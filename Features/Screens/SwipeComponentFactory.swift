import ScoutDesignSystem
import ScoutDomain
import SwiftUI

/// Renders only the validated BFF tree; native code supplies gestures and private image bytes.
struct SwipeComponentFactory: View {
    let node: SwipeNode
    let candidateID: UUID
    let model: SwipeModel
    var swipeChanged: ((CGSize) -> Void)? = nil
    var swipeEnded: ((CGSize, CGFloat, Bool) -> Void)? = nil
    var style: ScoutComponentStyle { node.presentation.nativeStyle }
    // Keep gestures on the nearest noninteractive subtree, never over a day selector.
    var body: some View {
        content.overlay {
            if !node.hasOwnGestureRegion, let swipeChanged, let swipeEnded {
                SwipePanSurface(enabled: model.canDecide, changed: swipeChanged, ended: swipeEnded)
                    .accessibilityHidden(true)
            }
        }
    }
    @ViewBuilder private var content: some View {
        switch node.content {
        case .availability(let week):
            SwipeAvailabilityPanel(week: week).id(candidateID)
        case .portable(let component):
            PortableComponentFactory(component: component, style: style) { ForEach(node.children) { render($0) } }
        case .card:
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 16) {
                ForEach(node.children) { child in render(child) }
            }.frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .padding(style.padding ?? EdgeInsets()).background(style.background ?? ScoutTheme.canvas)
        case .stack(let spacing):
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? CGFloat(spacing)) {
                ForEach(node.children) { child in render(child) }
            }.frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .padding(style.padding ?? EdgeInsets()).foregroundStyle(style.foreground ?? ScoutTheme.primary).background(style.background ?? .clear, in: RoundedRectangle(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).stroke(style.border ?? .clear, lineWidth: 1))
        case .gallery(let photos, let distance):
            SwipePhotoGallery(photos: photos, distance: distance, identity: node.children.first, candidateID: candidateID, model: model, style: style, swipeChanged: swipeChanged, swipeEnded: swipeEnded)
        case .identity(let identity): identityView(identity)
        case .stats(let items):
            ScoutStatGrid(items: items.map { .init(id: $0.id, label: $0.label, value: $0.value) }, style: style)
        case .iconRows(let rows):
            ScoutIconRows(rows: rows.map { .init(id: $0.id, title: $0.title, detail: $0.detail) }, style: style)
        case .vibe(let vibe):
            ScoutMatchVibe(eyebrow: vibe.eyebrow, title: vibe.title, detail: vibe.detail, traitsHeading: vibe.traitsHeading, basis: vibe.basis,
                           traits: vibe.traits.map { .init(label: $0.label, descriptor: $0.descriptor, value: $0.value, color: $0.accent == "mint" ? ScoutTheme.mint : $0.accent == "blue" ? ScoutTheme.blue : ScoutTheme.violet) }, style: style)
        case .text(let text, let role):
            Text(text).font(ScoutTheme.font(role == "headline" ? .headline : role == "caption" ? .caption : role == "label" ? .label : .body))
                .foregroundStyle(style.foreground ?? ScoutTheme.secondary).multilineTextAlignment(style.textAlignment)
                .frame(maxWidth: .infinity, alignment: style.frameAlignment)
                .padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
        }
    }
    private func render(_ child: SwipeNode) -> AnyView {
        AnyView(SwipeComponentFactory(node: child, candidateID: candidateID, model: model,
            swipeChanged: node.hasOwnGestureRegion ? swipeChanged : nil,
            swipeEnded: node.hasOwnGestureRegion ? swipeEnded : nil))
    }
    private func identityView(_ identity: SwipeIdentity) -> some View {
        VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(identity.name).font(ScoutTheme.swipeFont(size: 40, weight: .black))
                Text(identity.age.formatted()).font(ScoutTheme.swipeFont(size: 24, weight: .black)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
            }.accessibilityElement(children: .combine)
            if let introduction = identity.introduction { Text(introduction).font(ScoutTheme.font(.body)) }
            Text(identity.sportLabel).font(ScoutTheme.font(.label)).foregroundStyle(style.accent ?? ScoutTheme.cyan)
            if let level = identity.levelLabel { Text(level).font(ScoutTheme.font(.caption)).foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary) }
        }.foregroundStyle(style.foreground ?? ScoutTheme.primary)
            .multilineTextAlignment(style.textAlignment).frame(maxWidth: .infinity, alignment: style.frameAlignment)
            .padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
    }
}

