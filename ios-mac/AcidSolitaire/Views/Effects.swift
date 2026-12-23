import SwiftUI

// Shared timing and geometry for the effects copied from the original app.
// The same numbers are used on Android, Windows, the web and Linux so every version moves alike.
enum EffectSpec {
    // Sparkle Hint, matched to a recording of the original: the card to move gets a thin green outline, and
    // a little group of yellow stars bursts from its top-left corner, flies over the cards in an arc and
    // settles into a glow on the top-left corner of where it goes. Loops until the next move.
    static let hintGreen = Color(red: 0.2, green: 0.933, blue: 0.2)   // #33EE33
    static let hintPeriod = 1.1
    static let hintFlight = 0.55
    static let hintLag = 0.07
    static let hintArc = 2.2
    static let hintOffsets: [Double] = [0, 0.14, -0.12]

    struct HintStar { var glint: Bool; var x, y, size, alpha, rotation, glow: Double }   // glint: sparkle2 art, else sparkle

    static func hintStars(_ t: Double, x0: Double, y0: Double, x1: Double, y1: Double, cardW cw: Double, cardH ch: Double) -> [HintStar] {
        let tc = t.truncatingRemainder(dividingBy: hintPeriod)
        var out: [HintStar] = []
        func ease(_ u: Double) -> Double { u * u * (3 - 2 * u) }
        // the burst at the card being moved
        if tc < 0.25 {
            out.append(HintStar(glint: false, x: x0, y: y0, size: cw * (0.3 + 0.5 * tc / 0.25), alpha: 1 - tc / 0.25, rotation: 0, glow: cw * 0.3))
        }
        let len = hypot(x1 - x0, y1 - y0)
        if len > 1 {
            // higher arcs for longer sideways trips; never above the top of the board
            let lift = min(hintArc * ch, 0.6 * abs(x1 - x0) + 0.8 * ch)
            let cx = (x0 + x1) / 2, cy = max(0, min(y0, y1) - lift)
            for (k, off) in hintOffsets.enumerated() {
                let u = (tc - Double(k) * hintLag) / hintFlight
                guard u >= 0, u <= 1 else { continue }
                let e = ease(u), a = 1 - e
                let x = a * a * x0 + 2 * a * e * cx + e * e * x1
                let y = a * a * y0 + 2 * a * e * cy + e * e * y1
                let s = sin(.pi * u) * off * cw          // spread out mid-flight, together at both ends
                out.append(HintStar(glint: true, x: x - (y1 - y0) / len * s, y: y + (x1 - x0) / len * s,
                                    size: cw * 0.42 * (0.85 + 0.25 * sin(tc * 25 + Double(k) * 2)), alpha: 1,
                                    rotation: tc * 6 + Double(k), glow: cw * 0.32))
            }
        }
        // the glow where it lands
        if tc > 0.5 {
            let a = tc < 0.6 ? (tc - 0.5) / 0.1 : max(0, 1 - (tc - 0.6) / 0.5)
            out.append(HintStar(glint: true, x: x1, y: y1, size: cw * 0.6, alpha: a, rotation: tc * 3, glow: cw * 0.5))
        }
        return out
    }

    // Title letters drop in one at a time and bounce into place.
    static let titleStagger = 0.09
    static let titleDuration = 0.6
    /// Vertical offset in font sizes for a letter that is `p` (0...1) through its drop.
    static func titleOffset(_ p: Double) -> Double {
        if p <= 0 { return -1.3 }
        if p >= 1 { return 0 }
        return -1.3 * exp(-3.6 * p) * cos(1.5 * .pi * p)
    }

    // Fact ticker: each phrase slides in from the right, holds, then slides out to the left.
    static let tickerSlot = 2.6
    static let tickerSlide = 0.4
    static let tickerPause = 1.4
    /// Horizontal offset in widths for phrase `j` at time `t` into the cycle, or nil when it isn't on screen.
    static func tickerOffset(_ j: Int, _ t: Double) -> Double? {
        let s = Double(j) * tickerSlot
        guard t >= s, t <= s + tickerSlot + tickerSlide else { return nil }
        let e = min(max((t - s) / tickerSlide, 0), 1)
        let x = min(max((t - s - tickerSlot) / tickerSlide, 0), 1)
        let easeOut = 1 - (1 - e) * (1 - e)
        let easeIn = x * x
        return (1 - easeOut) * 0.75 - easeIn * 0.75
    }
    static func tickerCycle(_ count: Int) -> Double { Double(count) * tickerSlot + tickerSlide + tickerPause }

