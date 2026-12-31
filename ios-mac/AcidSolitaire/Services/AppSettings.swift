import Foundation
import Combine

enum WallpaperMode: String, CaseIterable {
    /// `folder` is a folder of pictures on the Mac (like the Windows version). Backups store it as "album",
    /// the shared format's name for a set of pictures to pick from.
    case builtin, photo, album, folder
}

struct BuiltinWallpaper: Identifiable {
    let id: String      // asset name
    let title: String
    let tiled: Bool

    static let all: [BuiltinWallpaper] = [
        .init(id: "bg_galaxy", title: "Spiral Galaxy", tiled: false),
        .init(id: "bg_ocean", title: "Ocean", tiled: false),
        .init(id: "bg_beach", title: "Beach", tiled: false),
        .init(id: "bg_felt", title: "Green Felt", tiled: false),
        .init(id: "bg_marbles", title: "Glass Marbles", tiled: false),
    ]
    static let defaultID = "bg_felt"

    /// The original four backgrounds were replaced; a saved old one becomes the closest new one.
    static func canonical(_ id: String) -> String {
        switch id {
        case "bg_starfield": return "bg_galaxy"
        case "bg_water": return "bg_ocean"
        case "bg_circuitBoard", "bg_pinstripes": return defaultID
        default: return id
        }
    }

    static func named(_ id: String) -> BuiltinWallpaper {
        let id = canonical(id)
        return all.first { $0.id == id } ?? all.first { $0.id == defaultID }!
    }
}

