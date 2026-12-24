import SwiftUI

/// The original eight-button bar: collection, new game, restart (green), info, card finder,
/// redo (orange), undo (red), hint. Pressing a button magnifies it and floats a copy up with its name.
struct GameToolbar: View {
    var onMenu: () -> Void
    var onNewGame: () -> Void
    var onRestart: () -> Void
    var onInfo: () -> Void
    var onFinder: () -> Void
    var onUndo: () -> Void
    var onRedo: () -> Void
    var onHint: () -> Void
    var canUndo: Bool
    var canRedo: Bool
    /// Used on the win screen: every other button keeps its slot but is invisible and inactive.
    var onlyNewGame: Bool = false

    @State private var floater: Floater?

    private struct Floater: Identifiable {
        let id = UUID()
        let slot: Int
        let image: String
        let label: String
    }

    var body: some View {
        HStack(spacing: 0) {
            button(0, "btn_asc", label: "Game\nCollection", action: onMenu)
                .keyboardShortcut(.escape, modifiers: [])
                .hiddenOnWin(onlyNewGame)
            button(1, "btn_newgame", label: "New\nGame", action: onNewGame)
                .keyboardShortcut("n", modifiers: .command)
            button(2, "btn_restart", label: "Restart\nGame", action: onRestart)
                .keyboardShortcut("r", modifiers: .command)
                .hiddenOnWin(onlyNewGame)
            button(3, "btn_info", label: "Settings", action: onInfo)
                .keyboardShortcut(",", modifiers: .command)
                .hiddenOnWin(onlyNewGame)
            button(4, "btn_cardfinder", label: "Card\nFinder", action: onFinder)
                .keyboardShortcut("f", modifiers: .command)
                .hiddenOnWin(onlyNewGame)
            // Note: the original art names are swapped — "btn_redo" is the orange arrow and "btn_undo" the red one.
            button(5, "btn_redo", label: "Redo\nMove", action: onRedo).opacity(canRedo ? 1 : 0.45)
                .accessibilityValue(canRedo ? "" : "Unavailable")
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .hiddenOnWin(onlyNewGame)
            button(6, "btn_undo", label: "Undo\nMove", action: onUndo).opacity(canUndo ? 1 : 0.45)
                .accessibilityValue(canUndo ? "" : "Unavailable")
                .keyboardShortcut("z", modifiers: .command)
                .hiddenOnWin(onlyNewGame)
            button(7, "btn_hint", label: "Sparkle\nHint", action: onHint)
                .keyboardShortcut("h", modifiers: [])
                .hiddenOnWin(onlyNewGame)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .topLeading) {
            GeometryReader { geo in
                if let f = floater {
                    let slotW = (geo.size.width - 8) / 8
                    FloatingLabel(image: f.image, label: f.label)
                        .id(f.id)
                        .position(x: 4 + slotW * (CGFloat(f.slot) + 0.5), y: -30)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func button(_ slot: Int, _ image: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            floater = Floater(slot: slot, image: image, label: label)
            let id = floater?.id
            DispatchQueue.main.asyncAfter(deadline: .now() + FloatingLabel.duration) {
                if floater?.id == id { floater = nil }
            }
            action()
        } label: {
            Image(image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(maxWidth: 58, maxHeight: 58)
                .shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label.replacingOccurrences(of: "\n", with: " "))
    }
}

/// A small copy of the pressed button that rises and fades, with the button's name above it.
struct FloatingLabel: View {
    static let duration = 1.0
    let image: String
    let label: String
    @State private var up = false

    init(image: String, label: String) {
        self.image = image
        self.label = label
    }

    var body: some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.custom(acidFontName, size: 13))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 2)
                .fixedSize()
            Image(image)
                .resizable()
                .scaledToFit()
                .frame(width: 34, height: 34)
        }
        .offset(y: up ? -44 : 0)
        .opacity(up ? 0 : 1)
        .onAppear {
            withAnimation(.easeIn(duration: Self.duration)) { up = true }
        }
    }
}

/// Dock-style press: the button swells while your finger is on it.
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 1.3 : 1, anchor: .bottom)
            .zIndex(configuration.isPressed ? 1 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The game background: built-in texture, chosen photo, or album photo.
struct WallpaperBackground: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var wallpaper: WallpaperManager

    init() {}

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                content
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
            }
        }
        .animation(.easeInOut(duration: 0.6), value: wallpaper.photoImage)
        .animation(.easeInOut(duration: 0.6), value: settings.builtinWallpaper)
        // Decoration only: VoiceOver skips it (it covers the whole screen and would trap swiping).
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var content: some View {
        if settings.wallpaperMode != .builtin, let img = wallpaper.photoImage {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .id(ObjectIdentifier(img))
                .transition(.opacity)
        } else {
            builtin(BuiltinWallpaper.named(settings.builtinWallpaper))
        }
    }

    @ViewBuilder
    private func builtin(_ w: BuiltinWallpaper) -> some View {
        if w.tiled {
            Image(w.id).resizable(resizingMode: .tile)
                .id(w.id)
                .transition(.opacity)
        } else {
            Image(w.id).resizable().scaledToFill()
                .id(w.id)
                .transition(.opacity)
        }
    }
}

private extension View {
    /// Keeps the view's space in the toolbar but hides it and turns it off.
    func hiddenOnWin(_ hide: Bool) -> some View {
        self.opacity(hide ? 0 : 1)
            .allowsHitTesting(!hide)
            .disabled(hide)
            .accessibilityHidden(hide)
    }
}
