import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
final class ConversationModel {
    struct Pending {
        let id: UUID
        let text: String
    }
    let userID, matchID: UUID
    let provider: any ConversationProviding
    let games: GameTools?
    private(set) var messages: [ChatMessage] = []
    private(set) var before: Int?
    private(set) var readThrough = 0
    enum Access { case active, unavailable, expired, closed }
    enum History { case idle, loading, failed }
    enum Delivery {
        case idle, sending(Pending), failed(Pending)
    }
    private(set) var access = Access.active
    private(set) var history = History.idle
    private(set) var delivery = Delivery.idle
    private(set) var copy: ConversationCopy?
    private(set) var presentation: ConversationPresentation?
    private var readingThrough: Int?
    var pending: Pending? {
        switch delivery {
        case .idle: nil
        case .sending(let item), .failed(let item): item
        }
    }
    var draft = ""
    var canSend: Bool {
        guard access == .active, presentation != nil, case .idle = delivery else { return false }
        return !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.unicodeScalars.count <= 2000
    }

    init(userID: UUID, matchID: UUID, provider: any ConversationProviding) {
        self.userID = userID
        self.matchID = matchID
        self.provider = provider
        games = (provider as? any GameProviding).map { GameTools($0, userID: userID, matchID: matchID) }
    }

    func revoke() {
        clear(.unavailable)
    }

    func clear(_ reason: Access = .closed) {
        games?.clear()
        access = reason
        history = .idle
        readingThrough = nil
        messages = []
        presentation = nil
        if reason != .unavailable { copy = nil }
        draft = ""
        delivery = .idle
        before = nil
        readThrough = 0
    }

    func refresh(older: Bool = false) async {
        guard access == .active, history != .loading, !older || before != nil else { return }
        let previous = history
        history = .loading
        defer { if history == .loading { history = previous } }
        do {
            let page = try await provider.history(userID: userID, matchID: matchID, before: older ? before : nil)
            guard access == .active, !Task.isCancelled else { return }
            if older || messages.isEmpty {
                before = page.nextBefore
            } else if let cursor = page.nextBefore {
                // A send receipt can be newer than a missing page. Check the
                // entire loaded prefix before keeping its older cursor.
                let firstLoaded = before ?? 1
                if messages.prefix(while: { $0.sequence < cursor }).count < cursor - firstLoaded {
                    messages.removeAll { $0.sequence < cursor }
                    before = cursor
                }
            }
            merge(page.messages)
            readThrough = max(readThrough, page.readThrough)
            if !older { presentation = page.presentation; copy = page.presentation.copy }
            history = .idle
        } catch {
            guard access == .active, !Task.isCancelled else { return }
            history = .failed
            handle(error)
        }
    }

    func send() async {
        guard canSend else { return }
        let attempt = Pending(id: UUID(), text: draft.trimmingCharacters(in: .whitespacesAndNewlines))
        draft = ""
        await deliver(attempt)
    }

    func retry() async {
        guard case .failed(let attempt) = delivery else { return }
        await deliver(attempt)
    }

    private func deliver(_ attempt: Pending) async {
        delivery = .sending(attempt)
        // History may reconcile this send before the request returns.
        defer {
            if case .sending(let current) = delivery, current.id == attempt.id {
                delivery = .failed(attempt)
            }
        }
        do {
            let receipt = try await provider.sendMessage(userID: userID, matchID: matchID,
                clientMessageID: attempt.id, text: attempt.text)
            guard access == .active, receipt.fromMe, receipt.clientMessageID == attempt.id,
                  receipt.text == attempt.text else { return }
            merge([receipt])
        } catch { handle(error) }
    }

    private func merge(_ items: [ChatMessage]) {
        var bySequence = Dictionary(uniqueKeysWithValues: messages.map { ($0.sequence, $0) })
        for item in items {
            bySequence[item.sequence] = item
            if item.fromMe, item.clientMessageID == pending?.id, item.text == pending?.text { delivery = .idle }
        }
        messages = bySequence.values.sorted { $0.sequence < $1.sequence }
    }

    func read(through sequence: Int) async {
        guard access == .active, readingThrough == nil, sequence > readThrough, sequence == messages.last?.sequence else { return }
        readingThrough = sequence
        defer { readingThrough = nil }
        do {
            let saved = try await provider.markRead(userID: userID, matchID: matchID, through: sequence)
            guard access == .active else { return }
            readThrough = max(readThrough, saved)
        } catch { handle(error) }
    }

    private func handle(_ error: Error) {
        guard access == .active else { return }
        if error as? ScreenFailure == .unauthorized { clear(.expired) }
        if error is ChatFailure { revoke() }
    }
}
