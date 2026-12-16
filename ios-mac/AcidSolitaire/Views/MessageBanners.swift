import SwiftUI

/// Plain see-through gray band with one line of white text.
struct MessageBand: View {
    let text: String

    init(text: String) {
        self.text = text
    }

    var body: some View {
        ZStack {
            Color(white: 0.3).opacity(0.55)
            Text(text)
                .id(text)
                .font(.custom("Futura-Medium", size: 30))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.75), radius: 2, y: 1)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.horizontal, 12)
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 52)
        .clipped()
        .allowsHitTesting(false)
    }
}

/// Bottom-of-board message shown when only one useful move remains.
struct OneMoveLeftBanner: View {
    init() {}

    var body: some View {
        MessageBand(text: "One Useful Move Left")
            .padding(.bottom, 6)
    }
}

/// Centered two-line message shown when the game is stuck. Pages through its lines two at a time.
struct NoMovesBanner: View {
    let lines: [String]

    @State private var page = 0
    private let timer = Timer.publish(every: 2.4, on: .main, in: .common).autoconnect()

    init(lines: [String]) {
        self.lines = lines
    }

    private var pageCount: Int { max(1, (lines.count + 1) / 2) }

    private func line(_ i: Int) -> String { i < lines.count ? lines[i] : "" }

    var body: some View {
        VStack(spacing: 2) {
            MessageBand(text: line(page * 2))
            MessageBand(text: line(page * 2 + 1))
        }
        .onReceive(timer) { _ in
            withAnimation(.easeInOut(duration: 0.5)) { page = (page + 1) % pageCount }
        }
        .allowsHitTesting(false)
    }
}
