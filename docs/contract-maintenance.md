# Pinned mobile contracts

The backend owns authored definitions, generated validator schemas, compatibility examples,
and the deterministic ZIP export. iOS commits only `Configuration/contract-source.json`:
manifest version, repository, exact Git commit, artifact path, and SHA-256. No `latest`
lookup, implicit pin update, or per-file native provenance list exists.

## First setup and offline use

Authenticate `gh` for repository access, then run:

```sh
make contracts-fetch
make build
make test
```

The explicit fetch verifies the archive hash and its backend-owned index before writing
`.cache/contracts/<sha256>/artifact.zip`. Only the 18 indexed mobile fixtures are generated
under ignored `Resources/ContractCache`. Schemas and the unused native session example stay
in the archive, outside the app bundle. Debug tests/previews use the same fixture filenames.
Release excludes all JSON development resources, checked against the built app.

When adopting this change over an existing build, run `make clean` once to remove old bundled schema output; the verified contract cache is retained.

After initial setup, `make build` and `make test` prepare resources from the verified local
cache without network access. A missing cache fails with the setup command. An invalid hash
fails rather than silently downloading or changing the pin. `make validate-contracts` checks
both cached content and generated files without rewriting them. `make contracts-prepare`
restores generated fixtures from the verified cache. Keep the cache when cleaning build output.

CI caches the archive by the manifest hash, explicitly runs `make contracts-fetch` on cold
setup, then validates and builds offline. The public backend repository requires no new secret;
CI uses its existing GitHub token. Forks receive read-only access.

## Intentional update

1. Have Damon publish and review a deterministic artifact at an immutable backend commit.
2. Review the exported schema/example changes and supported consumers. Update the single
   manifest's commit, artifact path if changed, and archive hash to that reviewed artifact.
3. Run `make contracts-fetch`, `make check-contracts-upstream`, the decoder/rendering tests,
   and `make build-release`. Commit the manifest and any necessary typed Swift changes together.

`make check-contracts-upstream` explicitly checks the pinned remote artifact even on a cache
hit. Neither validation nor fetching regenerates expected hashes. Do not hand-edit extracted
fixtures. Archive entries must be indexed, bounded regular files with safe relative paths;
duplicate paths, duplicate mobile names, invalid JSON and mismatched fingerprints fail closed.

## Consumer audit

All eight screen capabilities still have explicit native compatibility tests and/or Debug
preview consumers. Current native onboarding uses v2; released/deployed compatibility remains
with v1 and older auth capabilities, as confirmed with Damon. This maintenance change retires
no runtime capability. The session response remains typed and tested in Swift; `session.json`
was never read by a native test or preview and is no longer bundled. See the fixture inventory
for the distinct retained test behaviors.
