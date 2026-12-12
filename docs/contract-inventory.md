# Mobile contract consumers

The backend artifact owns file mappings and fingerprints. iOS pins only its immutable revision
and archive hash in `Configuration/contract-source.json`. The archive contains 29 assets:
10 generated schemas and 19 examples. Only the 18 consumed screen examples are materialized
into ignored `Resources/ContractCache` for Debug. No development JSON ships in Release.

| Capability | Generated fixture filenames | Distinct consumers/behavior |
| --- | --- | --- |
| auth-v1 | auth-login; credential-value; unknown-component; unsafe-navigation | ScreenContractTests canonical login and shared credential/component/navigation rejection; default Debug preview and launch smoke |
| auth-composition-v1 | composition-alternate-layout; composition-invalid-nested-footer | ScreenContractTests dynamic nesting/order/omission and footer boundary; composition preview; PresentationContractTests omitted styling compatibility |
| auth-composition-v2 | presentation-default; presentation-alternate; presentation-invalid-unknown-token | PresentationContractTests serialization, styles/progress and unsupported token; presentation preview/UI test |
| auth-flow-v1 | auth-flow-create-account; auth-flow-invalid-confirmation-gate-bypass | AuthFlowContractTests signup and native-state gate boundary; unapproved-legal Debug preview/UI test |
| auth-flow-v2 | auth-messages-create-account | AuthFlowContractTests closed copy catalog; mock-policy/signup-copy UI previews |
| auth-recovery-v1 | recovery-new-password; recovery-invalid-public-password-update | RecoveryContractTests and RecoveryAdapterTests native recovery gate; recovery preview/UI test |
| onboarding-v1 | onboarding-basics; onboarding-sport-choice; onboarding-saved-photo | OnboardingContractTests and OnboardingModelTests form/choice/private-photo resume; offline previews and UI tests |
| onboarding-v2 | onboarding-v2-basics | OnboardingContractTests catalog/header compatibility; backend-driven header UI preview |

All filenames above end in `.json`. Invalid combinations beyond the small shared boundary suite
are parameterized mutations in Swift, not additional committed snapshots. Native Swift decoding,
action handling and component rendering are unchanged by artifact adoption.

## Removed native copies

All 29 manually committed mirrors were removed after comparing them byte-for-byte with the
backend export. The 18 fixture contents above still arrive unchanged from that export.
Swift never loaded any of the 10 schema files; schema validation/generation remains backend-owned.
The session example was referenced only by provenance/packaging checks, not by a native test or
preview. It stays in the backend artifact but is no longer bundled; native session verification
and its actual SDK/transport tests remain.

## Version decision

The current native branch uses auth-recovery-v1 and onboarding-v2. Older capabilities have explicit
compatibility and preview consumers above, and Damon confirmed deployed/backend compatibility
is still retained. Only native PR20 is active; older local branches are historical/backups.
No runtime capability is retired in this maintenance change. No experimental auth-v2 consumer
exists in the current native or backend implementation. Removing supported decoding later requires
an explicit consumer/rollout decision, not deleting tests to manufacture an unused version.

## Swipe addition

`swipe-v1` adds one mobile example, `swipe-deck.json`, consumed by
`SwipeContractTests`, `SwipeModelTests` and the Debug-only swipe preview/UI tests.
It covers a photo identity overlay, nested body, empty feedback, development disclosure and the ordered confirmed-match presentation. The card-detail follow-up also covers the reusable StatGrid/IconRows leaves and server-composed availability/About empty states; malformed variants remain Swift mutations. No additional per-player or match-state fixture is committed.
The response/action schemas remain artifact cache only. Repetitive invalid cases and preview
candidate variations are code mutations. Existing compatibility consumers remain unchanged.

## Match inbox addition

`match-inbox-v1` adds one backend-authored mobile example, `match-inbox.json`: ordered
participant-bound rows and distinct earlier/completing recipient delivery state.
`MatchInboxTests` and the `--swipe-fixture --match-inbox` Debug preview/UI tests consume it.
Malformed trees and account/acknowledgment combinations remain Swift mutations and backend
tests. The generated schema stays cache-only; Release contains neither schema nor fixture.
