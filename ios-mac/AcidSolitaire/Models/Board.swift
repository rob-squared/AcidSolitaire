import Foundation

extension PileRef {
    var isFoundation: Bool { if case .foundation = self { return true }; return false }
    var isTableau: Bool { if case .tableau = self { return true }; return false }
    var isCell: Bool { if case .cell = self { return true }; return false }
}

/// The complete state of one deal. A value type so undo/redo is just a stack of copies.
struct Board: Codable, Equatable {
    var kind: GameKind
    var gameNumber: Int
    var drawCount: Int
    var spiderSuits: Int

    var stock: [Card] = []
    var waste: [Card] = []
    var foundations: [[Card]] = []
    var tableau: [[Card]] = []
    var cells: [Card?] = []

    var moveCount = 0
    var hintsUsed = 0
    var elapsed: Double = 0
    var started = false
    var finished = false

    /// Cards the player dragged off a foundation. Auto-move leaves these alone
    /// until the player puts them back on a foundation themselves.
    var noAutoMove: Set<Int> = []

    // MARK: - Dealing

    init(kind: GameKind, gameNumber: Int, drawCount: Int = 1, spiderSuits: Int = 1) {
        self.kind = kind
        self.gameNumber = gameNumber
        self.drawCount = drawCount
        self.spiderSuits = spiderSuits

        var rng = SeededGenerator(seed: UInt64(truncatingIfNeeded: gameNumber) &* 1_000_003 &+ kind.seedSalt)
        var deck: [Card] = []
        var nextID = 0

        if kind == .spider {
            let suits: [Suit]
            switch spiderSuits {
            case 4: suits = [.clubs, .diamonds, .hearts, .spades]
            case 2: suits = [.spades, .hearts]
            default: suits = [.spades]
            }
            for _ in 0..<(8 / suits.count) {
                for s in suits {
                    for r in 1...13 {
                        deck.append(Card(id: nextID, suit: s, rank: r, faceUp: false))
                        nextID += 1
                    }
                }
            }
        } else {
            for s in Suit.allCases {
                for r in 1...13 {
                    deck.append(Card(id: nextID, suit: s, rank: r, faceUp: false))
                    nextID += 1
                }
            }
        }

        // Fisher–Yates with our own generator so deals never change between iOS versions.
        if deck.count > 1 {
            for i in stride(from: deck.count - 1, to: 0, by: -1) {
                let j = Int(rng.next() % UInt64(i + 1))
                deck.swapAt(i, j)
            }
        }

        foundations = Array(repeating: [], count: kind.foundationCount)
        tableau = Array(repeating: [], count: kind.columns)

        switch kind {
        case .solitaire:
            var idx = 0
            for col in 0..<7 {
                for row in 0...col {
                    var c = deck[idx]
                    c.faceUp = (row == col)
                    tableau[col].append(c)
                    idx += 1
                }
            }
            stock = Array(deck[idx...])
        case .freecell:
            cells = Array(repeating: nil, count: 4)
            for (i, card) in deck.enumerated() {
                var c = card
                c.faceUp = true
                tableau[i % 8].append(c)
            }
        case .spider:
            for i in 0..<54 {
                tableau[i % 10].append(deck[i])
            }
            stock = Array(deck[54...])
            normalize()
        }
    }

    // MARK: - Pile access

    func pile(_ p: PileRef) -> [Card] {
        switch p {
        case .stock: return stock
        case .waste: return waste
        case .foundation(let i): return foundations[i]
        case .tableau(let i): return tableau[i]
        case .cell(let i):
            if let c = cells[i] { return [c] }
            return []
        }
    }

    mutating func setPile(_ p: PileRef, _ cards: [Card]) {
        switch p {
        case .stock: stock = cards
        case .waste: waste = cards
        case .foundation(let i): foundations[i] = cards
        case .tableau(let i): tableau[i] = cards
        case .cell(let i): cells[i] = cards.first
        }
    }

    var allPiles: [PileRef] {
        var out: [PileRef] = [.stock, .waste]
        out += foundations.indices.map { PileRef.foundation($0) }
        out += tableau.indices.map { PileRef.tableau($0) }
        out += cells.indices.map { PileRef.cell($0) }
        return out
    }

    func location(of cardID: Int) -> (pile: PileRef, index: Int)? {
        for p in allPiles {
            if let i = pile(p).firstIndex(where: { $0.id == cardID }) { return (p, i) }
        }
        return nil
    }

    var allCards: [Card] {
        stock + waste + foundations.flatMap { $0 } + tableau.flatMap { $0 } + cells.compactMap { $0 }
    }