    // Win crawl: lines lie on a floor plane and slide toward you from the horizon.
    static let horizon = 0.52        // fraction of the height where the floor starts
    static let dMin = 0.6            // distance just past the bottom edge
    static let dStart = 3.8          // where the first line starts
    static let dFar = 4.2            // lines are invisible beyond this
    static let gap = 0.7             // distance between lines
    static let speed = 1.0           // distance units per second
    static let font = 0.075          // font size at distance 1, as a fraction of height
    static let dragScale = 2.2       // distance units per floor-height of finger travel
    static let relax = 0.7           // seconds for a flick to settle back to the normal speed

    static func crawlCycle(_ count: Int) -> Double { Double(count) * gap + (dFar - dMin) }
    static func crawlDistance(_ i: Int, scroll: Double, count: Int) -> Double {
        let c = crawlCycle(count)
        var v = (dStart - dMin + Double(i) * gap - scroll).truncatingRemainder(dividingBy: c)
        if v < 0 { v += c }
        return dMin + v
    }
}

// MARK: - Facts

struct Fact: Decodable {
    let c: String
    let t: String
}

enum FactLibrary {
    static let all: [Fact] = {
        guard let url = Bundle.main.url(forResource: "facts", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([Fact].self, from: data) else { return [] }
        return list
    }()

    /// One random fact, broken into short phrases for the ticker.
    static func randomPhrases() -> [String] {
        guard let f = all.randomElement() else { return ["Thanks For Playing"] }
        return ["\(f.c) Fact"] + chunk(f.t)
    }

    /// Greedy word wrap into phrases of at most `max` characters.
    static func chunk(_ text: String, max: Int = 20) -> [String] {
        var out: [String] = []
        var cur = ""
        for w in text.split(separator: " ") {
            if cur.isEmpty { cur = String(w) }
            else if cur.count + 1 + w.count <= max { cur += " " + w }
            else { out.append(cur); cur = String(w) }
        }
        if !cur.isEmpty { out.append(cur) }
        return out
    }
}

let acidFontName = "Futura-Medium"

// MARK: - Title

/// "AcidSolitaire" in the top-right corner, dropping in one letter at a time.
struct AnimatedTitleView: View {
    let text: String
    let fontSize: CGFloat

    @State private var start = Date()
    @State private var finished = false

    init(text: String, fontSize: CGFloat) {
        self.text = text
        self.fontSize = fontSize
    }

