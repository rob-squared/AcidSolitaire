import Foundation

enum Suit: Int, Codable, CaseIterable {
    case clubs, diamonds, hearts, spades

    var isRed: Bool { self == .diamonds || self == .hearts }

    /// Name used in the card image files (e.g. "def_hearts12").
    var imageName: String {
        switch self {
        case .clubs: return "clubs"
        case .diamonds: return "diamonds"
        case .hearts: return "hearts"
        case .spades: return "spades"
        }
    }

    var symbol: String {
        switch self {
        case .clubs: return "♣"
        case .diamonds: return "♦"
        case .hearts: return "♥"
        case .spades: return "♠"
        }
    }
}

struct Card: Codable, Hashable, Identifiable {
    let id: Int
    let suit: Suit
    let rank: Int          // 1 (Ace) ... 13 (King)
    var faceUp: Bool

    var isRed: Bool { suit.isRed }

    var rankName: String {
        switch rank {
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return "\(rank)"
        }
    }

    func imageName(style: CardStyle) -> String {
        "\(style.prefix)_\(suit.imageName)\(rank)"
    }
}

/// The picture on the back of the cards (Settings › Cards). Blue is the original.
enum CardBack: String, Codable, CaseIterable, Identifiable {
    case blue, saturn, starfield, crab, pickle

    var id: String { rawValue }
    var imageName: String { self == .blue ? "card_back" : "cardback_\(rawValue)" }
    var title: String {
        switch self {
        case .blue: return "Blue"
        case .saturn: return "Saturn"
        case .starfield: return "Starfield"
        case .crab: return "Crab"
        case .pickle: return "Pickle"
        }
    }
}

enum CardStyle: String, Codable, CaseIterable, Identifiable {
    case standard = "default"
    case simple = "simple"

    var id: String { rawValue }
    var prefix: String { self == .standard ? "def" : "smp" }
    var title: String { self == .standard ? "Classic" : "Simple" }
}

/// Deterministic random generator so a game number always deals the same layout.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
