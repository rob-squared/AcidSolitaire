package com.robsquared.acidsolitaire.data

import com.robsquared.acidsolitaire.model.Board
import com.robsquared.acidsolitaire.model.Card
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.Suit
import org.json.JSONArray
import org.json.JSONObject

/**
 * Saves boards as JSON with the same keys the iOS app uses, so games in progress
 * inside an XML backup restore on either platform.
 */
object BoardJson {
    private fun card(c: Card) = JSONObject()
        .put("id", c.id).put("suit", c.suit.raw).put("rank", c.rank).put("faceUp", c.faceUp)

    private fun cards(list: List<Card>) = JSONArray().apply { list.forEach { put(card(it)) } }

    fun encode(b: Board): String {
        val o = JSONObject()
        o.put("kind", b.kind.raw)
        o.put("gameNumber", b.gameNumber)
        o.put("drawCount", b.drawCount)
        o.put("spiderSuits", b.spiderSuits)
        o.put("stock", cards(b.stock))
        o.put("waste", cards(b.waste))
        o.put("foundations", JSONArray().apply { b.foundations.forEach { put(cards(it)) } })
        o.put("tableau", JSONArray().apply { b.tableau.forEach { put(cards(it)) } })
        o.put("cells", JSONArray().apply { b.cells.forEach { put(if (it == null) JSONObject.NULL else card(it)) } })
        o.put("moveCount", b.moveCount)
        o.put("hintsUsed", b.hintsUsed)
        o.put("elapsed", b.elapsed)
        o.put("started", b.started)
        o.put("finished", b.finished)
        o.put("noAutoMove", JSONArray(b.noAutoMove.toList()))
        return o.toString()
    }

    private fun readCard(o: JSONObject) =
        Card(o.getInt("id"), Suit.fromRaw(o.getInt("suit")), o.getInt("rank"), o.getBoolean("faceUp"))

    private fun readCards(a: JSONArray?): MutableList<Card> {
        if (a == null) return mutableListOf()
        return MutableList(a.length()) { readCard(a.getJSONObject(it)) }
    }

    fun decode(json: String): Board? = runCatching {
        val o = JSONObject(json)
        val kind = GameKind.fromRaw(o.getString("kind")) ?: return null
        val b = Board.restore(kind, o.getInt("gameNumber"), o.optInt("drawCount", 1), o.optInt("spiderSuits", 1))
        b.stock = readCards(o.optJSONArray("stock"))
        b.waste = readCards(o.optJSONArray("waste"))
        val f = o.getJSONArray("foundations")
        b.foundations = MutableList(f.length()) { readCards(f.getJSONArray(it)) }
        val t = o.getJSONArray("tableau")
        b.tableau = MutableList(t.length()) { readCards(t.getJSONArray(it)) }
        val c = o.optJSONArray("cells") ?: JSONArray()
        b.cells = MutableList(c.length()) { if (c.isNull(it)) null else readCard(c.getJSONObject(it)) }
        b.moveCount = o.optInt("moveCount")
        b.hintsUsed = o.optInt("hintsUsed")
        b.elapsed = o.optDouble("elapsed", 0.0)
        b.started = o.optBoolean("started")
        b.finished = o.optBoolean("finished")
        val n = o.optJSONArray("noAutoMove") ?: JSONArray()
        b.noAutoMove = MutableList(n.length()) { n.getInt(it) }.toMutableSet()
        if (b.foundations.size != kind.foundationCount || b.tableau.size != kind.columns) return null
        b
    }.getOrNull()
}
