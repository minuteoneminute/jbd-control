import hashlib
import json
import os
import pathlib
import shutil
import subprocess
from server_bundle import build_server_bundle

root = pathlib.Path(__file__).resolve().parents[1]
name, code = os.environ['VERSION_NAME'], int(os.environ['VERSION_CODE'])
repository = os.environ.get('GITHUB_REPOSITORY', 'minuteoneminute/jbd-control')
destination = root / 'dist'
destination.mkdir(exist_ok=True)
apk = destination / f'Ronic-Battery-Manager-{name}.apk'
shutil.copyfile(root / 'app/build/app/outputs/flutter-apk/app-release.apk', apk)
source_commit = subprocess.check_output(['git', '-C', str(root), 'rev-parse', 'HEAD'], text=True).strip()
server = build_server_bundle(name, source_commit, destination)
manifest = {'versionName': name, 'versionCode': code, 'size': apk.stat().st_size,
    'sha256': hashlib.sha256(apk.read_bytes()).hexdigest(),
    'url': f'https://github.com/{repository}/releases/download/v{name}/{apk.name}',
    'notes': 'Eticheta de sus este Temperatura Baterie. Antetul are înălțime stabilă pentru textul actualizat acum, corectând saltul paginilor la citiri. Intervalul de citire și poziția de derulare se păstrează. Redenumește bateria este vizibilă în Config și în meniul fiecărei baterii din Bateriile mele. Numele se salvează local pentru bateria aleasă, inclusiv în timpul citirilor. Setările, parola Service și istoricul se păstrează.'}
(destination / 'update.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
(destination / 'SHA256SUMS.txt').write_text(
    f'{manifest["sha256"]}  {apk.name}\n'
    f'{hashlib.sha256(server.read_bytes()).hexdigest()}  {server.name}\n', encoding='utf-8')
