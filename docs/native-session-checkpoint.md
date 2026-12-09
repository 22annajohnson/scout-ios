# Native session checkpoint — Stephan

Scope: shared checklist S0/F2, user request 2026-12-08. No Jira or merges.

The later [component composition revision](component-composition.md) supersedes the original fixed
login shape and uses backend `f7b755a`. Session evidence below remains historical and unchanged.

## Preserved baseline

Original `/Users/anna/scout-ios` staged starter project and untracked documents remain untouched.
Implementation checkout: `/private/tmp/scout-stephan-native-auth`, based on develop `3f63b24`.
Foundation [PR #9](https://github.com/22annajohnson/scout-ios/pull/9); this integration is stacked on it.

## Configuration

The composition root selects the user-supplied Scout development Supabase project and publishable key.
No private/service-role key is used. Debug builds (simulator and device) default to `https://scout-backend-7trc.onrender.com`;
`SCOUT_BFF_URL` can select another reviewed development endpoint. Release hosting is not configured. The hosted development deployment currently supports authentication only; PostgreSQL connectivity is not verified. Hosted login, reopening/restoration and sign-out were accepted by the user on 2026-12-08 (native `8b37fd8`), separately from earlier local BFF evidence.
Callback is exactly `scout://auth/callback`; user confirmed it is already allowed by Supabase.
The native parser accepts only that route with one PKCE code. Actual email callback delivery remains unverified.

Backend `/v1/session` exists on Damon's `codex/damon-auth-contract`, commit
`cd0bd0b52f66d9af1dc4a05c3850750acc06e545`, inherited from the unmerged bootstrap.
The durable service runs from `/Users/anna/scout-backend`. No database work was needed.

## Verified evidence

- Clean develop: `make build` and `make test` passed.
- Canonical positive and five negative fixtures mirrored byte-for-byte; checksums in
  `Configuration/contract-source.json`. Unsupported actions/components/versions, duplicate IDs,
  credential values, oversized/non-JSON responses fail closed before rendering.
- `make test RESULT_BUNDLE=build/SignedSession.xcresult` passed: 11 unit tests plus native UI smoke.
- Live iPhone Air / iOS 26.1 `LiveSessionIntegrationTests` passed against the actual development project:
  native SDK password sign-in, access-token request to Spring Boot, exact SDK/BFF user-ID equality,
  restoration with the same identity, sign-out, then no restored session.
- No credentials/tokens recorded in test assertions, logs or source. Temporary credential file removed.
- Initial unsigned simulator test exposed Keychain OSStatus -34018. Canonical Makefile now uses
  ad hoc signing; the corrected test verifies Keychain access before attempting live auth.
- Native UI test checks editable email, secure password, visibility toggle and screenshot.
  Visual inspection caught/fixed color alpha formatting in the foundation.

## User refinements

Fitting login uses a fixed, non-scrollable shell and omits both email and password helper captions. Following the December 8 signup layout feedback, compact or keyboard-constrained screens scroll the complete composition, including actions, rather than clipping the form above a pinned footer. The explicit footer remains after body content; contract bytes and action ordering are unchanged. Older backend README descriptions of an always-pinned/non-scrollable shell will be reconciled in the next backend change.
The revised composition contract supplies empty helper captions; native renders its supplied parameters.
Legacy fixtures remain unchanged for compatibility.
Hosted manual login acceptance is recorded above.

## Remaining scope

Signup/confirmation/resend uses the user-authorized development mock-policy exception below and awaits real email verification. Recovery/update, full callback outcomes, refresh failure UX, onboarding
routing/persistence, optional location/photo, comprehensive accessibility and small-screen keyboard
coverage remain follow-ups. The successful session diagnostic does not claim a completed onboarding flow.
Terms/Privacy URLs are configured below but their placeholder content is unapproved. Photo/location policy remains unresolved. Minimum age is 18 per user decision.
Use the [shared checklist](https://github.com/22annajohnson/scout-planning/blob/codex/damon-auth-onboarding-plan/implementation/auth-onboarding-checklist.md)
for ownership and dependency state.

Account creation (pending acceptance): `auth-flow-v1` adds signup and confirmation presentation;
credentials, pending email, resend and PKCE exchange remain native. `LegalConfiguration.development`
links to `https://scoutsports.app/terms/` and `/privacy/` and keeps `policiesApproved: false`.
On 2026-12-08 the user authorized mock policies for development signup: Debug explicitly enables
`usesMockPolicies` and displays a notice. Release ignores that exception and remains disabled.
URL reachability is not approval; do not mark the policies approved without explicit confirmation.
Backend #5 must be deployed before using this capability against Render. No PostgreSQL change is needed.
For an isolated BFF on port 8081, the optional UI navigation test uses a local
`/private/tmp/scout-live-screen-check` marker; remove it after the run. It submits no credentials.

Review follow-up: authentication uses one mutually exclusive state enum. Auth-flow-v2 carries a closed 15-key message catalog; native outcomes select keys and never infer success from copy. The host reads messages only from the current validated document, with three bounded offline fallback strings when unavailable. Backend PR #19 must be deployed before this native revision selects auth-flow-v2; older capabilities remain supported.

## Password recovery increment

Signup/email verification was accepted on December 8 after backend #19 deployment. Recovery now uses `auth-recovery-v1`; deploy backend #20 before installing this revision against Render. The same `scout://auth/callback` redirect applies. No database or production deployment is included.

A native reset request persists only email, expiry and phase in Keychain; Supabase owns the PKCE verifier and tokens. The pinned SDK emits signed-in for a PKCE exchange, so recovery requires a pending local reset intent, successful SDK exchange, matching confirmed account email and BFF-verified UUID. A normal session does not unlock password update. Recovery intent expires after one hour, survives interruption, and is cancelled on account changes. Successful update clears the local SDK session before showing completion; other-device revocation is not claimed. Cancelled intent is retained as a tombstone so old reset callbacks cannot fall through as ordinary sign-in.

Recovery UI previews and stub tests do not prove email delivery or a real password change. Those remain manual acceptance checks after paired deployment. Onboarding remains the next milestone.
