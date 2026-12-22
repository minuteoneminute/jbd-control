"""Receive battery observations. There are deliberately no BMS command routes."""
from datetime import datetime, timezone
from contextlib import contextmanager
import json
import os
from pathlib import Path
import re
import secrets
import sqlite3
from typing import Annotated, Literal

from fastapi import FastAPI, Header, HTTPException, Response
from pydantic import BaseModel, ConfigDict, Field, model_validator


@contextmanager
def connection(path):
    db = sqlite3.connect(path, timeout=10)
    try:
        with db:
            yield db
    finally:
        db.close()


class Sample(BaseModel):
    model_config = ConfigDict(extra='forbid', allow_inf_nan=False)
    time: datetime
    voltage: Annotated[float, Field(ge=0, le=1000)]
    current: Annotated[float, Field(ge=-100000, le=100000)]
    remaining: Annotated[float, Field(ge=0, le=100000)]
    capacity: Annotated[float, Field(ge=0, le=100000)]
    cycles: Annotated[int, Field(ge=0, le=65535)]
    soc: Annotated[int, Field(ge=0, le=100)]
    balance: Annotated[int, Field(ge=0, le=0xffffffff)]
    protections: Annotated[int, Field(ge=0, le=65535)]
    fet: Annotated[int, Field(ge=0, le=255)]
    cellCount: Annotated[int, Field(ge=1, le=32)]
    firmware: Annotated[str, Field(max_length=80)]
    production: Annotated[str, Field(max_length=80)]
    sourceProtocol: Literal['jbd', 'bmsMonitoring'] = 'jbd'
    additionalAlarms: Annotated[list[Annotated[str, Field(max_length=160)]], Field(max_length=16)] = Field(default_factory=list)
    temperatures: Annotated[list[Annotated[float, Field(ge=-100, le=200)]], Field(max_length=32)]
    cells: Annotated[list[Annotated[float, Field(ge=0, le=10)]], Field(max_length=32)]

    @model_validator(mode='after')
    def consistent(self):
        if self.time.tzinfo is None:
            raise ValueError('Measurement timestamp must include a timezone')
        if self.time.timestamp() > datetime.now(timezone.utc).timestamp() + 120:
            raise ValueError('Measurement timestamp is in the future')
        if len(self.cells) != self.cellCount:
            raise ValueError('Cell count differs from measurements')
        return self


class Battery(BaseModel):
    model_config = ConfigDict(extra='forbid')
    id: Annotated[str, Field(pattern=r'^[A-Za-z0-9:_-]{1,80}$')]
    name: Annotated[str, Field(min_length=1, max_length=160)]
    model: Annotated[str, Field(max_length=160)]
    connected: bool
    sample: Sample | None = None


class Snapshot(BaseModel):
    model_config = ConfigDict(extra='forbid')
    batteries: Annotated[list[Battery], Field(max_length=32)]

    @model_validator(mode='after')
    def unique(self):
        if len({b.id for b in self.batteries}) != len(self.batteries):
            raise ValueError('Duplicate battery identifiers')
        return self


class BodyLimit:
    def __init__(self, app, maximum=65536):
        self.app, self.maximum = app, maximum

    async def __call__(self, scope, receive, send):
        if scope['type'] != 'http' or scope['method'] not in ('POST', 'PUT', 'PATCH'):
            return await self.app(scope, receive, send)
        messages, length = [], 0
        while True:
            message = await receive()
            if message['type'] == 'http.disconnect':
                return
            length += len(message.get('body', b''))
            if length > self.maximum:
                return await Response('Request too large', status_code=413)(scope, receive, send)
            messages.append(message)
            if not message.get('more_body', False):
                break

        async def replay():
            if messages:
                return messages.pop(0)
            return await receive()

        await self.app(scope, replay, send)


def create_app(config: dict, database: str | Path):
    gateways, viewers = config['gateways'], config['viewers']
    tokens = []
    for gateway, credential in gateways.items():
        if not re.fullmatch(r'[A-Za-z0-9_-]{1,80}', gateway):
            raise ValueError('Invalid gateway ID')
        tokens.append(credential['writeToken'])
    for viewer in viewers:
        if not viewer['gateways'] or any(g not in gateways for g in viewer['gateways']):
            raise ValueError('Invalid viewer scope')
        tokens.append(viewer['token'])
    if not tokens or any(len(t) < 32 for t in tokens) or len(set(tokens)) != len(tokens):
        raise ValueError('Use distinct credentials of at least 32 characters')
    database = str(database)
    Path(database).parent.mkdir(parents=True, exist_ok=True)
    with connection(database) as db:
        db.execute('PRAGMA journal_mode=WAL')
        db.execute('CREATE TABLE IF NOT EXISTS snapshots (gateway TEXT PRIMARY KEY, received REAL NOT NULL, data TEXT NOT NULL)')
    app = FastAPI(docs_url=None, redoc_url=None, openapi_url=None)
    app.add_middleware(BodyLimit)

    @app.middleware('http')
    async def privacy_headers(request, next_handler):
        response = await next_handler(request)
        response.headers['Cache-Control'] = 'no-store'
        response.headers['X-Content-Type-Options'] = 'nosniff'
        return response

    def matches(header, expected):
        supplied = header[7:] if header and header.startswith('Bearer ') else ''
        return bool(supplied) and secrets.compare_digest(supplied.encode(), expected.encode())

    @app.get('/health')
    def health():
        return {'status': 'ok'}

    @app.post('/api/v1/gateways/{gateway}/batteries')
    def publish(gateway: str, body: Snapshot, authorization: str | None = Header(default=None)):
        credential = gateways.get(gateway)
        if credential is None or not matches(authorization, credential['writeToken']):
            raise HTTPException(403, 'Access denied')
        received = datetime.now(timezone.utc).timestamp()
        with connection(database) as db:
            db.execute('INSERT OR REPLACE INTO snapshots VALUES (?,?,?)',
                       (gateway, received, body.model_dump_json()))
        return {'accepted': len(body.batteries)}

    @app.get('/api/v1/batteries')
    def read(authorization: str | None = Header(default=None)):
        allowed = set()
        for viewer in viewers:
            if matches(authorization, viewer['token']):
                allowed.update(viewer['gateways'])
        if not allowed:
            raise HTTPException(403, 'Access denied')
        with connection(database) as db:
            rows = db.execute('SELECT gateway,received,data FROM snapshots').fetchall()
        now = datetime.now(timezone.utc).timestamp()
        result = []
        for gateway, received, data in rows:
            if gateway not in allowed:
                continue
            online = 0 <= now - received <= 60
            for battery in json.loads(data)['batteries']:
                sample = battery['sample']
                age = None if sample is None else now - datetime.fromisoformat(sample['time'].replace('Z', '+00:00')).timestamp()
                result.append({**battery, 'gateway': gateway,
                    'receivedAt': datetime.fromtimestamp(received, timezone.utc).isoformat(),
                    'gatewayOnline': online,
                    'fresh': bool(online and battery['connected'] and age is not None and -2 <= age <= 210)})
        return {'serverTime': datetime.now(timezone.utc).isoformat(), 'batteries': result}

    return app


def app_from_env():
    with open(os.environ['RONIC_CONFIG'], encoding='utf-8') as f:
        config = json.load(f)
    return create_app(config, os.environ.get('RONIC_DATABASE', '/data/ronic.db'))
