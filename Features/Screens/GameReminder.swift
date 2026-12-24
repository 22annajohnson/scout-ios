import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Redraw at the server-supplied boundaries even if no new message arrives.
struct GameReminder: View {
    let game: SinglesGame
    let label: String

    var window: Range<Date>? {
        guard let reminder = game.remindAt else { return nil }
        return reminder..<game.start
    }

    var body: some View {
        if let window {
            TimelineView(.explicit([Date.distantPast, window.lowerBound, window.upperBound])) { context in
                if window.contains(context.date) {
                    Text(label).foregroundStyle(ScoutTheme.cyan)
                }
            }
        }
    }
}
