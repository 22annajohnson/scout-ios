import Foundation
import Observation
import ScoutDomain

@MainActor @Observable
public final class MatchInboxModel {
    public private(set) var pages: [MatchInboxPage] = []
    public private(set) var notifications: [MatchEvent] = []
    public private(set) var loading = false
    public private(set) var message: String?
    public private(set) var unauthorized = false
    public private(set) var selectedEventID: UUID?
    struct ThreadRoute {
        let event: MatchEvent
        let model: ConversationModel
    }
    private(set) var thread: ThreadRoute?
    enum Filter { case all, new }
    var filter = Filter.all
    struct Incoming: Equatable {
        let event: MatchEvent
        let name: String
        let message: ChatMessage
    }
    private(set) var incoming: Incoming?
    struct Proposal: Identifiable {
        let id: String
        let gameID: UUID
        let event: MatchEvent
        let name: String
        let start: Date
    }
    private var announced: Set<String> = []
    private var opened: Set<String> = []
    private var dismissed: Set<String> = []
    var proposalBanner: String?
    var proposals: [Proposal] {
        var ids = Set<String>()
        return pages.flatMap { page in
            page.invites.compactMap { invite -> Proposal? in
                guard invite.start > Date.now, !dismissed.contains(invite.id),
                      let event = (page.events + page.notifications).first(where: { $0.matchID == invite.matchID && $0.available }),
                      ids.insert(invite.id).inserted else { return nil }
                return Proposal(id: invite.id, gameID: invite.gameID, event: event, name: page.root.peerName(for: event.id) ?? "", start: invite.start)
            }
        }
    }
    var hasUnread: Bool {
        pages.flatMap(\.events).contains(where: isUnread) || proposals.contains { !opened.contains($0.id) }
    }
    func dismissProposal(_ id: String) {
        dismissed.insert(id)
        if proposalBanner == id { proposalBanner = nil }
    }
    private var seen: [UUID: Int] = [:]
    private var recent: [UUID: ChatMessage] = [:]

    func dismissIncoming() { incoming = nil }

    func latest(_ event: MatchEvent) -> ChatMessage? {
        guard event.available else { return nil }
        if let local = recent[event.matchID], local.sequence > (event.latestMessage?.sequence ?? 0) { return local }
        return event.latestMessage
    }

    func updatePreviews(_ page: MatchInboxPage, announce: Bool) {
        // Only one banner per refresh, but process every invite in the visible thread.
        var canAnnounce = announce
        for invite in page.invites {
            if thread?.event.matchID == invite.matchID {
                opened.insert(invite.id)
                announced.insert(invite.id)
            } else if canAnnounce && !opened.contains(invite.id) && !dismissed.contains(invite.id) && announced.insert(invite.id).inserted {
                proposalBanner = invite.id
                canAnnounce = false
            }
        }
        var newest: Incoming?
        for event in page.events {
            let key = event.matchID
            guard event.available else {
                recent[key] = nil
                if incoming?.event.matchID == key { incoming = nil }
                continue
            }
            let previous = seen[key]
            let sequence = event.latestMessage?.sequence ?? 0
            seen[key] = max(previous ?? 0, sequence)
            if sequence >= (recent[key]?.sequence ?? 0) { recent[key] = nil }
            if incoming?.event.matchID == key && !isUnread(event) { incoming = nil }
            guard announce, let message = event.latestMessage, !message.fromMe, isUnread(event),
                  sequence > (previous ?? 0), thread?.event.matchID != key,
                  newest.map({ $0.message.sentAt < message.sentAt }) ?? true,
                  let name = page.root.peerName(for: event.id) else { continue }
            newest = Incoming(event: event, name: name, message: message)
        }
        if let newest { incoming = newest }
    }

    var updates: [MatchEvent] {
        notifications.filter { event($0.id).map { latest($0) == nil } ?? true }.filter { !acknowledged.contains(.init(id: $0.id, kind: .banner)) }
    }
    private var started: Set<UUID> = []
    var overviewRows: InboxRows { InboxRows(pages: pages, started: started) }
    private var readPositions: [UUID: Int] = [:]
    private var unfinished: [UUID: ConversationModel] = [:]
    var supportsChat: Bool { provider is any ConversationProviding }

