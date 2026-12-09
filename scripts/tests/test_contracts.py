import hashlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

spec = importlib.util.spec_from_file_location('artifact', Path(__file__).parents[1] / 'contract-artifact.py')
artifact = importlib.util.module_from_spec(spec)
spec.loader.exec_module(artifact)


class ContractArtifactTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'Configuration').mkdir()
        self.pin = dict(version=1, repository='owner/backend', commit='a' * 40,
                        artifact='contracts/dist/mobile.zip', sha256='0' * 64)
        self.entry = dict(source='contracts/v1/login.json', local='Resources/Fixtures/login.json',
                          sha256=hashlib.sha256(b'{}').hexdigest(), kind='fixture', mobileBundle=True)
        self.install()

    def archive(self, entries=None, payloads=None):
        entries = [self.entry] if entries is None else entries
        payloads = {'contracts/v1/login.json': b'{}'} if payloads is None else payloads
        output = io.BytesIO()
        with zipfile.ZipFile(output, 'w') as z:
            z.writestr('index.json', json.dumps(dict(version=1, files=entries)))
            for name, data in payloads.items():
                z.writestr(name, data)
        return output.getvalue()

    def install(self, data=None):
        data = self.archive() if data is None else data
        self.pin['sha256'] = hashlib.sha256(data).hexdigest()
        (self.root / artifact.MANIFEST).write_text(json.dumps(self.pin))
        path = artifact.cache_path(self.root, self.pin)
        path.parent.mkdir(parents=True, exist_ok=True); path.write_bytes(data)
        return data

    def invalid_archive(self, data, message):
        self.install(data)
        with self.assertRaisesRegex(artifact.InvalidContract, message):
            artifact.load(self.root)

    def test_offline_prepare_and_cache_hit_never_fetch(self):
        with patch.object(artifact, 'fetch_github', side_effect=AssertionError('network')):
            self.assertEqual(artifact.main(['--root', str(self.root), '--fetch']), 0)
            self.assertEqual(artifact.main(['--root', str(self.root)]), 0)
            self.assertEqual(artifact.main(['--root', str(self.root), '--prepare']), 0)
        self.assertEqual((self.root / artifact.GENERATED / 'login.json').read_bytes(), b'{}')

    def test_clean_setup_fetches_only_exact_pin(self):
        data = self.archive(); artifact.cache_path(self.root, self.pin).unlink()
        with patch.object(artifact, 'fetch_github', return_value=data) as fetch:
            self.assertEqual(artifact.main(['--root', str(self.root), '--fetch']), 0)
            fetch.assert_called_once_with(self.pin)

    def test_missing_cache_has_actionable_setup_message(self):
        artifact.cache_path(self.root, self.pin).unlink()
        with self.assertRaisesRegex(artifact.InvalidContract, 'make contracts-fetch'):
            artifact.load(self.root)

    def test_corrupt_archive_is_not_repaired_by_validation(self):
        path = artifact.cache_path(self.root, self.pin); path.write_bytes(b'corrupt')
        with self.assertRaisesRegex(artifact.InvalidContract, 'SHA-256 mismatch'):
            artifact.load(self.root)
        self.assertEqual(path.read_bytes(), b'corrupt')

    def test_invalid_pin_never_accepts_latest(self):
        for field, value in [('commit', 'latest'), ('sha256', 'oops'), ('artifact', '../evil.zip'), ('version', True)]:
            pin = dict(self.pin); pin[field] = value
            (self.root / artifact.MANIFEST).write_text(json.dumps(pin))
            with self.assertRaises(artifact.InvalidContract): artifact.manifest(self.root)

    def test_duplicate_manifest_keys_rejected(self):
        (self.root / artifact.MANIFEST).write_text('{"version":1,"version":1}')
        with self.assertRaisesRegex(artifact.InvalidContract, 'duplicate JSON key'):
            artifact.manifest(self.root)

    def test_missing_entry_and_unindexed_file_rejected(self):
        self.invalid_archive(self.archive(payloads={}), 'missing indexed')
        self.invalid_archive(self.archive(payloads={'contracts/v1/login.json': b'{}', 'extra.json': b'{}'}), 'missing from its index')

    def test_entry_hash_and_conflicting_mapping_rejected(self):
        self.invalid_archive(self.archive(payloads={'contracts/v1/login.json': b'[]'}), 'checksum mismatch')
        self.invalid_archive(self.archive(entries=[self.entry, self.entry]), 'duplicate/conflicting')

    def test_unsafe_member_rejected(self):
        self.invalid_archive(self.archive(payloads={'../outside.json': b'{}'}), 'unsafe artifact path')

    def test_duplicate_archive_members_and_symlink_entries_rejected(self):
        import warnings
        output = io.BytesIO()
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', UserWarning)
            with zipfile.ZipFile(output, 'w') as archive:
                archive.writestr('index.json', '{}')
                archive.writestr('index.json', '{}')
        self.invalid_archive(output.getvalue(), 'duplicate ZIP entries')
        output = io.BytesIO()
        with zipfile.ZipFile(output, 'w') as archive:
            entry = zipfile.ZipInfo('linked.json'); entry.external_attr = 0o120777 << 16
            archive.writestr(entry, '/outside')
        self.invalid_archive(output.getvalue(), 'regular files')

    def test_asset_catalog_metadata_is_not_a_contract(self):
        fixtures = artifact.load(self.root); artifact.prepare(self.root, fixtures)
        asset = self.root / 'Resources/Assets.xcassets'; asset.mkdir()
        (asset / 'Contents.json').write_text('{}')
        artifact.validate_prepared(self.root, fixtures)

    def test_schema_cannot_be_bundled(self):
        entry = dict(self.entry, kind='schema')
        self.invalid_archive(self.archive(entries=[entry]), 'invalid or duplicate mobile')

    def test_schema_is_cached_but_not_prepared(self):
        entry = dict(self.entry, kind='schema', mobileBundle=False)
        self.install(self.archive(entries=[entry])); self.assertEqual(artifact.load(self.root), {})

    def test_modified_missing_and_extra_generated_files_fail(self):
        fixtures = artifact.load(self.root); artifact.prepare(self.root, fixtures)
        path = self.root / artifact.GENERATED / 'login.json'; path.write_bytes(b'[]')
        with self.assertRaisesRegex(artifact.InvalidContract, 'checksum mismatch'):
            artifact.validate_prepared(self.root, fixtures)
        path.unlink()
        with self.assertRaisesRegex(artifact.InvalidContract, 'missing or unexpected'):
            artifact.validate_prepared(self.root, fixtures)
        artifact.prepare(self.root, fixtures)
        (self.root / 'Resources/unmanaged.json').write_bytes(b'{}')
        with self.assertRaisesRegex(artifact.InvalidContract, 'Unmanaged'):
            artifact.validate_prepared(self.root, fixtures)

    def test_symlink_cache_is_rejected(self):
        path = artifact.cache_path(self.root, self.pin); path.unlink()
        target = self.root / 'elsewhere'; target.write_bytes(self.archive()); path.symlink_to(target)
        with self.assertRaisesRegex(artifact.InvalidContract, 'symlink'):
            artifact.load(self.root)

    def test_failed_download_does_not_replace_existing_cache(self):
        path = artifact.cache_path(self.root, self.pin); original = path.read_bytes()
        with patch.object(artifact, 'fetch_github', return_value=b'bad'):
            self.assertEqual(artifact.main(['--root', str(self.root), '--check-upstream']), 1)
        self.assertEqual(path.read_bytes(), original)
