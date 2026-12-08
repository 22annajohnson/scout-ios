#!/usr/bin/env python3
"""Check built artifacts, not just Xcode settings: Debug retains mirrors; Release excludes them."""
import hashlib
import json
from pathlib import Path
import sys


def check(configuration, bundle, mappings):
    if configuration not in ('Debug', 'Release'):
        raise ValueError('configuration must be Debug or Release')
    if not bundle.is_dir():
        raise ValueError(f'missing built app: {bundle}')
    files = list(bundle.rglob('*.json'))
    if configuration == 'Release':
        if files:
            raise ValueError('Release contains JSON test resources: ' + ', '.join(sorted(p.name for p in files)))
        return
    expected = {Path(mapping['local']).name for mapping in mappings}
    extras = sorted({p.name for p in files} - expected)
    if extras:
        raise ValueError('Debug contains unmanifested JSON: ' + ', '.join(extras))
    for mapping in mappings:
        name = Path(mapping['local']).name
        matches = [p for p in files if p.name == name]
        if len(matches) != 1:
            raise ValueError(f'Debug requires exactly one copy of {name}; found {len(matches)}')
        if hashlib.sha256(matches[0].read_bytes()).hexdigest() != mapping['sha256']:
            raise ValueError(f'Debug bundled checksum mismatch: {name}')


if __name__ == '__main__':
    try:
        if len(sys.argv) != 3:
            raise ValueError('usage: check-bundle-contracts.py Debug|Release PATH_TO_APP')
        root = Path(__file__).resolve().parents[1]
        manifest = json.loads((root / 'Configuration/contract-source.json').read_text())
        mappings = [entry for contract in manifest['contracts'] for entry in contract['files']]
        check(sys.argv[1], Path(sys.argv[2]), mappings)
        print(f'{sys.argv[1]} contract resource packaging passed ({len(mappings)} mirrors)')
    except (ValueError, OSError, KeyError) as error:
        sys.exit(f'Resource packaging failed: {error}')
