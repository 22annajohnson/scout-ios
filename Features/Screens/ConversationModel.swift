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
    private(set) var messages: [ChatMessage] = []
    private(set) var before: Int?
    private(set) var readThrough = 0
    private(set) var pending: Pending?
    private(set) var sending = false
    private(set) var loading = false
    private(set) var presentation: ConversationPresentation?
    var loaded: Bool { presentation != nil }
    private(set) var loadFailed = false
    private(set) var inaccessible = false
    private(set) var unauthorized = false
    private var reading = false
    private var closed = false
    var draft = ""
    var canSend: Bool {
        loaded && !closed && pending == nil && !sending &&
        !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && draft.unicodeScalars.count <= 2000
    }

    init(userID: UUID, matchID: UUID, provider: any ConversationProviding) {
        self.userID = userID
        self.matchID = matchID
        self.provider = provider
    }

    func revoke() {
        inaccessible = true
        clear()
    }

    func clear() {
        closed = true
        messages = []
        presentation = nil
        draft = ""
        pending = nil
        before = nil
        readThrough = 0
    }

    func refresh(older: Bool = false) async {
        guard !closed, !loading, !older || before != nil else { return }
        loading = true
        defer { loading = false }
        do {
            let page = try await provider.history(userID: userID, matchID: matchID, before: older ? before : nil)
            guard !closed, !Task.isCancelled else { return }
            if older || !loaded { before = page.nextBefore }
            // A long absence can leave a gap. Restart pagination from the newest contiguous page.
            if loaded, !older, let first = page.messages.first, let last = messages.last,
               first.sequence - last.sequence > 1 {
                messages = []
                before = page.nextBefore
            }
            merge(page.messages)
            readThrough = max(readThrough, page.readThrough)
            if !older { presentation = page.presentation }
            loadFailed = false
        } catch {
            if !closed && !Task.isCancelled { handle(error); loadFailed = !closed }
        }
    }

    func send(retry: Bool = false) async {
        guard !closed, !sending else { return }
        if !retry {
            guard canSend else { return }
            pending = Pending(id: UUID(), text: draft.trimmingCharacters(in: .whitespacesAndNewlines))
            draft = ""
        }
        guard let attempt = pending else { return }
        sending = true
        defer { sending = false }
        do {
            let receipt = try await provider.sendMessage(userID: userID, matchID: matchID,
                clientMessageID: attempt.id, text: attempt.text)
            guard !closed, receipt.fromMe, receipt.clientMessageID == attempt.id,
                  receipt.text == attempt.text else { return }
            merge([receipt])
        } catch { handle(error) }
    }

    private func merge(_ items: [ChatMessage]) {
        var bySequence = Dictionary(uniqueKeysWithValues: messages.map { ($0.sequence, $0) })
        for item in items {
            bySequence[item.sequence] = item
            if item.fromMe, item.clientMessageID == pending?.id, item.text == pending?.text { pending = nil }
        }
        messages = bySequence.values.sorted { $0.sequence < $1.sequence }
    }

    func read(through sequence: Int) async {
        guard !closed, !reading, sequence > readThrough, sequence == messages.last?.sequence else { return }
        reading = true
        defer { reading = false }
        do {
            let saved = try await provider.markRead(userID: userID, matchID: matchID, through: sequence)
            guard !closed else { return }
            readThrough = max(readThrough, saved)
        } catch { handle(error) }
    }

    private func handle(_ error: Error) {
        if error as? ScreenFailure == .unauthorized { unauthorized = true; clear() }
        if error is ChatFailure { revoke() }
    }
}
