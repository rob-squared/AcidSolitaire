import SwiftUI

@main
struct AcidSolitaireApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @StateObject private var game = GameController()
    @StateObject private var settings = AppSettings.shared
    @StateObject private var stats = StatsStore.shared
    @StateObject private var wallpaper = WallpaperManager.shared
    // Like the original, reopen straight into the last game when there is one.
    @State private var showMenu = UserDefaults.standard.data(
        forKey: GameController.storageKey(AppSettings.shared.lastKind)) == nil
    @State private var showSplash = true
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if showSplash {
                Color.black.ignoresSafeArea()      // the game opens (and its title drops in) after the splash
            } else if showMenu {
                MainMenuView { kind in
                    game.switchTo(kind)
                    withAnimation(.easeInOut(duration: 0.35)) { showMenu = false }
                }
                .transition(.opacity)
            } else {
                GameView {
                    game.save()
                    withAnimation(.easeInOut(duration: 0.35)) { showMenu = true }
                }
                .transition(.opacity)
            }

            if showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(100)
            }
        }
        .onAppear {
            // Read the win-screen facts in the background so the first win doesn't pause to parse them.
            DispatchQueue.global(qos: .utility).async { _ = FactLibrary.all.count }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) {
                withAnimation(.easeOut(duration: 0.35)) { showSplash = false }
            }
        }
        .environmentObject(game)
        .environmentObject(settings)
        .environmentObject(stats)
        .environmentObject(wallpaper)
        .statusBarHidden(showSplash || !settings.showStatusBar)
        .modifier(MacWindowSetup())
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { game.resume() } else { game.pause() }
        }
    }
}

/// On the Mac, makes sure there's always a game window. After a crash, macOS can relaunch the app with its
/// saved window thrown away and no new one made, leaving only the menu bar (File > New Window was the way out).
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if targetEnvironment(macCatalyst)
        NotificationCenter.default.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            Self.ensureWindow()
        }
        // Give a restored window time to appear before deciding there isn't one.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Self.ensureWindow() }
        #endif
        return true
    }

    #if targetEnvironment(macCatalyst)
    private static func ensureWindow() {
        guard UIApplication.shared.connectedScenes.isEmpty else { return }
        UIApplication.shared.requestSceneSessionActivation(nil, userActivity: nil, options: nil, errorHandler: nil)
    }
    #endif
}

/// On the Mac, give the window a sensible minimum size and a title.
struct MacWindowSetup: ViewModifier {
    func body(content: Content) -> some View {
        #if targetEnvironment(macCatalyst)
        content.onAppear {
            for scene in UIApplication.shared.connectedScenes {
                guard let windowScene = scene as? UIWindowScene else { continue }
                windowScene.sizeRestrictions?.minimumSize = CGSize(width: 420, height: 680)
                windowScene.title = "AcidSolitaire Collection"
            }
        }
        #else
        content
        #endif
    }
}
