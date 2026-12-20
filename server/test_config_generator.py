import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest


class ConfigGeneratorTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='ronic_config_test_')
        self.root = Path(self.temporary.name).resolve()
        self.assertEqual(self.root.parent, Path(tempfile.gettempdir()).resolve())
        self.assertTrue(self.root.name.startswith('ronic_config_test_'))
        self.target = self.root / 'private/ronic.json'
        self.script = Path(__file__).with_name('create_config.py')

    def tearDown(self):
        self.temporary.cleanup()

    def run_generator(self, *args):
        return subprocess.run([sys.executable, str(self.script), str(self.target), *args],
            capture_output=True, env={**os.environ, 'PYTHONIOENCODING': 'ascii'})

    def test_redirected_ascii_console_succeeds_without_printing_credentials(self):
        result = self.run_generator('--gateway', 'site-2')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(result.stdout.isascii())
        config = json.loads(self.target.read_text())
        writer = config['gateways']['site-2']['writeToken']
        viewer = config['viewers'][0]['token']
        self.assertNotEqual(writer, viewer)
        self.assertGreaterEqual(len(writer), 32)
        self.assertEqual(config['viewers'][0]['gateways'], ['site-2'])
        self.assertNotIn(writer.encode(), result.stdout + result.stderr)
        self.assertNotIn(viewer.encode(), result.stdout + result.stderr)
        if os.name == 'posix':
            self.assertEqual(stat.S_IMODE(self.target.stat().st_mode), 0o600)
            self.assertEqual(stat.S_IMODE(self.target.parent.stat().st_mode), 0o700)

    def test_existing_configuration_is_never_overwritten(self):
        self.assertEqual(self.run_generator().returncode, 0)
        original = self.target.read_bytes()
        self.assertNotEqual(self.run_generator().returncode, 0)
        self.assertEqual(self.target.read_bytes(), original)

    def test_invalid_gateway_id_fails_before_creating_configuration(self):
        for gateway in ['../bad', '', 'with spaces', 'x' * 81]:
            self.assertNotEqual(self.run_generator('--gateway', gateway).returncode, 0)
            self.assertFalse(self.target.exists())


if __name__ == '__main__':
    unittest.main()
