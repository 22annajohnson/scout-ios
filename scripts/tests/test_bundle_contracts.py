import hashlib
import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('bundle_contracts', Path(__file__).parents[1] / 'check-bundle-contracts.py')
validator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(validator)


class BundleContractTests(unittest.TestCase):
    def test_debug_requires_exact_bytes_and_single_copy(self):
        with tempfile.TemporaryDirectory() as directory:
            bundle = Path(directory)
            mappings = [{'local': 'Resources/Fixtures/fixture.json', 'sha256': hashlib.sha256(b'{}').hexdigest()}]
            with self.assertRaisesRegex(ValueError, 'found 0'):
                validator.check('Debug', bundle, mappings)
            (bundle / 'fixture.json').write_bytes(b'{}')
            validator.check('Debug', bundle, mappings)
            (bundle / 'fixture.json').write_bytes(b'changed')
            with self.assertRaisesRegex(ValueError, 'checksum mismatch'):
                validator.check('Debug', bundle, mappings)
            (bundle / 'nested').mkdir()
            (bundle / 'nested/fixture.json').write_bytes(b'{}')
            with self.assertRaisesRegex(ValueError, 'found 2'):
                validator.check('Debug', bundle, mappings)

    def test_release_rejects_even_unmanifested_json(self):
        with tempfile.TemporaryDirectory() as directory:
            bundle = Path(directory)
            validator.check('Release', bundle, [])
            (bundle / 'new-fixture.json').write_bytes(b'{}')
            with self.assertRaisesRegex(ValueError, 'Release contains'):
                validator.check('Release', bundle, [])

    def test_debug_rejects_unmanifested_json(self):
        with tempfile.TemporaryDirectory() as directory:
            bundle = Path(directory)
            (bundle / 'stale-fixture.json').write_bytes(b'{}')
            with self.assertRaisesRegex(ValueError, 'Debug contains unmanifested'):
                validator.check('Debug', bundle, [])

    def test_missing_bundle_or_unknown_configuration_fails(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaisesRegex(ValueError, 'missing built app'):
                validator.check('Release', Path(directory) / 'absent.app', [])
            with self.assertRaisesRegex(ValueError, 'configuration must'):
                validator.check('Typo', Path(directory), [])
