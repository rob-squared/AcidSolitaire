import SwiftUI
import UIKit

// SCREEN READER SUPPORT (Dec 2026): VoiceOver (and Voice Control / Switch Control) can play the game.
// Each pile is one accessibility element with a spoken description. Double-tap makes the best move for that
// pile (like Tap to Move); swipe up or down for every other legal move ("Move 7 of Spades to Column 4").
// Moves, deals, undo, hints, Card Finder results, the out-of-moves messages and wins are announced.
// None of this draws anything or changes touch handling; it only matters when a screen reader is on.
// The same design is used on Android (BoardAccessibility.kt).

extension Suit {
    var spokenName: String {
        switch self {
        case .clubs: return "Clubs"
        case .diamonds: return "Diamonds"
        case .hearts: return "Hearts"
        case .spades: return "Spades"
        }
    }
}

extension Card {
    var spokenRank: String {
        switch rank {
        case 1: return "Ace"
        case 11: return "Jack"
        case 12: return "Queen"
        case 13: return "King"
        default: return "\(rank)"
        }
    }
    /// "Queen of Hearts"
    var spokenName: String { "\(spokenRank) of \(suit.spokenName)" }
}

extension Board {
    func spokenName(_ p: PileRef) -> String {
        switch p {
        case .stock: return "Deck"
        case .waste: return "Waste pile"
        case .foundation(let i): return "Foundation \(i + 1)"
        case .tableau(let i): return "Column \(i + 1)"
        case .cell(let i): return "Free cell \(i + 1)"
        }
    }

    /// What a screen reader says for a pile, e.g. "Column 3. 6 of Hearts on top, then 7 of Spades. 2 face down."
    func spokenDescription(_ p: PileRef) -> String {
        let name = spokenName(p)
        let cards = pile(p)
        switch p {
        case .stock:
            if kind == .spider {
                let deals = stock.count / max(1, tableau.count)
                return stock.isEmpty ? "\(name), empty" : "\(name), \(deals) \(deals == 1 ? "deal" : "deals") left"
            }
            if stock.isEmpty { return waste.isEmpty ? "\(name), empty" : "\(name), empty. The waste pile can be turned back over." }
            return "\(name), \(stock.count) \(stock.count == 1 ? "card" : "cards")"
        case .waste:
            guard let top = cards.last else { return "\(name), empty" }
            return "\(name), \(top.spokenName) on top, \(cards.count) \(cards.count == 1 ? "card" : "cards")"
        case .cell:
            guard let c = cards.first else { return "\(name), empty" }
            return "\(name), \(c.spokenName)"
        case .foundation:
            guard let first = cards.first, let top = cards.last else { return "\(name), empty" }
            if kind == .spider { return "\(name), completed run of \(first.suit.spokenName)" }
            return cards.count == 1 ? "\(name), Ace of \(first.suit.spokenName)"
                                    : "\(name), \(first.suit.spokenName), Ace to \(top.spokenRank)"
        case .tableau:
            if cards.isEmpty { return "\(name), empty" }
            // Top (playable) card first, then the face-up cards under it, then how many are face down.
            let down = cards.filter { !$0.faceUp }.count
            let up = cards.filter(\.faceUp).reversed().map(\.spokenName)
            guard let first = up.first else { return "\(name). \(down) face down" }
            var text = "\(name). \(first) on top"
            if up.count > 1 { text += ", then " + up.dropFirst().joined(separator: ", ") }
            if down > 0 { text += ". \(down) face down" }
            return text
        }
    }

    /// Every move a player can make from this pile (cards can also come back off a foundation).
    func accessibleMoves(from p: PileRef) -> [Move] {
        var moves = allMoves().filter { $0.from == p }
        if case .foundation = p, kind != .spider, let last = pile(p).indices.last {
            for i in tableau.indices {
                let m = Move(from: p, index: last, to: .tableau(i))
                if canApply(m) { moves.append(m) }
            }
            for i in cells.indices {
                let m = Move(from: p, index: last, to: .cell(i))
                if canApply(m) { moves.append(m) }
            }
        }
        // Best moves first, so the list starts with the most useful ones. One empty free cell or empty column
        // is enough to offer; the others would be the same move.
        var seen = Set<String>()
        return moves.sorted { hintScore($0) > hintScore($1) }.filter { m in
            let emptyDest: String?
            switch m.to {
            case .cell: emptyDest = "cell"
            case .tableau: emptyDest = pile(m.to).isEmpty ? "column" : nil
            default: emptyDest = nil
            }
            guard let d = emptyDest else { return true }
            return seen.insert("\(m.index)-\(d)").inserted
        }
    }

    /// "7 of Spades to Column 4, onto 8 of Hearts" (describe before the move is made).
    func describe(_ m: Move) -> String {
        let src = pile(m.from)
        guard m.index < src.count else { return "" }
        let card = src[m.index]
        let extra = src.count - m.index - 1
        var what = card.spokenName
        if extra > 0 { what += extra == 1 ? " and the card on it" : " and the \(extra) cards on it" }
        var whereTo = spokenName(m.to)
        if case .foundation = m.to { whereTo = "the foundation" }
        if case .tableau = m.to, let top = pile(m.to).last { whereTo += ", onto \(top.spokenName)" }
        if case .tableau = m.to, pile(m.to).isEmpty { whereTo += ", which was empty" }
        return "\(what) to \(whereTo)"
    }