/// Only the gallery sets layout bounds. Aspect-fill overflow must never move the badge or identity.
struct SwipePhotoSurface<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScoutTheme.panel.overlay { content() }.clipped()
    }
}

private struct SwipePhotoGallery: View {
    let photos: [SwipePhoto]
    let distance: String?
    let identity: SwipeNode?
    let candidateID: UUID
    let model: SwipeModel
    let style: ScoutComponentStyle
    var swipeChanged: ((CGSize) -> Void)?
    var swipeEnded: ((CGSize, CGFloat, Bool) -> Void)?
    @State private var selected = 0
    @Environment(\.dynamicTypeSize) private var dynamicType
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            let photo = photos[selected]
            SwipePhotoSurface {
                if let data = model.imageData(photoID: photo.id, candidateID: candidateID), let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "person.crop.rectangle")
                        Text(model.text(.photoUnavailable)).font(ScoutTheme.font(.caption))
                    }.foregroundStyle(style.secondaryForeground ?? ScoutTheme.secondary)
                }
            }.accessibilityLabel(photo.accessibilityLabel)
                .task(id: photo.id) { await model.photo(photo, candidateID: candidateID) }
            LinearGradient(stops: [.init(color: ScoutTheme.canvas.opacity(0.05), location: 0.35), .init(color: ScoutTheme.canvas.opacity(0.7), location: 0.7), .init(color: ScoutTheme.canvas, location: 1)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
            if let identity {
                SwipeComponentFactory(node: identity, candidateID: candidateID, model: model)
                    .padding(24).allowsHitTesting(false)
            }
            VStack(alignment: style.alignment ?? .leading, spacing: style.spacing ?? 16) {
                HStack(spacing: 4) {
                    ForEach(photos.indices, id: \.self) { index in Capsule().fill(index == selected ? (style.accent ?? ScoutTheme.primary) : ScoutTheme.border).frame(height: 4) }
                }.accessibilityHidden(true)
                if let distance { Text(distance).font(ScoutTheme.font(.label)).padding(8).background(ScoutTheme.canvas.opacity(0.7), in: Capsule()) }
                Spacer()
            }.padding(24).allowsHitTesting(false)
        }
        .frame(height: dynamicType.isAccessibilitySize ? 680 : 556)
        .overlay {
            if let swipeChanged, let swipeEnded {
                SwipePanSurface(enabled: model.canDecide, tapped: { forward in
                    selected = min(photos.count - 1, max(0, selected + (forward ? 1 : -1)))
                }, changed: swipeChanged, ended: swipeEnded).accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("swipe.photos")
        .accessibilityValue(photos[selected].id.uuidString.lowercased())
        .accessibilityAction(named: model.text(.retry)) { Task { await model.photo(photos[selected], candidateID: candidateID) } }
        .clipped().foregroundStyle(style.foreground ?? ScoutTheme.primary)
        .padding(style.padding ?? EdgeInsets()).background(style.background ?? .clear)
        .accessibilityAction(named: model.text(.previousPhoto)) { selected = max(0, selected - 1) }
        .accessibilityAction(named: model.text(.nextPhoto)) { selected = min(photos.count - 1, selected + 1) }
    }
}


private extension SwipeNode {
    var hasOwnGestureRegion: Bool {
        switch content {
        case .gallery, .availability: true
        default: children.contains { $0.hasOwnGestureRegion }
        }
    }
}
