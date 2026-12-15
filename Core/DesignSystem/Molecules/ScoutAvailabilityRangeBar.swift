import SwiftUI

/// Scout V2 232:266. A shared 24-hour axis; gaps stay empty.
public struct ScoutAvailabilityRangeBar: View {
    public struct Segment: Identifiable {
        public let id: String
        public let startMinute, endMinute: Int
        public init(id: String, startMinute: Int, endMinute: Int) {
            self.id = id; self.startMinute = startMinute; self.endMinute = endMinute
        }
    }
    let segments: [Segment]
    let scaleLabels: [String]
    let accessibilityLabel: String
    let style: ScoutComponentStyle
    public init(segments: [Segment], scaleLabels: [String], accessibilityLabel: String, style: ScoutComponentStyle = .init()) {
        self.segments = segments; self.scaleLabels = scaleLabels
        self.accessibilityLabel = accessibilityLabel; self.style = style
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 4) {
            HStack(spacing: 0) {
                ForEach(Array(scaleLabels.enumerated()), id: \.offset) { index, label in
                    if index > 0 { Spacer(minLength: 0) }
                    Text(label).font(ScoutTheme.font(.caption))
                }
            }.foregroundStyle(style.foreground ?? style.secondaryForeground ?? ScoutTheme.secondary)
            ScoutTimeTrack(ranges: segments.map { segment in
                let start = min(1440, max(0, segment.startMinute))
                let end = min(1440, max(start, segment.endMinute))
                return (CGFloat(start) / 1440)...(CGFloat(end) / 1440)
            }, color: (style.accent ?? ScoutTheme.blue).opacity(0.35)).frame(height: 12)
        }
        .multilineTextAlignment(style.textAlignment)
        .frame(maxWidth: .infinity, alignment: style.frameAlignment)
        .padding(style.padding ?? EdgeInsets())
        .background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(style.border ?? .clear))
        .accessibilityElement(children: .ignore).accessibilityLabel(accessibilityLabel)
    }
}

/// Scout V2 184:293. Server-supplied day, range summary, and action copy.
public struct ScoutAvailabilityDayRow: View {
    let day, summary, actionLabel: String
    let available: Bool
    let action: () -> Void
    let style: ScoutComponentStyle
    public init(day: String, summary: String, actionLabel: String, available: Bool,
                style: ScoutComponentStyle = .init(), action: @escaping () -> Void) {
        self.day = day; self.summary = summary; self.actionLabel = actionLabel
        self.available = available; self.style = style; self.action = action
    }
    public var body: some View {
        HStack(spacing: style.spacing ?? 8) {
            Text(day).font(ScoutTheme.font(.label)).frame(minWidth: 44, alignment: style.frameAlignment)
            Text(summary).font(ScoutTheme.font(.body))
                .foregroundStyle(available ? style.foreground ?? ScoutTheme.primary : style.secondaryForeground ?? ScoutTheme.secondary)
                .frame(maxWidth: .infinity, alignment: style.frameAlignment).fixedSize(horizontal: false, vertical: true)
            Button(actionLabel, action: action).font(ScoutTheme.font(.body))
                .foregroundStyle(style.accent ?? ScoutTheme.cyan)
                .padding(.horizontal, 12).frame(minWidth: 72, minHeight: 44)
        }
        .frame(minHeight: 56).multilineTextAlignment(style.textAlignment)
        .padding(style.padding ?? EdgeInsets())
        .background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(style.border ?? .clear))
        .foregroundStyle(style.foreground ?? ScoutTheme.primary)
    }
}

/// Shared normalized axis for the profile editor and the swipe comparison.
public struct ScoutTimeTrack: View {
    let ranges: [ClosedRange<CGFloat>]
    let color: Color
    public init(ranges: [ClosedRange<CGFloat>], color: Color) {
        self.ranges = ranges
        self.color = color
    }
    public var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(ScoutTheme.disabled)
                ForEach(ranges.indices, id: \.self) { index in
                    let range = ranges[index]
                    Capsule().fill(color)
                        .frame(width: geometry.size.width * (range.upperBound - range.lowerBound))
                        .offset(x: geometry.size.width * range.lowerBound)
                }
            }
        }.frame(height: 8)
    }
}
