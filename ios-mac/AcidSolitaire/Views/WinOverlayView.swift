import SwiftUI

/// "You Win!" screen: a starfield above a blue floor, with the stats sliding toward you along the floor
/// (drag up or down to scrub them back and forth) and a random fact ticking across the top.
struct WinOverlayView: View {
    let kind: GameKind
    let lines: [String]

    @State private var start = Date()
    @State private var phrases = FactLibrary.randomPhrases()
    private let fireworkTimer = Timer.publish(every: FireworksView.burstInterval, on: .main, in: .common).autoconnect()

    init(kind: GameKind, lines: [String]) {
        self.kind = kind
        self.lines = lines
    }

    var body: some View {
        ZStack {
            GeometryReader { geo in
                let horizon = geo.size.height * EffectSpec.horizon
                ZStack(alignment: .top) {
                    Color.black
                    LinearGradient(colors: [Color(red: 0.03, green: 0.03, blue: 0.30),
                                            Color(red: 0.09, green: 0.09, blue: 0.58)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: geo.size.height - horizon)
                        .offset(y: horizon)
                    Image("bg_starfield")
                        .resizable()
                        .scaledToFill()
                        .opacity(0.75)
                        .blendMode(.screen)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipped()
                }
            }
            .ignoresSafeArea()

            FireworksView(start: start)
                .ignoresSafeArea()

            Image(kind.logoImage)
                .resizable()
                .frame(width: 64, height: 64)
                .opacity(0.4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 12)
                .padding(.top, 56)
                .allowsHitTesting(false)

            WinCrawlView(lines: lines)
                .ignoresSafeArea()

            FactTickerView(phrases: phrases, start: start)
                .frame(height: 34)
                .frame(maxHeight: .infinity, alignment: .top)
                .padding(.top, 28)
        }
        // The stats crawl and fact ticker are drawn as pictures; screen readers get them as text.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lines.joined(separator: ". ") + ". " + phrases.joined(separator: " "))
        .accessibilityAddTraits(.isHeader)
        .onReceive(fireworkTimer) { _ in
            SoundManager.shared.play(.firework, volumeScale: 0.5)
        }
    }
}

/// Particle fireworks drawn with the original firework sprite.
struct FireworksView: View {
    static let burstInterval: TimeInterval = 0.8
    var start: Date = Date()

    private let colors: [Color] = [.red, .yellow, .green, .cyan, .pink, .orange, .purple, .white]
    private let particles = 36
    private let life: Double = 1.9

    init(start: Date = Date()) {
        self.start = start
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSince(start)
                guard let spot = context.resolveSymbol(id: 0) else { return }
                let newest = Int(t / Self.burstInterval)
                let oldest = max(0, newest - Int(life / Self.burstInterval) - 1)
                context.blendMode = .plusLighter
                guard newest >= oldest else { return }
                for burst in oldest...newest {
                    let age = t - Double(burst) * Self.burstInterval
                    guard age >= 0, age < life else { continue }
                    var rng = SeededGenerator(seed: UInt64(burst) &* 7919)
                    let ox = size.width * (0.15 + 0.7 * Double(rng.next() % 1000) / 1000)
                    let oy = size.height * (0.12 + 0.4 * Double(rng.next() % 1000) / 1000)
                    let color = colors[Int(rng.next() % UInt64(colors.count))]
                    let speed = min(size.width, size.height) * (0.22 + 0.12 * Double(rng.next() % 1000) / 1000)
                    let fade = 1 - age / life
                    var c = context
                    c.addFilter(.colorMultiply(color))
                    c.opacity = fade
                    for p in 0..<particles {
                        let angle = Double(p) / Double(particles) * 2 * .pi
                        let x = ox + cos(angle) * speed * age
                        let y = oy + sin(angle) * speed * age + 60 * age * age
                        let s = 18 * (0.5 + fade)
                        c.draw(spot, in: CGRect(x: x - s / 2, y: y - s / 2, width: s, height: s))
                    }
                }
            } symbols: {
                Image("firework_spot").resizable().frame(width: 32, height: 32).tag(0)
            }
        }
        .allowsHitTesting(false)
    }
}