    // MARK: - Rules

    func isValidSequence(_ run: [Card]) -> Bool {
        guard run.count > 1 else { return true }
        for i in 1..<run.count {
            let a = run[i - 1], b = run[i]
            if b.rank != a.rank - 1 { return false }
            if kind == .spider {
                if a.suit != b.suit { return false }
            } else if a.isRed == b.isRed {
                return false
            }
        }
        return true
    }

    /// The cards that would move if the player grabbed `index` in pile `p`, or nil if they can't be picked up.
    func movableRun(from p: PileRef, index: Int) -> [Card]? {
        let cards = pile(p)
        guard index >= 0, index < cards.count else { return nil }
        switch p {
        case .stock:
            return nil
        case .waste, .cell:
            return index == cards.count - 1 ? [cards[index]] : nil
        case .foundation:
            guard kind != .spider, index == cards.count - 1 else { return nil }
            return [cards[index]]
        case .tableau:
            let run = Array(cards[index...])
            guard run.allSatisfy({ $0.faceUp }), isValidSequence(run) else { return nil }
            return run
        }
    }

    func maxFreecellRun(toEmptyColumn: Bool) -> Int {
        let freeCells = cells.filter { $0 == nil }.count
        var emptyCols = tableau.filter { $0.isEmpty }.count
        if toEmptyColumn { emptyCols -= 1 }
        return (freeCells + 1) * (1 << max(0, emptyCols))
    }

    func canPlace(_ run: [Card], on dest: PileRef, from source: PileRef) -> Bool {
        guard let first = run.first, dest != source else { return false }
        let target = pile(dest)
        switch dest {
        case .stock, .waste:
            return false
        case .cell(let i):
            return kind == .freecell && run.count == 1 && cells[i] == nil
        case .foundation:
            guard kind != .spider, run.count == 1 else { return false }
            if let top = target.last {
                return top.suit == first.suit && first.rank == top.rank + 1
            }
            return first.rank == 1
        case .tableau:
            if let top = target.last {
                guard top.faceUp, first.rank == top.rank - 1 else { return false }
                if kind != .spider && top.isRed == first.isRed { return false }
            } else if kind == .solitaire && first.rank != 13 {
                return false
            }
            if kind == .freecell {
                return run.count <= maxFreecellRun(toEmptyColumn: target.isEmpty)
            }
            return true
        }
    }

    func canApply(_ move: Move) -> Bool {
        guard let run = movableRun(from: move.from, index: move.index) else { return false }
        return canPlace(run, on: move.to, from: move.from)
    }

    @discardableResult
    mutating func apply(_ move: Move) -> Bool {
        guard let run = movableRun(from: move.from, index: move.index),
              canPlace(run, on: move.to, from: move.from) else { return false }
        var src = pile(move.from)
        src.removeSubrange(move.index...)
        setPile(move.from, src)
        var dst = pile(move.to)
        dst.append(contentsOf: run)
        setPile(move.to, dst)

        if move.from.isFoundation { noAutoMove.insert(run[0].id) }
        if move.to.isFoundation { noAutoMove.remove(run[0].id) }

        moveCount += 1
        started = true
        normalize()
        return true
    }

    enum StockResult { case dealt, recycled, blocked, nothing }

    mutating func tapStock() -> StockResult {
        switch kind {
        case .solitaire:
            if stock.isEmpty {
                guard !waste.isEmpty else { return .nothing }
                stock = waste.reversed().map { card in
                    var flipped = card
                    flipped.faceUp = false
                    return flipped
                }
                waste = []
                moveCount += 1
                started = true
                return .recycled
            }
            for _ in 0..<min(drawCount, stock.count) {
                var c = stock.removeLast()
                c.faceUp = true
                waste.append(c)
            }
            moveCount += 1
            started = true
            return .dealt
        case .spider:
            guard !stock.isEmpty else { return .nothing }
            guard !tableau.contains(where: { $0.isEmpty }) else { return .blocked }
            for i in tableau.indices where !stock.isEmpty {
                var c = stock.removeLast()
                c.faceUp = true
                tableau[i].append(c)
            }
            moveCount += 1
            started = true
            normalize()
            return .dealt
        case .freecell:
            return .nothing
        }
    }

    /// Flips exposed cards and, in Spider, clears completed King-to-Ace runs.
    mutating func normalize() {
        flipTops()
        guard kind == .spider else { return }
        var found = true
        while found {
            found = false
            for i in tableau.indices where tableau[i].count >= 13 {
                let run = Array(tableau[i].suffix(13))
                guard run[0].rank == 13, run.allSatisfy({ $0.faceUp }), isValidSequence(run),
                      let slot = foundations.firstIndex(where: { $0.isEmpty }) else { continue }
                foundations[slot] = Array(run.reversed())
                tableau[i].removeLast(13)
                flipTops()
                found = true
            }
        }
    }

