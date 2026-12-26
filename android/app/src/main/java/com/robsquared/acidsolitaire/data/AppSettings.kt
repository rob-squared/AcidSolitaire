package com.robsquared.acidsolitaire.data

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.robsquared.acidsolitaire.model.CardBack
import com.robsquared.acidsolitaire.model.CardStyle
import com.robsquared.acidsolitaire.model.GameKind

enum class WallpaperMode(val raw: String) {
    BUILTIN("builtin"), PHOTO("photo"), ALBUM("album");

    companion object {
        fun fromRaw(raw: String?) = entries.firstOrNull { it.raw == raw }
    }
}

data class BuiltinWallpaper(val id: String, val title: String, val tiled: Boolean) {
    /** Android resource names are lowercase; ids match the iOS version for backups. */
    val drawableName: String get() = id.lowercase()

    companion object {
        val all = listOf(
            BuiltinWallpaper("bg_galaxy", "Spiral Galaxy", false),
            BuiltinWallpaper("bg_ocean", "Ocean", false),
            BuiltinWallpaper("bg_beach", "Beach", false),
            BuiltinWallpaper("bg_felt", "Green Felt", false),
            BuiltinWallpaper("bg_marbles", "Glass Marbles", false),
        )
        const val DEFAULT_ID = "bg_felt"

        /** The original four backgrounds were replaced; a saved old one becomes the closest new one. */
        fun canonical(id: String) = when (id) {
            "bg_starfield" -> "bg_galaxy"
            "bg_water" -> "bg_ocean"
            "bg_circuitBoard", "bg_pinstripes" -> DEFAULT_ID
            else -> id
        }

        fun named(id: String): BuiltinWallpaper {
            val c = canonical(id)
            return all.firstOrNull { it.id == c } ?: all.first { it.id == DEFAULT_ID }
        }
    }
}

/** Every user setting. Observable from Compose and saved as it changes. Keys match the iOS app. */
class AppSettings(context: Context) {
    private val prefs: SharedPreferences = context.getSharedPreferences("settings", Context.MODE_PRIVATE)

    private var _volume by mutableStateOf(prefs.getFloat("volume", 0.8f))
    private var _drawCount by mutableStateOf(prefs.getInt("drawCount", 1))
    private var _spiderSuits by mutableStateOf(prefs.getInt("spiderSuits", 1))
    private var _cardStyle by mutableStateOf(CardStyle.fromRaw(prefs.getString("cardStyle", null)) ?: CardStyle.STANDARD)
    private var _cardBack by mutableStateOf(CardBack.fromRaw(prefs.getString("cardBack", null)) ?: CardBack.BLUE)
    private var _tapToMove by mutableStateOf(prefs.getBoolean("tapToMove", true))
    private var _autoMove by mutableStateOf(prefs.getBoolean("autoMoveToFoundation", true))
    private var _wallpaperMode by mutableStateOf(WallpaperMode.fromRaw(prefs.getString("wallpaperMode", null)) ?: WallpaperMode.BUILTIN)
    private var _builtinWallpaper by mutableStateOf(
        BuiltinWallpaper.canonical(prefs.getString("builtinWallpaper", BuiltinWallpaper.DEFAULT_ID) ?: BuiltinWallpaper.DEFAULT_ID))
    private var _albumIdentifier by mutableStateOf(prefs.getString("albumIdentifier", "") ?: "")
    private var _albumTitle by mutableStateOf(prefs.getString("albumTitle", "") ?: "")
    private var _randomOnWin by mutableStateOf(prefs.getBoolean("randomWallpaperOnWin", false))
    private var _lastKind by mutableStateOf(GameKind.fromRaw(prefs.getString("lastKind", null)) ?: GameKind.SOLITAIRE)
    private var _showStatusBar by mutableStateOf(prefs.getBoolean("showStatusBar", true))
    private var _haptics by mutableStateOf(prefs.getBoolean("haptics", true))

    /** 0 = muted, 1 = full volume. Applies to every sound the app makes. */
    var volume: Float
        get() = _volume
        set(v) { _volume = v.coerceIn(0f, 1f); prefs.edit().putFloat("volume", _volume).apply() }

    var drawCount: Int
        get() = _drawCount
        set(v) { _drawCount = v; prefs.edit().putInt("drawCount", v).apply() }

    var spiderSuits: Int
        get() = _spiderSuits
        set(v) { _spiderSuits = v; prefs.edit().putInt("spiderSuits", v).apply() }

