package com.robsquared.acidsolitaire.model

/**
 * The complete state of one deal. Every change is made on a [copy] so undo/redo
 * is just a stack of boards. Rules match the iOS version exactly.
 */
class Board private constructor(
    val kind: GameKind,
    val gameNumber: Int,
    val drawCount: Int,
    val spiderSuits: Int,
) {
    var stock: MutableList<Card> = mutableListOf()
    var waste: MutableList<Card> = mutableListOf()
    var foundations: MutableList<MutableList<Card>> = mutableListOf()
    var tableau: MutableList<MutableList<Card>> = mutableListOf()
    var cells: MutableList<Card?> = mutableListOf()

    var moveCount = 0
    var hintsUsed = 0
    var elapsed = 0.0
    var started = false
    var finished = false

    /** Cards the player dragged off a foundation; auto-move leaves them alone. */
    var noAutoMove: MutableSet<Int> = mutableSetOf()

    companion object {
        fun deal(kind: GameKind, gameNumber: Int, drawCount: Int = 1, spiderSuits: Int = 1): Board {
            val b = Board(kind, gameNumber, drawCount, spiderSuits)
            val rng = SeededGenerator(gameNumber.toLong().toULong() * 1_000_003uL + kind.seedSalt)
            val deck = mutableListOf<Card>()
            var nextId = 0

            if (kind == GameKind.SPIDER) {
                val suits = when (spiderSuits) {
                    4 -> listOf(Suit.CLUBS, Suit.DIAMONDS, Suit.HEARTS, Suit.SPADES)
                    2 -> listOf(Suit.SPADES, Suit.HEARTS)
                    else -> listOf(Suit.SPADES)
                }
                repeat(8 / suits.size) {
                    for (s in suits) for (r in 1..13) deck.add(Card(nextId++, s, r, false))
                }
            } else {
                for (s in Suit.entries) for (r in 1..13) deck.add(Card(nextId++, s, r, false))
            }

            for (i in deck.size - 1 downTo 1) {
                val j = (rng.next() % (i + 1).toULong()).toInt()
                val t = deck[i]; deck[i] = deck[j]; deck[j] = t
            }

            b.foundations = MutableList(kind.foundationCount) { mutableListOf() }
            b.tableau = MutableList(kind.columns) { mutableListOf() }

            when (kind) {
                GameKind.SOLITAIRE -> {
                    var idx = 0
                    for (col in 0 until 7) {
                        for (row in 0..col) {
                            b.tableau[col].add(deck[idx].copy(faceUp = row == col))
                            idx++
                        }
                    }
                    b.stock = deck.subList(idx, deck.size).toMutableList()
                }
                GameKind.FREECELL -> {
                    b.cells = MutableList(4) { null }
                    deck.forEachIndexed { i, c -> b.tableau[i % 8].add(c.copy(faceUp = true)) }
                }
                GameKind.SPIDER -> {
                    for (i in 0 until 54) b.tableau[i % 10].add(deck[i])
                    b.stock = deck.subList(54, deck.size).toMutableList()
                    b.normalize()
                }
            }
            return b
        }

        /** Rebuilds a saved board (used by the JSON codec). */
        fun restore(kind: GameKind, gameNumber: Int, drawCount: Int, spiderSuits: Int): Board =
            Board(kind, gameNumber, drawCount, spiderSuits)
    }

    fun copy(): Board {
        val b = Board(kind, gameNumber, drawCount, spiderSuits)
        b.stock = stock.toMutableList()
        b.waste = waste.toMutableList()
        b.foundations = foundations.map { it.toMutableList() }.toMutableList()
        b.tableau = tableau.map { it.toMutableList() }.toMutableList()
        b.cells = cells.toMutableList()
        b.moveCount = moveCount
        b.hintsUsed = hintsUsed
        b.elapsed = elapsed
        b.started = started
        b.finished = finished
        b.noAutoMove = noAutoMove.toMutableSet()
        return b
    }

    // ---------------------------------------------------------------- piles

    fun pile(p: PileRef): List<Card> = when (p) {
        PileRef.Stock -> stock
        PileRef.Waste -> waste
        is PileRef.Foundation -> foundations[p.index]
        is PileRef.Tableau -> tableau[p.index]
        is PileRef.Cell -> listOfNotNull(cells[p.index])
    }

    private fun setPile(p: PileRef, cards: List<Card>) {
        when (p) {
            PileRef.Stock -> stock = cards.toMutableList()
            PileRef.Waste -> waste = cards.toMutableList()
            is PileRef.Foundation -> foundations[p.index] = cards.toMutableList()
            is PileRef.Tableau -> tableau[p.index] = cards.toMutableList()
            is PileRef.Cell -> cells[p.index] = cards.firstOrNull()
        }
    }

    val allPiles: List<PileRef>
        get() = listOf(PileRef.Stock, PileRef.Waste) +
            foundations.indices.map { PileRef.Foundation(it) } +
            tableau.indices.map { PileRef.Tableau(it) } +
            cells.indices.map { PileRef.Cell(it) }

    fun location(cardId: Int): Pair<PileRef, Int>? {
        for (p in allPiles) {
            val i = pile(p).indexOfFirst { it.id == cardId }
            if (i >= 0) return p to i
        }
        return null
    }

    val allCards: List<Card>
        get() = stock + waste + foundations.flatten() + tableau.flatten() + cells.filterNotNull()

    // ---------------------------------------------------------------- rules

    fun isValidSequence(run: List<Card>): Boolean {
        for (i in 1 until run.size) {
            val a = run[i - 1]
            val b = run[i]
            if (b.rank != a.rank - 1) return false
            if (kind == GameKind.SPIDER) {
                if (a.suit != b.suit) return false
            } else if (a.isRed == b.isRed) {
                return false
            }
        }
        return true
    }

    fun movableRun(p: PileRef, index: Int): List<Card>? {
        val cards = pile(p)
        if (index < 0 || index >= cards.size) return null
        return when (p) {
            PileRef.Stock -> null
            PileRef.Waste, is PileRef.Cell -> if (index == cards.size - 1) listOf(cards[index]) else null
            is PileRef.Foundation ->
                if (kind != GameKind.SPIDER && index == cards.size - 1) listOf(cards[index]) else null
            is PileRef.Tableau -> {
                val run = cards.subList(index, cards.size).toList()
                if (run.all { it.faceUp } && isValidSequence(run)) run else null
            }
        }
    }

    fun maxFreecellRun(toEmptyColumn: Boolean): Int {
        val freeCells = cells.count { it == null }
        var emptyCols = tableau.count { it.isEmpty() }
        if (toEmptyColumn) emptyCols -= 1
        return (freeCells + 1) * (1 shl maxOf(0, emptyCols))
    }

    fun canPlace(run: List<Card>, dest: PileRef, source: PileRef): Boolean {
        val first = run.firstOrNull() ?: return false
        if (dest == source) return false
        val target = pile(dest)
        return when (dest) {
            PileRef.Stock, PileRef.Waste -> false
            is PileRef.Cell -> kind == GameKind.FREECELL && run.size == 1 && cells[dest.index] == null
            is PileRef.Foundation -> {
                if (kind == GameKind.SPIDER || run.size != 1) return false
                val top = target.lastOrNull()
                if (top != null) top.suit == first.suit && first.rank == top.rank + 1 else first.rank == 1
            }
            is PileRef.Tableau -> {
                val top = target.lastOrNull()
                if (top != null) {
                    if (!top.faceUp || first.rank != top.rank - 1) return false
                    if (kind != GameKind.SPIDER && top.isRed == first.isRed) return false
                } else if (kind == GameKind.SOLITAIRE && first.rank != 13) {
                    return false
                }
                if (kind == GameKind.FREECELL) run.size <= maxFreecellRun(target.isEmpty()) else true
            }
        }
    }

    fun canApply(m: Move): Boolean {
        val run = movableRun(m.from, m.index) ?: return false
        return canPlace(run, m.to, m.from)
    }

    /** Applies a move in place. Call on a copy. */
    fun apply(m: Move): Boolean {
        val run = movableRun(m.from, m.index) ?: return false
        if (!canPlace(run, m.to, m.from)) return false
        val src = pile(m.from).toMutableList()
        src.subList(m.index, src.size).clear()
        setPile(m.from, src)
        setPile(m.to, pile(m.to) + run)

        if (m.from.isFoundation) noAutoMove.add(run[0].id)
        if (m.to.isFoundation) noAutoMove.remove(run[0].id)

        moveCount++
        started = true
        normalize()
        return true
    }

    enum class StockResult { DEALT, RECYCLED, BLOCKED, NOTHING }

    fun tapStock(): StockResult {
        when (kind) {
            GameKind.SOLITAIRE -> {
                if (stock.isEmpty()) {
                    if (waste.isEmpty()) return StockResult.NOTHING
                    stock = waste.reversed().map { it.copy(faceUp = false) }.toMutableList()
                    waste = mutableListOf()
                    moveCount++
                    started = true
                    return StockResult.RECYCLED
                }
                repeat(minOf(drawCount, stock.size)) {
                    waste.add(stock.removeAt(stock.size - 1).copy(faceUp = true))
                }
                moveCount++
                started = true
                return StockResult.DEALT
            }
            GameKind.SPIDER -> {
                if (stock.isEmpty()) return StockResult.NOTHING
                if (tableau.any { it.isEmpty() }) return StockResult.BLOCKED
                for (i in tableau.indices) {
                    if (stock.isEmpty()) break
                    tableau[i].add(stock.removeAt(stock.size - 1).copy(faceUp = true))
                }
                moveCount++
                started = true
                normalize()
                return StockResult.DEALT
            }
            GameKind.FREECELL -> return StockResult.NOTHING
        }
    }

    /** Flips exposed cards and, in Spider, clears completed King-to-Ace runs. */
    fun normalize() {
        flipTops()
        if (kind != GameKind.SPIDER) return
        var found = true
        while (found) {
            found = false
            for (i in tableau.indices) {
                val col = tableau[i]
                if (col.size < 13) continue
                val run = col.subList(col.size - 13, col.size).toList()
                if (run[0].rank != 13 || !run.all { it.faceUp } || !isValidSequence(run)) continue
                val slot = foundations.indexOfFirst { it.isEmpty() }
                if (slot < 0) continue
                foundations[slot] = run.reversed().toMutableList()
                tableau[i] = col.subList(0, col.size - 13).toMutableList()
                flipTops()
                found = true
            }
        }
    }

    private fun flipTops() {
        for (i in tableau.indices) {
            val col = tableau[i]
            val last = col.lastOrNull() ?: continue
            if (!last.faceUp) col[col.size - 1] = last.copy(faceUp = true)
        }
    }

    val isWon: Boolean get() = foundations.all { it.size == 13 }

    // ---------------------------------------------------------------- auto-move

    fun foundationTop(suit: Suit): Int = foundations.firstOrNull { it.firstOrNull()?.suit == suit }?.size ?: 0

    fun isSafeToAutoMove(c: Card): Boolean {
        if (c.rank <= 2) return true
        return Suit.entries.filter { it.isRed != c.isRed }.all { foundationTop(it) >= c.rank - 1 }
    }

    fun foundationTarget(card: Card, source: PileRef): PileRef? {
        for (i in foundations.indices) {
            if (canPlace(listOf(card), PileRef.Foundation(i), source)) return PileRef.Foundation(i)
        }
        return null
    }

    val canAutoFinish: Boolean
        get() = when (kind) {
            // AUTO-FINISH WITH DECK (Dec 2026): Solitaire now finishes by itself as soon as no face-down cards are left
            // in the columns, even with cards still in the deck/waste. To undo, add back `stock.isEmpty() && waste.isEmpty() &&`
            // here, restore the plain noAutoMove check in nextAutoMove, and drop autoFlip/wantsAutoFlip (+ their use in
            // GameController.runAutoMoves).
            GameKind.SOLITAIRE -> tableau.all { col -> col.all { it.faceUp } }
            GameKind.FREECELL -> tableau.all { col -> col.zipWithNext().all { (a, b) -> a.rank > b.rank } }
            GameKind.SPIDER -> false
        }

    /** AUTO-FINISH WITH DECK: while Solitaire is finishing itself, is there deck/waste left to turn over? */
    val wantsAutoFlip: Boolean
        get() = kind == GameKind.SOLITAIRE && canAutoFinish && (stock.isNotEmpty() || waste.isNotEmpty())

    /** AUTO-FINISH WITH DECK: turns one deck card over (one at a time, whatever the draw setting, so every card
     *  comes up), or turns the waste back into the deck when the deck is empty. Not counted as a move. */
    fun autoFlip(): Boolean {
        if (!wantsAutoFlip) return false
        if (stock.isNotEmpty()) {
            waste.add(stock.removeAt(stock.size - 1).copy(faceUp = true))
            return true
        }
        stock = waste.reversed().map { it.copy(faceUp = false) }.toMutableList()
        waste = mutableListOf()
        return true
    }

    fun nextAutoMove(): Move? {
        if (kind == GameKind.SPIDER) return null
        val finishing = canAutoFinish
        val sources = mutableListOf<PileRef>()
        if (kind == GameKind.SOLITAIRE) sources.add(PileRef.Waste)
        sources += cells.indices.map { PileRef.Cell(it) }
        sources += tableau.indices.map { PileRef.Tableau(it) }

        var best: Move? = null
        var bestRank = Int.MAX_VALUE
        for (s in sources) {
            val cards = pile(s)
            val c = cards.lastOrNull() ?: continue
            // While finishing, cards the player dragged back down off a top stack go back up too (AUTO-FINISH WITH DECK).
            if (!c.faceUp || (!finishing && c.id in noAutoMove)) continue
            if (!finishing && !isSafeToAutoMove(c)) continue
            val dest = foundationTarget(c, s) ?: continue
            val m = Move(s, cards.size - 1, dest)
            if (!finishing) return m
            if (c.rank < bestRank) {
                best = m
                bestRank = c.rank
            }
        }
        return best
    }

    // ---------------------------------------------------------------- tap to move

    fun smartMove(s: PileRef, index: Int): Move? {
        val run = movableRun(s, index) ?: return null

        if (run.size == 1 && kind != GameKind.SPIDER && !s.isFoundation) {
            foundationTarget(run[0], s)?.let { return Move(s, index, it) }
        }

        var best: Move? = null
        var bestScore = Int.MIN_VALUE
        for (i in tableau.indices) {
            val d = PileRef.Tableau(i)
            if (!canPlace(run, d, s)) continue
            if (tableau[i].isEmpty() && s.isTableau && index == 0) continue
            var score = if (tableau[i].isEmpty()) 1 else 10
            val top = tableau[i].lastOrNull()
            if (kind == GameKind.SPIDER && top != null && top.suit == run[0].suit) score += 10
            if (score > bestScore) {
                best = Move(s, index, d)
                bestScore = score
            }
        }
        if (best != null) return best

        if (kind == GameKind.FREECELL && run.size == 1 && !s.isCell) {
            val free = cells.indexOfFirst { it == null }
            if (free >= 0) return Move(s, index, PileRef.Cell(free))
        }
        return null
    }

    // ---------------------------------------------------------------- hints

    fun allMoves(): List<Move> {
        val sources = mutableListOf<Pair<PileRef, Int>>()
        if (kind == GameKind.SOLITAIRE && waste.isNotEmpty()) sources.add(PileRef.Waste to waste.size - 1)
        for (i in cells.indices) if (cells[i] != null) sources.add(PileRef.Cell(i) to 0)
        tableau.forEachIndexed { i, col ->
            for (j in col.indices) {
                if (col[j].faceUp && movableRun(PileRef.Tableau(i), j) != null) sources.add(PileRef.Tableau(i) to j)
            }
        }
        val dests = foundations.indices.map { PileRef.Foundation(it) } +
            tableau.indices.map { PileRef.Tableau(it) } +
            cells.indices.map { PileRef.Cell(it) }

        val out = mutableListOf<Move>()
        for ((s, idx) in sources) {
            val run = movableRun(s, idx) ?: continue
            for (d in dests) if (canPlace(run, d, s)) out.add(Move(s, idx, d))
        }
        return out
    }

    fun hintScore(m: Move): Int {
        val src = pile(m.from)
        val first = src[m.index]
        return when (val to = m.to) {
            is PileRef.Foundation -> 100
            is PileRef.Cell -> 2
            is PileRef.Tableau -> {
                val target = tableau[to.index]
                val top = target.lastOrNull()
                if (m.from.isTableau) {
                    val revealsHidden = m.index > 0 && !src[m.index - 1].faceUp
                    // Moving cards off a face-up card that can then go up to a foundation (e.g. shifting a run from
                    // one red 7 onto the other red 7 to free the first one) is real progress too.
                    val freesFoundationCard = m.index > 0 && src[m.index - 1].faceUp && kind != GameKind.SPIDER &&
                        foundationTarget(src[m.index - 1], m.from) != null
                    val emptiesColumn = m.index == 0
                    if (target.isEmpty() && emptiesColumn) return -1
                    var s = when {
                        revealsHidden -> 80
                        freesFoundationCard -> 70
                        // In Solitaire only a king can use an empty column, so emptying one helps only if a king is waiting.
                        emptiesColumn && (kind != GameKind.SOLITAIRE || kingWaiting) -> 50
                        kind == GameKind.SPIDER && top != null && top.suit == first.suit &&
                            src[m.index - 1].suit != first.suit -> 45
                        else -> return -1
                    }
                    if (kind == GameKind.SPIDER && top != null && top.suit == first.suit) s += 15
                    if (target.isEmpty()) s -= 30
                    s
                } else {
                    if (target.isEmpty()) 40 else 60
                }
            }
            else -> 0
        }
    }

    /** Solitaire: is there a king that would gain from an empty column (in the stock/waste, or on face-down cards)? */
    val kingWaiting: Boolean
        get() = (stock + waste).any { it.rank == 13 } ||
            tableau.any { col -> col.indices.any { i -> i > 0 && col[i].rank == 13 && col[i].faceUp && !col[i - 1].faceUp } }

    /** How many different cards can still make progress ("One Useful Move Left" / "No Moves Left"). */
    fun usefulMoveCount(): Int {
        val cardsThatCanMove = mutableSetOf<Int>()
        for (m in allMoves()) if (hintScore(m) > 0) cardsThatCanMove.add(pile(m.from)[m.index].id)
        return when (kind) {
            GameKind.SOLITAIRE -> {
                for (c in stock + waste) {
                    val card = c.copy(faceUp = true)
                    val playable = foundationTarget(card, PileRef.Waste) != null ||
                        tableau.indices.any { canPlace(listOf(card), PileRef.Tableau(it), PileRef.Waste) }
                    if (playable) cardsThatCanMove.add(c.id)
                }
                cardsThatCanMove.size
            }
            GameKind.SPIDER -> {
                val canDeal = stock.isNotEmpty() && tableau.none { it.isEmpty() }
                cardsThatCanMove.size + if (canDeal) 1 else 0
            }
            GameKind.FREECELL -> cardsThatCanMove.size
        }
    }

    fun bestHint(): Move? =
        allMoves().map { it to hintScore(it) }.filter { it.second > 0 }.maxByOrNull { it.second }?.first
}
