import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Scout V2 35:55. All labels and normalized ranges use the same viewer-local axis.
struct SwipeAvailabilityPanel: View {
    let week: SwipeAvailability
    @State private var selection: Int?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var day: SwipeAvailability.Day { week.days[(selection ?? week.selectedDay) - 1] }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Circle().fill(week.days.contains { !$0.both.isEmpty } ? ScoutTheme.mint : ScoutTheme.secondary)
                    .frame(width: 8, height: 8).accessibilityHidden(true)
                Text(week.eyebrow).font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.mint)
            }
            Text(week.title).font(ScoutTheme.font(.headline))
            Text(week.bestFit).font(ScoutTheme.font(.body))
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2),
                                     count: typeSize.isAccessibilitySize ? 3 : 7), spacing: 0) {
                ForEach(week.days) { item in
                    let active = item.id == day.id
                    Button { selection = item.id } label: {
                        Text(item.label).font(ScoutTheme.font(.caption))
                            .foregroundStyle(active ? ScoutTheme.mint : ScoutTheme.secondary)
                            .frame(maxWidth: .infinity, minHeight: 32)
                            .background(active ? ScoutTheme.mint.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10))
                            .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("swipe.day.\(item.id)")
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .accessibilityValue(item.summary)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(day.summary).font(ScoutTheme.font(.caption))
                    .accessibilityIdentifier("swipe.sharedTimes")
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 6) {
                    GridRow {
                        Color.clear.frame(width: 0, height: 0)
                        HStack(spacing: 0) {
                            ForEach(day.scaleLabels.indices, id: \.self) { index in
                                if index > 0 { Spacer(minLength: 0) }
                                Text(day.scaleLabels[index])
                            }
                        }
                    }
                    track(week.viewerLabel, day.viewer, ScoutTheme.blue.opacity(0.4))
                    track(week.playerLabel, day.player, ScoutTheme.violet.opacity(0.4))
                    track(week.bothLabel, day.both, ScoutTheme.mint)
                }
                .font(ScoutTheme.swipeFont(size: 10, weight: .regular))
                .foregroundStyle(ScoutTheme.secondary)
                .accessibilityHidden(true)
                Text(week.hint).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay {
                SwipePanSurface(enabled: true, changed: { _ in }, ended: { offset, _, cancelled in
                    guard !cancelled, abs(offset.width) >= 32 else { return }
                    selection = min(7, max(1, day.id + (offset.width < 0 ? 1 : -1)))
                }).accessibilityHidden(true)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: selection)
        .foregroundStyle(ScoutTheme.primary)
        .padding(16)
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(ScoutTheme.border))
    }

    private func track(_ label: String, _ segments: [SwipeAvailability.Segment], _ color: Color) -> some View {
        GridRow {
            Text(label)
            ScoutTimeTrack(ranges: segments.map {
                (CGFloat($0.start) / 1000)...(CGFloat($0.end) / 1000)
            }, color: color)
        }
    }
}
