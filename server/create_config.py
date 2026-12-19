"""Create credentials locally; never place the generated file in Git."""
import argparse
import json
from pathlib import Path
import secrets

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('destination', type=Path)
    parser.add_argument('--gateway', default='ronic-1')
    args = parser.parse_args()
    args.destination.parent.mkdir(parents=True, exist_ok=True)
    data = {'gateways': {args.gateway: {'writeToken': secrets.token_urlsafe(32)}},
            'viewers': [{'token': secrets.token_urlsafe(32), 'gateways': [args.gateway]}]}
    # Exclusive creation prevents accidentally rotating a running installation.
    with args.destination.open('x', encoding='utf-8') as f:
        json.dump(data, f, indent=2)
    print('Configurația a fost creată. Păstrează fișierul privat; conține cheile de acces.')
