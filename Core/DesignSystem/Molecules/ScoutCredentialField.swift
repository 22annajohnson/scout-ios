import SwiftUI
import UIKit
#if DEBUG
import OSLog
#endif

/// Keep the same input session through edits and password visibility changes.
struct ScoutCredentialField: UIViewRepresentable {
    let label, placeholder: String
    let password, revealed: Bool
    @Binding var value: String
    let style: ScoutComponentStyle
    @Environment(\.isEnabled) private var enabled
    @Environment(\.layoutDirection) private var direction

    func makeCoordinator() -> Coordinator { Coordinator($value) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.edited), for: .editingChanged)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        field.returnKeyType = .done
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.inlinePredictionType = .no
        field.smartDashesType = .no
        field.smartQuotesType = .no
        field.smartInsertDeleteType = .no
        if #available(iOS 18.0, *) { field.writingToolsBehavior = .none }
        field.adjustsFontForContentSizeCategory = true
        _ = ScoutTheme.font(.body)
        let font = UIFont(name: "Inter", size: 15) ?? .systemFont(ofSize: 15, weight: .medium)
        field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: font)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.value = $value
        if field.isEnabled != enabled { field.isEnabled = enabled }
        let content: UITextContentType = password ? .password : .username
        if field.textContentType != content { field.textContentType = content }
        let keyboard: UIKeyboardType = password ? .default : .emailAddress
        if field.keyboardType != keyboard { field.keyboardType = keyboard }
        if field.isSecureTextEntry != (password && !revealed) {
            let selection = field.selectedTextRange
            field.isSecureTextEntry = password && !revealed
            // UIKit can clear reassigned secure text on the next keystroke. Restore
            // the active editor through its input buffer without ending the session.
            if field.isFirstResponder, !value.isEmpty {
                let existing = value
                field.text = ""
                field.insertText(existing)
            } else {
                field.text = value
            }
            if let selection { field.selectedTextRange = selection }
        }
        if field.text != value && (field.markedTextRange == nil || value.isEmpty) { field.text = value }
        let appearance = Appearance(label: label, placeholder: placeholder, foreground: style.foreground,
                                    secondary: style.secondaryForeground, tint: style.accent,
                                    alignment: style.textAlignment, direction: direction)
        guard context.coordinator.appearance != appearance else { return }
        context.coordinator.appearance = appearance
        field.accessibilityIdentifier = "field.\(label)"
        field.accessibilityLabel = label
        field.textColor = UIColor(style.foreground ?? ScoutTheme.primary)
        field.tintColor = UIColor(style.accent ?? ScoutTheme.cyan)
        field.textAlignment = switch style.textAlignment {
        case .center: .center
        case .leading: direction == .leftToRight ? .left : .right
        case .trailing: direction == .leftToRight ? .right : .left
        }
        let prompt = NSAttributedString(string: placeholder, attributes: [.foregroundColor: UIColor(style.secondaryForeground ?? ScoutTheme.secondary)])
        if field.attributedPlaceholder != prompt { field.attributedPlaceholder = prompt }
    }

    struct Appearance: Equatable {
        let label, placeholder: String
        let foreground, secondary, tint: Color?
        let alignment: TextAlignment
        let direction: LayoutDirection
    }

    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        var appearance: Appearance?
        var value: Binding<String>
        init(_ value: Binding<String>) { self.value = value }
        private weak var activeField: UITextField?

        #if DEBUG
        // Elapsed times only. Never log the input, its length, or credentials.
        private static let log = Logger(subsystem: "com.scout.v2.scout", category: "KeyboardTiming")
        private var focusStart: TimeInterval?

        func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool {
            let start = ProcessInfo.processInfo.systemUptime
            focusStart = start
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(250)) {
                let delay = Int((ProcessInfo.processInfo.systemUptime - start) * 1000) - 250
                if delay > 250 { Self.log.warning("KeyboardTiming main queue late by \(delay) ms") }
            }
            return true
        }
        #endif

        func textFieldDidBeginEditing(_ textField: UITextField) {
            activeField = textField
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown),
                name: UIResponder.keyboardDidShowNotification, object: nil)
            // When the keyboard is already up, moving focus may not send a show notification.
            // Let UIKit finish the tap before checking the scroll viewport.
            DispatchQueue.main.async { [weak self] in self?.revealField() }
        }

        @objc private func keyboardShown() {
            #if DEBUG
            if let start = focusStart {
                let elapsed = Int((ProcessInfo.processInfo.systemUptime - start) * 1000)
                Self.log.debug("KeyboardTiming focus to keyboard shown: \(elapsed) ms")
                focusStart = nil
            }
            #endif
            revealField()
        }

        func textFieldDidEndEditing(_ textField: UITextField) {
            activeField = nil
            NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardDidShowNotification, object: nil)
        }

        // SwiftUI resizes the scroll viewport when the keyboard opens. Keep the
        // whole input row visible both then and when switching between fields.
        private func revealField() {
            guard let field = activeField, field.isFirstResponder else { return }
            var parent = field.superview
            while let view = parent {
                if let scroll = view as? UIScrollView, scroll.isScrollEnabled {
                    let row = field.convert(field.bounds.insetBy(dx: 0, dy: -16), to: scroll)
                    scroll.scrollRectToVisible(row, animated: false)
                    return
                }
                parent = view.superview
            }
        }

        @objc func edited(_ field: UITextField) {
            let updated = field.text ?? ""
            if value.wrappedValue != updated { value.wrappedValue = updated }
        }
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
            return true
        }
    }
}
