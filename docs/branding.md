# Approved Scout branding

Owner: Stephan. Source: [approved Figma handoff](https://www.figma.com/design/qEktHx6Uo52KgAYNt4VHw3/Scout-V2?node-id=283-226),
inspected 2026-12-08. Supplied files: `Scout_Logo_Handoff` in Anna's Scout documents.

## Native implementation

`ScoutLogo` is the reusable atom. The supplied mint vector PDF is copied byte-for-byte
into the design-system package catalog, preserving vector representation and original
rendering. No fonts, traced Swift paths, tint, gradients, or geometry transforms recreate it.
The image has one VoiceOver label, “Scout”, and is not an interactive control.

Authentication navigation renders the atom through `NativeComponentFactory` at 112 points
wide in the Figma 180-by-32 brand slot within a 44-point header. Existing server container
padding, alignment and background still apply. Damon confirmed `brand: SCOUT` is the semantic
bundled brand slot: foreground applies to textual chrome, not to repainting approved artwork.
No wire changes, capability changes, or contract mirror changes are needed.

The atom also supports the designed 96-point onboarding size and the approved 80-point
minimum. Its preview and raster tests cover those sizes. Surrounding layouts must preserve
H/4 clear space; the existing 24-point outer inset and 44-point header provide that space.
Onboarding screens, Back actions and persistence remain unfinished; these size previews do
not enable or certify an onboarding flow. No screen-ID-based layout inference was added.

The app target uses the supplied opaque, square 1024 PNG as `AppIcon` in Debug and Release.
iOS supplies the rounded mask. Existing UI colors are unchanged. In particular, handoff violet
`#A78BFA` is an artwork color and does not replace any UI token; no violet asset is used here.

## Source fingerprints

| Supplied file | SHA-256 of unchanged bundled copy |
| --- | --- |
| `01_Wordmark/Vector_PDF/scout-wordmark-mint.pdf` | `52566ea267031f42efff49014ded1f4293d25bb788a17c93837a9a9d5a5eb62c` |
| `03_App_Icons/scout-app-icon-mint-on-ink-1024.png` | `49880782d7cde15670bb620b16dd195488357d3c8189b302f1a76add866c06b6` |

## Verification

Use `make build`, then `make test` with an explicit available `SIMULATOR_ID` and a fresh
`RESULT_BUNDLE`. Logo tests render all three sizes and check dimensions, visible ink and mint
color even when a parent applies a red foreground. Existing UI tests exercise legacy,
composition and styled composition factory headers and verify the accessible logo.
Live simulator launch and screenshots supplement automated checks; fixture tests do not
claim signup, recovery or onboarding service readiness.