    var cardStyle: CardStyle
        get() = _cardStyle
        set(v) { _cardStyle = v; prefs.edit().putString("cardStyle", v.raw).apply() }

    var cardBack: CardBack
        get() = _cardBack
        set(v) { _cardBack = v; prefs.edit().putString("cardBack", v.raw).apply() }

    var tapToMove: Boolean
        get() = _tapToMove
        set(v) { _tapToMove = v; prefs.edit().putBoolean("tapToMove", v).apply() }

    var autoMoveToFoundation: Boolean
        get() = _autoMove
        set(v) { _autoMove = v; prefs.edit().putBoolean("autoMoveToFoundation", v).apply() }

    var wallpaperMode: WallpaperMode
        get() = _wallpaperMode
        set(v) { _wallpaperMode = v; prefs.edit().putString("wallpaperMode", v.raw).apply() }

    var builtinWallpaper: String
        get() = _builtinWallpaper
        set(v) { _builtinWallpaper = v; prefs.edit().putString("builtinWallpaper", v).apply() }

    var albumIdentifier: String
        get() = _albumIdentifier
        set(v) { _albumIdentifier = v; prefs.edit().putString("albumIdentifier", v).apply() }

    var albumTitle: String
        get() = _albumTitle
        set(v) { _albumTitle = v; prefs.edit().putString("albumTitle", v).apply() }

    var randomWallpaperOnWin: Boolean
        get() = _randomOnWin
        set(v) { _randomOnWin = v; prefs.edit().putBoolean("randomWallpaperOnWin", v).apply() }

    var lastKind: GameKind
        get() = _lastKind
        set(v) { _lastKind = v; prefs.edit().putString("lastKind", v.raw).apply() }

    /** Show the system status bar (time, battery) above the game, like the original. */
    var showStatusBar: Boolean
        get() = _showStatusBar
        set(v) { _showStatusBar = v; prefs.edit().putBoolean("showStatusBar", v).apply() }

    /** A light tap you can feel when you touch a card. */
    var haptics: Boolean
        get() = _haptics
        set(v) { _haptics = v; prefs.edit().putBoolean("haptics", v).apply() }

    // ---------------------------------------------------------------- backup

    fun exportValues(): Map<String, String> = mapOf(
        "volume" to volume.toString(),
        "drawCount" to drawCount.toString(),
        "spiderSuits" to spiderSuits.toString(),
        "cardStyle" to cardStyle.raw,
        "cardBack" to cardBack.raw,
        "tapToMove" to tapToMove.toString(),
        "autoMoveToFoundation" to autoMoveToFoundation.toString(),
        "wallpaperMode" to wallpaperMode.raw,
        "builtinWallpaper" to builtinWallpaper,
        "albumIdentifier" to albumIdentifier,
        "albumTitle" to albumTitle,
        "randomWallpaperOnWin" to randomWallpaperOnWin.toString(),
        "lastKind" to lastKind.raw,
        "showStatusBar" to showStatusBar.toString(),
        "haptics" to haptics.toString(),
    )

    fun importValues(v: Map<String, String>) {
        v["volume"]?.toFloatOrNull()?.let { volume = it }
        v["drawCount"]?.toIntOrNull()?.takeIf { it == 1 || it == 3 }?.let { drawCount = it }
        v["spiderSuits"]?.toIntOrNull()?.takeIf { it in listOf(1, 2, 4) }?.let { spiderSuits = it }
        CardStyle.fromRaw(v["cardStyle"])?.let { cardStyle = it }
        CardBack.fromRaw(v["cardBack"])?.let { cardBack = it }
        v["tapToMove"]?.toBooleanStrictOrNull()?.let { tapToMove = it }
        v["autoMoveToFoundation"]?.toBooleanStrictOrNull()?.let { autoMoveToFoundation = it }
        WallpaperMode.fromRaw(v["wallpaperMode"])?.let { wallpaperMode = it }
        v["builtinWallpaper"]?.let { builtinWallpaper = BuiltinWallpaper.canonical(it) }
        v["albumIdentifier"]?.let { albumIdentifier = it }
        v["albumTitle"]?.let { albumTitle = it }
        v["randomWallpaperOnWin"]?.toBooleanStrictOrNull()?.let { randomWallpaperOnWin = it }
        GameKind.fromRaw(v["lastKind"])?.let { lastKind = it }
        v["showStatusBar"]?.toBooleanStrictOrNull()?.let { showStatusBar = it }
        v["haptics"]?.toBooleanStrictOrNull()?.let { haptics = it }
    }
}
