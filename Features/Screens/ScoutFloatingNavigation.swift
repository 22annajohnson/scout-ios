import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Scout V2 expanding navigation: persistent native chrome above the BFF card tree.
/// Explicit geometry preserves the shared action buttons while the dock changes orientation.
struct ScoutFloatingNavigation: View {
    @Binding var selected: ScoutMainTabs.Tab
    @Binding var expanded: Bool
    let width: CGFloat
    let reduceMotion: Bool
    let model: SwipeModel
    var hasUnread = false
    let decide: (SwipeDecision) -> Void
    private var isSwipe: Bool { selected == .swipe }
    private var compact: Bool { width < 376 }
    private var docked: Bool { isSwipe && expanded }
    private var height: CGFloat { isSwipe ? (docked && compact ? 240 : 176) : 64 }
    private var navigationWidth: CGFloat { !isSwipe || (docked && compact) ? width : docked ? width - 70 : 76 }
    private var navigationY: CGFloat { !isSwipe ? 0 : docked ? (compact ? 176 : 100) : 88 }
    var body: some View {
        ZStack(alignment: .topLeading) {
            if isSwipe {
                let layout = docked ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 0))
                layout {
                    action(.pass, icon: .pass)
                    if !docked { Spacer(minLength: 0) }
                    Button {} label: {
                        ScoutSwipeIcon(.bolt).frame(width: docked ? 44 : 52, height: docked ? 44 : 52)
                            .foregroundStyle(ScoutTheme.inverse).background(ScoutTheme.cyan, in: Circle())
                    }.disabled(true).opacity(0.4).accessibilityLabel(model.text(.boostUnavailable))
                    if !docked { Spacer(minLength: 0) }
                    action(.like, icon: .like)
                }
                .padding(.horizontal, docked ? 6 : 12).padding(.vertical, 6)
                .frame(width: docked ? 56 : width - 104, height: docked ? 164 : 76)
                .background(surface).offset(y: docked ? 0 : 88)
            }
            HStack(spacing: 4) {
                if !isSwipe || expanded {
                    ForEach(ScoutMainTabs.Tab.allCases, id: \.self) { tab in
                        Button { selected = tab } label: {
                            ScoutSwipeIcon(tab.icon)
                                .overlay(alignment: .topTrailing) {
                                    if tab == .messages && hasUnread {
                                        Circle().fill(selected == tab ? ScoutTheme.inverse : ScoutTheme.mint)
                                            .frame(width: 9, height: 9).offset(x: 5, y: -3)
                                            .accessibilityIdentifier("tab.messages.unread")
                                    }
                                }.frame(maxWidth: .infinity).frame(height: 48)
                                .background(selected == tab ? ScoutTheme.mint : .clear, in: RoundedRectangle(cornerRadius: 16))
                        }.foregroundStyle(selected == tab ? ScoutTheme.inverse : ScoutTheme.secondary)
                            .accessibilityLabel(tab.rawValue).accessibilityAddTraits(selected == tab ? .isSelected : [])
                            .accessibilityIdentifier("tab." + tab.rawValue.lowercased())
                    }
                }
                if isSwipe {
                    Button { expanded.toggle() } label: {
                        ScoutSwipeIcon(expanded ? .menuClose : .menu)
                            .frame(width: expanded ? 44 : 76, height: expanded ? 48 : 76)
                    }.foregroundStyle(ScoutTheme.primary)
                        .accessibilityLabel(expanded ? "Close navigation" : "Open navigation")
                        .accessibilityIdentifier("navigation.toggle")
                        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
                }
            }
            .padding(!isSwipe || expanded ? 8 : 0)
            .frame(width: navigationWidth, height: !isSwipe || expanded ? 64 : 76)
            .background(surface)
            .offset(x: width - navigationWidth, y: navigationY)
        }.frame(width: width, height: height, alignment: .topLeading)
            .environment(\.colorScheme, .dark)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: expanded)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: selected)
    }
    private var surface: some View {
        RoundedRectangle(cornerRadius: 24).fill(ScoutTheme.panel)
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(ScoutTheme.border, lineWidth: 1))
            .shadow(color: .black.opacity(0.26), radius: 14, y: 12)
    }
    private func action(_ decision: SwipeDecision, icon: ScoutSwipeIcon.Kind) -> some View {
        Button { decide(decision) } label: {
            ScoutSwipeIcon(icon).frame(width: docked ? 44 : 52, height: docked ? 44 : 52)
                .background(decision == .like ? ScoutTheme.selected : ScoutTheme.glass, in: Circle())
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().stroke(decision == .like ? ScoutTheme.accentBorder : ScoutTheme.border, lineWidth: 1))
        }.foregroundStyle(ScoutTheme.primary).disabled(!model.canDecide)
            .accessibilityLabel(model.text(decision == .like ? .like : .pass))
            .accessibilityIdentifier("swipe." + decision.rawValue)
    }
}
