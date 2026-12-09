import Foundation

/// Approval is a product decision, never inferred from a reachable URL.
public struct LegalConfiguration: Sendable {
    public let termsURL: URL
    public let privacyURL: URL
    public let policiesApproved: Bool
    public let usesMockPolicies: Bool
    public var allowsAccountCreation: Bool { policiesApproved || usesMockPolicies }
    public init(termsURL: URL, privacyURL: URL, policiesApproved: Bool, allowDevelopmentMocks: Bool = false) throws {
        for url in [termsURL, privacyURL] {
            guard url.scheme == "https", url.host?.isEmpty == false,
                  url.user == nil, url.password == nil else { throw ScreenFailure.configuration }
        }
        self.termsURL = termsURL; self.privacyURL = privacyURL; self.policiesApproved = policiesApproved
        #if DEBUG
        self.usesMockPolicies = allowDevelopmentMocks && !policiesApproved
        #else
        self.usesMockPolicies = false
        #endif
    }
    public static let unapproved = try! LegalConfiguration(
        termsURL: URL(string: "https://scoutsports.app/terms/")!,
        privacyURL: URL(string: "https://scoutsports.app/privacy/")!,
        policiesApproved: false)
    /// User-authorized development exception; Release ignores this flag.
    public static let development = try! LegalConfiguration(
        termsURL: unapproved.termsURL, privacyURL: unapproved.privacyURL,
        policiesApproved: false, allowDevelopmentMocks: true)
}
