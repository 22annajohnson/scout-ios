import Foundation
import XCTest
@testable import ScoutData
import ScoutDomain

final class MatchTransportTests: XCTestCase {
    func testOnlyDisclosedPublicationOptsIntoPlayerHoursAfterRestore() async throws {
        let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); MatchTransportProtocol.state.reset() }
        let provider = try BFFProfileProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { _ in "offline" })
        MatchTransportProtocol.state.set(data: try ContractTestSupport.fixture("profile-builder"))
        for notice: Bool? in [nil, false, true] {
            let body = try ProfileMutation(expectedRevision: 1, change: .publish).encoded()
            let pending = ProfilePendingSave(payload: .section(body: body, section: nil, savedDraft: ProfileDraft()), disclosedAvailability: notice)
            let restored = try JSONDecoder().decode(ProfilePendingSave.self, from: JSONEncoder().encode(pending))
            _ = try await provider.submit(body, userID: user, disclosedAvailability: restored.disclosedAvailability == true)
            XCTAssertEqual(MatchTransportProtocol.state.request?.value(forHTTPHeaderField: "X-Scout-Availability"), notice == true ? "week-v2" : nil)
        }
    }

    func testWeekHeaderOnlyOnCandidateReadsAndLegacyDeckStillLoads() async throws {
        let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); MatchTransportProtocol.state.reset() }
        let provider = try BFFSwipeProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { _ in "offline" })
        MatchTransportProtocol.state.set(data: try ContractTestSupport.fixture("swipe-deck"))
        let deck = try await provider.load(userID: user)
        XCTAssertEqual(deck.candidates.count, 1)
        XCTAssertEqual(MatchTransportProtocol.state.request?.value(forHTTPHeaderField: "X-Scout-Availability"), "week-v2")
        MatchTransportProtocol.state.set(data: try InboxTestPayload.page(user: user))
        _ = try await provider.matches(userID: user, cursor: nil, focus: nil)
        XCTAssertNil(MatchTransportProtocol.state.request?.value(forHTTPHeaderField: "X-Scout-Availability"))
    }

    func testFocusCapabilityActorBoundAcknowledgmentAndNoRedirectConfiguration() async throws {
        let user = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [MatchTransportProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); MatchTransportProtocol.state.reset() }
        let provider = try BFFSwipeProvider(baseURL: URL(string: "https://scout.invalid")!, session: session, token: { actor in
            guard actor == user else { throw ScreenFailure.unauthorized }; return "offline-test-token"
        })
        MatchTransportProtocol.state.set(data: try InboxTestPayload.page(user: user))
        _ = try await provider.matches(userID: user, cursor: nil, focus: InboxTestPayload.eventID)
        let request = try XCTUnwrap(MatchTransportProtocol.state.request)
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Scout-Capabilities"), "match-inbox-v1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Scout-Components"), "presentation-tree-v1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer offline-test-token")
        XCTAssertEqual(request.url?.host, "scout.invalid")
        XCTAssertEqual(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems, [URLQueryItem(name: "focus", value: InboxTestPayload.eventID.uuidString.lowercased())])
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        let wrongAck: [String: Any] = ["version": 1, "requestId": "test", "result": ["userId": user.uuidString.lowercased(), "eventId": UUID().uuidString.lowercased(), "kind": "banner"]]
        MatchTransportProtocol.state.set(data: try JSONSerialization.data(withJSONObject: wrongAck))
        do { try await provider.acknowledge(InboxTestPayload.eventID, kind: .banner, userID: user); XCTFail("Mismatched event must fail") }
        catch { XCTAssertEqual(error as? ScreenFailure, .invalidResponse) }
        MatchTransportProtocol.state.set(data: Data(), status: 401)
        do { _ = try await provider.matches(userID: user, cursor: nil, focus: nil); XCTFail("Expired session must fail") }
        catch { XCTAssertEqual(error as? ScreenFailure, .unauthorized) }
    }
}
private final class MatchTransportState: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes = Data()
    private var status = 200
    private var recorded: URLRequest?
    var request: URLRequest? { lock.lock(); defer { lock.unlock() }; return recorded }
    func set(data: Data, status: Int = 200) { lock.lock(); defer { lock.unlock() }; bytes = data; self.status = status }
    func reply(_ request: URLRequest) -> (Data, Int) { lock.lock(); defer { lock.unlock() }; recorded = request; return (bytes, status) }
    func reset() { lock.lock(); defer { lock.unlock() }; bytes = Data(); recorded = nil; status = 200 }
}
private final class MatchTransportProtocol: URLProtocol, @unchecked Sendable {
    static let state = MatchTransportState()
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "scout.invalid" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let (data, status) = Self.state.reply(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
