import SwiftUI

/// Native binding stays in the feature; the design system never serializes form state.
public struct ScoutInputField: View {
    public enum Input { case text, name, integer }
    let input: Input
    let style: ScoutComponentStyle
    let label: String
    let placeholder: String
    let helper: String
    let secure: Bool
    let email: Bool
    @Binding var value: String
    @State private var revealed = false
    @FocusState private var focused: Bool
    public init(label: String, placeholder: String, helper: String, secure: Bool = false,
                email: Bool = false, value: Binding<String>, style: ScoutComponentStyle = .init(), input: Input = .text) {
        self.input = input; self.style = style; self.label = label; self.placeholder = placeholder; self.helper = helper
        self.secure = secure; self.email = email; self._value = value
    }
    public var body: some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
            Text(label).font(ScoutTheme.font(.label)).foregroundStyle(style.foreground ?? ScoutTheme.primary)
            HStack {
                Group {
                    if secure && !revealed {
                        SecureField(placeholder, text: $value, prompt: Text(placeholder).foregroundColor(style.secondaryForeground ?? ScoutTheme.secondary)).textContentType(.password)
                    } else {
                        TextField(placeholder, text: $value, prompt: Text(placeholder).foregroundColor(style.secondaryForeground ?? ScoutTheme.secondary))
                            .keyboardType(email ? .emailAddress : (input == .integer ? .numberPad : .default))
                            .textContentType(email ? .emailAddress : (secure ? .password : (input == .integer ? nil : .name)))
                    }
                }
                .focused($focused)
                .submitLabel(.done)
                .onSubmit { focused = false }
                .textInputAutocapitalization(input == .name ? .words : .never).autocorrectionDisabled()
                .tint(style.accent ?? ScoutTheme.cyan)
                .multilineTextAlignment(style.textAlignment)
                .accessibilityLabel(label).accessibilityIdentifier("field.\(label)")
                if secure {
                    Button(revealed ? "Hide" : "Show") { revealed.toggle() }
                        .buttonStyle(ScoutTextButtonStyle(style: .init(foreground: style.accent)))
                        .accessibilityLabel(revealed ? "Hide password" : "Show password")
                }
            }
            .font(ScoutTheme.font(.body)).foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .padding(style.padding ?? EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16)).frame(minHeight: 56)
            .background(style.background ?? ScoutTheme.glass, in: RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius))
            .overlay(RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius).strokeBorder(style.border ?? ScoutTheme.border))
            if !helper.isEmpty {
                Text(helper).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .toolbar {
            if focused && !email && !secure {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focused = false }.accessibilityIdentifier("keyboard.dismiss.\(label)")
                }
            }
        }
    }
}
