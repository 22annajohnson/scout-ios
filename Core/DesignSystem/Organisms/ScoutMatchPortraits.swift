import SwiftUI

/// Paired portraits from Scout V2 448:8946. All profile content and imagery are supplied.
public struct ScoutMatchPortraits: View {
    let you, status, name, sport: String
    let currentPhoto, candidatePhoto: Data?
    let style: ScoutComponentStyle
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
            let available = max(0, geometry.size.width - 12)
            let height = min(320, geometry.size.height)
            let compact = height < 255
            let diameter = max(0, min(112, available * 0.42 - 16, height * 0.44))
            HStack(spacing: 12) {
                VStack(spacing: compact ? 8 : 16) {
                    portrait(currentPhoto).frame(width: diameter, height: diameter).clipShape(Circle())
                    Text(you).font(ScoutTheme.swipeFont(size: 22, weight: .bold)).minimumScaleFactor(0.65)
                    Text(status).font(ScoutTheme.swipeFont(size: 10, weight: .bold))
                        .foregroundStyle(Color("scout-brand-violet", bundle: .module)).minimumScaleFactor(0.7)
                }.padding(.horizontal, 8).frame(width: available * 156 / 340, height: height * 0.88)
                    .background(Color("scout-promo-violet", bundle: .module), in: RoundedRectangle(cornerRadius: 28))
                    .offset(x: atRest ? 0 : -20, y: atRest ? 0 : 10)
                VStack(spacing: 0) {
                    ScoutTheme.panel.overlay { portrait(candidatePhoto) }.clipped()
                    VStack(spacing: 5) {
                        Text(name).font(ScoutTheme.swipeFont(size: 22, weight: .bold))
                            .lineLimit(6).minimumScaleFactor(0.45)
                            .accessibilityIdentifier("swipe.match.name")
                        Text(sport).font(ScoutTheme.swipeFont(size: 10, weight: .bold))
                            .foregroundStyle(ScoutTheme.mint).lineLimit(2).minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 8).padding(.vertical, compact ? 8 : 12)
                    .frame(maxHeight: height * 0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                }.frame(width: available * 184 / 340, height: height)
                    .background(ScoutTheme.panel).clipShape(RoundedRectangle(cornerRadius: 28))
                    .offset(x: atRest ? 0 : 20, y: atRest ? 0 : 10)
            }.frame(maxWidth: .infinity, maxHeight: .infinity).multilineTextAlignment(style.alignment == nil ? .center : style.textAlignment)
        }.foregroundStyle(style.foreground ?? ScoutTheme.primary)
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
