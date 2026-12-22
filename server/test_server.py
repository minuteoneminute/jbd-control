from datetime import datetime, timedelta, timezone
import json
from pathlib import Path
import tempfile
import unittest
from fastapi.testclient import TestClient
from ronic_server import create_app, connection

WRITER = 'writer_test_' + 'a' * 32
WRITER_B = 'writer_test_' + 'b' * 32
VIEWER = 'viewer_test_' + 'c' * 32


def battery(identifier='AA:BB:CC:DD:EE:FF'):
    return {'id': identifier, 'name': 'Baterie încercare', 'model': 'JBD',
        'connected': True, 'sample': {
            'time': datetime.now(timezone.utc).isoformat(), 'voltage': 13.3,
            'current': -5.0, 'remaining': 78, 'capacity': 100, 'cycles': 3,
            'soc': 78, 'balance': 0, 'protections': 0, 'fet': 3,
            'cellCount': 4, 'firmware': '2.10', 'production': '2025-01-01',
            'temperatures': [20.0], 'cells': [3.3, 3.3, 3.3, 3.4]}}


class ServerTests(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory(prefix='ronic_server_test_')
        self.db = Path(self.dir.name) / 'test.db'
        self.app = create_app({'gateways': {'one': {'writeToken': WRITER},
            'two': {'writeToken': WRITER_B}}, 'viewers': [{'token': VIEWER, 'gateways': ['one']}]}, self.db)
        self.client = TestClient(self.app)

    def tearDown(self):
        self.client.close()
        self.dir.cleanup()

    def publish(self, items, gateway='one', token=WRITER):
        return self.client.post(f'/api/v1/gateways/{gateway}/batteries',
            headers={'Authorization': f'Bearer {token}'}, json={'batteries': items})

    def read(self, token=VIEWER):
        return self.client.get('/api/v1/batteries', headers={'Authorization': f'Bearer {token}'})

    def test_roundtrip_and_persistence(self):
        self.assertEqual(self.publish([battery()]).status_code, 200)
        result = self.read()
        self.assertEqual(result.status_code, 200)
        row = result.json()['batteries'][0]
        self.assertTrue(row['fresh'])
        self.assertEqual(row['sample']['cells'], [3.3, 3.3, 3.3, 3.4])
        self.assertEqual(row['name'], 'Baterie încercare')
        self.assertEqual(result.headers['cache-control'], 'no-store')
        with connection(self.db) as db:
            self.assertEqual(db.execute('SELECT count(*) FROM snapshots').fetchone()[0], 1)

    def test_legacy_telemetry_preserves_protocol_and_extra_sensor_alarms(self):
        item = battery()
        item['sample'].update(sourceProtocol='bmsMonitoring',
            additionalAlarms=['Circuit de măsurare celule întrerupt'], firmware='Neraportat')
        self.assertEqual(self.publish([item]).status_code, 200)
        observed = self.read().json()['batteries'][0]['sample']
        self.assertEqual(observed['sourceProtocol'], 'bmsMonitoring')
        self.assertEqual(observed['additionalAlarms'], item['sample']['additionalAlarms'])
        item['sample']['sourceProtocol'] = 'unknown'
        self.assertEqual(self.publish([item]).status_code, 422)

    def test_roles_scopes_and_no_command_routes(self):
        self.assertEqual(self.read(token=WRITER).status_code, 403)
        self.assertEqual(self.read(token='wrong').status_code, 403)
        self.assertEqual(self.publish([battery()], token=VIEWER).status_code, 403)
        self.assertEqual(self.publish([battery()], gateway='two').status_code, 403)
        self.assertEqual(self.publish([battery()], gateway='two', token=WRITER_B).status_code, 200)
        self.assertEqual(self.read().json()['batteries'], [])
        self.assertEqual(self.client.post('/api/v1/commands', json={'mos': False}).status_code, 404)

    def test_stale_measurements_and_offline_gateway(self):
        item = battery()
        item['sample']['time'] = (datetime.now(timezone.utc) - timedelta(minutes=5)).isoformat()
        self.assertEqual(self.publish([item]).status_code, 200)
        row = self.read().json()['batteries'][0]
        self.assertFalse(row['fresh'])
        self.assertTrue(row['gatewayOnline'])
        self.assertEqual(self.publish([battery()]).status_code, 200)
        with connection(self.db) as db:
            db.execute('UPDATE snapshots SET received = received - 120')
        row = self.read().json()['batteries'][0]
        self.assertFalse(row['fresh'])
        self.assertFalse(row['gatewayOnline'])

    def test_three_minute_sampling_remains_recent_until_tolerance_expires(self):
        item = battery()
        item['sample']['time'] = (datetime.now(timezone.utc) - timedelta(seconds=185)).isoformat()
        self.assertEqual(self.publish([item]).status_code, 200)
        row = self.read().json()['batteries'][0]
        self.assertTrue(row['fresh'])
        item['sample']['time'] = (datetime.now(timezone.utc) - timedelta(seconds=220)).isoformat()
        self.assertEqual(self.publish([item]).status_code, 200)
        self.assertFalse(self.read().json()['batteries'][0]['fresh'])

    def test_invalid_data_and_oversized_body_rejected(self):
        item = battery()
        item['sample']['cellCount'] = 5
        self.assertEqual(self.publish([item]).status_code, 422)
        item = battery()
        item['sample']['time'] = datetime.now().isoformat()
        self.assertEqual(self.publish([item]).status_code, 422)
        item = battery()
        item['sample']['time'] = (datetime.now(timezone.utc) + timedelta(days=1)).isoformat()
        self.assertEqual(self.publish([item]).status_code, 422)
        self.assertEqual(self.publish([battery(), battery()]).status_code, 422)
        item = battery()
        item['parameters'] = {'0': 10000}
        self.assertEqual(self.publish([item]).status_code, 422)
        response = self.client.post('/api/v1/gateways/one/batteries',
            headers={'Authorization': f'Bearer {WRITER}', 'Content-Type': 'application/json'},
            content=json.dumps({'data': 'x' * 65536}))
        self.assertEqual(response.status_code, 413)

    def test_empty_snapshot_removes_previously_published_batteries(self):
        self.publish([battery()])
        self.publish([])
        self.assertEqual(self.read().json()['batteries'], [])


if __name__ == '__main__':
    unittest.main()
