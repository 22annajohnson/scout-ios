#if DEBUG
import Foundation
import ScoutDomain
import ScoutFeatures
import SwiftUI

/// Explicit offline UI test mode. It never writes to the development service.
struct SwipePreview: View {
    let userID = UUID(uuidString: "10000000-0000-4000-8000-000000000001")!
    private let provider = SwipePreviewProvider()
    @State private var previewDeck: SwipeDeck?
    var body: some View {
        if ProcessInfo.processInfo.arguments.contains("--read-only-card") {
            ZStack {
                Color.clear
                if let previewDeck, let card = previewDeck.candidates.first {
                    ReadOnlyPlayerCard(root: card.root, ownerID: card.id, photos: [:], messages: previewDeck.messages) { _ in }
                }
            }.task { previewDeck = try? await provider.load(userID: userID) }
        } else {
            ScoutMainTabs(userID: userID, provider: provider, forceReduceMotion: ProcessInfo.processInfo.arguments.contains("--swipe-reduce-motion"), signOut: {})
        }
    }
}
private actor SwipePreviewProvider: SwipeProviding, MatchInboxProviding, ConversationProviding {
    private var schedules: [UUID: [[String: Any]]] = [:]
    private var threads: [UUID: [ChatMessage]] = [:]
    private var failedOnce = false
    func history(userID: UUID, matchID: UUID, before: Int?) async throws -> ChatPage {
        let name = matchID.uuidString.hasSuffix("101") ? "Demo match 1" : "Alex"
        let header: [String: Any] = ["item": "ConversationHeader", "version": 1, "id": "chat.header",
            "parameters": ["name": name, "subtitle": "Your match", "backLabel": "Back to Messages",
                           "showAvatar": true, "showSafety": false]]
        func label(_ role: String, _ text: String, _ color: String) -> [String: Any] {
            ["item": "Text", "version": 1, "id": "chat." + role, "parameters": ["role": role, "text": text],
             "presentation": ["foreground": color]]
        }
        let empty: [String: Any] = ["item": "Stack", "version": 1, "id": "chat.empty",
            "parameters": ["spacing": "regular"], "components": [
                label("caption", "YOU MATCHED WITH " + name.uppercased(), "accent.mint"),
                label("headline", "The first hello is yours.", "text.primary"),
                label("body", "Say hello or ask when they’d like to play.", "text.secondary")
            ]]
        let copy = ["earlierMessages": "Earlier messages", "today": "TODAY", "sendFailedRetry": "Send failed · Retry",
                    "placeholder": "Message…", "sendLabel": "Send message", "tooLong": "Use 2,000 characters or fewer.",
                    "photosDisabled": "Messages", "loadFailedRetry": "Couldn’t load messages. Retry",
                    "unavailable": "Conversation unavailable", "backLabel": "Back to Messages"]
        return try ChatPage(messages: threads[matchID] ?? [], nextBefore: nil, readThrough: 0,
            presentation: ConversationPresentation.decode(header: header, emptyState: empty, copy: copy))
    }
    func sendMessage(userID: UUID, matchID: UUID, clientMessageID: UUID, text: String) async throws -> ChatMessage {
        if let existing = threads[matchID]?.first(where: { $0.clientMessageID == clientMessageID }) { return existing }
        if ProcessInfo.processInfo.arguments.contains("--chat-retry"), !failedOnce {
            failedOnce = true
            throw ScreenFailure.unavailable
        }
        let message = ChatMessage(clientMessageID: clientMessageID, sequence: (threads[matchID]?.count ?? 0) + 1,
                                  fromMe: true, text: text, sentAt: Date())
        threads[matchID, default: []].append(message)
        if ProcessInfo.processInfo.arguments.contains("--chat-reply") {
            threads[matchID, default: []].append(ChatMessage(clientMessageID: UUID(), sequence: message.sequence + 1,
                fromMe: false, text: "After 6 works.", sentAt: Date()))
        }
        return message
    }
    func markRead(userID: UUID, matchID: UUID, through: Int) async throws -> Int { through }

    var acknowledgments: Set<String> = []
    nonisolated let pendingStore: any SwipePendingStoring = PreviewPendingStore()
    var saved: Set<UUID> = []
    var receipts: [UUID: SwipeReceipt] = [:]
    var attempts = 0
    private var deckRequests = 0
    func load(userID: UUID) async throws -> SwipeDeck {
        guard let url = Bundle.main.url(forResource: "swipe-deck", withExtension: "json") else { throw ScreenFailure.configuration }
        var object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        var result = object["result"] as! [String: Any]
        deckRequests += 1
        if ProcessInfo.processInfo.arguments.contains("--swipe-loading-demo") {
            try await Task.sleep(for: .seconds(4))
        }
        if ProcessInfo.processInfo.arguments.contains("--swipe-retry-demo") {
            if deckRequests > 1 { try await Task.sleep(for: .seconds(2)) }
            result["candidates"] = []
            object["result"] = result
            return try SwipeDeck.decode(JSONSerialization.data(withJSONObject: object), userID: userID)
        }
        let original = (result["candidates"] as! [[String: Any]])[0]
        // Distinct data cases reuse one independently authored compatibility example.
        var candidates: [[String: Any]] = []
        for index in 1...3 {
            let id = String(format: "20000000-0000-4000-8000-%012d", index)
            if saved.contains(UUID(uuidString: id)!) { continue }
            var candidate = original
            candidate["candidateId"] = id
            var match = candidate["matchPresentation"] as! [String: Any]
            var matchRoot = (match["components"] as! [[String: Any]])[0]
            var matchParameters = matchRoot["parameters"] as! [String: Any]
            matchParameters["candidateId"] = id; matchRoot["parameters"] = matchParameters
            if ProcessInfo.processInfo.arguments.contains("--long-match-name"),
               var nodes = matchRoot["components"] as? [[String: Any]],
               let slot = nodes.firstIndex(where: { $0["item"] as? String == "MatchPortraits" }),
               var fields = nodes[slot]["parameters"] as? [String: Any] {
                fields["candidateName"] = "Demo Luis Alejandro Diaz"
                nodes[slot]["parameters"] = fields
                if let heading = nodes.firstIndex(where: { $0["id"] as? String == "match.heading" }),
                   var labels = nodes[heading]["components"] as? [[String: Any]],
                   let detail = labels.firstIndex(where: { $0["id"] as? String == "match.detail" }) {
                    labels[detail]["parameters"] = ["role": "body", "text": "You and Demo Luis Alejandro Diaz both want to play."]
                    nodes[heading]["components"] = labels
                }
                matchRoot["components"] = nodes
            }
            match["components"] = [matchRoot]; candidate["matchPresentation"] = match
            var screen = candidate["screen"] as! [String: Any]
            var root = (screen["components"] as! [[String: Any]])[0]
            var parameters = root["parameters"] as! [String: Any]; parameters["candidateId"] = id; root["parameters"] = parameters
            var children = root["components"] as! [[String: Any]]
            if let galleryIndex = children.firstIndex(where: { $0["item"] as? String == "PhotoGallery" }) {
                var gallery = children[galleryIndex]
                var galleryParameters = gallery["parameters"] as! [String: Any]
                galleryParameters["photos"] = (1...2).map { photo in
                    ["id": String(format: "30000000-0000-4000-8000-%012d", photo), "accessibilityLabel": "Development photo \(photo)"]
                }
                if ProcessInfo.processInfo.arguments.contains("--swipe-long-name"),
                   var identities = gallery["components"] as? [[String: Any]],
                   var identity = identities.first?["parameters"] as? [String: Any] {
                    identity["name"] = "Demo Luis Diaz"
                    identity["age"] = 40
                    identities[0]["parameters"] = identity
                    gallery["components"] = identities
                }
                gallery["parameters"] = galleryParameters; children[galleryIndex] = gallery
            }
            if ProcessInfo.processInfo.arguments.contains("--swipe-week"),
               let index = children.firstIndex(where: { $0["item"] as? String == "Stack" }),
               var nodes = children[index]["components"] as? [[String: Any]],
               let slot = nodes.firstIndex(where: { $0["id"] as? String == "profile.availability" }) {
                let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"].enumerated().map { i, name -> [String: Any] in
                    let shared = [1, 3, 5].contains(i)
                    let both = shared ? [["start": 771, "end": 833]] : []
                    let player = shared ? [["start": 771, "end": 875]] : (i == 2 ? [["start": 375, "end": 458]] : [])
                    let summary = shared ? "6:30–8 PM" : (i == 2 ? "Player 9–11 AM · No shared times" : "No shared times")
                    return ["day": i + 1, "label": name, "summary": name + " · " + summary,
                            "scaleLabels": ["12 AM", "12 PM", "12 AM"], "viewer": [["start": 729, "end": 833]], "player": player, "both": both]
                }
                let data: [String: Any] = ["eyebrow": "AVAILABILITY OVERLAP", "title": "3 shared windows",
                    "bestFit": "Best fit · Tue, 6:30–8 PM", "hint": "Swipe days ↔  ·  Your local time",
                    "viewerLabel": "You", "playerLabel": "Player", "bothLabel": "Both", "selectedDay": 2, "days": days]
                nodes[slot] = ["id": "profile.availability", "item": "AvailabilityOverlap", "version": 1, "parameters": data]
                children[index]["components"] = nodes
            }
            if ProcessInfo.processInfo.arguments.contains("--swipe-traits"),
               let bodyIndex = children.firstIndex(where: { $0["item"] as? String == "Stack" }) {
                var body = children[bodyIndex]
                var bodyChildren = body["components"] as! [[String: Any]]
                if let vibeIndex = bodyChildren.firstIndex(where: { $0["item"] as? String == "MatchVibe" }) {
                    var vibe = bodyChildren[vibeIndex]
                    var values = vibe["parameters"] as! [String: Any]
                    values["title"] = "Similar vibe"
                    values["detail"] = "Fictional trait values for visual testing."
                    values["traitsHeading"] = "HOW PLAYERS DESCRIBE THIS EXAMPLE"
                    values["traits"] = [
                        ["label": "Friendliness", "descriptor": "Warm", "value": 4.8, "accent": "mint"],
                        ["label": "Competitiveness", "descriptor": "Balanced", "value": 3.2, "accent": "blue"],
                        ["label": "Playfulness", "descriptor": "Playful", "value": 4.6, "accent": "violet"]
                    ]
                    values["basis"] = "Development example · not real reviews"
                    vibe["parameters"] = values; bodyChildren[vibeIndex] = vibe
                }
                body["components"] = bodyChildren; children[bodyIndex] = body
            }
            root["components"] = children
            screen["components"] = [root]; candidate["screen"] = screen; candidates.append(candidate)
        }
        result["candidates"] = candidates; object["result"] = result
        return try SwipeDeck.decode(JSONSerialization.data(withJSONObject: object), userID: userID)
    }
    func submit(_ mutation: SwipeMutation, userID: UUID) async throws -> SwipeReceipt {
        if let receipt = receipts[mutation.idempotencyKey] { return receipt }
        attempts += 1
        try await Task.sleep(for: .milliseconds(ProcessInfo.processInfo.arguments.contains("--swipe-slow") ? 3000 : 300))
        if ProcessInfo.processInfo.arguments.contains("--swipe-failure") && attempts == 1 { throw ScreenFailure.unavailable }
        let value: [String: Any] = ["version": 1, "requestId": "offline-preview", "result": ["userId": userID.uuidString.lowercased(), "candidateId": mutation.candidateID.uuidString.lowercased(), "idempotencyKey": mutation.idempotencyKey.uuidString.lowercased(), "decision": mutation.decision.rawValue, "outcome": "saved", "matchStatus": ProcessInfo.processInfo.arguments.contains("--swipe-match") && mutation.decision == .like ? "matched" : "none", "matchId": ProcessInfo.processInfo.arguments.contains("--swipe-match") && mutation.decision == .like ? "50000000-0000-4000-8000-000000000001" : NSNull()]]
        let receipt = try SwipeReceipt.decode(JSONSerialization.data(withJSONObject: value), userID: userID, mutation: mutation)
        saved.insert(mutation.candidateID); receipts[mutation.idempotencyKey] = receipt
        return receipt
    }
    private func inboxObject(userID: UUID) throws -> [String: Any] {
        guard let url = Bundle.main.url(forResource: "match-inbox", withExtension: "json") else { throw ScreenFailure.configuration }
        var object = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        var result = object["result"] as! [String: Any]
        result["userId"] = userID.uuidString.lowercased()
        var events = result["events"] as! [[String: Any]]
        if let matched = receipts.values.first(where: { $0.matchID != nil }) {
            events[1]["matchId"] = matched.matchID?.uuidString.lowercased()
            events[1]["peerCandidateId"] = matched.mutation.candidateID.uuidString.lowercased()
        }
        for index in events.indices {
            let id = events[index]["eventId"] as! String
            if acknowledgments.contains(id + ":banner") { events[index]["bannerPending"] = false; events[index]["banner"] = NSNull() }
            if acknowledgments.contains(id + ":inbox") { events[index]["unread"] = false }
            if acknowledgments.contains(id + ":celebration") { events[index]["celebrationPending"] = false }
        }
        if ProcessInfo.processInfo.arguments.contains("--portable-inbox") {
            var screen = result["screen"] as! [String: Any]
            var roots = screen["components"] as! [[String: Any]]
            var children = roots[0]["components"] as! [[String: Any]]
            // A code-derived composition exercises existing components in a new page.
            children.insert(["item": "AuthNotice", "id": "portable.notice", "version": 1,
                "parameters": ["title": "Your match updates", "detail": "An existing component placed above messages.", "tone": "info"]], at: 0)
            children.insert(["item": "StatGrid", "id": "portable.stats", "version": 1,
                "parameters": ["columns": 3, "items": [["id": "matches", "label": "Matches", "value": String(events.count)]]]], at: 1)
            roots[0]["components"] = children; screen["components"] = roots; result["screen"] = screen
        }
        result["events"] = events
        result["notifications"] = ProcessInfo.processInfo.arguments.contains("--match-inbox") ? events.filter { $0["bannerPending"] as? Bool == true } : []
        object["result"] = result
        if receipts.values.contains(where: { $0.matchID != nil }) {
            let data = try JSONSerialization.data(withJSONObject: object)
            let named = String(decoding: data, as: UTF8.self).replacingOccurrences(of: "Demo match 2", with: "Alex")
            return try JSONSerialization.jsonObject(with: Data(named.utf8)) as! [String: Any]
        }
        return object
    }
    func matches(userID: UUID, cursor: UUID?, focus: UUID?) async throws -> MatchInboxPage {
        var object = try inboxObject(userID: userID)
        let overview = ProcessInfo.processInfo.arguments.contains("--inbox-overview")
        if overview {
            var result = object["result"] as! [String: Any]
            var events = result["events"] as! [[String: Any]]
            for index in events.indices {
                let match = UUID(uuidString: events[index]["matchId"] as! String)!
                events[index]["latestMessage"] = NSNull()
                events[index]["unreadMessages"] = false
                if let last = threads[match]?.last {
                    events[index]["latestMessage"] = ["sequence": last.sequence, "fromMe": last.fromMe,
                        "text": last.text, "clientMessageId": last.clientMessageID.uuidString.lowercased(),
                        "sentAt": last.sentAt.ISO8601Format()] as [String: Any]
                }
            }
            result["events"] = events
            result["notifications"] = events.filter { $0["bannerPending"] as? Bool == true }
            let styles: [String: [String: Any]] = [
                "updatesHeading": ["fontSize": 12, "foreground": "accent.mint"],
                "sectionHeading": ["fontSize": 19],
                "filter": ["cornerRadius": 14, "foreground": "text.primary"],
                "selectedFilter": ["cornerRadius": 14, "foreground": "accent.cyan"],
                "starter": ["spacing": 6, "secondarySize": 13],
                "updateCard": ["accent": "accent.cyan", "fontSize": 17],
                "row": ["spacing": 12, "accent": "accent.mint"],
                "messageBanner": ["background": "surface.elevated", "cornerRadius": 20]
            ]
            result["overview"] = ["styles": styles, "dismissLabel": "Dismiss notification", "all": "All", "newMatches": "New", "startChat": "Start a chat",
                "updates": "YOUR UPDATES", "conversations": "Conversations", "emptyNew": "No new matches here."] as [String: Any]
            object["result"] = result
        }
        return try MatchInboxPage.decode(JSONSerialization.data(withJSONObject: object), userID: userID,
            portable: ProcessInfo.processInfo.arguments.contains("--portable-inbox"), messaging: overview)
    }
    func match(_ matchID: UUID, userID: UUID) async throws -> MatchEvent {
        let object = try inboxObject(userID: userID)
        let result = object["result"] as! [String: Any]
        var event = (result["events"] as! [[String: Any]])[1]
        guard let receipt = receipts.values.first(where: { $0.matchID == matchID }) else { throw ScreenFailure.unavailable }
        event["matchId"] = matchID.uuidString.lowercased()
        event["peerCandidateId"] = receipt.mutation.candidateID.uuidString.lowercased()
        return try MatchEvent.decodeDetail(JSONSerialization.data(withJSONObject: ["version": 1, "requestId": "preview", "result": ["userId": userID.uuidString.lowercased(), "event": event]]), userID: userID, matchID: matchID)
    }
    func acknowledge(_ eventID: UUID, kind: MatchAcknowledgment, userID: UUID) async throws {
        acknowledgments.insert(eventID.uuidString.lowercased() + ":" + kind.rawValue)
    }
    func matchPhoto(_ photoID: UUID, matchID: UUID, userID: UUID) async throws -> Data { throw ScreenFailure.unavailable }
    func photo(_ photoID: UUID, candidateID: UUID, userID: UUID) async throws -> Data { throw ScreenFailure.unavailable }
}

