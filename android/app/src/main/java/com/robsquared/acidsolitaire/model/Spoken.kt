package com.robsquared.acidsolitaire.model

// SCREEN READER SUPPORT (Dec 2026): what TalkBack says about cards, piles and moves.
// Same wording as the iPhone version (BoardAccessibility.swift).

val Suit.spokenName: String
    get() = when (this) {
        Suit.CLUBS -> "Clubs"
        Suit.DIAMONDS -> "Diamonds"
        Suit.HEARTS -> "Hearts"
        Suit.SPADES -> "Spades"
    }

val Card.spokenRank: String
    get() = when (rank) {
        1 -> "Ace"
        11 -> "Jack"
        12 -> "Queen"
        13 -> "King"
        else -> rank.toString()
    }

/** "Queen of Hearts" */
val Card.spokenName: String get() = "$spokenRank of ${suit.spokenName}"

fun Board.spokenName(p: PileRef): String = when (p) {
    PileRef.Stock -> "Deck"
    PileRef.Waste -> "Waste pile"
    is PileRef.Foundation -> "Foundation ${p.index + 1}"
    is PileRef.Tableau -> "Column ${p.index + 1}"
    is PileRef.Cell -> "Free cell ${p.index + 1}"
}

private fun cards(n: Int) = if (n == 1) "1 card" else "$n cards"

/** What a screen reader says for a pile, e.g. "Column 3. 6 of Hearts on top, then 7 of Spades. 2 face down." */
fun Board.spokenDescription(p: PileRef): String {
    val name = spokenName(p)
    val list = pile(p)
    return when (p) {
        PileRef.Stock -> when {
            kind == GameKind.SPIDER -> {
                val deals = stock.size / maxOf(1, tableau.size)
                if (stock.isEmpty()) "$name, empty" else "$name, $deals ${if (deals == 1) "deal" else "deals"} left"
            }
            stock.isEmpty() -> if (waste.isEmpty()) "$name, empty" else "$name, empty. The waste pile can be turned back over."
            else -> "$name, ${cards(stock.size)}"
        }
        PileRef.Waste -> list.lastOrNull()?.let { "$name, ${it.spokenName} on top, ${cards(list.size)}" } ?: "$name, empty"
        is PileRef.Cell -> list.firstOrNull()?.let { "$name, ${it.spokenName}" } ?: "$name, empty"
        is PileRef.Foundation -> {
            val first = list.firstOrNull() ?: return "$name, empty"
            when {
                kind == GameKind.SPIDER -> "$name, completed run of ${first.suit.spokenName}"
                list.size == 1 -> "$name, Ace of ${first.suit.spokenName}"
                else -> "$name, ${first.suit.spokenName}, Ace to ${list.last().spokenRank}"
            }
        }
        is PileRef.Tableau -> {
            if (list.isEmpty()) return "$name, empty"
            // Top (playable) card first, then the face-up cards under it, then how many are face down.
            val down = list.count { !it.faceUp }
            val up = list.filter { it.faceUp }.reversed().map { it.spokenName }
            var text = "$name. ${up.first()} on top"
            if (up.size > 1) text += ", then " + up.drop(1).joinToString(", ")
            if (down > 0) text += ". $down face down"
            text
        }
    }
}

/** Every move a player can make from this pile (cards can also come back off a foundation), best first. */
fun Board.accessibleMoves(p: PileRef): List<Move> {
    val moves = allMoves().filter { it.from == p }.toMutableList()
    if (p is PileRef.Foundation && kind != GameKind.SPIDER && pile(p).isNotEmpty()) {
        val last = pile(p).size - 1
        for (i in tableau.indices) Move(p, last, PileRef.Tableau(i)).takeIf { canApply(it) }?.let { moves += it }
        for (i in cells.indices) Move(p, last, PileRef.Cell(i)).takeIf { canApply(it) }?.let { moves += it }
    }
    // One empty free cell or empty column is enough to offer; the others would be the same move.
    val seen = mutableSetOf<String>()
    return moves.sortedByDescending { hintScore(it) }.filter { m ->
        val emptyDest = when (m.to) {
            is PileRef.Cell -> "cell"
            is PileRef.Tableau -> if (pile(m.to).isEmpty()) "column" else null
            else -> null
        }
        emptyDest == null || seen.add("${m.index}-$emptyDest")
    }
}

/** "7 of Spades to Column 4, onto 8 of Hearts" (describe before the move is made). */
fun Board.describe(m: Move): String {
    val src = pile(m.from)
    if (m.index !in src.indices) return ""
    val extra = src.size - m.index - 1
    var what = src[m.index].spokenName
    if (extra > 0) what += if (extra == 1) " and the card on it" else " and the $extra cards on it"
    val dest = pile(m.to)
    val whereTo = when (m.to) {
        is PileRef.Foundation -> "the foundation"
        is PileRef.Tableau -> spokenName(m.to) + (dest.lastOrNull()?.let { ", onto ${it.spokenName}" } ?: ", which was empty")
        else -> spokenName(m.to)
    }
    return "$what to $whereTo"
}

/** Where a card is, for Card Finder: "in Column 3, face down". */
fun Board.spokenLocation(cardId: Int): String {
    val (p, index) = location(cardId) ?: return "not found"
    val card = pile(p)[index]
    return when (p) {
        PileRef.Stock -> "in the deck"
        PileRef.Waste -> if (index == waste.size - 1) "on top of the waste pile" else "in the waste pile"
        is PileRef.Foundation -> "on a foundation"
        is PileRef.Cell -> "in free cell ${p.index + 1}"
        is PileRef.Tableau -> {
            val col = tableau[p.index]
            if (index == col.size - 1) "on top of Column ${p.index + 1}"
            else "in Column ${p.index + 1}" + if (card.faceUp) ", face up" else ", face down"
        }
    }
}

/** Cards turned face up by the last change, and Spider runs that were completed. */
fun Board.spokenChanges(before: Board): String {
    val notes = mutableListOf<String>()
    val beforeTableau = before.tableau.flatten()
    val wasUp = beforeTableau.filter { it.faceUp }.map { it.id }.toSet()
    val wasThere = beforeTableau.map { it.id }.toSet()
    for (col in tableau) {
        val top = col.lastOrNull() ?: continue
        if (top.faceUp && top.id !in wasUp && top.id in wasThere) notes += "${top.spokenName} turned over"
    }
    if (kind == GameKind.SPIDER) {
        val done = foundations.count { it.isNotEmpty() } - before.foundations.count { it.isNotEmpty() }
        if (done > 0) notes += if (done == 1) "Run completed" else "$done runs completed"
    }
    return notes.joinToString(". ")
}
