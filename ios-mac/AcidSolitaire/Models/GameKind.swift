import Foundation

enum GameKind: String, Codable, CaseIterable, Identifiable {
    case solitaire, freecell, spider

    var id: String { rawValue }

    var title: String {
        switch self {
        case .solitaire: return "AcidSolitaire"
        case .freecell: return "AcidFreecell"
        case .spider: return "AcidSpider"
        }
    }

    var shortTitle: String {
        switch self {
        case .solitaire: return "Solitaire"
        case .freecell: return "Freecell"
        case .spider: return "Spider"
        }
    }

    var logoImage: String { "logo_\(rawValue)" }
    var titleTextImage: String { "title_\(rawValue)" }
    var menuTitleImage: String { "menu_title_\(rawValue)" }

    var columns: Int {
        switch self {
        case .solitaire: return 7
        case .freecell: return 8
        case .spider: return 10
        }
    }

    var foundationCount: Int { self == .spider ? 8 : 4 }

    /// Letter shown before the game number (S1234, F1234, P1234).
    var numberPrefix: String {
        switch self {
        case .solitaire: return "S"
        case .freecell: return "F"
        case .spider: return "P"
        }
    }

    var seedSalt: UInt64 {
        switch self {
        case .solitaire: return 0x51
        case .freecell: return 0xF3
        case .spider: return 0x5D
        }
    }
}

enum PileRef: Hashable, Codable {
    case stock
    case waste
    case foundation(Int)
    case tableau(Int)
    case cell(Int)
}

struct Move: Equatable {
    var from: PileRef
    var index: Int      // index of the first moving card inside the source pile
    var to: PileRef
}
