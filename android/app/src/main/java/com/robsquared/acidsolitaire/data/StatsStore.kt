package com.robsquared.acidsolitaire.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.robsquared.acidsolitaire.model.GameKind
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar

/** Per-game statistics. Stored as a key → number map so the keys line up with the iOS backup format. */
data class GameStats(val values: Map<String, Int> = emptyMap()) {
    operator fun get(key: String): Int = values[key] ?: 0

    fun with(change: MutableMap<String, Int>.() -> Unit): GameStats =
        GameStats(values.toMutableMap().apply(change))

    val played get() = this["played"]
    val won get() = this["won"]
    val winPercentage: Double get() = if (played == 0) 0.0 else won.toDouble() / played * 100

    companion object {
        /** Key and label for every stat, in display order. */
        val fields = listOf(
            "played" to "Games Played",
            "won" to "Games Won",
            "currentWinStreak" to "Current Win Streak",
            "bestWinStreak" to "Best Win Streak",
            "currentLoseStreak" to "Current Lose Streak",
            "worstLoseStreak" to "Worst Lose Streak",
            "secondsPlayed" to "Seconds Played",
            "lastGameSeconds" to "Last Game Seconds",
            "fastestGameSeconds" to "Fastest Game Seconds",
            "totalMoves" to "Total Moves",
            "hintsUsed" to "Hints Used",
            "todayPlayed" to "Today Played",
            "todayWon" to "Today Won",
            "secondsToday" to "Seconds Today",
            "todayStamp" to "Today Stamp",
        )
    }
}

private fun MutableMap<String, Int>.add(key: String, n: Int) { this[key] = (this[key] ?: 0) + n }

class StatsStore(context: Context) {
    private val prefs = context.getSharedPreferences("stats", Context.MODE_PRIVATE)

    var stats by mutableStateOf<Map<String, GameStats>>(emptyMap())
        private set

    /** Game numbers started but not won, most recent first. */
    var unfinished by mutableStateOf<Map<String, List<Int>>>(emptyMap())
        private set

    init {
        runCatching {
            val o = JSONObject(prefs.getString("stats", "{}") ?: "{}")
            stats = o.keys().asSequence().associateWith { k ->
                val so = o.getJSONObject(k)
                GameStats(so.keys().asSequence().associateWith { so.getInt(it) })
            }
        }
        runCatching {
            val o = JSONObject(prefs.getString("unfinished", "{}") ?: "{}")
            unfinished = o.keys().asSequence().associateWith { k ->
                val a = o.getJSONArray(k)
                List(a.length()) { a.getInt(it) }
            }
        }
    }

    fun stats(kind: GameKind): GameStats = rollToday(stats[kind.raw] ?: GameStats())

    fun unfinished(kind: GameKind): List<Int> = unfinished[kind.raw] ?: emptyList()

    private val todayStamp: Int
        get() {
            val c = Calendar.getInstance()
            return c.get(Calendar.YEAR) * 10000 + (c.get(Calendar.MONTH) + 1) * 100 + c.get(Calendar.DAY_OF_MONTH)
        }

    private fun rollToday(s: GameStats): GameStats {
        val today = todayStamp
        if (s["todayStamp"] == today) return s
        return s.with {
            this["todayStamp"] = today
            this["todayPlayed"] = 0
            this["todayWon"] = 0
            this["secondsToday"] = 0
        }
    }

    private fun update(kind: GameKind, change: MutableMap<String, Int>.() -> Unit) {
        stats = stats + (kind.raw to stats(kind).with(change))
        persist()
    }

    fun recordStart(kind: GameKind, number: Int) {
        update(kind) {
            add("played", 1)
            add("todayPlayed", 1)
        }
        unfinished = unfinished + (kind.raw to (listOf(number) + unfinished(kind).filter { it != number }).take(200))
        persist()
    }

    fun recordWin(kind: GameKind, number: Int, seconds: Int, moves: Int, hints: Int) {
        update(kind) {
            add("won", 1)
            add("todayWon", 1)
            add("currentWinStreak", 1)
            this["bestWinStreak"] = maxOf(this["bestWinStreak"] ?: 0, this["currentWinStreak"] ?: 0)
            this["currentLoseStreak"] = 0
            add("secondsPlayed", seconds)
            add("secondsToday", seconds)
            this["lastGameSeconds"] = seconds
            val fastest = this["fastestGameSeconds"] ?: 0
            if (fastest == 0 || seconds < fastest) this["fastestGameSeconds"] = seconds
            add("totalMoves", moves)
            add("hintsUsed", hints)
        }
        removeUnfinished(kind, number)
    }

    fun recordLoss(kind: GameKind, seconds: Int, moves: Int, hints: Int) {
        update(kind) {
            this["currentWinStreak"] = 0
            add("currentLoseStreak", 1)
            this["worstLoseStreak"] = maxOf(this["worstLoseStreak"] ?: 0, this["currentLoseStreak"] ?: 0)
            add("secondsPlayed", seconds)
            add("secondsToday", seconds)
            this["lastGameSeconds"] = seconds
            add("totalMoves", moves)
            add("hintsUsed", hints)
        }
    }

    fun removeUnfinished(kind: GameKind, number: Int) {
        unfinished = unfinished + (kind.raw to unfinished(kind).filter { it != number })
        persist()
    }

    fun clearUnfinished(kind: GameKind) {
        unfinished = unfinished + (kind.raw to emptyList())
        persist()
    }

    fun reset(kind: GameKind) {
        stats = stats + (kind.raw to GameStats())
        persist()
    }

    fun replaceAll(newStats: Map<String, GameStats>, newUnfinished: Map<String, List<Int>>) {
        stats = newStats
        unfinished = newUnfinished
        persist()
    }

    private fun persist() {
        val s = JSONObject()
        for ((k, v) in stats) s.put(k, JSONObject(v.values as Map<*, *>))
        val u = JSONObject()
        for ((k, v) in unfinished) u.put(k, JSONArray(v))
        prefs.edit().putString("stats", s.toString()).putString("unfinished", u.toString()).apply()
    }
}
