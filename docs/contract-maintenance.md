# Contract provenance and maintenance

Stephan owns the native mirrors; Damon owns the authoritative backend contracts.
`Configuration/contract-source.json` is the only provenance manifest. Version 1 contains
explicit contract IDs, capability headers (null for endpoints with no capability), backend
repository/full immutable commit, and source-to-local mappings with SHA-256 of exact bytes.
It is maintenance metadata, not a runtime screen or capability selector.

## Retained contracts

| Contract ID | Capability | Original backend commit | Mirrored files | Why retained |
| --- | --- | --- | --- | --- |
| auth-v1 | auth-v1 | cd0bd0b52f66d9af1dc4a05c3850750acc06e545 | 7 | Decoder/provider compatibility defaults, legacy fixture launch and five rejection fixtures remain tested. |
| session-v1 | None | cd0bd0b52f66d9af1dc4a05c3850750acc06e545 | 2 | Native bearer verification still consumes `/v1/session`; retain schema and success fixture. |
| auth-composition-v1 | auth-composition-v1 | f7b755ad8ad687a5bdd9178d575503f1e0dac5ae | 18 | Supported decoder branch, six conditional/layout fixtures and eleven negative fixtures remain tested. |
| auth-composition-v2 | auth-composition-v2 | 4bb734268afd0af677842c4fc473155ccbfefd1e | 17 | Current live capability; three style fixtures and thirteen negatives remain tested. |

Consolidation retains all 44 schema/fixture files at their existing paths and preserves all
original fingerprints. The old legacy manifest grouped auth and session under one pin;
the new manifest separates their identities without changing that pin. Legacy source paths
now explicitly distinguish `contracts/v1/*.schema.json` from `contracts/v1/fixtures/**`.
Only the two superseded provenance manifests were removed; no contract assets were removed.

## Routine offline checks

```sh
make validate-contracts
make test-contracts
```

Both commands require Python 3 standard library only, no Xcode, network or credentials.
Validation is read-only and fails on malformed/duplicate JSON fields, incomplete entries,
mutable or malformed pins, unsafe paths, duplicate contract/capability/source/local mappings,
missing/symlinked files, checksum mismatches and unlisted contract files.

Inventory is independent of the manifest: it includes every JSON file beneath any
`Resources/**/*Fixtures/` directory and every `Resources/**/*.schema.json`. New contract
mirrors must follow those locations; arbitrary asset-catalog JSON is excluded. Removing an
entry therefore cannot hide a remaining fixture. Runtime support/tests must be inspected
before intentionally removing both a mirror and its entry. This validator checks provenance
and coverage, not whether a negative fixture conforms to its schema; native contract tests
remain responsible for accepted/rejected behavior.

The `Contract provenance checks` job runs these two Makefile targets on every Repository
Validation workflow run, with no upstream access. `Repository validation` fails if that job
fails, is cancelled or is skipped. Existing iOS and documentation/configuration checks remain.

## Explicit upstream verification and intentional updates

```sh
make check-contracts-upstream
```

This opt-in command first runs all offline checks, then uses the existing authenticated
`gh api` repository access to fetch each source at its full pinned commit. It compares exact
backend bytes to the recorded fingerprint. It never changes mirrors, pins or checksums, and
reports an actionable access/path error if the original cannot be verified. CI does not run it.

To intentionally update a contract:

1. Agree the backend change with Damon and select the reviewed, full immutable commit SHA.
   Keep unrelated contract pins unchanged; inspect native support and compatibility tests.
2. Obtain the listed backend source files at that SHA using authenticated `gh api` (GitHub
   Contents API, raw media response) or the verified backend Git checkout. Copy the exact
   bytes to the existing local paths. Add explicit mappings for any new schemas/fixtures.
3. Review the byte diff, update that contract's commit and each changed file's fingerprint
   using `shasum -a 256 <local-file>`, and preserve unchanged provenance. Never refresh hashes
   merely to silence a mismatch. The manifest has no automatic regeneration mode.
4. Run the two offline targets, the explicit upstream check, and affected native contract/UI
   tests. Review schemas, positive and negative fixtures together. Submit the pin, mirrors,
   decoder changes if needed, and evidence for peer review; do not merge automatically.

A routine offline pass proves local files match recorded provenance. The explicit upstream
pass additionally proves those fingerprints match the pinned backend originals. Neither
proves a service is deployed, a user authenticated, or a newer contract has replaced an older one.

## Build packaging

See the [per-file inventory](contract-inventory.md) for every retained mirror and consumer.
The app's Release target excludes loose JSON source resources; there are currently no
runtime JSON files. Asset-catalog `Contents.json` files are compiler inputs, not loose app
resources, so artwork and colors remain available. A future production JSON resource needs
an explicit packaging-policy change and updated guards rather than silently shipping fixtures.
Debug retains all 44 byte-exact mirrors for unit tests and the three UI-test launch modes.
Schemas remain offline reference/provenance assets, not runtime schema evaluators.

`make build` checks the built Debug bundle for every mirror and its original hash.
`make build-release` verifies the actual Release bundle contains no loose JSON files.
`make test-resource-packaging` tests missing, duplicate, corrupt and leaked resources.
CI runs these checks alongside the existing unit/UI tests. No source assets move or change.
