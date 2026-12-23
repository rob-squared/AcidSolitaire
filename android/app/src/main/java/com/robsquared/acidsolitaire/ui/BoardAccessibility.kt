package com.robsquared.acidsolitaire.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.unit.IntOffset
import com.robsquared.acidsolitaire.game.GameController
import com.robsquared.acidsolitaire.model.Board
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.PileRef
import com.robsquared.acidsolitaire.model.accessibleMoves
import com.robsquared.acidsolitaire.model.describe
import com.robsquared.acidsolitaire.model.spokenDescription
import kotlin.math.roundToInt

/**
 * SCREEN READER SUPPORT (Dec 2026): one TalkBack element over each pile (deck, waste pile, free cells,
 * foundations, columns) with a spoken description. Double-tap makes the best move for that pile (like Tap to
 * Move); the actions menu lists every legal move ("Move 7 of Spades to Column 4"). These boxes draw nothing and
 * have no touch handling, so the board's own drag and tap code still gets every touch: it looks and plays the
 * same for everyone else. Same design as the iPhone version (BoardAccessibility.swift).
 */
@Composable
fun BoardAccessibilityLayer(game: GameController, layout: BoardLayout, board: Board, modifier: Modifier = Modifier) {
    val density = LocalDensity.current
    Box(modifier.fillMaxSize().semantics { isTraversalGroup = true }) {
        piles(board).forEachIndexed { order, p ->
            val r = rect(layout, board, p)
            val moves = board.accessibleMoves(p)
            Box(
                Modifier
                    .offset { IntOffset(r.left.roundToInt(), r.top.roundToInt()) }
                    .size(with(density) { maxOf(1f, r.width).toDp() }, with(density) { maxOf(1f, r.height).toDp() })
                    .semantics {
                        contentDescription = board.spokenDescription(p)
                        role = Role.Button
                        traversalIndex = order.toFloat()
                        onClick(label = clickLabel(board, p, moves.isNotEmpty())) { game.accessibilityPlay(p); true }
                        customActions = moves.map { m ->
                            CustomAccessibilityAction("Move " + board.describe(m)) { game.accessibilityMove(m); true }
                        }
                    }
            )
        }
    }
}

/** Reading order: deck, waste pile, free cells, foundations, then the columns left to right. */
private fun piles(b: Board): List<PileRef> = buildList {
    if (b.kind != GameKind.FREECELL) add(PileRef.Stock)
    if (b.kind == GameKind.SOLITAIRE) add(PileRef.Waste)
    b.cells.indices.forEach { add(PileRef.Cell(it)) }
    b.foundations.indices.forEach { add(PileRef.Foundation(it)) }
    b.tableau.indices.forEach { add(PileRef.Tableau(it)) }
}

private fun rect(layout: BoardLayout, b: Board, p: PileRef): Rect {
    if (p is PileRef.Tableau) {
        val last = layout.tableauOffsets(b.tableau[p.index]).lastOrNull()
        if (last != null) {
            val slot = layout.slotRect(p)
            val top = layout.cardRect(p.index, layout.tableauY + last)
            return Rect(minOf(slot.left, top.left), minOf(slot.top, top.top), maxOf(slot.right, top.right), maxOf(slot.bottom, top.bottom))
        }
    }
    return layout.slotRect(p)
}

/** TalkBack reads this as "Double-tap to …". */
private fun clickLabel(b: Board, p: PileRef, hasMoves: Boolean): String = when (p) {
    PileRef.Stock -> when {
        b.kind == GameKind.SPIDER -> "deal a new row"
        b.stock.isEmpty() -> "turn the waste pile back over"
        b.drawCount == 3 -> "turn over 3 cards"
        else -> "turn over a card"
    }
    else -> if (hasMoves) "make the best move" else "check for moves"
}
