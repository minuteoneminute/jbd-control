"""Package the self-hosted server using an explicit list of public files."""
import argparse
import json
from pathlib import Path
import re
import subprocess
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
PUBLIC_FILES = (
    '.dockerignore', '.env.example', '.gitignore', 'Caddyfile', 'Dockerfile',
    'README.md', 'compose.yaml', 'create_config.py', 'requirements.txt',
    'requirements-test.txt', 'ronic_server.py', 'test_server.py', 'test_config_generator.py',
)


def build_server_bundle(version, source_commit, destination, server_root=None):
    if not re.fullmatch(r'\d+\.\d+\.\d+(?:-[A-Za-z0-9._-]+)?', version):
        raise ValueError('Invalid package version')
    if not re.fullmatch(r'[0-9a-f]{40}', source_commit):
        raise ValueError('Expected the full source commit SHA')
    server_root = Path(server_root) if server_root else ROOT / 'server'
    # Read everything before creating the output, including missing-file errors.
    files = {
        name: (server_root / name).read_text(encoding='utf-8').replace('\r\n', '\n').encode('utf-8')
        for name in PUBLIC_FILES
    }
    files['PACKAGE.json'] = (json.dumps({
        'name': 'Ronic Monitor Server', 'version': version,
        'sourceCommit': source_commit, 'apiVersion': 1,
    }, indent=2) + '\n').encode('utf-8')
    destination = Path(destination)
    destination.mkdir(parents=True, exist_ok=True)
    path = destination / f'Ronic-Monitor-Server-{version}.zip'
    prefix = f'ronic-monitor-server-{version}/'
    with ZipFile(path, 'w', compression=ZIP_DEFLATED, compresslevel=9) as archive:
        for name, data in sorted(files.items()):
            info = ZipInfo(prefix + name, date_time=(2020, 1, 1, 0, 0, 0))
            info.create_system = 3
            info.external_attr = 0o100644 << 16
            info.compress_type = ZIP_DEFLATED
            archive.writestr(info, data, compresslevel=9)
    return path


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('version')
    parser.add_argument('--destination', type=Path, default=ROOT / 'dist')
    args = parser.parse_args()
    commit = subprocess.check_output(
        ['git', '-C', str(ROOT), 'rev-parse', 'HEAD'], text=True).strip()
    result = build_server_bundle(args.version, commit, args.destination)
    print(result)
