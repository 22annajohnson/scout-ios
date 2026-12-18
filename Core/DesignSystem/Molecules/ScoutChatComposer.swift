import SwiftUI

public struct ScoutChatIcon: View {
    public enum Glyph: String {
        case back = "chevron.backward", send = "paperplane", plus = "plus", safety = "checkmark.shield"
    }
    let icon: Glyph
    public init(_ icon: Glyph) { self.icon = icon }
    public var body: some View {
        Image(systemName: icon.rawValue)
            .font(.system(size: icon == .back ? 16 : 19, weight: .medium))
            .rotationEffect(.degrees(icon == .send ? 45 : 0))
            .frame(width: 24, height: 24)
            .frame(width: 44, height: 44).accessibilityHidden(true)
    }
}

public struct ScoutChatComposer: View {
    @Binding var draft: String
    let placeholder, sendLabel: String
    let hint: String?
    let canSend: Bool
    let toolsLabel: String?
    let openTools: () -> Void
    let send: () -> Void
    public init(draft: Binding<String>, canSend: Bool, placeholder: String, sendLabel: String,
                hint: String?, toolsLabel: String?, openTools: @escaping () -> Void, send: @escaping () -> Void) {
        self.toolsLabel = toolsLabel; self.openTools = openTools
        self.placeholder = placeholder; self.sendLabel = sendLabel; self.hint = hint
        _draft = draft; self.canSend = canSend; self.send = send
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let hint { Text(hint).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary) }
            HStack(spacing: 8) {
                if let toolsLabel {
                    Button(action: openTools) { ScoutChatIcon(.plus).background(ScoutTheme.selected, in: Circle()) }
                        .accessibilityLabel(toolsLabel).accessibilityIdentifier("chat.tools")
                }
                TextField(placeholder, text: $draft, prompt: Text(placeholder).foregroundColor(ScoutTheme.secondary), axis: .vertical)
                    .lineLimit(1...5).font(ScoutTheme.font(.body)).accessibilityIdentifier("chat.input")
                Button(action: send) {
                    ScoutChatIcon(.send).background(ScoutTheme.selected, in: Circle())
                }.accessibilityLabel(sendLabel).accessibilityIdentifier("chat.send")
                    .disabled(!canSend).opacity(canSend ? 1 : 0.5)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(ScoutTheme.panel, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(ScoutTheme.border))
        }.padding(.horizontal, 16).padding(.vertical, 8)
    }
}
