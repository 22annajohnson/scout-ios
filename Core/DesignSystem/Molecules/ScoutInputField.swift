import SwiftUI

/// Native binding stays in the feature; the design system never serializes form state.
public struct ScoutInputField: View {
    let label: String
    let placeholder: String
    let helper: String
    let secure: Bool
    let email: Bool
    @Binding var value: String
    @State private var revealed = false
    public init(label: String, placeholder: String, helper: String, secure: Bool = false,
                email: Bool = false, value: Binding<String>) {
        self.label = label; self.placeholder = placeholder; self.helper = helper
        self.secure = secure; self.email = email; self._value = value
    }
    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(ScoutTheme.font(.label)).foregroundStyle(ScoutTheme.primary)
            HStack {
                Group {
                    if secure && !revealed {
                        SecureField(placeholder, text: $value).textContentType(.password)
                    } else {
                        TextField(placeholder, text: $value)
                            .keyboardType(email ? .emailAddress : .default)
                            .textContentType(email ? .emailAddress : (secure ? .password : .name))
                    }
                }
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityLabel(label).accessibilityIdentifier("field.\(label)")
                if secure {
                    Button(revealed ? "Hide" : "Show") { revealed.toggle() }
                        .buttonStyle(ScoutTextButtonStyle())
                        .accessibilityLabel(revealed ? "Hide password" : "Show password")
                }
            }
            .font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.primary)
            .padding(.horizontal, 16).frame(minHeight: 56)
            .background(ScoutTheme.glass, in: RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius))
            .overlay(RoundedRectangle(cornerRadius: ScoutTheme.fieldRadius).strokeBorder(ScoutTheme.border))
            if !helper.isEmpty {
                Text(helper).font(ScoutTheme.font(.caption)).foregroundStyle(ScoutTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
