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
    private(set) var replacement: SinglesGame?

    func select(_ action: GameAction, for game: SinglesGame) async {
        guard canEdit, game.actions.contains(action) else { return }
        switch action {
        case .reschedule:
            replacement = game
            sheet = .proposal
        case .cancel: await perform(.respond(game.id, .cancel))
        case .accept, .decline: await perform(.respond(game.id, action))
        }
    }

    var sheet: Sheet? {
        didSet {
            guard sheet == nil else { return }
            replacement = nil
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
    @State private var start = GameSlots.roundUp(Date.now.addingTimeInterval(3600))
    @State private var minutes = 60
    @State private var court = ""

    private var title: GamePage.Label {
        tools.replacement != nil ? .reschedule : tools.sheet == .proposal ? .sheetTitle : .tools
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Text(page[title]).font(ScoutTheme.font(.headline))
                    Spacer()
                    Button { tools.sheet = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel(page[.closeLabel])
                }
                if tools.sheet == .proposal {
                    proposal.onAppear {
                        if let original = tools.replacement {
                            start = GameSlots.rescheduleStart(original.start)
                            minutes = original.minutes
                            court = original.court
                        }
                    }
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
        let slot = GameCommand.check(start, minutes, replacing: tools.replacement?.id)
        let venue = court.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 12) {
                DatePicker(page[.date], selection: Binding(get: { start }, set: {
                    start = GameSlots.roundUp(max($0, Date.now))
                }), in: Date.now..., displayedComponents: .date)
                    .font(.headline)
                GameWeek(start: $start)
                HStack {
                    Text(page[.time]).font(.subheadline.bold())
                    Spacer()
                    Text(start..<start.addingTimeInterval(Double(minutes * 60)), format: .interval.hour().minute())
                        .font(.subheadline.weight(.semibold)).foregroundStyle(ScoutTheme.mint)
                }
                QuarterHourGrid(start: $start, busy: page.busy, loaded: tools.checked == slot, selectedBusy: page.free == false)
                Text(TimeZone.current.identifier.replacingOccurrences(of: "_", with: " "))
                    .font(.caption).foregroundStyle(ScoutTheme.secondary)
            }
            .padding(16).background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 22))
            Stepper("\(page[.duration]) · \(minutes)", value: $minutes, in: 30...180, step: 15)
            TextField(page[.court], text: $court).padding().background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
                .accessibilityIdentifier("games.court")
            Button {
                let command = GameCommand.propose(UUID(), start, minutes, venue, replacing: tools.replacement?.id)
                Task { await tools.perform(command) }
            } label: {
                Text(page[tools.replacement == nil ? .propose : .reschedule]).font(.headline).foregroundStyle(ScoutTheme.canvas)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(LinearGradient(colors: [ScoutTheme.mint, ScoutTheme.cyan], startPoint: .leading, endPoint: .trailing), in: Capsule())
            }
            .buttonStyle(.plain)
            .opacity(venue.isEmpty || page.free != true || tools.checked != slot ? 0.5 : 1)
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
    private var title: GamePage.Label {
        switch game.status {
        case .pending: game.replacesGameID == nil ? .pending : .replacementPending
        case .confirmed: .confirmed
        case .declined: .declined
        case .cancelled: .cancelled
        case .rescheduled: .rescheduled
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(page[title])
                .font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.mint)
            Text(verbatim: game.court).font(ScoutTheme.font(.body))
            Text(game.start..<game.start.addingTimeInterval(Double(game.minutes * 60)), format: .interval.day().month().hour().minute())
                .font(ScoutTheme.font(.caption))
            if let reminder = game.remindAt, reminder <= Date.now, game.start > Date.now {
                Text(page[.reminder]).foregroundStyle(ScoutTheme.cyan)
            }
            GameControls(game: game, page: page, tools: tools)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding().background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 18))
    }
}

struct GameControls: View {
    let game: SinglesGame
    let page: GamePage
    let tools: GameTools

    private func label(_ action: GameAction) -> GamePage.Label {
        switch action {
        case .accept: .accept
        case .decline: .decline
        case .cancel: .cancelGame
        case .reschedule: .reschedule
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { buttons }.fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading) { buttons }
        }
        .buttonStyle(.bordered)
        .disabled(!tools.canEdit)
        .confirmationDialog(page[.cancelGame], isPresented: $confirmCancel, titleVisibility: .visible) {
            Button(page[.cancelGame], role: .destructive) {
                Task { await tools.select(.cancel, for: game) }
            }.accessibilityIdentifier("games.confirmCancellation")
        } message: { Text(verbatim: game.court) }
    }

    @State private var confirmCancel = false

    private var buttons: some View {
        ForEach(game.actions, id: \.rawValue) { action in
            Button(page[label(action)]) {
                if action == .cancel { confirmCancel = true }
                else { Task { await tools.select(action, for: game) } }
            }
        }
    }
}