    /// Where a card is, for Card Finder: "in Column 3, face down".
    func spokenLocation(of cardID: Int) -> String {
        guard let loc = location(of: cardID) else { return "not found" }
        let card = pile(loc.pile)[loc.index]
        switch loc.pile {
        case .stock: return "in the deck"
        case .waste: return loc.index == waste.count - 1 ? "on top of the waste pile" : "in the waste pile"
        case .foundation: return "on a foundation"
        case .cell(let i): return "in free cell \(i + 1)"
        case .tableau(let i):
            let col = tableau[i]
            if loc.index == col.count - 1 { return "on top of Column \(i + 1)" }
            return "in Column \(i + 1)" + (card.faceUp ? ", face up" : ", face down")
        }
    }

    /// Cards that were turned face up by the last change, and Spider runs that were completed.
    func spokenChanges(since before: Board) -> String {
        var notes: [String] = []
        let wasUp = Set(before.tableau.joined().filter(\.faceUp).map(\.id))
        for col in tableau {
            if let top = col.last, top.faceUp, !wasUp.contains(top.id),
               before.tableau.joined().contains(where: { $0.id == top.id }) {
                notes.append("\(top.spokenName) turned over")
            }
        }
        if kind == .spider {
            let done = foundations.filter { !$0.isEmpty }.count - before.foundations.filter { !$0.isEmpty }.count
            if done > 0 { notes.append(done == 1 ? "Run completed" : "\(done) runs completed") }
        }
        return notes.joined(separator: ". ")
    }
}

/// Speaks a message through VoiceOver (queued, so it doesn't cut off what VoiceOver is saying).
/// Does nothing when VoiceOver is off.
enum Speech {
    static var isOn: Bool { UIAccessibility.isVoiceOverRunning }

    static func say(_ text: String) {
        guard isOn, !text.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            UIAccessibility.post(notification: .announcement,
                                 argument: NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true]))
        }
    }
}

/// The board's accessibility elements, one per pile. GameView passes this to `accessibilityChildren`, so it is
/// never drawn and never receives touches: the board looks and plays exactly the same for everyone else.
struct BoardAccessibilityLayer: View {
    @ObservedObject var game: GameController
    let layout: BoardLayout

    init(game: GameController, layout: BoardLayout) {
        self.game = game
        self.layout = layout
    }

    var body: some View {
        let b = game.board
        ZStack(alignment: .topLeading) {
            ForEach(Array(piles(b).enumerated()), id: \.offset) { order, p in
                let r = rect(for: p, board: b)
                Color.clear
                    .frame(width: max(1, r.width), height: max(1, r.height))
                    .position(x: r.midX, y: r.midY)
                    .accessibilityElement()
                    .accessibilityLabel(b.spokenDescription(p))
                    .accessibilityHint(hint(for: p, board: b))
                    .accessibilityAddTraits(.isButton)
                    .accessibilitySortPriority(Double(1000 - order))
                    .accessibilityAction { game.accessibilityPlay(p) }
                    .accessibilityActions {
                        ForEach(Array(b.accessibleMoves(from: p).enumerated()), id: \.offset) { _, m in
                            Button("Move " + b.describe(m)) { game.accessibilityMove(m) }
                        }
                    }
            }
        }
    }

    /// Reading order: deck, waste pile, free cells, foundations, then the columns left to right.
    private func piles(_ b: Board) -> [PileRef] {
        var list: [PileRef] = []
        if b.kind != .freecell { list.append(.stock) }
        if b.kind == .solitaire { list.append(.waste) }
        list += b.cells.indices.map { PileRef.cell($0) }
        list += b.foundations.indices.map { PileRef.foundation($0) }
        list += b.tableau.indices.map { PileRef.tableau($0) }
        return list
    }

    private func rect(for p: PileRef, board b: Board) -> CGRect {
        if case .tableau(let i) = p, let last = layout.tableauOffsets(b.tableau[i]).last {
            return layout.slotRect(p).union(layout.cardRect(column: i, y: layout.tableauY + last))
        }
        return layout.slotRect(p)
    }

    private func hint(for p: PileRef, board b: Board) -> String {
        switch p {
        case .stock:
            if b.kind == .spider { return b.stock.isEmpty ? "" : "Double-tap to deal a new row." }
            if b.stock.isEmpty { return b.waste.isEmpty ? "" : "Double-tap to turn the waste pile back over." }
            return b.drawCount == 3 ? "Double-tap to turn over 3 cards." : "Double-tap to turn over a card."
        case .foundation:
            return b.accessibleMoves(from: p).isEmpty ? "" : "Swipe up or down to move the top card back."
        default:
            return b.accessibleMoves(from: p).isEmpty ? "No moves right now." : "Double-tap for the best move. Swipe up or down for other moves."
        }
    }
}
