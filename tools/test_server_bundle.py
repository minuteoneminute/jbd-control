import json
from pathlib import Path
import shutil
import tempfile
import unittest
from zipfile import ZipFile
from server_bundle import PUBLIC_FILES, ROOT, build_server_bundle


class BundleTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='ronic_bundle_test_')
        self.root = Path(self.temporary.name).resolve()
        # All fixture deletion is confined to this newly created temp directory.
        self.assertEqual(self.root.parent, Path(tempfile.gettempdir()).resolve())
        self.assertTrue(self.root.name.startswith('ronic_bundle_test_'))
        self.server = self.root / 'server'
        self.server.mkdir()
        for name in PUBLIC_FILES:
            shutil.copyfile(ROOT / 'server' / name, self.server / name)

    def tearDown(self):
        self.temporary.cleanup()

    def test_only_public_installation_files_are_included_and_archive_is_reproducible(self):
        private = self.server / 'private'
        private.mkdir()
        marker = 'fixture-private-content-not-for-distribution'
        (private / 'ronic.json').write_text(marker)
        for name in ['.env', 'ronic.db', 'upload-keystore.jks', 'temporary.txt']:
            (self.server / name).write_text(marker)
        a = build_server_bundle('1.0.11', 'a' * 40, self.root / 'first', self.server)
        b = build_server_bundle('1.0.11', 'a' * 40, self.root / 'second', self.server)
        self.assertEqual(a.read_bytes(), b.read_bytes())
        with ZipFile(a) as archive:
            self.assertIsNone(archive.testzip())
            prefix = 'ronic-monitor-server-1.0.11/'
            self.assertEqual(set(archive.namelist()),
                {prefix + name for name in PUBLIC_FILES} | {prefix + 'PACKAGE.json'})
            for name in archive.namelist():
                self.assertNotIn(marker.encode(), archive.read(name))
            manifest = json.loads(archive.read(prefix + 'PACKAGE.json'))
            self.assertEqual(manifest['sourceCommit'], 'a' * 40)
            self.assertEqual(manifest['apiVersion'], 1)
            self.assertIn(b'RONIC_DOMAIN=', archive.read(prefix + '.env.example'))

    def test_invalid_versions_cannot_create_paths_outside_the_destination(self):
        for version in ['../outside', '/absolute', '1.2.3/../other', 'release']:
            with self.assertRaises(ValueError):
                build_server_bundle(version, 'a' * 40, self.root / 'out', self.server)
        with self.assertRaises(ValueError):
            build_server_bundle('1.0.11', 'unknown', self.root / 'out', self.server)
        self.assertFalse((self.root / 'out').exists())

    def test_missing_deployment_file_fails_without_publishing_a_partial_archive(self):
        (self.server / 'Dockerfile').unlink()
        with self.assertRaises(FileNotFoundError):
            build_server_bundle('1.0.11', 'a' * 40, self.root / 'out', self.server)
        self.assertFalse((self.root / 'out').exists())


if __name__ == '__main__':
    unittest.main()
