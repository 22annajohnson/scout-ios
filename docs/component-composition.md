# Native component composition

The negotiated `auth-composition-v1` capability uses Damon's reusable component contract.
Template IDs and revisions are metadata, never native layout selectors. The decoder validates
individual parameters, supported parent/child relationships, unique IDs, bounded depth/node/byte
counts and semantic action requirements. It does not require a particular login tree.

The factory renders body children in supplied order, including recursive compact/regular stacks.
Only a root action group explicitly marked `placement: footer` goes to the pinned footer;
inline action groups remain at their supplied position. Forms permit email/password in either
order with an optional notice. Empty helper strings omit captions; other supplied text renders.

Conditional content is resolved by the server through omission. There is no expression evaluator,
implicit hidden-node support or unknown-node skipping. Unknown components, actions, extra
parameters, unsupported versions, invalid nesting and credential-bearing fields reject the entire
response before any action can execute. A `sessionVerified` composition additionally requires
native session verification; the server cannot establish that state by supplying a screen.

The shared composition example covers nesting and reordered fields. A shared nested-footer
negative protects cross-platform layout agreement. Additional invalid trees, conditional omission
and the independent native session gate are exercised with explicit Swift mutations. Account,
entitlement and onboarding combinations belong to backend Java composer tests, not native
screen snapshots. Native auth remains sign-in only; unsupported navigation reports unavailable.

Validation: canonical simulator tests cover all shared fixtures, field reordering, explicit
footer placement independent of array position, omission, native state gates, and UI rendering
of a nested form with a notice. Live credential integration evidence remains the earlier
SignedSession checkpoint; these composition tests do not repeat authentication or prove fresh
process session restoration.

Historical pre-cleanup evidence: `make test RESULT_BUNDLE=build/CompositionFinal.xcresult` passed 17 tests;
one credential-gated test skipped. Mirrored fixtures/schema are pinned to backend `f7b755a`
in `Configuration/contract-source.json`. Live iPhone Air / iOS 26.1 render
against the revised Spring Boot service on port 8081 passed visual inspection.

## Server-selected presentation

`auth-composition-v2` adds optional per-component presentation values and `AuthProgress`.
Damon's typed Java composer selects semantic colors, component padding, spacing/alignment,
and primary/secondary button fills or gradients. The factory resolves the closed token list
into native assets. Supplied values replace defaults; unsupported per-component fields,
raw colors, fractional/out-of-range spacing and incomplete gradients fail closed.

Progress label, accessibility label, current step and total all come from the component.
There is no native English progress interpolation. The alternate fixture demonstrates it;
progress has not been added to live login or claimed as completed onboarding.

The retained v2 schema, default/alternate examples and unknown-token negative are pinned
byte-for-byte in the backend artifact pinned by `Configuration/contract-source.json`. Native tests verify
capability negotiation, parsed overrides, rejection cases and rendered supplied progress text.
Visual inspection of the alternate fixture confirmed a centered cyan title, changed padding,
solid blue primary button and supplied progress label. Actual styled default login rendered
from the isolated BFF on port 8081. Credentials were not needed for these presentation tests.
