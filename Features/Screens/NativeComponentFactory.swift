import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Typed component registry. Layout, text and supported styling come from the validated BFF tree.
public struct NativeComponentFactory: View {
    let node: ScreenNode
    @Bindable var form: NativeFormState
    let dispatch: (ScreenAction) -> Void
    private var style: ScoutComponentStyle { node.presentation.nativeStyle }
    public init(node: ScreenNode, form: NativeFormState, dispatch: @escaping (ScreenAction) -> Void) {
        self.node = node; self.form = form; self.dispatch = dispatch
    }
    public var body: some View {
        switch node.content {
        case .authScreen:
            ScoutScreenLayout(style: style) {
                ForEach(node.children.filter { !$0.isFooter }) { child in render(child) }
            } actions: {
                ForEach(node.children.filter(\.isFooter)) { child in render(child) }
            }
        case let .stack(spacing):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? (spacing == .compact ? 8 : ScoutTheme.stackGap)) {
                ForEach(node.children) { child in render(child) }
            }
            .padding(style.padding ?? EdgeInsets())
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .background(style.background ?? .clear)
        case let .progress(label, accessibilityLabel, current, total):
            ScoutStepProgress(label: label, accessibilityText: accessibilityLabel, current: current, total: total, style: style)
        case let .notice(title, detail, tone):
            ScoutPanel(style: style) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                    Label {
                        Text(title).foregroundStyle(style.foreground ?? ScoutTheme.primary)
                    } icon: {
                        Image(systemName: tone == .info ? "info.circle" : "checkmark.circle")
                            .foregroundStyle(style.accent ?? style.foreground ?? ScoutTheme.primary)
                    }
                    .font(ScoutTheme.font(.headline))
                    Text(detail).font(ScoutTheme.font(.body)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                }
                .multilineTextAlignment(style.textAlignment)
                .accessibilityElement(children: .combine)
            }
        case let .navigation(brand, _):
            Text(brand).font(ScoutTheme.font(.headline)).frame(minHeight: 44)
                .padding(style.padding ?? EdgeInsets())
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .foregroundStyle(style.foreground ?? ScoutTheme.primary)
                .background(style.background ?? .clear)
        case let .introduction(eyebrow, title, detail):
            ScoutIntroduction(eyebrow: eyebrow, title: title, detail: detail, style: style)
        case let .authForm(_, secondary):
            ScoutPanel(style: style) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? ScoutTheme.stackGap) {
                    ForEach(node.children) { child in render(child) }
                    if let secondary { button(secondary, primary: false) }
                }
            }
        case let .authField(field, label, placeholder, helper):
            ScoutInputField(label: label, placeholder: placeholder, helper: helper,
                            secure: field != .email, email: field == .email,
                            value: Binding(get: { form[field] }, set: { form[field] = $0 }), style: style)
        case let .actions(primary, secondary, _):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                button(primary, primary: true)
                if let secondary { button(secondary, primary: false) }
            }
            .padding(style.padding ?? EdgeInsets())
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .background(style.background ?? .clear)
        }
    }
    private func render(_ child: ScreenNode) -> AnyView {
        AnyView(NativeComponentFactory(node: child, form: form, dispatch: dispatch).id(child.id))
    }
    @ViewBuilder private func button(_ descriptor: ScreenButton, primary: Bool) -> some View {
        if primary {
            Button(descriptor.label) { dispatch(descriptor.action) }.buttonStyle(ScoutPrimaryButtonStyle(style: descriptor.presentation.nativeStyle))
        } else {
            Button(descriptor.label) { dispatch(descriptor.action) }.buttonStyle(ScoutTextButtonStyle(style: descriptor.presentation.nativeStyle))
        }
    }
}
