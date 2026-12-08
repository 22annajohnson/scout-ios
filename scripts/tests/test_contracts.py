"""Contract-maintenance failure cases; isolated temporary files, no network."""
import base64
import copy
import hashlib
import importlib.util
import json
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SPEC = importlib.util.spec_from_file_location('contracts', Path(__file__).resolve().parents[1] / 'validate-contracts.py')
contracts = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(contracts)


class ContractValidationTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.file = self.root / 'Resources/TestFixtures/positive.json'
        self.file.parent.mkdir(parents=True)
        self.file.write_bytes(b'{"value":1}\n')
        self.entry = {'source': 'contracts/test/fixtures/positive.json',
                      'local': 'Resources/TestFixtures/positive.json',
                      'sha256': hashlib.sha256(self.file.read_bytes()).hexdigest()}
        self.document = {'version': 1, 'contracts': [{'id': 'test-v1', 'capability': 'test-v1',
                         'repository': 'owner/backend', 'commit': 'a' * 40, 'files': [self.entry]}]}
        (self.root / 'Configuration').mkdir()
        self.save()

    def save(self):
        (self.root / contracts.MANIFEST).write_text(json.dumps(self.document), encoding='utf-8')

    def fails(self, message):
        self.save()
        with self.assertRaisesRegex(contracts.InvalidContract, message):
            contracts.validate(self.root)

    def test_valid_offline_check_is_read_only_and_never_uses_subprocess(self):
        before = (self.root / contracts.MANIFEST).read_bytes(), self.file.read_bytes()
        with patch.object(contracts.subprocess, 'run', side_effect=AssertionError('offline invoked process')):
            self.assertEqual(contracts.main(['--root', str(self.root)]), 0)
        self.assertEqual(before, ((self.root / contracts.MANIFEST).read_bytes(), self.file.read_bytes()))

    def test_missing_file(self):
        self.file.unlink()
        self.fails('missing mapped file')

    def test_corruption_fails_without_rewriting_manifest(self):
        before = (self.root / contracts.MANIFEST).read_bytes()
        self.file.write_bytes(b'changed')
        self.fails('SHA-256 mismatch')
        self.assertEqual(before, (self.root / contracts.MANIFEST).read_bytes())

    def test_inventory_detects_unmapped_fixtures_and_schemas(self):
        for name in ['Resources/TestFixtures/invalid/new.json', 'Resources/NewFixtures/example.json',
                     'Resources/new.schema.json']:
            with self.subTest(name=name):
                extra = self.root / name
                extra.parent.mkdir(parents=True, exist_ok=True)
                extra.write_text('{}')
                self.fails('missing from Configuration/contract-source.json')
                extra.unlink()

    def test_noncontract_assets_do_not_require_provenance(self):
        asset = self.root / 'Resources/Assets.xcassets/Contents.json'
        asset.parent.mkdir(parents=True)
        asset.write_text('{}')
        self.assertEqual(len(contracts.validate(self.root)), 1)

    def test_duplicate_or_conflicting_local_mappings(self):
        for digest in [self.entry['sha256'], 'b' * 64]:
            self.document['contracts'][0]['files'] = [self.entry, {**self.entry, 'sha256': digest}]
            self.fails('duplicate/conflicting local mapping')

    def test_duplicate_pinned_source_under_another_local_path(self):
        self.document['contracts'][0]['files'].append({**self.entry, 'local': 'Resources/TestFixtures/copy.json'})
        self.fails('duplicate/conflicting pinned source')

    def test_duplicate_contract_or_capability(self):
        duplicate = copy.deepcopy(self.document['contracts'][0])
        self.document['contracts'].append(duplicate)
        self.fails('duplicate contract id')
        duplicate['id'] = 'other-v1'
        self.fails('duplicate capability')

    def test_null_capability_for_session_contract(self):
        self.document['contracts'][0]['capability'] = None
        self.save()
        self.assertEqual(len(contracts.validate(self.root)), 1)

    def test_malformed_entries_and_unknown_fields(self):
        original = copy.deepcopy(self.document)
        mutations = [lambda d: d.update(version=True), lambda d: d.update(contracts=[]),
                     lambda d: d.update(extra=1), lambda d: d['contracts'][0].update(commit='main'),
                     lambda d: d['contracts'][0].update(repository='https://example.invalid'),
                     lambda d: d['contracts'][0].update(capability=3),
                     lambda d: d['contracts'][0].update(files=[]),
                     lambda d: d['contracts'][0]['files'][0].update(sha256='not-a-hash'),
                     lambda d: d['contracts'][0]['files'][0].update(extra=True),
                     lambda d: d['contracts'][0]['files'][0].pop('source')]
        for index, mutate in enumerate(mutations):
            with self.subTest(index=index):
                self.document = copy.deepcopy(original)
                mutate(self.document)
                self.fails('.')

    def test_malformed_json_and_duplicate_json_keys(self):
        for data in ['{', '{"version":1,"version":1,"contracts":[]}']:
            (self.root / contracts.MANIFEST).write_text(data)
            with self.assertRaisesRegex(contracts.InvalidContract, 'valid manifest'):
                contracts.validate(self.root)

    def test_unsafe_or_noncanonical_paths(self):
        for key, value in [('source', '../secret.json'), ('source', 'contracts/../secret.json'),
                           ('source', '/contracts/test.json'), ('local', 'Resources/TestFixtures/../escape.json'),
                           ('local', 'Resources//TestFixtures/positive.json'), ('local', 'Resources/ordinary.json')]:
            with self.subTest(path=value):
                original = self.entry[key]
                self.entry[key] = value
                self.fails('.')
                self.entry[key] = original

    def test_symlink_rejected(self):
        outside = self.root / 'outside.json'
        outside.write_bytes(self.file.read_bytes())
        self.file.unlink()
        self.file.symlink_to(outside)
        self.fails('symlink mappings')

    def test_upstream_check_uses_pinned_mapping_and_detects_wrong_original(self):
        mappings = contracts.validate(self.root)
        calls = []
        def fetch(repo, commit, source):
            calls.append((repo, commit, source))
            return self.file.read_bytes()
        contracts.check_upstream(mappings, fetch)
        self.assertEqual(calls, [('owner/backend', 'a' * 40, self.entry['source'])])
        with self.assertRaisesRegex(contracts.InvalidContract, 'upstream SHA-256 mismatch'):
            contracts.check_upstream(mappings, lambda *args: b'wrong original')

    def test_github_fetch_errors_are_actionable_without_leaking_output(self):
        with patch.object(contracts.subprocess, 'run', side_effect=subprocess.CalledProcessError(1, 'gh', stderr=b'SENSITIVE')):
            with self.assertRaises(contracts.InvalidContract) as raised:
                contracts.github_file('owner/backend', 'a' * 40, self.entry['source'])
        self.assertIn('Check gh authentication', str(raised.exception))
        self.assertNotIn('SENSITIVE', str(raised.exception))

    def test_github_fetch_decodes_exact_bytes(self):
        response = {'type': 'file', 'encoding': 'base64', 'content': base64.b64encode(self.file.read_bytes()).decode()}
        with patch.object(contracts.subprocess, 'run', return_value=subprocess.CompletedProcess('gh', 0, json.dumps(response).encode())) as run:
            self.assertEqual(contracts.github_file('owner/backend', 'a' * 40, self.entry['source']), self.file.read_bytes())
            self.assertIn('?ref=' + 'a' * 40, run.call_args.args[0][-1])


if __name__ == '__main__':
    unittest.main()
