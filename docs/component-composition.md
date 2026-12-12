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

## Swipe vertical slice

`swipe-v1` uses the current Scout V2 frames 40:1632, 40:1870, 124:7183 and
338:8729. The separate typed swipe factory renders the ordered BFF tree (Gallery,
Identity, Stack, MatchVibe and Text), rather than inferring layouts from candidate IDs.
Tapping the left/right photo region browses photos; horizontal drags anywhere on the card decide
pass/like, while vertical intent remains with the profile scroll view. Accessible buttons
provide the same decisions. Reduce Motion replaces travel/rotation with a fade.

A decision is persisted to a bounded device-only Keychain outbox before its exit animation;
network delivery is serial and does not block the next card. Retries keep the original key.
Account changes clear visible private data and cancel delivery; pending decisions remain scoped
to the same verified actor and backend URL for restoration. Storage failures keep the card.
Network failures expose retry; only explicit terminal rejections offer discard. iOS may suspend
background transport, so pending work resumes when the app returns to the foreground.

The ordered match tree follows Scout V2 448:8919: reusable header, portraits and actions with
Stack/Text children and match-only display typography/optional Play icon. At least one close or
continuation action is required. The icon stack defaults to panel; explicit presentation wins.
Only a fresh locally enqueued actor/candidate/decision receipt plus participant detail with
`celebrationPending` unlocks the celebration; restored outbox receipts never do. Delivery is
acknowledged before presentation, so a crash in that interval may omit the screen but not the match;
incomingLike is not authorization. Keep swiping/close dismiss without undoing the match.
A recovered receipt without in-memory profile context shows the confirmed status, not invented
profile content. `match-inbox-v1` supplies the ordered Messages inbox and the earlier liker’s in-app banner
(Scout V2 244:3623 / 502:4403). Banner dismissal, inbox read and celebration delivery have
separate actor-scoped acknowledgments. The app refreshes while active every 30 seconds, on
resume and Messages entry; a banner outside the current page opens its owned focus page.
Server copy/presentation and stable event IDs stay separate from native action authority.
Chat sending, push notifications, resurfacing and boosts remain unavailable.
Other tabs are placeholders, with swipe controls confined to Swipe. Development publication is
opt-in on the backend; private onboarding photos are not automatically shared.

The backend-owned `swipe-deck` example is the only new mobile fixture. Decoder mutations,
model tests and `--swipe-fixture` UI cases reuse it; preview decisions never reach the service.
The pinned artifact carries the schema; Release still excludes all contract test assets.

The floating navigation follows Scout V2 40:1870 / 338:8729: a collapsed action tray and menu morph into a left action dock and five icon tabs over 300 ms ease-in/out. The card viewport extends behind this native organism; trailing scroll clearance keeps the last content reachable above it. Narrow screens place the expanded dock above the full-width tabs to preserve 44pt targets. Reduce Motion switches layouts without travel. Other tabs show only navigation; the unsupported bolt remains disabled.

The swipe viewport starts directly with the card (no separate page headline) and disables edge bounce only on its own scroll view. The current slice still omits the Figma availability/week overlap, court statistics, highlights, About section and score rail; these need a separate card-completion pass and real backend data, not invented ratings or activity.

## Shared presentation registry

Current auth recovery, onboarding v2, swipe and match inbox requests advertise
`X-Scout-Components: presentation-tree-v1`. Their body containers delegate to one typed
registry and native renderer: Text, Stack/AuthStack, AuthIntroduction, AuthNotice,
AuthProgress, StatGrid, IconRows, ProfileIdentity and MatchVibe. The BFF may reorder,
nest or omit these installed components without another mobile release. A component
not installed in this registry still requires a mobile release; this does not add a carousel.

Both stack names accept compact/regular/spacious spacing and the optional bundled Play
icon. Text body/caption defaults to secondary; headline/label/display defaults to primary.
Explicit supported presentation values win. Credential fields, forms, gallery overlays,
root-only navigation/footer and event-bound actions retain their contextual rules and
native authorization. Unknown nodes and malformed trees reject the response.

Header-absent decoding retains prior contracts. The pinned artifact includes the shared
registry and generated contextual schemas; no new JSON fixture is needed. Parameterized
cross-page tests and `--portable-inbox` reuse existing examples to prove a notice and
statistics can render above Messages rows without an inbox-specific component branch.
