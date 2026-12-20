"""Create credentials locally; never place the generated file in Git."""
import argparse
import json
import os
from pathlib import Path
import re
import secrets


def gateway_id(value):
    if not re.fullmatch(r'[A-Za-z0-9_-]{1,80}', value):
        raise argparse.ArgumentTypeError('Gateway ID must use 1-80 letters, digits, underscores or hyphens')
    return value

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('destination', type=Path)
    parser.add_argument('--gateway', type=gateway_id, default='ronic-1')
    args = parser.parse_args()
    args.destination.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    data = {'gateways': {args.gateway: {'writeToken': secrets.token_urlsafe(32)}},
            'viewers': [{'token': secrets.token_urlsafe(32), 'gateways': [args.gateway]}]}
    # Exclusive creation prevents accidentally rotating a running installation.
    descriptor = os.open(args.destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=2)
    # Also works when stdout is redirected under a legacy Windows code page.
    print('Configuratia a fost creata. Pastreaza fisierul privat; contine cheile de acces.')