/// Every user setting, persisted to UserDefaults as it changes.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()

    private let defaults = UserDefaults.standard

    /// 0 = muted, 1 = full volume. Applies to every sound the app makes.
    @Published var volume: Double { didSet { save("volume", volume); SoundManager.shared.volume = Float(volume) } }
    @Published var drawCount: Int { didSet { save("drawCount", drawCount) } }
    @Published var spiderSuits: Int { didSet { save("spiderSuits", spiderSuits) } }
    @Published var cardStyle: CardStyle { didSet { save("cardStyle", cardStyle.rawValue) } }
    @Published var cardBack: CardBack { didSet { save("cardBack", cardBack.rawValue) } }
    @Published var tapToMove: Bool { didSet { save("tapToMove", tapToMove) } }
    @Published var autoMoveToFoundation: Bool { didSet { save("autoMoveToFoundation", autoMoveToFoundation) } }
    @Published var wallpaperMode: WallpaperMode { didSet { save("wallpaperMode", wallpaperMode.rawValue) } }
    @Published var builtinWallpaper: String { didSet { save("builtinWallpaper", builtinWallpaper) } }
    @Published var albumIdentifier: String { didSet { save("albumIdentifier", albumIdentifier) } }
    @Published var albumTitle: String { didSet { save("albumTitle", albumTitle) } }
    /// Mac: the chosen pictures folder, its name, and a security-scoped bookmark that keeps the sandboxed app's
    /// permission to read it after a relaunch.
    @Published var folderPath: String { didSet { save("folderPath", folderPath) } }
    @Published var folderTitle: String { didSet { save("folderTitle", folderTitle) } }
    var folderBookmark: Data? {
        get { defaults.data(forKey: "folderBookmark") }
        set { defaults.set(newValue, forKey: "folderBookmark") }
    }
    @Published var randomWallpaperOnWin: Bool { didSet { save("randomWallpaperOnWin", randomWallpaperOnWin) } }
    @Published var lastKind: GameKind { didSet { save("lastKind", lastKind.rawValue) } }
    /// iPhone/iPad: show the system status bar (time, battery) above the game, like the original.
    @Published var showStatusBar: Bool { didSet { save("showStatusBar", showStatusBar) } }
    /// iPhone: a light tap you can feel when you touch a card.
    @Published var haptics: Bool { didSet { save("haptics", haptics) } }

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "volume": 0.8,
            "drawCount": 1,
            "spiderSuits": 1,
            "cardStyle": CardStyle.standard.rawValue,
            "cardBack": CardBack.blue.rawValue,
            "tapToMove": true,
            "autoMoveToFoundation": true,
            "wallpaperMode": WallpaperMode.builtin.rawValue,
            "builtinWallpaper": BuiltinWallpaper.defaultID,
            "albumIdentifier": "",
            "albumTitle": "",
            "folderPath": "",
            "folderTitle": "",
            "randomWallpaperOnWin": false,
            "lastKind": GameKind.solitaire.rawValue,
            "showStatusBar": true,
            "haptics": true,
        ])
        volume = d.double(forKey: "volume")
        drawCount = d.integer(forKey: "drawCount")
        spiderSuits = d.integer(forKey: "spiderSuits")
        cardStyle = CardStyle(rawValue: d.string(forKey: "cardStyle") ?? "") ?? .standard
        cardBack = CardBack(rawValue: d.string(forKey: "cardBack") ?? "") ?? .blue
        tapToMove = d.bool(forKey: "tapToMove")
        autoMoveToFoundation = d.bool(forKey: "autoMoveToFoundation")
        wallpaperMode = WallpaperMode(rawValue: d.string(forKey: "wallpaperMode") ?? "") ?? .builtin
        builtinWallpaper = BuiltinWallpaper.canonical(d.string(forKey: "builtinWallpaper") ?? BuiltinWallpaper.defaultID)
        albumIdentifier = d.string(forKey: "albumIdentifier") ?? ""
        albumTitle = d.string(forKey: "albumTitle") ?? ""
        folderPath = d.string(forKey: "folderPath") ?? ""
        folderTitle = d.string(forKey: "folderTitle") ?? ""
        randomWallpaperOnWin = d.bool(forKey: "randomWallpaperOnWin")
        lastKind = GameKind(rawValue: d.string(forKey: "lastKind") ?? "") ?? .solitaire
        showStatusBar = d.bool(forKey: "showStatusBar")
        haptics = d.bool(forKey: "haptics")
        SoundManager.shared.volume = Float(volume)
    }

    private func save(_ key: String, _ value: Any) {
        defaults.set(value, forKey: key)
    }

    // MARK: - Backup support

    func exportValues() -> [String: String] {
        [
            "volume": String(volume),
            "drawCount": String(drawCount),
            "spiderSuits": String(spiderSuits),
            "cardStyle": cardStyle.rawValue,
            "cardBack": cardBack.rawValue,
            "tapToMove": String(tapToMove),
            "autoMoveToFoundation": String(autoMoveToFoundation),
            "wallpaperMode": wallpaperMode == .folder ? WallpaperMode.album.rawValue : wallpaperMode.rawValue,
            "builtinWallpaper": builtinWallpaper,
            "albumIdentifier": wallpaperMode == .folder ? folderPath : albumIdentifier,
            "albumTitle": wallpaperMode == .folder ? folderTitle : albumTitle,
            "randomWallpaperOnWin": String(randomWallpaperOnWin),
            "lastKind": lastKind.rawValue,
            "showStatusBar": String(showStatusBar),
            "haptics": String(haptics),
        ]
    }

    func importValues(_ v: [String: String]) {
        if let x = v["volume"].flatMap(Double.init) { volume = min(max(x, 0), 1) }
        if let x = v["drawCount"].flatMap(Int.init), [1, 3].contains(x) { drawCount = x }
        if let x = v["spiderSuits"].flatMap(Int.init), [1, 2, 4].contains(x) { spiderSuits = x }
        if let x = v["cardStyle"].flatMap(CardStyle.init(rawValue:)) { cardStyle = x }
        if let x = v["cardBack"].flatMap(CardBack.init(rawValue:)) { cardBack = x }
        if let x = v["tapToMove"].flatMap(Bool.init) { tapToMove = x }
        if let x = v["autoMoveToFoundation"].flatMap(Bool.init) { autoMoveToFoundation = x }
        if let x = v["wallpaperMode"].flatMap(WallpaperMode.init(rawValue:)) { wallpaperMode = x }
        if let x = v["builtinWallpaper"] { builtinWallpaper = BuiltinWallpaper.canonical(x) }
        if let x = v["albumIdentifier"] { albumIdentifier = x }
        if let x = v["albumTitle"] { albumTitle = x }
        if let x = v["randomWallpaperOnWin"].flatMap(Bool.init) { randomWallpaperOnWin = x }
        if let x = v["lastKind"].flatMap(GameKind.init(rawValue:)) { lastKind = x }
        if let x = v["showStatusBar"].flatMap(Bool.init) { showStatusBar = x }
        if let x = v["haptics"].flatMap(Bool.init) { haptics = x }
    }
}
