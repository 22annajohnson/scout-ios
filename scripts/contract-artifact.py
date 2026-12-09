#!/usr/bin/env python3
"""Pinned backend contract artifact. Network access is explicit; builds prepare offline."""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path, PurePosixPath
import re
import shutil
import stat
import subprocess
import sys
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = Path('Configuration/contract-source.json')
GENERATED = Path('Resources/ContractCache')
MAX_ARCHIVE = 8 * 1024 * 1024


class InvalidContract(ValueError):
    pass


def unique(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise InvalidContract(f'duplicate JSON key: {key}')
        result[key] = value
    return result


def read_json(data):
    try:
        return json.loads(data, object_pairs_hook=unique)
    except (ValueError, UnicodeError) as error:
        raise InvalidContract(f'invalid JSON: {error}') from error


def fields(value, expected, where):
    if not isinstance(value, dict) or set(value) != set(expected):
        raise InvalidContract(f'{where}: expected fields {sorted(expected)}')


def matches(value, pattern, where):
    if not isinstance(value, str) or not re.fullmatch(pattern, value):
        raise InvalidContract(f'{where}: invalid value')


def safe_path(value):
    matches(value, r'[A-Za-z0-9_./-]+', 'artifact path')
    path = PurePosixPath(value)
    if path.is_absolute() or '..' in path.parts or str(path) != value:
        raise InvalidContract(f'unsafe artifact path: {value}')
    return path


def manifest(root):
    try:
        value = read_json((root / MANIFEST).read_bytes())
    except OSError as error:
        raise InvalidContract(f'{MANIFEST}: {error}') from error
    fields(value, ['version', 'repository', 'commit', 'artifact', 'sha256'], 'manifest')
    if type(value['version']) is not int or value['version'] != 1:
        raise InvalidContract('unsupported manifest version')
    matches(value['repository'], r'[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+', 'repository')
    matches(value['commit'], r'[0-9a-f]{40}', 'commit must be a full immutable SHA')
    matches(value['sha256'], r'[0-9a-f]{64}', 'archive SHA-256')
    safe_path(value['artifact'])
    if not value['artifact'].endswith('.zip'):
        raise InvalidContract('artifact must be a ZIP path')
    return value


def cache_path(root, pin):
    return root / '.cache/contracts' / pin['sha256'] / 'artifact.zip'


def no_symlinks(root, path):
    relative = path.relative_to(root)
    if any((root / part).is_symlink() for part in [relative, *relative.parents]):
        raise InvalidContract(f'symlink is not allowed: {relative}')


def unpack(data, pin):
    if len(data) > MAX_ARCHIVE or hashlib.sha256(data).hexdigest() != pin['sha256']:
        raise InvalidContract('artifact SHA-256 mismatch; restore the pinned artifact, never regenerate hashes during validation')
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            entries = archive.infolist()
            names = [entry.filename for entry in entries]
            if len(names) != len(set(names)):
                raise InvalidContract('duplicate ZIP entries')
            if sum(entry.file_size for entry in entries) > 32 * 1024 * 1024:
                raise InvalidContract('artifact exceeds expanded size limit')
            for entry in entries:
                safe_path(entry.filename)
                if entry.is_dir() or stat.S_ISLNK(entry.external_attr >> 16):
                    raise InvalidContract('artifact entries must be regular files')
            if 'index.json' not in names:
                raise InvalidContract('artifact missing index.json')
            index = read_json(archive.read('index.json'))
            fields(index, ['version', 'files'], 'artifact index')
            if type(index['version']) is not int or index['version'] != 1 or not isinstance(index['files'], list) or not index['files']:
                raise InvalidContract('unsupported or empty artifact index')
            sources, locals_seen, bundle_names = set(), set(), set()
            fixtures = {}
            for entry in index['files']:
                fields(entry, ['source', 'local', 'sha256', 'kind', 'mobileBundle'], 'index entry')
                source = str(safe_path(entry['source']))
                local = str(safe_path(entry['local']))
                matches(entry['sha256'], r'[0-9a-f]{64}', 'entry SHA-256')
                if source in sources or local in locals_seen:
                    raise InvalidContract(f'duplicate/conflicting mapping: {source}')
                sources.add(source); locals_seen.add(local)
                if entry['kind'] not in ('schema', 'fixture') or type(entry['mobileBundle']) is not bool:
                    raise InvalidContract('invalid asset kind or mobileBundle flag')
                if source not in names:
                    raise InvalidContract(f'missing indexed file: {source}')
                payload = archive.read(source)
                if hashlib.sha256(payload).hexdigest() != entry['sha256']:
                    raise InvalidContract(f'checksum mismatch: {source}')
                read_json(payload)
                if entry['mobileBundle']:
                    name = PurePosixPath(local).name
                    if entry['kind'] != 'fixture' or not name.endswith('.json') or name in bundle_names:
                        raise InvalidContract(f'invalid or duplicate mobile fixture: {name}')
                    bundle_names.add(name); fixtures[name] = payload
            if set(names) != sources | {'index.json'}:
                raise InvalidContract('archive contains files missing from its index')
            return fixtures
    except (zipfile.BadZipFile, KeyError, RuntimeError) as error:
        raise InvalidContract(f'invalid artifact ZIP: {error}') from error


def fetch_github(pin):
    endpoint = f"repos/{pin['repository']}/contents/{pin['artifact']}?ref={pin['commit']}"
    try:
        result = subprocess.run(['gh', 'api', endpoint], check=True, capture_output=True, timeout=60)
        value = json.loads(result.stdout)
        if value.get('type') != 'file' or value.get('encoding') != 'base64':
            raise ValueError('expected file content')
        return base64.b64decode(''.join(value['content'].split()), validate=True)
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        raise InvalidContract('Pinned artifact fetch failed. Check gh authentication and repository/commit access; no cache was changed.') from error


def load(root):
    pin = manifest(root); path = cache_path(root, pin); no_symlinks(root, path)
    try:
        data = path.read_bytes()
    except OSError as error:
        raise InvalidContract('Pinned artifact cache missing. Run make contracts-fetch once with network access.') from error
    return unpack(data, pin)


def prepare(root, fixtures):
    target = root / GENERATED; no_symlinks(root, target)
    target.parent.mkdir(parents=True, exist_ok=True)
    # Replace only this generated directory, never other resources or user files.
    with tempfile.TemporaryDirectory(dir=target.parent, prefix='.contract-stage-') as stage:
        stage = Path(stage)
        for name, data in fixtures.items():
            (stage / name).write_bytes(data)
        if target.exists():
            shutil.rmtree(target)
        stage.rename(target)


def validate_prepared(root, fixtures):
    target = root / GENERATED; no_symlinks(root, target)
    actual = {path.name for path in target.glob('*')} if target.exists() else set()
    if actual != set(fixtures):
        raise InvalidContract('Generated fixtures missing or unexpected. Run make contracts-prepare; do not edit generated files.')
    for name, data in fixtures.items():
        path = target / name; no_symlinks(root, path)
        if not path.is_file() or path.read_bytes() != data:
            raise InvalidContract(f'Generated fixture checksum mismatch: {name}; run make contracts-prepare')
    extras = [p for p in (root / 'Resources').rglob('*.json') if GENERATED not in p.relative_to(root).parents
              and not any(part.endswith('.xcassets') for part in p.parts)]
    if extras:
        raise InvalidContract('Unmanaged contract JSON in Resources: ' + ', '.join(str(p.relative_to(root)) for p in extras))


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT)
    parser.add_argument('--fetch', action='store_true', help='explicit pinned download on cache miss; then prepare fixtures')
    parser.add_argument('--check-upstream', action='store_true', help='explicitly verify pinned remote archive even on cache hit')
    parser.add_argument('--prepare', action='store_true', help='materialize Debug fixtures from verified local cache, offline')
    args = parser.parse_args(argv); root = args.root.resolve()
    try:
        pin = manifest(root); path = cache_path(root, pin); no_symlinks(root, path)
        if args.check_upstream or (args.fetch and not path.exists()):
            data = fetch_github(pin); unpack(data, pin)
            path.parent.mkdir(parents=True, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
                temp.write(data); temporary = Path(temp.name)
            temporary.replace(path)
        fixtures = load(root)
        if args.fetch or args.prepare:
            prepare(root, fixtures)
        validate_prepared(root, fixtures)
        print(f'Validated pinned artifact and {len(fixtures)} generated mobile fixtures (offline unless explicitly fetching).')
        return 0
    except (InvalidContract, OSError) as error:
        print(f'Contract artifact error: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
