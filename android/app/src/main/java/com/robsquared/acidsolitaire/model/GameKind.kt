package com.robsquared.acidsolitaire.model

enum class GameKind(
    val raw: String,
    val title: String,
    val shortTitle: String,
    val columns: Int,
    val numberPrefix: String,
    val seedSalt: ULong,
) {
    SOLITAIRE("solitaire", "AcidSolitaire", "Solitaire", 7, "S", 0x51uL),
    FREECELL("freecell", "AcidFreecell", "Freecell", 8, "F", 0xF3uL),
    SPIDER("spider", "AcidSpider", "Spider", 10, "P", 0x5DuL);

    val foundationCount: Int get() = if (this == SPIDER) 8 else 4
    val logoImage: String get() = "logo_$raw"
    val titleTextImage: String get() = "title_$raw"

    companion object {
        fun fromRaw(raw: String?): GameKind? = entries.firstOrNull { it.raw == raw }
    }
}

sealed class PileRef {
    data object Stock : PileRef()
    data object Waste : PileRef()
    data class Foundation(val index: Int) : PileRef()
    data class Tableau(val index: Int) : PileRef()
    data class Cell(val index: Int) : PileRef()

    val isFoundation: Boolean get() = this is Foundation
    val isTableau: Boolean get() = this is Tableau
    val isCell: Boolean get() = this is Cell
}

data class Move(val from: PileRef, val index: Int, val to: PileRef)