    func enter(_ event: MatchEvent) {
        guard event.available, let userID, let chat = provider as? any ConversationProviding else {
            Task { await open(event) }
            return
        }
        if incoming?.event.matchID == event.matchID { incoming = nil }
        for proposal in proposals where proposal.event.matchID == event.matchID {
            opened.insert(proposal.id)
            if proposalBanner == proposal.id { proposalBanner = nil }
        }
        let model = unfinished.removeValue(forKey: event.matchID)
            ?? ConversationModel(userID: userID, matchID: event.matchID, provider: chat)
        thread = ThreadRoute(event: event, model: model)
        Task { await open(event) }
    }

    func leaveThread() {
        guard let route = thread else { return }
        if let games = route.model.games?.page?.games {
            for proposal in proposals where proposal.event.matchID == route.event.matchID {
                if games.contains(where: { $0.id == proposal.gameID && $0.status != .pending }) {
                    dismissProposal(proposal.id)
                }
            }
        }
        if let last = route.model.messages.last, route.event.available {
            recent[route.event.matchID] = last
            seen[route.event.matchID] = max(last.sequence, seen[route.event.matchID] ?? 0)
            started.insert(route.event.matchID)
            filter = .all
        }
        readPositions[route.event.matchID] = max(readPositions[route.event.matchID] ?? 0, route.model.readThrough)
        if route.model.pending != nil || !route.model.draft.isEmpty {
            unfinished[route.event.matchID] = route.model
        } else { route.model.clear() }
        thread = nil
    }

    private var userID: UUID?
    private var generation = UUID()
    private var requestedFocus: UUID?
    private var requestedOpen: MatchEvent?
    private let provider: any MatchInboxProviding
    private var acknowledged: Set<Ack> = []
    private var pending: Set<Ack> = []
    private var ackFlights: Set<Ack> = []
    private struct PhotoKey: Hashable { let eventID, photoID: UUID }
    private var photos: [PhotoKey: Data] = [:]
    private var photoFlights: [PhotoKey: (id: UUID, task: Task<Data, Error>)] = [:]
    private struct Ack: Hashable { let id: UUID; let kind: MatchAcknowledgment }
    public init(provider: any MatchInboxProviding) { self.provider = provider }
    public var banner: MatchEvent? { updates.first }
    public var nextCursor: UUID? { pages.last?.nextCursor }
    public func text(_ key: MatchMessage) -> String { pages.first?.messages[key] ?? key.fallback }
    public func event(_ id: UUID) -> MatchEvent? { pages.lazy.flatMap(\.events).first { $0.id == id } ?? notifications.first { $0.id == id } }
    public func isUnread(_ event: MatchEvent) -> Bool {
        if let latest = event.latestMessage {
            return event.unreadMessages && latest.sequence > (readPositions[event.matchID] ?? 0)
        }
        return event.unread && !acknowledged.contains(.init(id: event.id, kind: .inbox))
    }
    public func image(_ event: MatchEvent) -> Data? { event.photoID.flatMap { photos[PhotoKey(eventID: event.id, photoID: $0)] } }
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var refreshWorker: Task<Void, Never>?
    private var subscriptionID = UUID()
    private var invalidation = 0

    func stopListening() {
        subscriptionID = UUID()
        listener?.cancel()
        listener = nil
        refreshWorker?.cancel()
        refreshWorker = nil
    }

    func listen(userID: UUID, source: any MessageSignalSource) {
        stopListening()
        guard self.userID == userID, !unauthorized else { return }
        let token = subscriptionID
        let stream = source.subscribe(MessageSubscription(userID: userID))
        listener = Task { [weak self] in
            for await _ in stream {
                guard let self, !Task.isCancelled, subscriptionID == token else { return }
                scheduleRefresh(userID: userID, token: token)
            }
        }
    }

