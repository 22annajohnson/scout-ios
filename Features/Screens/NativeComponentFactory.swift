import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Typed component registry. Order and supported nesting come from the validated BFF tree.
public struct NativeComponentFactory: View {
    let node: ScreenNode
    @Bindable var form: NativeFormState
    let dispatch: (ScreenAction) -> Void
    public init(node: ScreenNode, form: NativeFormState, dispatch: @escaping (ScreenAction) -> Void) {
        self.node = node; self.form = form; self.dispatch = dispatch
    }
    public var body: some View {
        switch node.content {
        case .authScreen:
            ScoutScreenLayout {
                ForEach(node.children.filter { !$0.isFooter }) { child in render(child) }
            } actions: {
                ForEach(node.children.filter(\.isFooter)) { child in render(child) }
            }
        case let .stack(spacing):
            VStack(alignment: .leading, spacing: spacing == .compact ? 8 : ScoutTheme.stackGap) {
                ForEach(node.children) { child in render(child) }
            }
        case let .notice(title, detail, tone):
            ScoutPanel {
                VStack(alignment: .leading, spacing: 8) {
                    Label(title, systemImage: tone == .info ? "info.circle" : "checkmark.circle")
                        .font(ScoutTheme.font(.headline))
                    Text(detail).font(ScoutTheme.font(.body)).foregroundStyle(ScoutTheme.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        case let .navigation(brand, _):
            Text(brand).font(ScoutTheme.font(.headline)).frame(height: 44)
        case let .introduction(eyebrow, title, detail):
            ScoutIntroduction(eyebrow: eyebrow, title: title, detail: detail)
        case let .authForm(_, secondary):
            ScoutPanel {
                VStack(alignment: .leading, spacing: ScoutTheme.stackGap) {
                    ForEach(node.children) { child in render(child) }
                    if let secondary { button(secondary, primary: false) }
                }
            }
        case let .authField(field, label, placeholder, helper):
            ScoutInputField(label: label, placeholder: placeholder, helper: helper,
                            secure: field != .email, email: field == .email,
                            value: Binding(get: { form[field] }, set: { form[field] = $0 }))
        case let .actions(primary, secondary, _):
            VStack(alignment: .leading, spacing: 8) {
                button(primary, primary: true)
                if let secondary { button(secondary, primary: false) }
            }
        }
    }
    private func render(_ child: ScreenNode) -> AnyView {
        AnyView(NativeComponentFactory(node: child, form: form, dispatch: dispatch).id(child.id))
    }
    @ViewBuilder private func button(_ descriptor: ScreenButton, primary: Bool) -> some View {
        if primary {
            Button(descriptor.label) { dispatch(descriptor.action) }.buttonStyle(ScoutPrimaryButtonStyle())
        } else {
            Button(descriptor.label) { dispatch(descriptor.action) }.buttonStyle(ScoutTextButtonStyle())
        }
    }
}
