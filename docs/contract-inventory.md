# Contract compatibility suite and deletion inventory

Owner: Stephan, agreed with Damon. No production decoder/composer behavior or capability is
retired by this cleanup. The original three screen capabilities retain consumers: legacy decoder/
provider defaults and debug login, composition debug/UI layout, styled debug/UI
presentation. Session-v1 remains the verified bearer response contract.

Before: 44 mirrors = four schemas + 40 fixtures. After: 14 mirrors = four schemas + 10 fixtures
(five positive including session, five shared negative). All 30 deletions below remove redundant
snapshots, not validation boundaries. Retained bytes and SHA-256 fingerprints are unchanged.
Local mutations are Swift code, never pretend backend originals or manifest entries.

Backend Java tests own account, entitlement and onboarding combinations. Native mutations
validate their baseline first, target explicit nodes, and assert unsupported versus invalidResponse
where practical. Shared negatives independently anchor type/security/footer/token agreement.
Every new fixture needs a distinct documented behavior; there is no arbitrary fixture-count target.

Account creation adds three mirrors (17 total): one auth-flow schema, one representative signup
composition and one independently authored confirmation-gate negative. `AuthFlowContractTests`
uses mutations for the remaining cases. Existing 14 mirrors and their pins are unchanged.

## Retained mirrors

| Local file | Contract | Consumer / distinct behavior |
| --- | --- | --- |
| `Resources/ContractFixtures/auth-login.json` | `auth-v1` | Legacy UI/debug login |
| `Resources/ContractFixtures/invalid/credential-value.json` | `auth-v1` | Shared security/type boundary; exact ScreenFailure assertion |
| `Resources/ContractFixtures/invalid/unknown-component.json` | `auth-v1` | Shared security/type boundary; exact ScreenFailure assertion |
| `Resources/ContractFixtures/invalid/unsafe-navigation.json` | `auth-v1` | Shared security/type boundary; exact ScreenFailure assertion |
| `Resources/ContractFixtures/screen.schema.json` | `auth-v1` | Canonical schema reference; offline provenance check |
| `Resources/ContractFixtures/session.json` | `session-v1` | Canonical response example for active BFFSessionVerifier; provenance check |
| `Resources/ContractFixtures/session.schema.json` | `session-v1` | Canonical schema reference; offline provenance check |
| `Resources/CompositionFixtures/composition-alternate-layout.json` | `auth-composition-v1` | Nested/reordered UI/debug example and v2 omitted-style defaults |
| `Resources/CompositionFixtures/composition-invalid-nested-footer.json` | `auth-composition-v1` | Shared nested-footer rejection |
| `Resources/CompositionFixtures/composition-screen.schema.json` | `auth-composition-v1` | Canonical schema reference; offline provenance check |
| `Resources/PresentationFixtures/presentation-alternate.json` | `auth-composition-v2` | Fixture-only overrides/progress demonstration; debug and UI rendering |
| `Resources/PresentationFixtures/presentation-default.json` | `auth-composition-v2` | Exact served default serialization and explicit root footer |
| `Resources/PresentationFixtures/presentation-invalid-unknown-token.json` | `auth-composition-v2` | Shared unknown-token rejection |
| `Resources/PresentationFixtures/presentation-screen.schema.json` | `auth-composition-v2` | Canonical schema reference; offline provenance check |
| `Resources/AuthFlowFixtures/auth-flow-screen.schema.json` | `auth-flow-v1` | Signup/confirmation schema; offline provenance |
| `Resources/AuthFlowFixtures/auth-flow-create-account.json` | `auth-flow-v1` | Native signup decode and legal-gated UI preview |
| `Resources/AuthFlowFixtures/auth-flow-invalid-confirmation-gate-bypass.json` | `auth-flow-v1` | Independent public-resend rejection and native-state gate tests |

## Deleted mirrors and replacement coverage