    // Coalesce bursts, but retain a trailing refresh if a commit raced the HTTP read.
    private func scheduleRefresh(userID: UUID, token: UUID) {
        invalidation &+= 1
        guard refreshWorker == nil else { return }
        refreshWorker = Task { [weak self] in
            defer { if self?.subscriptionID == token { self?.refreshWorker = nil } }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                guard let self, subscriptionID == token, !unauthorized else { return }
                guard !loading, thread?.model.history != .loading else { continue }
                let version = invalidation
                await refresh(userID: userID)
                guard subscriptionID == token, !Task.isCancelled, !unauthorized else { return }
                if let active = thread?.model {
                    if active.history == .loading { continue }
                    await active.refresh()
                }
                if invalidation == version { return }
            }
        }
    }

    func startForeground(userID: UUID) {
        if self.userID != userID { clear(); self.userID = userID }
        if let source = provider as? any MessageSignalSource {
            listen(userID: userID, source: source)
        }
    }

    public func clear() {
        stopListening()
        proposalBanner = nil
        opened = []; dismissed = []; announced = []
        thread?.model.clear()
        thread = nil
        unfinished.values.forEach { $0.clear() }
        unfinished = [:]
        readPositions = [:]
        recent = [:]; seen = [:]; incoming = nil
        started = []; filter = .all
        generation = UUID(); userID = nil
        photoFlights.values.forEach { $0.task.cancel() }; photoFlights = [:]; photos = [:]
        pages = []; notifications = []; acknowledged = []; pending = []; ackFlights = []
        requestedOpen = nil; requestedFocus = nil; selectedEventID = nil; loading = false; message = nil; unauthorized = false
    }
    public func refresh(userID: UUID, more: Bool = false, focus: UUID? = nil) async {
        if self.userID != userID { clear(); self.userID = userID }
        if let focus { requestedFocus = focus }
        guard !loading, !more || nextCursor != nil else { return }
        // Focus is a one-shot navigation request, never a persistent inbox filter.
        let target = requestedFocus
        requestedFocus = nil
        let epoch = generation
        let cursor = more && target == nil ? nextCursor : nil
        loading = true; message = nil
        defer {
            if generation == epoch {
                loading = false
                if requestedFocus != nil {
                    Task { [weak self] in
                        guard let self, generation == epoch else { return }
                        await refresh(userID: userID)
                    }
                }
            }
        }
        do {
            let page = try await provider.matches(userID: userID, cursor: cursor, focus: target)
            guard generation == epoch, !Task.isCancelled else { return }
            guard page.userID == userID else { throw ScreenFailure.unauthorized }
            if let target, page.events.first?.id != target { throw ScreenFailure.invalidResponse }
            if more && target == nil {
                let existing = Set(pages.flatMap(\.events).map(\.id))
                guard existing.isDisjoint(with: page.events.map(\.id)), page.nextCursor != cursor else { throw ScreenFailure.invalidResponse }
                pages.append(page)
            } else { pages = [page] }
            updatePreviews(page, announce: !more && target == nil && cursor == nil)
            for item in page.events where !item.available {
                started.remove(item.matchID)
                unfinished.removeValue(forKey: item.matchID)?.revoke()
                if thread?.event.matchID == item.matchID { thread?.model.revoke() }
            }
            notifications = page.notifications
            if let event = requestedOpen, page.events.contains(where: { $0.id == event.id && $0.matchID == event.matchID }) {
                requestedOpen = nil
                selectedEventID = event.id
                await acknowledge(event, kind: .inbox)
                guard generation == epoch else { return }
            }
            let visible = Set((pages.flatMap(\.events) + notifications).compactMap { event in event.photoID.map { PhotoKey(eventID: event.id, photoID: $0) } })
            photos = photos.filter { visible.contains($0.key) }
            for key in Array(photoFlights.keys) where !visible.contains(key) { photoFlights.removeValue(forKey: key)?.task.cancel() }
            for ack in pending { await send(ack, userID: userID, epoch: epoch) }
        } catch { if generation == epoch, !Task.isCancelled { fail(error) } }
    }
    public func open(_ event: MatchEvent) async {
        let epoch = generation
        if !pages.flatMap(\.events).contains(where: { $0.id == event.id }), let userID {
            requestedOpen = event
            await refresh(userID: userID, focus: event.id)
            return
        }
        guard generation == epoch, self.event(event.id)?.matchID == event.matchID else { return }
        selectedEventID = event.id
        await acknowledge(event, kind: .inbox)
    }
    public func acknowledge(_ event: MatchEvent, kind: MatchAcknowledgment) async {
        guard let userID, self.event(event.id)?.matchID == event.matchID else { return }
        let ack = Ack(id: event.id, kind: kind)
        let epoch = generation
        acknowledged.insert(ack); pending.insert(ack)
        await send(ack, userID: userID, epoch: epoch)
        if kind == .inbox, generation == epoch { await refresh(userID: userID) }
    }
    private func send(_ ack: Ack, userID: UUID, epoch: UUID) async {
        guard generation == epoch, !Task.isCancelled, ackFlights.insert(ack).inserted else { return }
        defer { if generation == epoch { ackFlights.remove(ack) } }
        do {
            try await provider.acknowledge(ack.id, kind: ack.kind, userID: userID)
            guard generation == epoch else { return }
            pending.remove(ack)
        } catch { if generation == epoch, !Task.isCancelled { fail(error) } }
    }
    public func photo(_ event: MatchEvent) async {
        guard let userID, let photoID = event.photoID, event.available, image(event) == nil, self.event(event.id) == event else { return }
        let epoch = generation
        let key = PhotoKey(eventID: event.id, photoID: photoID)
        let request: (id: UUID, task: Task<Data, Error>)
        if let existing = photoFlights[key] { request = existing }
        else {
            request = (UUID(), Task { [provider] in
                try Task.checkCancellation()
                return try await provider.matchPhoto(photoID, matchID: event.matchID, userID: userID)
            })
            photoFlights[key] = request
        }
        defer { if generation == epoch, photoFlights[key]?.id == request.id { photoFlights[key] = nil } }
        do {
            let bytes = try await request.task.value
            guard generation == epoch, photoFlights[key]?.id == request.id, self.event(event.id)?.photoID == photoID, bytes.count <= 2_097_152 else { return }
            // Separate bounded private thumbnail cache; never persisted to disk.
            while photos.count >= 20 || photos.values.reduce(0, { $0 + $1.count }) + bytes.count > 8 * 1024 * 1024 {
                guard let key = photos.keys.first else { break }; photos[key] = nil
            }
            photos[key] = bytes
        } catch {
            if generation == epoch, error as? ScreenFailure == .unauthorized { unauthorized = true }
        }
    }
    private func fail(_ error: Error) {
        if error as? ScreenFailure == .unauthorized { unauthorized = true }
        if let service = error as? MatchInboxServiceError { message = service.message; unauthorized = service.code == "unauthenticated" }
        else { message = text(.loadFailed) }
    }
}


