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
    var updates: [MatchEvent] {
        notifications.filter { !acknowledged.contains(.init(id: $0.id, kind: .banner)) }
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
        let model = unfinished.removeValue(forKey: event.matchID)
            ?? ConversationModel(userID: userID, matchID: event.matchID, provider: chat)
        thread = ThreadRoute(event: event, model: model)
        Task { await open(event) }
    }

    func leaveThread() {
        guard let route = thread else { return }
        if !route.model.messages.isEmpty {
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
    public var banner: MatchEvent? { notifications.first { !acknowledged.contains(.init(id: $0.id, kind: .banner)) } }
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
    public func clear() {
        thread?.model.clear()
        thread = nil
        unfinished.values.forEach { $0.clear() }
        unfinished = [:]
        readPositions = [:]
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
