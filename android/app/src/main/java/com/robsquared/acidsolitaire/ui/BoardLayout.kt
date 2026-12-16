package com.robsquared.acidsolitaire.ui

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import com.robsquared.acidsolitaire.model.Board
import com.robsquared.acidsolitaire.model.Card
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.PileRef

data class CardPlacement(val card: Card, val pile: PileRef, val index: Int, val rect: Rect, val z: Float)

/** Works out where every slot and card sits, in pixels. Same proportions as the iOS layout. */
class BoardLayout(val kind: GameKind, val width: Float, val height: Float, topInset: Float, density: Float) {
    val gap: Float = maxOf(2f * density, width * 0.008f)
    val cardW: Float
    val cardH: Float
    val originX: Float
    val topY: Float = topInset
    val tableauY: Float

    init {
        val n = kind.columns
        val margin = 4f * density
        var w = (width - 2 * margin - (n - 1) * gap) / n
        w = minOf(w, 120f * density, (height - topInset) / 5.2f * 0.72f)
        cardW = maxOf(w, 10f)
        cardH = cardW * 100f / 72f
        val total = n * cardW + (n - 1) * gap
        originX = (width - total) / 2
        tableauY = topInset + cardH + gap * 3
    }

    fun columnX(i: Int) = originX + i * (cardW + gap)

    fun cardRect(column: Int, y: Float) = Rect(Offset(columnX(column), y), Size(cardW, cardH))

    fun slotRect(p: PileRef): Rect = when {
        kind == GameKind.SOLITAIRE && p is PileRef.Foundation -> cardRect(p.index, topY)
        kind == GameKind.SOLITAIRE && p == PileRef.Waste -> cardRect(5, topY)
        kind == GameKind.SOLITAIRE && p == PileRef.Stock -> cardRect(6, topY)
        kind == GameKind.FREECELL && p is PileRef.Cell -> cardRect(p.index, topY)
        kind == GameKind.FREECELL && p is PileRef.Foundation -> cardRect(4 + p.index, topY)
        kind == GameKind.SPIDER && p is PileRef.Foundation -> cardRect(p.index, topY)
        kind == GameKind.SPIDER && p == PileRef.Stock -> cardRect(9, topY)
        p is PileRef.Tableau -> cardRect(p.index, tableauY)
        else -> Rect.Zero
    }

    fun dropRect(p: PileRef, board: Board): Rect = if (p is PileRef.Tableau) {
        val offsets = tableauOffsets(board.tableau[p.index])
        val bottom = tableauY + (offsets.lastOrNull() ?: 0f) + cardH
        Rect(columnX(p.index) - gap / 2, tableauY - gap, columnX(p.index) + cardW + gap / 2,
            maxOf(bottom, tableauY + cardH) + cardH * 0.5f)
    } else {
        slotRect(p).inflate(gap)
    }

    /** Vertical offset of each card in a column, squeezed to fit the screen. */
    fun tableauOffsets(cards: List<Card>): List<Float> {
        if (cards.isEmpty()) return emptyList()
        val down = cardH * 0.13f
        val up = cardH * if (kind == GameKind.SPIDER) 0.26f else 0.30f
        val steps = (0 until cards.size - 1).map { if (cards[it].faceUp) up else down }
        val needed = steps.sum()
        val available = height - tableauY - cardH - 6f
        val factor = if (needed > available && needed > 0f) maxOf(available / needed, 0.12f) else 1f
        val out = ArrayList<Float>(cards.size)
        var y = 0f
        out.add(0f)
        for (s in steps) {
            y += s * factor
            out.add(y)
        }
        return out
    }

    fun placements(board: Board): List<CardPlacement> {
        val out = ArrayList<CardPlacement>(110)
        val stockRect = slotRect(PileRef.Stock)
        board.stock.forEachIndexed { i, c -> out.add(CardPlacement(c, PileRef.Stock, i, stockRect, i.toFloat())) }

        val wasteRect = slotRect(PileRef.Waste)
        val fan = if (board.drawCount > 1) minOf(3, board.waste.size) else 1
        board.waste.forEachIndexed { i, c ->
            val fromTop = board.waste.size - 1 - i
            val r = if (fromTop < fan) wasteRect.translate(-fromTop * cardW * 0.32f, 0f) else wasteRect
            out.add(CardPlacement(c, PileRef.Waste, i, r, 300f + i))
        }

        board.foundations.forEachIndexed { f, pile ->
            val r = slotRect(PileRef.Foundation(f))
            pile.forEachIndexed { i, c -> out.add(CardPlacement(c, PileRef.Foundation(f), i, r, 600f + i)) }
        }

        board.cells.forEachIndexed { ci, c ->
            if (c != null) out.add(CardPlacement(c, PileRef.Cell(ci), 0, slotRect(PileRef.Cell(ci)), 900f))
        }

        board.tableau.forEachIndexed { col, pile ->
            val offsets = tableauOffsets(pile)
            pile.forEachIndexed { i, c ->
                out.add(CardPlacement(c, PileRef.Tableau(col), i, cardRect(col, tableauY + offsets[i]), 100f + i))
            }
        }
        return out
    }

    /** Piles the player might be aiming at, best overlap first. */
    fun dropCandidates(dragged: Rect, board: Board): List<PileRef> {
        val piles = board.foundations.indices.map { PileRef.Foundation(it) } +
            board.tableau.indices.map { PileRef.Tableau(it) } +
            board.cells.indices.map { PileRef.Cell(it) }
        val cardArea = cardW * cardH
        return piles.mapNotNull { p ->
            val r = dropRect(p, board)
            if (!r.overlaps(dragged)) return@mapNotNull null
            val o = r.intersect(dragged)
            var score = o.width * o.height
            if (r.contains(dragged.center)) score += cardArea
            if (score > cardArea * 0.08f) p to score else null
        }.sortedByDescending { it.second }.map { it.first }
    }
}