struct InboxRows {
    private(set) var header: [MatchInboxNode] = []
    private(set) var starters: [MatchInboxNode] = []
    private(set) var conversations: [MatchInboxNode] = []
    private(set) var showEmptyNew = false

    init(pages: [MatchInboxPage], started: Set<UUID>) {
        for (index, page) in pages.enumerated() {
            let newIDs = Set(page.events.filter {
                $0.available && $0.latestMessage == nil && !started.contains($0.matchID)
            }.map(\.id))
            append(page.root, newIDs: newIDs, includeHeader: index == 0)
        }
        showEmptyNew = !pages.isEmpty && pages.last?.nextCursor == nil && starters.isEmpty
    }

    private mutating func append(_ node: MatchInboxNode, newIDs: Set<UUID>, includeHeader: Bool) {
        if !node.children.isEmpty {
            for child in node.children { append(child, newIDs: newIDs, includeHeader: includeHeader) }
        } else if case .row(let id, _, _, _, _, _) = node.content {
            if newIDs.contains(id) { starters.append(node) }
            else { conversations.append(node) }
        } else if includeHeader {
            header.append(node)
        }
    }
}

private extension MatchInboxNode {
    func peerName(for eventID: UUID) -> String? {
        if case .row(let id, let name, _, _, _, _) = content, id == eventID { return name }
        for child in children {
            if let name = child.peerName(for: eventID) { return name }
        }
        return nil
    }
}
