#!/usr/bin/env python3
"""Read-only contract provenance checks. Offline unless --check-upstream is explicit."""
import argparse
import base64
import hashlib
import json
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = Path("Configuration/contract-source.json")


class InvalidContract(ValueError):
    pass


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        if key in result:
            raise InvalidContract(f"duplicate JSON key {key!r}")
        result[key] = value
    return result


def exact_keys(value, keys, where):
    if not isinstance(value, dict) or set(value) != set(keys):
        raise InvalidContract(f"{where}: expected exactly fields {', '.join(sorted(keys))}")


def matching(value, pattern, where):
    if not isinstance(value, str) or not re.fullmatch(pattern, value):
        raise InvalidContract(f"{where}: invalid value {value!r}")


def safe_path(value, prefix, where):
    matching(value, r"[A-Za-z0-9_./-]+", where)
    path = PurePosixPath(value)
    if (path.is_absolute() or '..' in path.parts or str(path) != value
            or not value.startswith(prefix + '/') or not value.endswith('.json')):
        raise InvalidContract(f"{where}: use a normalized relative JSON path under {prefix}/")
    return path


def contract_asset(path):
    """Independent inventory: all JSON in Resources/*Fixtures trees, plus any resource schema."""
    return path.suffix == '.json' and (
        path.name.endswith('.schema.json') or any(part.endswith('Fixtures') for part in path.parts[:-1]))


def load_mappings(root):
    try:
        manifest = json.loads((root / MANIFEST).read_text(encoding='utf-8'), object_pairs_hook=unique_object)
    except (OSError, ValueError) as error:
        raise InvalidContract(f"{MANIFEST}: cannot read valid manifest: {error}") from error
    exact_keys(manifest, ['version', 'contracts'], str(MANIFEST))
    if type(manifest['version']) is not int or manifest['version'] != 1:
        raise InvalidContract(f"{MANIFEST}: unsupported manifest version; expected integer 1")
    contracts = manifest['contracts']
    if not isinstance(contracts, list) or not contracts:
        raise InvalidContract(f"{MANIFEST}: contracts must be a nonempty array")
    identifiers, capabilities, locals_seen, sources_seen = set(), set(), set(), set()
    mappings = []
    for index, contract in enumerate(contracts):
        where = f"contracts[{index}]"
        exact_keys(contract, ['id', 'capability', 'repository', 'commit', 'files'], where)
        identifier = contract['id']
        matching(identifier, r'[a-z][a-z0-9-]*', where + '.id')
        if identifier in identifiers:
            raise InvalidContract(f"{where}: duplicate contract id {identifier}")
        identifiers.add(identifier)
        capability = contract['capability']
        if capability is not None:
            matching(capability, r'[a-z][a-z0-9-]*', where + '.capability')
            if capability in capabilities:
                raise InvalidContract(f"{where}: duplicate capability {capability}")
            capabilities.add(capability)
        matching(contract['repository'], r'[A-Za-z0-9_-]+/[A-Za-z0-9_.-]+', where + '.repository (owner/repo)')
        matching(contract['commit'], r'[0-9a-f]{40}', where + '.commit (full immutable SHA)')
        files = contract['files']
        if not isinstance(files, list) or not files:
            raise InvalidContract(f"{identifier}: files must be a nonempty array")
        for number, entry in enumerate(files):
            location = f"{identifier}.files[{number}]"
            exact_keys(entry, ['source', 'local', 'sha256'], location)
            safe_path(entry['source'], 'contracts', location + '.source')
            local = safe_path(entry['local'], 'Resources', location + '.local')
            if not contract_asset(local):
                raise InvalidContract(f"{location}: local file must be a resource schema or belong to a *Fixtures directory")
            matching(entry['sha256'], r'[0-9a-f]{64}', location + '.sha256')
            source = (contract['repository'], contract['commit'], entry['source'])
            if entry['local'] in locals_seen:
                raise InvalidContract(f"{location}: duplicate/conflicting local mapping {entry['local']}")
            if source in sources_seen:
                raise InvalidContract(f"{location}: duplicate/conflicting pinned source {entry['source']}")
            locals_seen.add(entry['local'])
            sources_seen.add(source)
            mappings.append({**entry, 'id': identifier, 'repository': contract['repository'], 'commit': contract['commit']})
    return sorted(mappings, key=lambda entry: entry['local'])


def validate(root):
    root = root.resolve()
    mappings = load_mappings(root)
    errors = []
    for entry in mappings:
        relative = Path(entry['local'])
        path = root / relative
        if any((root / parent).is_symlink() for parent in [relative, *relative.parents]):
            errors.append(f"{relative}: symlink mappings are not allowed; use a regular repository file")
            continue
        if not path.is_file():
            errors.append(f"{relative}: missing mapped file ({entry['id']}); restore it or review the mapping")
            continue
        try:
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
        except OSError as error:
            errors.append(f"{relative}: cannot read file: {error}")
            continue
        if actual != entry['sha256']:
            errors.append(f"{relative}: SHA-256 mismatch; expected {entry['sha256']}, got {actual}. "
                          "Restore the pinned bytes or explicitly review an upstream update; validation never rewrites hashes.")
    inventory = {path.relative_to(root).as_posix() for path in (root / 'Resources').rglob('*.json')
                 if contract_asset(path.relative_to(root))}
    for missing in sorted(inventory - {entry['local'] for entry in mappings}):
        errors.append(f"{missing}: contract schema/fixture missing from {MANIFEST}; add explicit pinned provenance")
    if errors:
        raise InvalidContract('\n'.join(errors))
    return mappings


def github_file(repository, commit, source):
    endpoint = f"repos/{repository}/contents/{quote(source, safe='/')}?ref={commit}"
    try:
        result = subprocess.run(['gh', 'api', endpoint], capture_output=True, check=True, timeout=60)
        response = json.loads(result.stdout)
        if response.get('type') != 'file' or response.get('encoding') != 'base64':
            raise ValueError('expected a base64 file response')
        return base64.b64decode(''.join(response['content'].split()), validate=True)
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, AttributeError) as error:
        # Do not echo authentication diagnostics or response bodies.
        raise InvalidContract(f"{repository}@{commit}:{source}: upstream fetch failed. "
                              "Check gh authentication/repository access and that the pinned commit/path exists.") from error


def check_upstream(mappings, fetch=github_file):
    for entry in mappings:
        data = fetch(entry['repository'], entry['commit'], entry['source'])
        actual = hashlib.sha256(data).hexdigest()
        if actual != entry['sha256']:
            raise InvalidContract(f"{entry['id']}: upstream SHA-256 mismatch for {entry['source']} at {entry['commit']}; "
                                  f"expected {entry['sha256']}, got {actual}. Review provenance; no files were changed.")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, default=ROOT, help='repository root (default: script location)')
    parser.add_argument('--check-upstream', action='store_true', help='explicitly verify pinned originals through authenticated gh API')
    args = parser.parse_args(argv)
    try:
        mappings = validate(args.root)
        if args.check_upstream:
            check_upstream(mappings)
    except InvalidContract as error:
        print(f"Contract validation failed:\n{error}", file=sys.stderr)
        return 1
    scope = 'local files and pinned GitHub originals' if args.check_upstream else 'local files (offline)'
    print(f"Validated {len(mappings)} mappings across {len({entry['id'] for entry in mappings})} contracts: {scope}")
    return 0


if __name__ == '__main__':
    sys.exit(main())
