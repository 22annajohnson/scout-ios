import Foundation
import Realtime
import ScoutDomain

struct MessageRealtime: Sendable {
    let url: URL
    let key: String

    static func accepts(_ envelope: JSONObject, for subscription: MessageSubscription) -> Bool {
        guard envelope["type"] == .string("broadcast"),
              case let .string(event) = envelope["event"],
              case var .object(payload) = envelope["payload"] else { return false }
        // Supabase adds a transport id to database broadcasts. Never use it as a domain id.
        if let id = payload.removeValue(forKey: "id") {
            guard case .string(let value) = id, UUID(uuidString: value) != nil else { return false }
        }
        guard let data = try? JSONEncoder().encode(payload) else { return false }
        return subscription.accepts(topic: subscription.topic, event: event, payload: data)
    }

    func stream(_ subscription: MessageSubscription,
                token: @escaping @Sendable (UUID) async throws -> String) -> AsyncStream<MessageSignal> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { output in
            let worker = Task {
                defer { output.finish() }
                guard (try? await token(subscription.userID)) != nil, !Task.isCancelled else { return }
                let client = RealtimeClientV2(url: url.appending(path: "realtime/v1"), options: .init(
                    headers: ["apikey": key], vsn: .v1,
                    accessToken: { try await token(subscription.userID) }, handleAppLifecycle: false))
                let channel = client.channel(subscription.topic) { $0.isPrivate = true }
                let status = channel.onStatusChange { if $0 == .subscribed { output.yield(.connected) } }
                let events = channel.onBroadcast(event: subscription.event) { envelope in
                    if Self.accepts(envelope, for: subscription) { output.yield(.changed) }
                }
                defer {
                    events.cancel()
                    status.cancel()
                    client.disconnect()
                }
                do {
                    try await channel.subscribeWithError()
                    while !Task.isCancelled {
                        try await Task.sleep(for: .seconds(300))
                        let fresh = try await token(subscription.userID)
                        try Task.checkCancellation()
                        await client.setAuth(fresh)
                    }
                } catch {
                    // Polling continues if the socket cannot join or credentials expire.
                }
                await client.removeChannel(channel)
            }
            output.onTermination = { _ in worker.cancel() }
        }
    }
}
