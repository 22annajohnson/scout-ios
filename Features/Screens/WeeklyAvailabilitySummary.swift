import ScoutDesignSystem
import ScoutDomain
import SwiftUI

private func weekday(_ day: Int, short: Bool = false) -> String {
    let calendar = Calendar.current
    return (short ? calendar.shortWeekdaySymbols : calendar.weekdaySymbols)[day % 7]
}

struct ScheduleTargets: View {
    @Binding var selection: Set<Int>
    let source: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Apply times to").font(ScoutTheme.font(.headline))
            HStack(spacing: 16) {
                Button("Every day") { selection = Set(1...7) }
                Button("Weekdays") { selection = Set(1...5) }
                Button("Just " + weekday(source, short: true)) { selection = [source] }
            }.font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.cyan).frame(minHeight: 44)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 8) {
                ForEach(1...7, id: \.self) { day in
                    let chosen = selection.contains(day)
                    Button {
                        if chosen { selection.remove(day) } else { selection.insert(day) }
                    } label: {
                        Text(weekday(day, short: true)).font(ScoutTheme.font(.caption))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(chosen ? ScoutTheme.canvas : ScoutTheme.primary)
                            .background(chosen ? ScoutTheme.mint : ScoutTheme.panel, in: Capsule())
                    }.accessibilityLabel(weekday(day)).accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            if selection.count > 1 || !selection.contains(source) {
                Text("Save times replaces the schedule for the selected days. Overnight times extend into the following day.")
                    .font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
            }
        }
    }
}

struct WeeklyAvailabilitySummary: View {
    let days: [AvailabilityDay]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your week").font(ScoutTheme.font(.headline))
            HStack {
                Color.clear.frame(width: 36, height: 1)
                Text("12 AM")
                Spacer()
                Text("Noon")
                Spacer()
                Text("12 AM")
            }.font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
            ForEach(days, id: \.day) { day in
                HStack {
                    Text(weekday(day.day, short: true)).font(ScoutTheme.font(.caption)).frame(width: 36, alignment: .leading)
                    GeometryReader { geometry in
                        ZStack(alignment: .leading) {
                            Capsule().fill(ScoutTheme.disabled)
                            ForEach(day.ranges.indices, id: \.self) { index in
                                let range = day.ranges[index]
                                let scale = geometry.size.width / 1440
                                Capsule().fill(ScoutTheme.mint)
                                    .frame(width: CGFloat(range.endMinute - range.startMinute) * scale)
                                    .offset(x: CGFloat(range.startMinute) * scale)
                            }
                        }
                    }.frame(height: 8)
                }
            }
        }.foregroundStyle(ScoutTheme.primary).padding(16)
            .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 20))
            .accessibilityHidden(true)
    }
}
