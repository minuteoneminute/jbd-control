"""Restore only the CI signing files; never print signing values."""
import base64
import os
import pathlib
import sys

root = pathlib.Path(__file__).resolve().parents[1] / 'app' / 'android'
key = root / 'upload-keystore.jks'
config = root / 'key.properties'
if '--clean' in sys.argv:
    key.unlink(missing_ok=True)
    config.unlink(missing_ok=True)
else:
    values = {name: os.environ[name] for name in ['KEYSTORE', 'STORE_PASSWORD', 'KEY_PASSWORD', 'KEY_ALIAS']}
    if not all(values.values()):
        raise SystemExit('Signing secrets are missing.')
    def property_value(value):
        return value.replace('\\', '\\\\').replace('\n', '\\n').replace('\r', '\\r')
    key.write_bytes(base64.b64decode(values['KEYSTORE'], validate=True))
    config.write_text('storeFile=../upload-keystore.jks\n' + '\n'.join([
        'storePassword=' + property_value(values['STORE_PASSWORD']),
        'keyPassword=' + property_value(values['KEY_PASSWORD']),
        'keyAlias=' + property_value(values['KEY_ALIAS']),
    ]) + '\n', encoding='utf-8')
