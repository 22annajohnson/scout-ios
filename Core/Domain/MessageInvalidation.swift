import Foundation

/// Join only as the authenticated recipient. No message data travels over this channel.
public struct MessageSubscription: Sendable, Equatable {
    public let userID: UUID
    public var topic: String { "scout:messages:" + userID.uuidString.lowercased() }
    public let event = "messages_changed"
    public init(userID: UUID) { self.userID = userID }

    public func accepts(topic: String, event: String, payload: Data) -> Bool {
        guard topic == self.topic, event == self.event, payload.count <= 128,
              let value = try? JSONSerialization.jsonObject(with: payload) as? [String: Any],
              value.count == 1 else { return false }
        return (try? SwipeJSON.integer(value["version"], range: 1...1)) == 1
    }
}

public enum MessageSignal: Sendable { case connected, changed }

/// Emit connected after every successful private join, including reconnects.
/// Buffer only the newest signal and unsubscribe on stream termination.
@MainActor public protocol MessageSignalSource: Sendable {
    func subscribe(_ subscription: MessageSubscription) -> AsyncStream<MessageSignal>
}
