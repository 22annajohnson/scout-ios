import SwiftUI

/// Paired portraits from Scout V2 448:8946. All profile content and imagery are supplied.
public struct ScoutMatchPortraits: View {
    let you, status, name, sport: String
    let currentPhoto, candidatePhoto: Data?
    let style: ScoutComponentStyle
    @Environment(\.dynamicTypeSize) private var dynamicType
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false
    private let animateEntrance: Bool
    private var atRest: Bool { settled || reduceMotion || !animateEntrance }

    public init(you: String, status: String, name: String, sport: String, currentPhoto: Data?, candidatePhoto: Data?, style: ScoutComponentStyle = .init(), animateEntrance: Bool = true) {
        self.animateEntrance = animateEntrance
        self.you = you; self.status = status; self.name = name; self.sport = sport
        self.currentPhoto = currentPhoto; self.candidatePhoto = candidatePhoto; self.style = style
    }
    public var body: some View {
        GeometryReader { geometry in
            let available = max(0, geometry.size.width - 36)
            HStack(spacing: 12) {
                VStack(spacing: 20) {
                    portrait(currentPhoto).frame(width: 112, height: 112).clipShape(Circle())
                    Text(you).font(ScoutTheme.swipeFont(size: 22, weight: .bold))
                    Text(status).font(ScoutTheme.swipeFont(size: 10, weight: .bold)).foregroundStyle(Color("scout-brand-violet", bundle: .module))
                }.padding(.horizontal, 8).frame(width: available * 156 / 340, height: dynamicType.isAccessibilitySize ? 350 : 250)
                    .background(Color("scout-promo-violet", bundle: .module), in: RoundedRectangle(cornerRadius: 28))
                    .offset(x: atRest ? 0 : -20, y: atRest ? 0 : 10)
                VStack(spacing: 12) {
                    portrait(candidatePhoto).frame(width: available * 184 / 340, height: 210).clipped()
                    Text(name).font(ScoutTheme.swipeFont(size: 22, weight: .bold)).lineLimit(2)
                    Text(sport).font(ScoutTheme.swipeFont(size: 10, weight: .bold)).foregroundStyle(ScoutTheme.mint).lineLimit(2)
                    Spacer(minLength: 0)
                }.frame(width: available * 184 / 340, height: dynamicType.isAccessibilitySize ? 390 : 290)
                    .background(ScoutTheme.panel).clipShape(RoundedRectangle(cornerRadius: 28))
                    .offset(x: atRest ? 0 : 20, y: atRest ? 0 : 10)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).multilineTextAlignment(style.alignment == nil ? .center : style.textAlignment)
        }.frame(height: dynamicType.isAccessibilitySize ? 410 : 310).foregroundStyle(style.foreground ?? ScoutTheme.primary)
        .onAppear {
            guard !atRest else { settled = true; return }
            withAnimation(.spring(duration: 0.4, bounce: 0.12)) { settled = true }
        }
    }
    @ViewBuilder private func portrait(_ data: Data?) -> some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill().accessibilityHidden(true)
        } else {
            ZStack {
                ScoutTheme.panel
                Image("MatchUser", bundle: .module).resizable().scaledToFit().frame(width: 35.4, height: 37.4)
            }.accessibilityHidden(true)
        }
    }
}

public struct ScoutMatchPlayIcon: View {
    public init() {}
    public var body: some View {
        Image("MatchPlay", bundle: .module).renderingMode(.template).resizable().scaledToFit()
            .frame(width: 19.7, height: 19.7).frame(width: 24, height: 24).accessibilityHidden(true)
    }
}