    private mutating func flipTops() {
        for i in tableau.indices {
            if let last = tableau[i].last, !last.faceUp {
                tableau[i][tableau[i].count - 1].faceUp = true
            }
        }
    }

    var isWon: Bool { foundations.allSatisfy { $0.count == 13 } }

    // MARK: - Auto-move

    func foundationTop(for suit: Suit) -> Int {
        foundations.first(where: { $0.first?.suit == suit })?.count ?? 0
    }

    func isSafeToAutoMove(_ c: Card) -> Bool {
        if c.rank <= 2 { return true }
        return Suit.allCases.filter { $0.isRed != c.isRed }.allSatisfy { foundationTop(for: $0) >= c.rank - 1 }
    }

    func foundationTarget(for card: Card, from source: PileRef) -> PileRef? {
        for i in foundations.indices where canPlace([card], on: .foundation(i), from: source) {
            return .foundation(i)
        }
        return nil
    }

    var canAutoFinish: Bool {
        switch kind {
        case .solitaire:
            // AUTO-FINISH WITH DECK (Dec 2026): Solitaire now finishes by itself as soon as no face-down cards are left
            // in the columns, even with cards still in the deck/waste. To undo, add back `stock.isEmpty && waste.isEmpty &&`
            // here, restore the plain noAutoMove check in nextAutoMove, and drop autoFlip/wantsAutoFlip (+ their use in
            // GameController.runAutoMoves).
            return tableau.allSatisfy { $0.allSatisfy { $0.faceUp } }
        case .freecell:
            return tableau.allSatisfy { col in zip(col, col.dropFirst()).allSatisfy { $0.rank > $1.rank } }
        case .spider:
            return false
        }
    }

    /// Next card that should fly to a foundation by itself, skipping cards the player pulled off a foundation.
    func nextAutoMove() -> Move? {
        guard kind != .spider else { return nil }
        let finishing = canAutoFinish
        var sources: [PileRef] = []
        if kind == .solitaire { sources.append(.waste) }
        sources += cells.indices.map { PileRef.cell($0) }
        sources += tableau.indices.map { PileRef.tableau($0) }

        var best: (move: Move, rank: Int)?
        for s in sources {
            let cards = pile(s)
            // While finishing, cards the player dragged back down off a top stack go back up too (AUTO-FINISH WITH DECK).
            guard let c = cards.last, c.faceUp, finishing || !noAutoMove.contains(c.id) else { continue }
            guard finishing || isSafeToAutoMove(c) else { continue }
            guard let dest = foundationTarget(for: c, from: s) else { continue }
            let m = Move(from: s, index: cards.count - 1, to: dest)
            if !finishing { return m }
            if best == nil || c.rank < best!.rank { best = (m, c.rank) }
        }
        return best?.move
    }

    /// AUTO-FINISH WITH DECK: while Solitaire is finishing itself, is there deck/waste left to turn over?
    var wantsAutoFlip: Bool {
        kind == .solitaire && canAutoFinish && !(stock.isEmpty && waste.isEmpty)
    }

    /// AUTO-FINISH WITH DECK: turns one deck card over (one at a time, whatever the draw setting, so every card
    /// comes up), or turns the waste back into the deck when the deck is empty. Not counted as a move.
    mutating func autoFlip() -> Bool {
        guard wantsAutoFlip else { return false }
        if var c = stock.popLast() {
            c.faceUp = true
            waste.append(c)
            return true
        }
        stock = waste.reversed().map { card in
            var flipped = card
            flipped.faceUp = false
            return flipped
        }
        waste = []
        return true
    }

    // MARK: - Tap to move ("Intellimove")

    func smartMove(from s: PileRef, index: Int) -> Move? {
        guard let run = movableRun(from: s, index: index) else { return nil }

        if run.count == 1, kind != .spider, !s.isFoundation,
           let f = foundationTarget(for: run[0], from: s) {
            return Move(from: s, index: index, to: f)
        }

        var best: (move: Move, score: Int)?
        for i in tableau.indices {
            let d = PileRef.tableau(i)
            guard canPlace(run, on: d, from: s) else { continue }
            if tableau[i].isEmpty, s.isTableau, index == 0 { continue } // whole column to empty column is pointless
            var score = tableau[i].isEmpty ? 1 : 10
            if kind == .spider, let top = tableau[i].last, top.suit == run[0].suit { score += 10 }
            if best == nil || score > best!.score { best = (Move(from: s, index: index, to: d), score) }
        }
        if let best { return best.move }

        if kind == .freecell, run.count == 1, !s.isCell,
           let free = cells.firstIndex(where: { $0 == nil }) {
            return Move(from: s, index: index, to: .cell(free))
        }
        return nil
    }

