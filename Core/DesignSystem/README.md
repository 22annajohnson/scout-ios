# Scout native design system

Owner: Stephan. Source: [Scout V2 authentication](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/Scout-V2?node-id=262-3970)
and [onboarding](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/Scout-V2?node-id=143-2), inspected 2026-12-08.

- Tokens: named Figma colors in the package asset catalog; Inter with its OFL license;
  semantic typography scales with Dynamic Type.
- Atoms: court atmosphere, glass panels, primary and text button styles.
- Molecules: introduction, native input field, choice card, photo picker card, and progress with supplied labels and counts.
- Organisms: a keyboard-aware screen shell with content/action slots and a reusable brand navigation header. The shell scrolls the full composition when it cannot fit.

The artwork is the original Figma court image, cropped to fill a 520-point header
at 18% opacity with the 600-point ink fade. It is decorative and hidden from VoiceOver.
No device bezel or prototype screen is embedded. System safe areas remain active.

Input values are bindings owned by native feature state. This module has no network,
serialization, credential storage or authentication dependency. Actions are closures.
Native auth fields must be cleared by the feature when leaving the flow.

Execution state belongs to the [shared checklist](https://github.com/22annajohnson/scout-planning/blob/codex/damon-auth-onboarding-plan/implementation/auth-onboarding-checklist.md).
Wire definitions belong to Damon in `scout-backend/contracts`; these views do not
introduce a second wire contract.

`ScoutComponentStyle` accepts resolved colors, padding, spacing and alignment from the native
factory. Supplied values replace component defaults. It does not parse JSON or choose server
policy. Semantic-token validation belongs to the shared wire decoder; native touch-target
minimums and Dynamic Type remain active. Progress never constructs English labels locally.

Approved branding: `ScoutLogo` renders supplied mint vector artwork at the authentication,
onboarding or minimum size. It retains original colors and proportions and has a single
accessible image label. See [branding provenance and placement](../../docs/branding.md).

`ScoutNavigationHeader` owns the branded horizontal header layout and accessible minimum
hit targets. Its factory adapter supplies logo size, caption or Back accessibility text,
typed action and presentation from the negotiated contract. The brand remains leading and
the content slot trailing; alignment controls wrapped caption text, not slot order. Choice/photo cards are reusable
visual components; permission requests and account state stay in their native feature.
Onboarding-v2 supplies the semantic feedback catalog. Native outcomes select keys; copy never
changes authorization, completion, or retry safety. Before a validated document exists (or for
legacy v1), one centralized offline fallback is used without cross-account caching.
