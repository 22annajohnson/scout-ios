import Auth
import Foundation
@testable import ScoutData
import XCTest

final class RecoveryIntentTests: XCTestCase {
    func testRealKeychainMissingReadAndDeleteAreNormalAndFreshStoreRestores() throws {
        let key = "test." + UUID().uuidString
        let storage = RecoveryKeychainStorage()
        defer { try? storage.remove(key: key) }
        let first = RecoveryIntentStore(storage: storage, key: key)
        XCTAssertNil(try first.read())
        try first.cancel()
        try first.remove()
        try first.write(RecoveryIntent(phase: .requested, email: "test@example.com", expiresAt: .distantFuture))
        let fresh = RecoveryIntentStore(storage: RecoveryKeychainStorage(), key: key)
        XCTAssertEqual(try fresh.read()?.phase, .requested)
        try fresh.cancel()
        XCTAssertEqual(try first.read()?.phase, .cancelled)
        try first.remove()
        XCTAssertNil(try fresh.read())
    }

    func testFreshStoreRestoresCorrelationAndCancellationLeavesTombstone() throws {
        let storage = MemoryRecoveryStorage()
        let first = RecoveryIntentStore(storage: storage, key: "project.recovery")
        let id = UUID()
        try first.write(RecoveryIntent(phase: .authorized(id), email: "Player@example.com", expiresAt: Date().addingTimeInterval(3600)))
        let recreated = RecoveryIntentStore(storage: storage, key: "project.recovery")
        let restored = try XCTUnwrap(recreated.read())
        XCTAssertEqual(restored.phase, .authorized(id))
        XCTAssertTrue(restored.matches(email: "player@example.com"))
        XCTAssertFalse(restored.matches(email: "other@example.com"))
        XCTAssertFalse(restored.matches(email: nil))
        XCTAssertFalse(restored.isExpired)
        try recreated.cancel()
        XCTAssertEqual(try first.read()?.phase, .cancelled)
        XCTAssertNil(try RecoveryIntentStore(storage: storage, key: "other-project.recovery").read())
    }
    func testExpiredAndCorruptIntentCannotBecomeAuthorization() throws {
        let storage = MemoryRecoveryStorage()
        let store = RecoveryIntentStore(storage: storage, key: "recovery")
        try store.write(RecoveryIntent(phase: .requested, email: "player@example.com", expiresAt: .distantPast))
        XCTAssertTrue(try XCTUnwrap(store.read()).isExpired)
        try storage.store(key: "recovery", value: Data("{}".utf8))
        XCTAssertThrowsError(try store.read())
        try store.remove()
        XCTAssertNil(try store.read())
    }
}
final class MemoryRecoveryStorage: AuthLocalStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    func store(key: String, value: Data) throws { lock.lock(); defer { lock.unlock() }; values[key] = value }
    func retrieve(key: String) throws -> Data? { lock.lock(); defer { lock.unlock() }; return values[key] }
    func remove(key: String) throws { lock.lock(); defer { lock.unlock() }; values.removeValue(forKey: key) }
}
