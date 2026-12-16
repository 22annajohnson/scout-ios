import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Typed component registry. Layout, text and supported styling come from the validated BFF tree.
public struct NativeComponentFactory: View {
    let node: ScreenNode
    @Bindable var form: NativeFormState
    let legal: LegalConfiguration?
    let onboarding: OnboardingFormState?
    let photoActivity: String?
    let actionsEnabled: Bool
    let confirmPhoto: (() -> Void)?
    let dispatch: (ScreenAction) -> Void
    private var style: ScoutComponentStyle { node.presentation.nativeStyle }
    public init(node: ScreenNode, form: NativeFormState, legal: LegalConfiguration? = nil, onboarding: OnboardingFormState? = nil, actionsEnabled: Bool = true, photoActivity: String? = nil, confirmPhoto: (() -> Void)? = nil, dispatch: @escaping (ScreenAction) -> Void) {
        self.photoActivity = photoActivity
        self.actionsEnabled = actionsEnabled; self.confirmPhoto = confirmPhoto; self.onboarding = onboarding; self.node = node; self.form = form; self.legal = legal; self.dispatch = dispatch
    }
    public var body: some View {
        switch node.content {
        case .portable(let component):
            PortableComponentFactory(component: component, style: style) { ForEach(node.children) { render($0) } }
        case .authScreen:
            ScoutScreenLayout(style: style) {
                ForEach(node.children.filter { !$0.isFooter }) { child in render(child) }
            } actions: {
                ForEach(node.children.filter(\.isFooter)) { child in render(child) }
            }
        case let .onboardingNavigation(back, caption):
            ScoutNavigationHeader(logoSize: .onboarding, caption: caption,
                backLabel: back ? "Back" : nil, enabled: actionsEnabled, style: style) {
                    dispatch(.submit(.back))
                }
        case let .navigationHeader(size, caption, backLabel, action):
            ScoutNavigationHeader(logoSize: size == "compact" ? .onboarding : .authentication,
                caption: caption, backLabel: backLabel, enabled: actionsEnabled, style: style) {
                    if let action { dispatch(action) }
                }
        case .profileForm:
            ScoutPanel(style: style) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? ScoutTheme.stackGap) {
                    ForEach(node.children) { child in render(child) }
                }
            }
        case let .profileField(field, label, placeholder, helper):
            ScoutInputField(label: label, placeholder: placeholder, helper: helper,
                value: Binding(get: { field == .firstName ? onboarding?.firstName ?? "" : onboarding?.age ?? "" }, set: {
                    if field == .firstName { onboarding?.firstName = $0 } else { onboarding?.age = $0 }
                }), style: style, input: field == .firstName ? .name : .integer)
                .disabled(onboarding == nil || !actionsEnabled)
        case let .choice(value, title, detail, status, selected, available):
            ScoutChoiceCard(title: title, detail: detail, status: status,
                selected: onboarding?.sportID.map { $0 == value } ?? selected, available: available && actionsEnabled, style: style) { onboarding?.sportID = value }
        case let .photoStarter(title, detail, available):
            ScoutPhotoPickerCard(image: onboarding?.photoData.flatMap { UIImage(data: $0) }.map { Image(uiImage: $0) },
                activity: photoActivity, title: title, detail: detail, accessibilityText: title, style: style)
                .contentShape(Rectangle())
                .onTapGesture { if available && actionsEnabled { dispatch(.device(.choosePhoto)) } }
                .accessibilityAddTraits(available ? .isButton : [])
                .accessibilityAction { if available && actionsEnabled { dispatch(.device(.choosePhoto)) } }
        case let .text(text, role):
            Text(text).font(ScoutTheme.font(role == "headline" ? .headline : role == "label" ? .label : role == "body" ? .body : .caption))
                .foregroundStyle(style.foreground ?? ScoutTheme.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(style.padding ?? EdgeInsets())
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .background(style.background ?? .clear)
        case let .stack(spacing):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? (spacing == .compact ? 8 : ScoutTheme.stackGap)) {
                ForEach(node.children) { child in render(child) }
            }
            .padding(style.padding ?? EdgeInsets())
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: style.border == nil ? 0 : ScoutTheme.panelRadius))
            .overlay(RoundedRectangle(cornerRadius: ScoutTheme.panelRadius).stroke(style.border ?? .clear, lineWidth: 1))
        case let .progress(label, accessibilityLabel, current, total):
            ScoutStepProgress(label: label, accessibilityText: accessibilityLabel, current: current, total: total, style: style)
        case let .notice(title, detail, tone):
            ScoutPanel(style: style) {
                VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                    Label {
                        Text(title).foregroundStyle(style.foreground ?? ScoutTheme.primary)
                    } icon: {
                        Image(systemName: tone == .info ? "info.circle" : "checkmark.circle")
                            .foregroundStyle(style.accent ?? ScoutTheme.cyan)
                    }
                    .font(ScoutTheme.font(.headline))
                    Text(detail).font(ScoutTheme.font(.body)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                }
                .multilineTextAlignment(style.textAlignment)
                .accessibilityElement(children: .combine)
            }
        case .navigation:
            ScoutLogo(size: .authentication)
                .frame(width: 180, height: 32, alignment: .topLeading)
                .frame(minHeight: 44)
                .padding(style.padding ?? EdgeInsets())
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .background(style.background ?? .clear)
        case let .introduction(eyebrow, title, detail):
            ScoutIntroduction(eyebrow: eyebrow, title: title, detail: detail, style: style)
        case let .legal(detail, termsLabel, privacyLabel):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
                Text(detail).font(ScoutTheme.font(.caption)).foregroundStyle(style.foreground ?? ScoutTheme.secondary).fixedSize(horizontal: false, vertical: true)
                if let legal {
                    HStack(spacing: 8) {
                        Link(termsLabel, destination: legal.termsURL).accessibilityIdentifier("legal.terms").frame(minHeight: 44)
                        Link(privacyLabel, destination: legal.privacyURL).accessibilityIdentifier("legal.privacy").frame(minHeight: 44)
                    }
                    .font(ScoutTheme.font(.body)).foregroundStyle(style.accent ?? ScoutTheme.cyan)
                }
                if legal?.usesMockPolicies == true {
                    Text("Development testing uses mock Terms and Privacy policies.")
                        .font(ScoutTheme.font(.caption)).foregroundStyle(style.foreground ?? ScoutTheme.secondary).fixedSize(horizontal: false, vertical: true)
                } else if legal?.allowsAccountCreation != true {
                    Text("Account creation is awaiting approved legal policies.")
                        .font(ScoutTheme.font(.caption)).foregroundStyle(style.foreground ?? ScoutTheme.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .multilineTextAlignment(style.textAlignment)
            .padding(style.padding ?? EdgeInsets())
            .frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .background(style.background ?? .clear)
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
        AnyView(NativeComponentFactory(node: child, form: form, legal: legal, onboarding: onboarding, actionsEnabled: actionsEnabled, photoActivity: photoActivity, confirmPhoto: confirmPhoto, dispatch: dispatch).id(child.id))
    }
    @ViewBuilder private func button(_ descriptor: ScreenButton, primary: Bool) -> some View {
        if primary, let confirmPhoto, descriptor.action == .device(.choosePhoto) || descriptor.action == .submit(.savePhoto) {
            Button("Save photo", action: confirmPhoto)
                .disabled(!actionsEnabled)
                .buttonStyle(ScoutPrimaryButtonStyle(style: descriptor.presentation.nativeStyle))
        } else if primary {
            Button(descriptor.label) { dispatch(descriptor.action) }.disabled(!actionsEnabled || descriptor.action == .native(.signUp) && legal?.allowsAccountCreation != true).buttonStyle(ScoutPrimaryButtonStyle(style: descriptor.presentation.nativeStyle))
        } else {
            Button(descriptor.label) { dispatch(descriptor.action) }.disabled(!actionsEnabled || descriptor.action == .native(.signUp) && legal?.allowsAccountCreation != true).buttonStyle(ScoutTextButtonStyle(style: descriptor.presentation.nativeStyle))
        }
    }
}
