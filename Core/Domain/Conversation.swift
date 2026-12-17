import Foundation

public struct ChatMessage: Sendable, Equatable, Identifiable {
    public let clientMessageID: UUID
    public let sequence: Int
    public let fromMe: Bool
    public let text: String
    public let sentAt: Date
    public var id: Int { sequence }

    public init(clientMessageID: UUID, sequence: Int, fromMe: Bool, text: String, sentAt: Date) {
        self.clientMessageID = clientMessageID
        self.sequence = sequence
        self.fromMe = fromMe
        self.text = text
        self.sentAt = sentAt
    }
}

public struct ChatPage: Sendable {
    public let messages: [ChatMessage]
    public let nextBefore: Int?
    public let readThrough: Int
    public let presentation: ConversationPresentation
    public init(messages: [ChatMessage], nextBefore: Int?, readThrough: Int, presentation: ConversationPresentation) {
        self.presentation = presentation
        self.messages = messages
        self.nextBefore = nextBefore
        self.readThrough = readThrough
    }
}

public enum ChatFailure: Error { case inaccessible }

public protocol ConversationProviding: Sendable {
    func history(userID: UUID, matchID: UUID, before: Int?) async throws -> ChatPage
    func sendMessage(userID: UUID, matchID: UUID, clientMessageID: UUID, text: String) async throws -> ChatMessage
    func markRead(userID: UUID, matchID: UUID, through: Int) async throws -> Int
}