enum GameSlots {
    // The server steps by 15 minutes from the requested start. Older games
    // can be off-grid, which would shift every returned conflict.
    static func rescheduleStart(_ original: Date) -> Date {
        roundUp(original)
    }

    static func roundUp(_ date: Date) -> Date {
        Date(timeIntervalSince1970: ceil(date.timeIntervalSince1970 / 900) * 900)
    }

    static func day(containing date: Date, calendar: Calendar = .current) -> [Date] {
        guard let day = calendar.dateInterval(of: .day, for: date) else { return [] }
        return (0..<Int(day.duration / 900)).map { day.start.addingTimeInterval(Double($0 * 900)) }
    }
}

private struct QuarterHourGrid: View {
    @Binding var start: Date
    let busy: Set<Date>
    let loaded, selectedBusy: Bool
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let slots = GameSlots.day(containing: start)
        let offsets = GameSlots.repeatedOffsets(slots, calendar: .current)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: size.isAccessibilitySize ? 2 : 4), spacing: 8) {
                    ForEach(slots, id: \.self) { time in
                        let blocked = busy.contains(time) || time <= Date.now || (loaded && start == time && selectedBusy)
                        let selected = start == time && !blocked
                        Button { start = time } label: {
                            VStack(spacing: 2) {
                                Text(time, style: .time).font(.caption.weight(.semibold))
                                    .lineLimit(1).minimumScaleFactor(0.7).strikethrough(blocked)
                                if let offset = offsets[time] {
                                    Text(verbatim: offset).font(.caption2).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                                .accessibilityElement(children: .combine)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundStyle(selected ? ScoutTheme.canvas : ScoutTheme.primary)
                                .background(selected ? ScoutTheme.mint : Color.white.opacity(0.07),
                                            in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain).disabled(blocked || !loaded)
                        .opacity(blocked ? 0.32 : 1)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .id(time)
                    }
                }
            }
            .frame(height: 148)
            .onChange(of: slots.first, initial: true) { _, _ in proxy.scrollTo(start, anchor: .center) }
        }
    }
}

private struct GameWeek: View {
    @Binding var start: Date
    @Environment(\.calendar) private var calendar

    var body: some View {
        let today = calendar.startOfDay(for: Date.now)
        let first = max(today, calendar.dateInterval(of: .weekOfYear, for: start)?.start ?? start)
        HStack(spacing: 4) {
            ForEach(0..<7, id: \.self) { index in
                if let date = calendar.date(byAdding: .day, value: index, to: first) {
                    let chosen = calendar.isDate(date, inSameDayAs: start)
                    Button {
                        let selected = calendar.date(bySettingHour: calendar.component(.hour, from: start),
                                                     minute: calendar.component(.minute, from: start), second: 0, of: date) ?? date
                        start = GameSlots.roundUp(max(selected, Date.now))
                    } label: {
                        VStack(spacing: 2) {
                            Text(date, format: .dateTime.weekday(.narrow)).font(.caption2)
                            Text(date, format: .dateTime.day()).font(.subheadline.bold())
                        }
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundStyle(chosen ? ScoutTheme.canvas : ScoutTheme.primary)
                        .background(chosen ? ScoutTheme.mint : Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
        }
    }
}

extension GameSlots {
    /// Both occurrences of a repeated clock time must remain selectable by instant.
    static func repeatedOffsets(_ slots: [Date], calendar: Calendar) -> [Date: String] {
        guard let first = slots.first, let last = slots.last,
              calendar.timeZone.secondsFromGMT(for: first) > calendar.timeZone.secondsFromGMT(for: last)
        else { return [:] }
        let groups = Dictionary(grouping: slots) { calendar.dateComponents([.hour, .minute], from: $0) }
        let formatter = DateFormatter()
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "OOOO"
        var offsets: [Date: String] = [:]
        for repeated in groups.values where repeated.count > 1 {
            for date in repeated { offsets[date] = formatter.string(from: date) }
        }
        return offsets
    }
}