| Deleted file | Retained coverage |
| --- | --- |
| `Resources/ContractFixtures/invalid/duplicate-id.json` | testLegacyInvalidMutations: duplicate-id |
| `Resources/ContractFixtures/invalid/unknown-action.json` | testLegacyInvalidMutations: unknown-action |
| `Resources/CompositionFixtures/composition-anonymous.json` | Backend Java composer state matrix; native testConditionalOmissionAndIndependentNativeGate and retained optional-control omission UI case |
| `Resources/CompositionFixtures/composition-invalid-credential-value.json` | testCompositionInvalidMutations: credential-value |
| `Resources/CompositionFixtures/composition-invalid-duplicate-field.json` | testCompositionInvalidMutations: duplicate-field |
| `Resources/CompositionFixtures/composition-invalid-duplicate-footer.json` | testCompositionInvalidMutations: duplicate-footer |
| `Resources/CompositionFixtures/composition-invalid-duplicate-form.json` | testCompositionInvalidMutations: duplicate-form |
| `Resources/CompositionFixtures/composition-invalid-duplicate-id.json` | testCompositionInvalidMutations: duplicate-id |
| `Resources/CompositionFixtures/composition-invalid-missing-form.json` | testCompositionInvalidMutations: missing-form |
| `Resources/CompositionFixtures/composition-invalid-nested-navigation.json` | testCompositionInvalidMutations: nested-navigation |
| `Resources/CompositionFixtures/composition-invalid-too-deep.json` | testCompositionInvalidMutations: too-deep |
| `Resources/CompositionFixtures/composition-invalid-unknown-component.json` | testCompositionInvalidMutations: unknown-component |
| `Resources/CompositionFixtures/composition-invalid-unsafe-navigation.json` | testCompositionInvalidMutations: unsafe-navigation |
| `Resources/CompositionFixtures/composition-onboarding-complete.json` | Backend Java composer state matrix; native testConditionalOmissionAndIndependentNativeGate and retained optional-control omission UI case |
| `Resources/CompositionFixtures/composition-resume-not-entitled.json` | Backend Java composer state matrix; native testConditionalOmissionAndIndependentNativeGate and retained optional-control omission UI case |
| `Resources/CompositionFixtures/composition-resume-onboarding.json` | Backend Java composer state matrix; native testConditionalOmissionAndIndependentNativeGate and retained optional-control omission UI case |
| `Resources/CompositionFixtures/composition-signup-unavailable.json` | Backend Java composer state matrix; native testConditionalOmissionAndIndependentNativeGate and retained optional-control omission UI case |
| `Resources/PresentationFixtures/presentation-invalid-excess-padding.json` | testPresentationInvalidMutations: excess-padding |
| `Resources/PresentationFixtures/presentation-invalid-excess-spacing.json` | testPresentationInvalidMutations: excess-spacing |
| `Resources/PresentationFixtures/presentation-invalid-fractional-spacing.json` | testPresentationInvalidMutations: fractional-spacing |
| `Resources/PresentationFixtures/presentation-invalid-gradient-without-start.json` | testPresentationInvalidMutations: gradient-without-start |
| `Resources/PresentationFixtures/presentation-invalid-negative-padding.json` | testPresentationInvalidMutations: negative-padding |
| `Resources/PresentationFixtures/presentation-invalid-progress-in-form.json` | testPresentationInvalidMutations: progress-in-form |
| `Resources/PresentationFixtures/presentation-invalid-progress-missing-label.json` | testPresentationInvalidMutations: progress-missing-label |
| `Resources/PresentationFixtures/presentation-invalid-progress-range.json` | testPresentationInvalidMutations: progress-range |
| `Resources/PresentationFixtures/presentation-invalid-progress-zero-total.json` | testPresentationInvalidMutations: progress-zero-total |
| `Resources/PresentationFixtures/presentation-invalid-raw-color.json` | testPresentationInvalidMutations: raw-color |
| `Resources/PresentationFixtures/presentation-invalid-unknown-property.json` | testPresentationInvalidMutations: unknown-property |
| `Resources/PresentationFixtures/presentation-invalid-wrong-component-field.json` | testPresentationInvalidMutations: wrong-component-field |
| `Resources/PresentationFixtures/presentation-omitted-presentation.json` | testOmittedPresentationUsesNativeDefaults reuses shared composition alternate under v2 |

Authoritative backend suite: `ab3bc1d97aedb165c66923229f22ee413212ffa8`,
[backend cleanup PR #11](https://github.com/22annajohnson/scout-backend/pull/11).
Backend clean verify: 84 passed, one PostgreSQL integration check skipped locally.
The 40-case state matrix and 24 mutation cases replace snapshot growth.

Auth-flow-v2 adds two mirrors: `AuthMessageFixtures/auth-messages-screen.schema.json` and `auth-messages-create-account.json`. The schema and single signup example protect the closed, typed message catalog. AuthFlowContractTests covers compatibility, bounded Unicode values and native authority with mutations; LaunchTests verifies server-provided missing-credentials copy. Existing supported versions remain.

Auth-recovery-v1 adds three pinned mirrors under `RecoveryFixtures`: its schema, a new-password rendering example, and an independently authored public-update rejection. `RecoveryContractTests` covers gate/form/catalog compatibility with mutations; `LaunchTests` uses the positive example with an offline Debug-only recovery service that cannot change passwords. All older contracts remain supported.


Onboarding-v1 adds five pinned mirrors under `OnboardingFixtures`: response and action schemas, plus basics (profile inputs), sport-choice (available/selected choices), and saved-photo (resumable private image reference) examples. `OnboardingContractTests` consumes all three; `OnboardingModelTests` exercises retry, conflict, account invalidation and photo restoration. `--onboarding-fixture` is an offline Debug preview; it cannot save or upload. Invalid state combinations are code mutations, not additional JSON files. All previous contracts remain supported; Release excludes these resources.

Onboarding-v2 adds two mirrors in the same folder: `onboarding-v2-response.schema.json` and `onboarding-v2-basics.json`. The single example protects the closed feedback catalog and typed navigation serialization. `OnboardingContractTests` validates both versions and derives invalid catalog/header cases in code; `OnboardingModelTests` checks supplied feedback and account clearing; the Debug preview and UI test render the new header. Actions reuse the existing v1 action schema. No prior mirror is removed.
