# Contract asset inventory

Owner: Stephan. Inspected all 44 files before restructuring PR #10. All are byte-for-byte
canonical backend mirrors; no assets were removed, reformatted or combined. Original pins
and fingerprints remain in `Configuration/contract-source.json` after PR #11.

The 39 positive/negative screen fixtures are directly consumed by parameterized Swift tests.
The four schemas are retained as authoritative contract references and checked for provenance,
not loaded by the runtime decoder. The session example has no direct existing Swift fixture
consumer; it remains the canonical response reference for the active `/v1/session` adapter.
No iOS-only duplicate JSON assets were found. Existing mutation tests already cover local
ordering, omission, future versions and unknown conditional nodes without extra JSON files.

| Local asset | Contract | Consumer / retention reason |
| --- | --- | --- |
| `Resources/ContractFixtures/auth-login.json` | `auth-v1` | ScreenContractTests.testCanonicalBackendFixtureDecodes; debug --contract-fixture; UI smoke |
| `Resources/ContractFixtures/invalid/credential-value.json` | `auth-v1` | ScreenContractTests.testSharedNegativeFixturesFailClosed |
| `Resources/ContractFixtures/invalid/duplicate-id.json` | `auth-v1` | ScreenContractTests.testSharedNegativeFixturesFailClosed |
| `Resources/ContractFixtures/invalid/unknown-action.json` | `auth-v1` | ScreenContractTests.testSharedNegativeFixturesFailClosed |
| `Resources/ContractFixtures/invalid/unknown-component.json` | `auth-v1` | ScreenContractTests.testSharedNegativeFixturesFailClosed |
| `Resources/ContractFixtures/invalid/unsafe-navigation.json` | `auth-v1` | ScreenContractTests.testSharedNegativeFixturesFailClosed |
| `Resources/ContractFixtures/screen.schema.json` | `auth-v1` | Authoritative wire reference; offline provenance validator (not runtime schema evaluation) |
| `Resources/ContractFixtures/session.json` | `session-v1` | Authoritative session response example; provenance validator (no existing direct Swift fixture consumer) |
| `Resources/ContractFixtures/session.schema.json` | `session-v1` | Authoritative wire reference; offline provenance validator (not runtime schema evaluation) |
| `Resources/CompositionFixtures/composition-alternate-layout.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionVariants; debug --composition-fixture; alternate-layout UI test |
| `Resources/CompositionFixtures/composition-anonymous.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionVariants |
| `Resources/CompositionFixtures/composition-invalid-credential-value.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-duplicate-field.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-duplicate-footer.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-duplicate-form.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-duplicate-id.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-missing-form.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-nested-footer.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-nested-navigation.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-too-deep.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-unknown-component.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-invalid-unsafe-navigation.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionNegativesFailClosed |
| `Resources/CompositionFixtures/composition-onboarding-complete.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionVariants |
| `Resources/CompositionFixtures/composition-resume-not-entitled.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionVariants |
| `Resources/CompositionFixtures/composition-resume-onboarding.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionVariants |
| `Resources/CompositionFixtures/composition-signup-unavailable.json` | `auth-composition-v1` | ScreenContractTests.testSharedCompositionVariants |
| `Resources/CompositionFixtures/composition-screen.schema.json` | `auth-composition-v1` | Authoritative wire reference; offline provenance validator (not runtime schema evaluation) |
| `Resources/PresentationFixtures/presentation-alternate.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyledFixturesAndBackendProgressText; debug --presentation-fixture; progress UI test |
| `Resources/PresentationFixtures/presentation-default.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyledFixturesAndBackendProgressText |
| `Resources/PresentationFixtures/presentation-invalid-excess-padding.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-excess-spacing.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-fractional-spacing.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-gradient-without-start.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-negative-padding.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-progress-in-form.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-progress-missing-label.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-progress-range.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-progress-zero-total.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-raw-color.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-unknown-property.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-unknown-token.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-invalid-wrong-component-field.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyleNegativesRejectBeforeRendering |
| `Resources/PresentationFixtures/presentation-omitted-presentation.json` | `auth-composition-v2` | PresentationContractTests.testSharedStyledFixturesAndBackendProgressText |
| `Resources/PresentationFixtures/presentation-screen.schema.json` | `auth-composition-v2` | Authoritative wire reference; offline provenance validator (not runtime schema evaluation) |