    // MARK: - Hints

    func allMoves() -> [Move] {
        var sources: [(PileRef, Int)] = []
        if kind == .solitaire, !waste.isEmpty { sources.append((.waste, waste.count - 1)) }
        for i in cells.indices where cells[i] != nil { sources.append((.cell(i), 0)) }
        for (i, col) in tableau.enumerated() {
            for j in col.indices where col[j].faceUp && movableRun(from: .tableau(i), index: j) != nil {
                sources.append((.tableau(i), j))
            }
        }
        var dests: [PileRef] = foundations.indices.map { PileRef.foundation($0) }
        dests += tableau.indices.map { PileRef.tableau($0) }
        dests += cells.indices.map { PileRef.cell($0) }

        var out: [Move] = []
        for (s, idx) in sources {
            guard let run = movableRun(from: s, index: idx) else { continue }
            for d in dests where canPlace(run, on: d, from: s) {
                out.append(Move(from: s, index: idx, to: d))
            }
        }
        return out
    }

    func hintScore(_ m: Move) -> Int {
        let src = pile(m.from)
        let first = src[m.index]
        switch m.to {
        case .foundation:
            return 100
        case .cell:
            return 2
        case .tableau(let col):
            let target = tableau[col]
            var s: Int
            if m.from.isTableau {
                let revealsHidden = m.index > 0 && !src[m.index - 1].faceUp
                // Moving cards off a face-up card that can then go up to a foundation (e.g. shifting a run from
                // one red 7 onto the other red 7 to free the first one) is real progress too.
                let freesFoundationCard = m.index > 0 && src[m.index - 1].faceUp && kind != .spider
                    && foundationTarget(for: src[m.index - 1], from: m.from) != nil
                let emptiesColumn = m.index == 0
                if target.isEmpty && emptiesColumn { return -1 }
                if revealsHidden {
                    s = 80
                } else if freesFoundationCard {
                    s = 70
                } else if emptiesColumn && (kind != .solitaire || kingWaiting) {
                    // In Solitaire only a king can use an empty column, so emptying one helps only if a king is waiting.
                    s = 50
                } else if kind == .spider, let top = target.last, top.suit == first.suit,
                          src[m.index - 1].suit != first.suit {
                    s = 45
                } else {
                    return -1
                }
                if kind == .spider, let top = target.last, top.suit == first.suit { s += 15 }
                if target.isEmpty { s -= 30 }
            } else {
                s = target.isEmpty ? 40 : 60
            }
            return s
        default:
            return 0
        }
    }

    /// Solitaire: is there a king that would gain from an empty column (in the stock/waste, or on face-down cards)?
    var kingWaiting: Bool {
        if (stock + waste).contains(where: { $0.rank == 13 }) { return true }
        return tableau.contains { col in
            col.indices.contains { i in i > 0 && col[i].rank == 13 && col[i].faceUp && !col[i - 1].faceUp }
        }
    }

    /// How many different cards can still make progress. Drives the
    /// "One Useful Move Left" and "No Moves Left" messages.
    func usefulMoveCount() -> Int {
        var cardsThatCanMove = Set<Int>()
        for m in allMoves() where hintScore(m) > 0 {
            cardsThatCanMove.insert(pile(m.from)[m.index].id)
        }
        switch kind {
        case .solitaire:
            // Any card still in the stock or waste that could be played somewhere counts.
            for c in stock + waste {
                var card = c
                card.faceUp = true
                let playable = foundationTarget(for: card, from: .waste) != nil
                    || tableau.indices.contains { canPlace([card], on: .tableau($0), from: .waste) }
                if playable { cardsThatCanMove.insert(c.id) }
            }
            return cardsThatCanMove.count
        case .spider:
            let canDeal = !stock.isEmpty && !tableau.contains(where: { $0.isEmpty })
            return cardsThatCanMove.count + (canDeal ? 1 : 0)
        case .freecell:
            return cardsThatCanMove.count
        }
    }

    func bestHint() -> Move? {
        allMoves()
            .map { ($0, hintScore($0)) }
            .filter { $0.1 > 0 }
            .max(by: { $0.1 < $1.1 })?.0
    }
}
