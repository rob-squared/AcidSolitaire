import SwiftUI

struct CardPlacement: Identifiable {
    let card: Card
    let pile: PileRef
    let index: Int
    let frame: CGRect
    let z: Double
    var id: Int { card.id }
}

/// Works out where every slot and card sits for a given screen size.
struct BoardLayout {
    let kind: GameKind
    let size: CGSize
    let cardW: CGFloat
    let cardH: CGFloat
    let gap: CGFloat
    let originX: CGFloat
    let topY: CGFloat
    let tableauY: CGFloat

    init(kind: GameKind, size: CGSize, topInset: CGFloat) {
        self.kind = kind
        self.size = size
        let n = CGFloat(kind.columns)
        let margin: CGFloat = 4
        gap = max(2, size.width * 0.008)
        var w = (size.width - 2 * margin - (n - 1) * gap) / n
        // Keep cards from getting huge on iPad, and short enough to fit in landscape.
        w = min(w, 120, (size.height - topInset) / 5.2 * 0.72)
        cardW = max(w, 10)
        cardH = cardW * 100 / 72
        let total = n * cardW + (n - 1) * gap
        originX = (size.width - total) / 2
        topY = topInset
        tableauY = topInset + cardH + gap * 3
    }

    func columnX(_ i: Int) -> CGFloat { originX + CGFloat(i) * (cardW + gap) }

    func cardRect(column: Int, y: CGFloat) -> CGRect {
        CGRect(x: columnX(column), y: y, width: cardW, height: cardH)
    }

    func slotRect(_ p: PileRef) -> CGRect {
        switch (kind, p) {
        case (.solitaire, .foundation(let i)): return cardRect(column: i, y: topY)
        case (.solitaire, .waste): return cardRect(column: 5, y: topY)
        case (.solitaire, .stock): return cardRect(column: 6, y: topY)
        case (.freecell, .cell(let i)): return cardRect(column: i, y: topY)
        case (.freecell, .foundation(let i)): return cardRect(column: 4 + i, y: topY)
        case (.spider, .foundation(let i)): return cardRect(column: i, y: topY)
        case (.spider, .stock): return cardRect(column: 9, y: topY)
        case (_, .tableau(let i)): return cardRect(column: i, y: tableauY)
        default: return .zero
        }
    }

    /// Generous drop area for a pile: whole column for tableau piles.
    func dropRect(_ p: PileRef, board: Board) -> CGRect {
        switch p {
        case .tableau(let i):
            let offsets = tableauOffsets(board.tableau[i])
            let bottom = tableauY + (offsets.last ?? 0) + cardH
            return CGRect(x: columnX(i) - gap / 2, y: tableauY - gap, width: cardW + gap, height: max(bottom, tableauY + cardH) - tableauY + cardH * 0.5)
        default:
            return slotRect(p).insetBy(dx: -gap / 2, dy: -gap)
        }
    }

    /// Vertical offset of each card in a tableau column, squeezed to fit the screen.
    func tableauOffsets(_ cards: [Card]) -> [CGFloat] {
        guard !cards.isEmpty else { return [] }
        let downStep = cardH * 0.13
        let upStep = cardH * (kind == .spider ? 0.26 : 0.30)
        var steps: [CGFloat] = []
        for i in 0..<(cards.count - 1) { steps.append(cards[i].faceUp ? upStep : downStep) }
        let needed = steps.reduce(0, +)
        let available = size.height - tableauY - cardH - 6
        let factor = (needed > available && needed > 0) ? max(available / needed, 0.12) : 1
        var y: CGFloat = 0
        var out: [CGFloat] = [0]
        for s in steps {
            y += s * factor
            out.append(y)
        }
        return out
    }

    func placements(for board: Board) -> [CardPlacement] {
        var out: [CardPlacement] = []

        let stockRect = slotRect(.stock)
        for (i, c) in board.stock.enumerated() {
            out.append(CardPlacement(card: c, pile: .stock, index: i, frame: stockRect, z: Double(i)))
        }

        let wasteRect = slotRect(.waste)
        let fanCount = board.drawCount > 1 ? min(3, board.waste.count) : 1
        for (i, c) in board.waste.enumerated() {
            var r = wasteRect
            let fromTop = board.waste.count - 1 - i
            if fromTop < fanCount { r.origin.x -= CGFloat(fromTop) * cardW * 0.32 }
            out.append(CardPlacement(card: c, pile: .waste, index: i, frame: r, z: 300 + Double(i)))
        }

        for (f, pile) in board.foundations.enumerated() {
            let r = slotRect(.foundation(f))
            for (i, c) in pile.enumerated() {
                out.append(CardPlacement(card: c, pile: .foundation(f), index: i, frame: r, z: 600 + Double(i)))
            }
        }

        for (ci, cell) in board.cells.enumerated() {
            if let c = cell {
                out.append(CardPlacement(card: c, pile: .cell(ci), index: 0, frame: slotRect(.cell(ci)), z: 900))
            }
        }

        for (col, pile) in board.tableau.enumerated() {
            let offsets = tableauOffsets(pile)
            for (i, c) in pile.enumerated() {
                let r = cardRect(column: col, y: tableauY + offsets[i])
                out.append(CardPlacement(card: c, pile: .tableau(col), index: i, frame: r, z: 100 + Double(i)))
            }
        }
        return out
    }

    /// Piles the player might be aiming at, best overlap first.
    func dropCandidates(for draggedFrame: CGRect, board: Board) -> [PileRef] {
        var scored: [(PileRef, CGFloat)] = []
        var piles: [PileRef] = board.foundations.indices.map { .foundation($0) }
        piles += board.tableau.indices.map { .tableau($0) }
        piles += board.cells.indices.map { .cell($0) }
        let center = CGPoint(x: draggedFrame.midX, y: draggedFrame.midY)
        for p in piles {
            let r = dropRect(p, board: board)
            let overlap = r.intersection(draggedFrame)
            guard !overlap.isNull else { continue }
            var score = overlap.width * overlap.height
            if r.contains(center) { score += cardW * cardH }
            if score > cardW * cardH * 0.08 { scored.append((p, score)) }
        }
        return scored.sorted { $0.1 > $1.1 }.map(\.0)
    }
}
