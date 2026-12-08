# Scout native design system

Owner: Stephan. Source: [Scout V2 authentication](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/Scout-V2?node-id=262-3970)
and [onboarding](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/Scout-V2?node-id=143-2), inspected 2026-12-08.

- Tokens: named Figma colors in the package asset catalog; Inter with its OFL license;
  semantic typography scales with Dynamic Type.
- Atoms: court atmosphere, glass panels, primary and text button styles.
- Molecules: introduction, native input field, progress with supplied label, accessibility label and counts.
- Organisms: one fixed, keyboard-aware screen shell with content and action slots.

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