private final class PreviewPendingStore: SwipePendingStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UUID: [SwipeMutation]] = [:]
    func read(userID: UUID) throws -> [SwipeMutation] { lock.lock(); defer { lock.unlock() }; return values[userID] ?? [] }
    func write(_ mutations: [SwipeMutation], userID: UUID) throws {
        lock.lock(); defer { lock.unlock() }
        values[userID] = try SwipePendingSnapshot(userID: userID, mutations: mutations).mutations
    }
}

#endif

#if DEBUG
extension SwipePreviewProvider: GameProviding {
    func schedule(userID: UUID, matchID: UUID, command: GameCommand) async throws -> GamePage {
        guard ProcessInfo.processInfo.arguments.contains("--game-tools") else { throw GameFailure.unavailable }
        let copy = ["propose":"Propose a game", "accept":"Accept", "decline":"Decline", "pending":"Game proposed",
            "confirmed":"Game confirmed", "declined":"Game declined", "reminder":"Your game starts soon",
            "busy":"Time unavailable", "tools":"Game tools", "date":"Date", "time":"Time", "duration":"Minutes",
            "court":"Court", "cancel":"Cancel", "retry":"Retry", "sheetTitle":"Propose a singles game",
            "closeLabel":"Close", "loadFailed":"Load failed", "saveFailed":"Save failed", "unavailable":"Unavailable",
            "invalidInput":"Check your input", "closed":"Closed", "reschedule":"Reschedule",
            "cancelGame":"Cancel game", "cancelled":"Cancelled", "rescheduled":"Rescheduled",
            "replacementPending":"New time proposed"]
        let future = Date(timeIntervalSince1970: floor(Date.now.timeIntervalSince1970 / 60) * 60 + 86400)
        var games = schedules[matchID] ?? [["gameId": UUID().uuidString.lowercased(), "court":"Riverside",
            "startsAt":future.ISO8601Format(), "durationMinutes":60, "fromMe":false, "actions":["accept","decline"],
            "status":"pending", "remindAt":NSNull(), "replacesGameId":NSNull()]]
        var free: Any = NSNull()
        switch command {
        case .list: break
        case .check: free = true
        case .propose(let id, let start, let minutes, let court, let original):
            if !games.contains(where: { $0["gameId"] as? String == id.uuidString.lowercased() }) {
                games.insert(["gameId":id.uuidString.lowercased(), "court":court, "startsAt":start.ISO8601Format(),
                    "durationMinutes":minutes, "fromMe":true, "actions":[], "status":"pending", "remindAt":NSNull(), "replacesGameId":NSNull()], at: 0)
                if let original, let i = games.firstIndex(where: { $0["gameId"] as? String == original.uuidString.lowercased() }) {
                    games[0]["replacesGameId"] = original.uuidString.lowercased()
                    games[i]["actions"] = ["cancel"]
                }
            }
        case .respond(let id, let action):
            guard let index = games.firstIndex(where: { $0["gameId"] as? String == id.uuidString.lowercased() }) else { throw GameFailure.closed }
            games[index]["status"] = action == .accept ? "confirmed" : action == .cancel ? "cancelled" : "declined"
            games[index]["actions"] = action == .accept ? ["reschedule", "cancel"] : []
            if action == .cancel {
                for i in games.indices where games[i]["replacesGameId"] as? String == id.uuidString.lowercased() {
                    games[i]["status"] = "cancelled"
                }
            }
        }
        schedules[matchID] = games
        let result: [String: Any] = ["userId":userID.uuidString.lowercased(), "matchId":matchID.uuidString.lowercased(),
                                     "copy":copy, "games":games, "free":free]
        let data = try JSONSerialization.data(withJSONObject:["version":1, "requestId":"preview", "result":result])
        return try GamePage(data: data, userID: userID, matchID: matchID)
    }
}
#endif
