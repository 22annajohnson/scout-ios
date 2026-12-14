# scout-ios
Scout V2 consumer iOS app built with Swift and SwiftUI.

## Pull requests

Use the [PR template](.github/pull_request_template.md) and
[AI review guide](.github/AI_REVIEW.md). Keep explanations short and concrete.

## App foundation

Open `Scout.xcodeproj` in Xcode 16.3 or later, select the Scout scheme and an iOS
simulator, then Run. The minimum deployment target is iOS 17. Device signing
requires your own development team; no team or credentials are committed.

The initial screen consumes the Spring Boot login composition. Native Supabase Auth
owns credentials and Keychain sessions. Sign-in displays a verified session only
after the BFF user ID matches the SDK user. Onboarding and other auth flows follow
in separate PRs; their destinations currently show an unavailable message.

## Boundaries

- `App/`: executable entry point and dependency composition root.
- `Core/Domain`: value types and provider interfaces (`ScoutDomain`).
- `Core/Data`: concrete providers (`ScoutData`), depending only on domain types.
- `Core/DesignSystem`: `Tokens/Atoms/Molecules/Organisms` (`ScoutDesignSystem`).
- `Features/`: feature models/views (`ScoutFeatures`), depending on domain and
  design-system modules, never concrete data providers.
- `Resources/`: app-owned assets.
- `Tests/`: dependency-injection unit tests and a simulator launch smoke test.

The local Swift package enforces these dependency directions. Supabase Auth is pinned to 2.55.8; the shared lockfile records transitive dependencies. Shared Xcode project/scheme files are source
configuration; build output and user workspace state are not.

The exact backend contract artifact is pinned in `Configuration/contract-source.json`.
Run `make contracts-fetch` once before the first build; subsequent builds/tests use the verified
cache offline. See [contract maintenance](docs/contract-maintenance.md) for intentional updates,
CI caching, and Release exclusions.

## Build and test

Xcode 16.3+ supports the project; CI selects Xcode 26.1 on `macos-15`. Install an iOS
simulator runtime in Xcode before testing. Run these commands from the repo root:

```sh
make contracts-fetch # first setup; fetches only the pinned artifact
make resolve
make build
make test-unit   # focused dependency-injection tests
make test        # unit tests plus the launch smoke test
```

`make build BFF_URL=http://127.0.0.1:8089` embeds the local journey backend in a Debug build,
so reopening the installed app keeps that environment. This changes no screen routing;
Release ignores this development setting. `SCOUT_BFF_URL` remains an explicit test override.

`make` lists commands without booting a simulator. Tests select an available iPhone
from the newest installed iOS runtime and disable parallel simulator clones. To
choose a specific device, use `make test SIMULATOR_ID=<UDID>`; find IDs with
`xcrun simctl list devices available`. `DEVELOPER_DIR` can select another Xcode.

Build output goes under `build/DerivedData`. Test results go to
`build/TestResults.xcresult`; open them in Xcode. To rerun without overwriting the
previous result, use `make test RESULT_BUNDLE=build/Retry.xcresult`.
The Makefile intentionally refuses to delete existing result bundles.

The `iOS` workflow runs dependency resolution, a simulator build, unit tests, and
the launch smoke test on pull requests to `develop` and pushes to `develop`. It
keeps result bundles for seven days, including failures, and uses read-only repo
permissions. Simulator builds use ad hoc signing so Keychain works; no Apple team, profile or
signing secrets are needed. The live integration test is opt-in and skips in CI.

Runner toolchain reference:
[GitHub macOS 15 image](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-Readme.md).
