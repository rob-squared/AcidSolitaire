import SwiftUI

/// Collection screen: scrolling wall of giant cards with the three game logos.
struct MainMenuView: View {
    var onSelect: (GameKind) -> Void

    @State private var pressed: GameKind?
    @State private var bob = false

    init(onSelect: @escaping (GameKind) -> Void) {
        self.onSelect = onSelect
    }

    var body: some View {
        GeometryReader { geo in
            let d = min(geo.size.width * 0.44, geo.size.height * 0.24, 260)
            ZStack {
                CardWallView()
                    .ignoresSafeArea()
                    .accessibilityHidden(true)

                RadialGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.55)],
                               center: .top, startRadius: 10, endRadius: geo.size.height * 0.9)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)

                VStack {
                    Image("title_collection")
                        .resizable()
                        .scaledToFit()
                        .accessibilityLabel("AcidSolitaire Collection")
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: min(geo.size.width * 0.8, 420))
                        .shadow(color: .black, radius: 4)
                        .padding(.top, 16)
                    Spacer()
                    Image("redmercury_logo")
                        .resizable()
                        .scaledToFit()
                        .accessibilityHidden(true)
                        .frame(maxWidth: min(geo.size.width * 0.86, 334))   // image is trimmed to the logo, so this centres it
                        .opacity(0.85)
                        .padding(.bottom, 12)
                }

                ZStack {
                    logo(.spider, d: d, at: CGPoint(x: 0, y: -d * 0.38), titleAbove: true)
                    logo(.solitaire, d: d, at: CGPoint(x: -d * 0.5, y: d * 0.42), titleAbove: false)
                    logo(.freecell, d: d, at: CGPoint(x: d * 0.5, y: d * 0.42), titleAbove: false)
                }
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { bob = true }
        }
    }

    private func logo(_ kind: GameKind, d: CGFloat, at p: CGPoint, titleAbove: Bool) -> some View {
        let phase: CGFloat = kind == .spider ? 1 : (kind == .solitaire ? -1 : 0.5)
        return VStack(spacing: 2) {
            if titleAbove { title(kind, d: d) }
            ZStack {
                Image("logo_shadow")
                    .resizable()
                    .frame(width: d * 1.17, height: d * 1.17)
                    .offset(x: d * 0.03, y: d * 0.05)
                Image(kind.logoImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: d, height: d)
            }
            if !titleAbove { title(kind, d: d) }
        }
        .scaleEffect(pressed == kind ? 1.15 : 1)
        .offset(x: p.x, y: p.y + (bob ? 4 : -4) * phase)
        .onTapGesture {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.5)) { pressed = kind }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                pressed = nil
                onSelect(kind)
            }
        }
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Play \(kind.title)")
    }

    private func title(_ kind: GameKind, d: CGFloat) -> some View {
        Image(kind.titleTextImage)
            .resizable()
            .scaledToFit()
            .frame(height: d * 0.14)
            .shadow(color: .black, radius: 3)
    }
}

/// Slowly drifting grid of oversized playing cards.
struct CardWallView: View {
    private let start = Date()

    init() {}

    var body: some View {
        GeometryReader { geo in
            let cardW = max(geo.size.width / 3.4, 90)
            let cardH = cardW * 1.4
            let rowH = cardH + 8
            let colW = cardW + 8
            let cols = Int(geo.size.width / colW) + 3
            let rows = Int(geo.size.height / rowH) + 3

            TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                let t = tl.date.timeIntervalSince(start)
                let shiftY = CGFloat(t * 14).truncatingRemainder(dividingBy: rowH)
                let shiftX = CGFloat(t * 6).truncatingRemainder(dividingBy: colW)
                let rowBase = Int(t * 14 / Double(rowH))
                let colBase = Int(t * 6 / Double(colW))

                ZStack(alignment: .topLeading) {
                    Color.black
                    ForEach(0..<rows, id: \.self) { r in
                        ForEach(0..<cols, id: \.self) { c in
                            BigCardFace(seed: (r + rowBase) * 31 + (c + colBase) * 7)
                                .frame(width: cardW, height: cardH)
                                .position(x: CGFloat(c) * colW - shiftX + cardW / 2 - colW,
                                          y: CGFloat(r) * rowH - shiftY + cardH / 2 - rowH)
                        }
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct BigCardFace: View {
    let seed: Int

    var body: some View {
        let n = ((seed &* 2_654_435_761) % 52 + 52) % 52
        let suit = Suit.allCases[n / 13]
        let rank = n % 13 + 1
        let card = Card(id: 0, suit: suit, rank: rank, faceUp: true)
        GeometryReader { g in
            ZStack {
                RoundedRectangle(cornerRadius: g.size.width * 0.07)
                    .fill(.white)
                RoundedRectangle(cornerRadius: g.size.width * 0.07)
                    .stroke(.black, lineWidth: 3)
                HStack(spacing: 0) {
                    Text(card.rankName)
                        .font(.system(size: g.size.height * 0.42, weight: .light, design: .rounded))
                    Text(suit.symbol)
                        .font(.system(size: g.size.height * 0.36))
                }
                .foregroundStyle(suit.isRed ? Color(red: 0.95, green: 0.2, blue: 0.1) : .black)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
            }
        }
    }
}
