import SwiftUI

/// Scout V2 184:250. Copy, completion summary and destination come from the BFF.
public struct ScoutProfileSectionRow: View {
    let title: String
    let detail: String
    let style: ScoutComponentStyle
    let action: () -> Void
    public init(title: String, detail: String, style: ScoutComponentStyle = .init(), action: @escaping () -> Void) {
        self.title = title; self.detail = detail; self.style = style; self.action = action
    }
    public var body: some View {
        Button(action: action) {
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
                HStack(spacing: 8) {
                    Text(title).font(ScoutTheme.font(.headline))
                    Spacer(minLength: 8)
                    Text("→").foregroundStyle(style.accent ?? ScoutTheme.cyan).accessibilityHidden(true)
                }
                Text(detail).font(ScoutTheme.font(.caption))
                    .foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .multilineTextAlignment(style.textAlignment)
            .frame(maxWidth: .infinity, minHeight: 50, alignment: style.frameAlignment)
            .padding(style.padding ?? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
            .background(style.background ?? ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(style.border ?? ScoutTheme.border))
        }.buttonStyle(.plain).accessibilityElement(children: .combine)
    }
}

/// Scout V2 197:276. The native editor holds the draft; the BFF owns its label and help.
public struct ScoutProfileTextArea: View {
    let label, placeholder, helper: String
    @Binding var text: String
    @FocusState private var focused: Bool
    let style: ScoutComponentStyle
    public init(label: String, placeholder: String, helper: String, text: Binding<String>, style: ScoutComponentStyle = .init()) {
        self.label = label; self.placeholder = placeholder; self.helper = helper
        _text = text; self.style = style
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 12) {
            HStack {
                Text(label).font(ScoutTheme.font(.label))
                Spacer()
                if focused {
                    Button { focused = false } label: {
                        Text("Done").font(ScoutTheme.font(.label))
                            .foregroundStyle(style.accent ?? ScoutTheme.cyan)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("profile.bio.dismiss")
                }
            }
            .frame(minHeight: 44)
            TextField(placeholder, text: $text, axis: .vertical)
                .focused($focused)
                .lineLimit(3...6).font(ScoutTheme.font(.body))
                .textInputAutocapitalization(.sentences).tint(style.accent ?? ScoutTheme.cyan)
                .accessibilityLabel(label).padding(16)
                .background(style.background ?? ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? ScoutTheme.border))
            if !helper.isEmpty {
                Text(helper).font(ScoutTheme.font(.caption))
                    .foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
            }
        }.foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .multilineTextAlignment(style.textAlignment).padding(style.padding ?? EdgeInsets())
    }
}