    var body: some View {
        let letters = Array(text)
        TimelineView(.animation(minimumInterval: nil, paused: finished)) { tl in
            let t = tl.date.timeIntervalSince(start)
            HStack(spacing: 0) {
                ForEach(letters.indices, id: \.self) { i in
                    let p = (t - Double(i) * EffectSpec.titleStagger) / EffectSpec.titleDuration
                    Text(String(letters[i]))
                        .font(.custom(acidFontName, size: fontSize))
                        .foregroundStyle(.white)
                        .offset(y: finished ? 0 : EffectSpec.titleOffset(p) * fontSize)
                        .opacity(finished || p > 0 ? 1 : 0)
                }
            }
            .shadow(color: .black.opacity(0.7), radius: 2, y: 1)
        }
        .onAppear {
            start = Date()
            finished = false
            let total = Double(letters.count) * EffectSpec.titleStagger + EffectSpec.titleDuration
            DispatchQueue.main.asyncAfter(deadline: .now() + total) { finished = true }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Fact ticker

struct FactTickerView: View {
    let phrases: [String]
    let start: Date

    init(phrases: [String], start: Date) {
        self.phrases = phrases
        self.start = start
    }

    var body: some View {
        GeometryReader { geo in
            TimelineView(.animation) { tl in
                let cycle = EffectSpec.tickerCycle(phrases.count)
                let t = tl.date.timeIntervalSince(start).truncatingRemainder(dividingBy: cycle)
                ZStack {
                    ForEach(phrases.indices, id: \.self) { j in
                        if let x = EffectSpec.tickerOffset(j, t) {
                            Text(phrases[j])
                                .font(.custom(acidFontName, size: min(max(geo.size.width * 0.05, 15), 26)))
                                .foregroundStyle(Color(white: 0.76))
                                .lineLimit(1)
                                .fixedSize()
                                .offset(x: x * geo.size.width)
                        }
                    }
                }
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Win crawl

/// Keeps the crawl's position between frames so a drag can scrub it back and forth.
final class CrawlMotion {
    var scroll = 0.0
    var velocity = EffectSpec.speed
    var lastFrame: Date?
    var dragging = false
    var dragY: CGFloat = 0
    var dragTime = Date()
    var dragVelocity = 0.0

    func advance(to now: Date) {
        defer { lastFrame = now }
        guard let last = lastFrame else { return }
        let dt = min(now.timeIntervalSince(last), 0.1)
        guard !dragging else { return }
        velocity = EffectSpec.speed + (velocity - EffectSpec.speed) * exp(-dt / EffectSpec.relax)
        scroll += velocity * dt
    }
}

struct WinCrawlView: View {
    let lines: [String]
    @State private var motion = CrawlMotion()

    init(lines: [String]) {
        self.lines = lines
    }

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let w = geo.size.width
            let horizon = h * EffectSpec.horizon
            let floor = h - horizon
            TimelineView(.animation) { tl in
                Canvas { ctx, size in
                    motion.advance(to: tl.date)
                    let resolved = lines.map {
                        ctx.resolve(Text($0).font(.custom(acidFontName, size: 100)).foregroundColor(.white))
                    }
                    for i in lines.indices {
                        let d = EffectSpec.crawlDistance(i, scroll: motion.scroll, count: lines.count)
                        guard d <= EffectSpec.dFar else { continue }
                        let y = horizon + floor / d
                        let fs = h * EffectSpec.font / d * (i < 2 ? 1.15 : 1)
                        guard y - fs < size.height + fs else { continue }
                        let alpha = min(max((EffectSpec.dFar - d) / 1.0, 0), 1)
                        var c = ctx
                        c.opacity = alpha
                        // Drawn at one fixed size and scaled, so the line keeps its exact shape as it grows
                        // (re-laying it out at every size makes it shimmy sideways).
                        let k = fs / 100
                        c.translateBy(x: w / 2, y: y)
                        c.scaleBy(x: k, y: k)
                        c.draw(resolved[i], at: .zero, anchor: .bottom)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { v in
                        let now = Date()
                        if !motion.dragging {
                            motion.dragging = true
                            motion.dragY = v.location.y
                            motion.dragTime = now
                            motion.dragVelocity = 0
                            return
                        }
                        let ds = Double(v.location.y - motion.dragY) / Double(floor) * EffectSpec.dragScale
                        let dt = max(now.timeIntervalSince(motion.dragTime), 0.001)
                        motion.scroll += ds
                        motion.dragVelocity = motion.dragVelocity * 0.6 + (ds / dt) * 0.4
                        motion.dragY = v.location.y
                        motion.dragTime = now
                    }
                    .onEnded { _ in
                        motion.dragging = false
                        motion.velocity = min(max(motion.dragVelocity, -8), 8)
                        motion.lastFrame = Date()
                    }
            )
        }
    }
}

// MARK: - Splash

/// The launch screen: the AcidSolitaire logo at the top, the collection badge in the bottom-right corner.
struct SplashView: View {
    init() {}

    var body: some View {
        GeometryReader { geo in
            let u = min(geo.size.width / 640, geo.size.height / 1136)
            ZStack(alignment: .topLeading) {
                Color.black
                Image("splash_logo")
                    .resizable()
                    .frame(width: 464 * u, height: 140 * u)
                    .position(x: (geo.size.width - 640 * u) / 2 + (84 + 232) * u,
                              y: geo.size.height * 0.18 + 70 * u)
                Image("splash_collection")
                    .resizable()
                    .frame(width: 608 * u, height: 247 * u)
                    .position(x: geo.size.width - 304 * u, y: geo.size.height - 123.5 * u)
            }
        }
        .ignoresSafeArea()
    }
}
