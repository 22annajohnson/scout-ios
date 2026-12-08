# Contract provenance and maintenance

Stephan owns the native mirrors; Damon owns the authoritative backend contracts.
`Configuration/contract-source.json` is the only provenance manifest. Version 1 contains
explicit contract IDs, capability headers (null for endpoints with no capability), backend
repository/full immutable commit, and source-to-local mappings with SHA-256 of exact bytes.
It is maintenance metadata, not a runtime screen or capability selector.

## Retained contracts

| Contract ID | Capability | Mirrored files | Actual consumer |
| --- | --- | --- | --- |
| auth-v1 | auth-v1 | 5 | Decoder/provider defaults and legacy debug/UI launch; shared security boundaries. |
| session-v1 | None | 2 | Native bearer verifier's `/v1/session` response contract and example. |
| auth-composition-v1 | auth-composition-v1 | 3 | Nested/reordered debug/UI launch and composition decoder; shared footer boundary. |
| auth-composition-v2 | auth-composition-v2 | 4 | Live app and styled debug/UI launch; shared token boundary. |

The agreed compatibility suite contains 14 mirrors: four schemas, five positive examples
(including the session response) and five shared negatives. Every retained file keeps its
original bytes and fingerprint. Source paths and immutable pins are explicit in the manifest.
No capability was retired. Any future retirement requires consumer confirmation and a separate
reviewable compatibility change. Native tests derive extra cases in Swift; those edits are not
backend mirrors and do not belong in this manifest.

Each new committed fixture must document a distinct compatibility or exact-serialization
behavior. Business-state combinations belong primarily in Java composer tests. Prefer explicit
parameterized native mutations for additional validation boundaries, with an independently
maintained valid shared baseline and the expected failure category. There is no fixture-count
target. Preserve shared negatives for security, unsupported-component, footer and token agreement.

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
Debug retains all 14 byte-exact mirrors for unit tests and the three UI-test launch modes.
Schemas remain offline reference/provenance assets, not runtime schema evaluators.

`make build` checks the built Debug bundle for every mirror and its original hash.
`make build-release` verifies the actual Release bundle contains no loose JSON files.
`make test-resource-packaging` tests missing, duplicate, corrupt and leaked resources.
CI runs these checks alongside the existing unit/UI tests. No source assets move or change.
