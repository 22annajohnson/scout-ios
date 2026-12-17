import ScoutDomain
import ScoutDesignSystem
import SwiftUI

@MainActor @Observable
final class GameTools {
    enum Sheet: Int, Identifiable {
        case tools, proposal
        var id: Int { rawValue }
    }
    enum State {
        case idle, checking, saving(GameCommand), failed(GameCommand, GamePage.Label), closed
    }
    let provider: any GameProviding
    let userID, matchID: UUID
    private(set) var state = State.idle
    private(set) var page: GamePage?
    var sheet: Sheet? {
        didSet {
            guard sheet == nil else { return }
            switch state {
            case .checking, .failed(_, .busy), .failed(_, .loadFailed), .failed(_, .invalidInput), .failed(_, .closed):
                revision += 1
                state = .idle
            default: break
            }
        }
    }
    private var revision = 0
    private(set) var checked: GameCommand?
    var ready: Bool {
        switch state {
        case .idle, .failed(_, .invalidInput): true
        default: false
        }
    }
    var canEdit: Bool {
        switch state {
        case .idle, .checking: true
        case .failed(_, let error): error != .saveFailed
        default: false
        }
    }

    init(_ provider: any GameProviding, userID: UUID, matchID: UUID) {
        self.provider = provider
        self.userID = userID
        self.matchID = matchID
    }

    func clear() {
        revision += 1
        page = nil
        state = .closed
        sheet = nil
    }

    func perform(_ command: GameCommand) async {
        switch state {
        case .saving, .closed: return
        case .failed(let previous, .saveFailed) where command != previous: return
        default: break
        }
        switch command {
        case .list:
            guard sheet == nil else { return }
            switch state {
            case .idle, .failed(_, .closed), .failed(_, .busy): break
            default: return
            }
        case .check: state = .checking
        default: state = .saving(command)
        }
        revision += 1
        let ticket = revision
        do {
            let result = try await provider.schedule(userID: userID, matchID: matchID, command: command)
            guard revision == ticket else { return }
            page = result
            switch command {
            case .check:
                checked = command
                state = result.free == true ? .idle : .failed(command, .busy)
            case .list: state = .idle
            default: state = .idle; sheet = nil
            }
        } catch {
            guard revision == ticket else { return }
            if error as? ScreenFailure == .unauthorized { clear(); return }
            if command == .list {
                if error as? GameFailure == .unavailable { clear() }
                return
            }
            switch error as? GameFailure {
            case .busy: state = .failed(command, .busy)
            case .closed: state = .failed(command, .closed)
            case .invalidInput: state = .failed(command, .invalidInput)
            case .unavailable: clear()
            case nil:
                if case .check = command { state = .failed(command, .loadFailed) }
                else { state = .failed(command, .saveFailed) }
            }
        }
    }
}

struct GameToolsSheet: View {
    let tools: GameTools
    let page: GamePage
    @State private var start = Date(timeIntervalSince1970: ceil(Date.now.timeIntervalSince1970 / 900) * 900 + 3600)
    @State private var minutes = 60
    @State private var court = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(page[tools.sheet == .proposal ? .sheetTitle : .tools]).font(ScoutTheme.font(.headline))
                    Spacer()
                    Button { tools.sheet = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel(page[.closeLabel])
                }
                if tools.sheet == .proposal {
                    proposal
                } else {
                    Button { tools.sheet = .proposal } label: {
                        Label(page[.propose], systemImage: "calendar.badge.plus").frame(maxWidth: .infinity, alignment: .leading)
                            .padding().background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                    }.disabled(!tools.canEdit).accessibilityIdentifier("games.propose")
                    ForEach(page.games) { game in
                        GameCard(game: game, page: page, tools: tools)
                    }
                }
                switch tools.state {
                case .checking, .saving: ProgressView()
                case .failed(let command, let label):
                    Text(page[label])
                    if label == .saveFailed || label == .loadFailed {
                        Button(page[.retry]) { Task { await tools.perform(command) } }
                    }
                default: EmptyView()
                }
            }.padding(20)
        }
        .foregroundStyle(ScoutTheme.primary).tint(ScoutTheme.mint)
        .presentationBackground(ScoutTheme.canvas).preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
    }

    private var proposal: some View {
        let slot = GameCommand.check(start, minutes)
        let venue = court.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(spacing: 16) {
            DatePicker(page[.date], selection: $start, in: Date.now..., displayedComponents: .date)
            DatePicker(page[.time], selection: $start, displayedComponents: .hourAndMinute)
            Stepper("\(page[.duration]) · \(minutes)", value: $minutes, in: 30...180, step: 15)
            TextField(page[.court], text: $court).padding().background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityIdentifier("games.court")
            Button(page[.propose]) {
                let command = GameCommand.propose(UUID(), start, minutes, venue)
                Task { await tools.perform(command) }
            }
            .buttonStyle(.borderedProminent).foregroundStyle(ScoutTheme.canvas)
            .disabled(venue.isEmpty || venue.unicodeScalars.count > 120 || start <= Date.now || page.free != true || tools.checked != slot || !tools.ready)
            .accessibilityIdentifier("games.submit")
        }
        .disabled(!tools.canEdit)
        .task(id: slot) { await tools.perform(slot) }
    }
}

struct GameCard: View {
    let game: SinglesGame
    let page: GamePage
    let tools: GameTools
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(page[game.status == .pending ? .pending : game.status == .confirmed ? .confirmed : .declined])
                .font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.mint)
            Text(verbatim: game.court).font(ScoutTheme.font(.body))
            Text(game.start..<game.start.addingTimeInterval(Double(game.minutes * 60)), format: .interval.day().month().hour().minute())
                .font(ScoutTheme.font(.caption))
            if let reminder = game.remindAt, reminder <= Date.now, game.start > Date.now {
                Text(page[.reminder]).foregroundStyle(ScoutTheme.cyan)
            }
            HStack {
                ForEach(game.actions, id: \.rawValue) { action in
                    Button(page[action == .accept ? .accept : .decline]) {
                        Task { await tools.perform(.respond(game.id, action)) }
                    }.buttonStyle(.bordered).disabled(!tools.canEdit)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 18))
    }
}
