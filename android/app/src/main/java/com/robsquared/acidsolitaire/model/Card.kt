package com.robsquared.acidsolitaire.model

enum class Suit(val raw: Int, val imageName: String, val symbol: String) {
    CLUBS(0, "clubs", "♣"),
    DIAMONDS(1, "diamonds", "♦"),
    HEARTS(2, "hearts", "♥"),
    SPADES(3, "spades", "♠");

    val isRed: Boolean get() = this == DIAMONDS || this == HEARTS

    companion object {
        fun fromRaw(raw: Int): Suit = entries.first { it.raw == raw }
    }
}

data class Card(
    val id: Int,
    val suit: Suit,
    val rank: Int,          // 1 (Ace) ... 13 (King)
    val faceUp: Boolean,
) {
    val isRed: Boolean get() = suit.isRed

    val rankName: String
        get() = when (rank) {
            1 -> "A"
            11 -> "J"
            12 -> "Q"
            13 -> "K"
            else -> rank.toString()
        }

    fun imageName(style: CardStyle): String = "${style.prefix}_${suit.imageName}$rank"
}

/** The picture on the back of the cards (Settings › Cards). Blue is the original. */
enum class CardBack(val raw: String, val title: String) {
    BLUE("blue", "Blue"),
    SATURN("saturn", "Saturn"),
    STARFIELD("starfield", "Starfield"),
    CRAB("crab", "Crab"),
    PICKLE("pickle", "Pickle");

    val imageName: String get() = if (this == BLUE) "card_back" else "cardback_$raw"

    companion object {
        fun fromRaw(raw: String?): CardBack? = entries.firstOrNull { it.raw == raw }
    }
}

enum class CardStyle(val raw: String, val prefix: String, val title: String) {
    STANDARD("default", "def", "Classic"),
    SIMPLE("simple", "smp", "Simple");

    companion object {
        fun fromRaw(raw: String?): CardStyle? = entries.firstOrNull { it.raw == raw }
    }
}

/**
 * Same SplitMix64 generator as the iOS version, so a game number deals
 * exactly the same cards on both platforms.
 */
class SeededGenerator(seed: ULong) {
    private var state: ULong = seed + 0x9E3779B97F4A7C15uL

    fun next(): ULong {
        state += 0x9E3779B97F4A7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58476D1CE4E5B9uL
        z = (z xor (z shr 27)) * 0x94D049BB133111EBuL
        return z xor (z shr 31)
    }
}
