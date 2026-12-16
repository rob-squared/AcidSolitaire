package com.robsquared.acidsolitaire.data

import android.util.Base64
import android.util.Xml
import com.robsquared.acidsolitaire.model.GameKind
import org.xmlpull.v1.XmlPullParser
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/**
 * Same XML format as the iOS app, so a backup made on one platform restores on the other.
 *
 * <AcidSolitaireBackup version="1" created="...">
 *   <Settings><Setting key="volume" value="0.8"/>…</Settings>
 *   <Stats><Game kind="solitaire" played="12" won="9" …/>…</Stats>
 *   <Unfinished><Game kind="solitaire" numbers="123,456"/>…</Unfinished>
 *   <SavedGames><Game kind="solitaire">base64 JSON</Game>…</SavedGames>
 * </AcidSolitaireBackup>
 */
object BackupXml {
    private const val ROOT = "AcidSolitaireBackup"

    class RestoreException(message: String) : Exception(message)

    fun suggestedFileName(): String {
        val f = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        return "AcidSolitaire Backup ${f.format(Date())}.xml"
    }

    fun make(settings: AppSettings, stats: StatsStore, savedBoards: Map<GameKind, String>): ByteArray {
        val iso = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
        val x = StringBuilder()
        x.append("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n")
        x.append("<$ROOT version=\"1\" created=\"${esc(iso.format(Date()))}\">\n")

        x.append("  <Settings>\n")
        for ((k, v) in settings.exportValues().toSortedMap()) {
            x.append("    <Setting key=\"${esc(k)}\" value=\"${esc(v)}\"/>\n")
        }
        x.append("  </Settings>\n")

        x.append("  <Stats>\n")
        for (kind in GameKind.entries) {
            val s = stats.stats(kind)
            x.append("    <Game kind=\"${kind.raw}\"")
            for ((key, _) in GameStats.fields) x.append(" $key=\"${s[key]}\"")
            x.append("/>\n")
        }
        x.append("  </Stats>\n")

        x.append("  <Unfinished>\n")
        for (kind in GameKind.entries) {
            x.append("    <Game kind=\"${kind.raw}\" numbers=\"${stats.unfinished(kind).joinToString(",")}\"/>\n")
        }
        x.append("  </Unfinished>\n")

        x.append("  <SavedGames>\n")
        for ((kind, json) in savedBoards) {
            val b64 = Base64.encodeToString(json.toByteArray(), Base64.NO_WRAP)
            x.append("    <Game kind=\"${kind.raw}\">$b64</Game>\n")
        }
        x.append("  </SavedGames>\n")
        x.append("</$ROOT>\n")
        return x.toString().toByteArray()
    }

    data class Restored(
        val settings: Map<String, String>,
        val stats: Map<String, GameStats>,
        val unfinished: Map<String, List<Int>>,
        val boards: Map<GameKind, String>,
    )

    fun parse(data: ByteArray): Restored {
        val root = try {
            parseTree(data)
        } catch (e: Exception) {
            throw RestoreException("The file couldn't be read as XML.")
        }
        if (root.name != ROOT) throw RestoreException("This isn't an AcidSolitaire backup file.")

        val settings = root.child("Settings")?.children.orEmpty()
            .filter { it.name == "Setting" }
            .mapNotNull { n -> n.attrs["key"]?.let { k -> n.attrs["value"]?.let { k to it } } }
            .toMap()

        val stats = root.child("Stats")?.children.orEmpty()
            .filter { it.name == "Game" && GameKind.fromRaw(it.attrs["kind"]) != null }
            .associate { n ->
                n.attrs["kind"]!! to GameStats(GameStats.fields.mapNotNull { (k, _) -> n.attrs[k]?.toIntOrNull()?.let { k to it } }.toMap())
            }

        val unfinished = root.child("Unfinished")?.children.orEmpty()
            .filter { it.name == "Game" && GameKind.fromRaw(it.attrs["kind"]) != null }
            .associate { n -> n.attrs["kind"]!! to (n.attrs["numbers"] ?: "").split(",").mapNotNull { it.trim().toIntOrNull() } }

        val boards = HashMap<GameKind, String>()
        for (n in root.child("SavedGames")?.children.orEmpty()) {
            val kind = GameKind.fromRaw(n.attrs["kind"]) ?: continue
            val json = runCatching { String(Base64.decode(n.text.trim(), Base64.DEFAULT)) }.getOrNull() ?: continue
            if (BoardJson.decode(json) != null) boards[kind] = json
        }
        return Restored(settings, stats, unfinished, boards)
    }

    private fun esc(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
        .replace("\"", "&quot;").replace("'", "&apos;")

    private class Node(val name: String, val attrs: Map<String, String>) {
        val children = mutableListOf<Node>()
        val textBuilder = StringBuilder()
        val text: String get() = textBuilder.toString()
        fun child(name: String) = children.firstOrNull { it.name == name }
    }

    private fun parseTree(data: ByteArray): Node {
        val p = Xml.newPullParser()
        p.setFeature(XmlPullParser.FEATURE_PROCESS_NAMESPACES, false)
        p.setInput(data.inputStream(), null)
        val stack = ArrayDeque<Node>()
        var root: Node? = null
        while (true) {
            when (p.next()) {
                XmlPullParser.START_TAG -> {
                    val attrs = (0 until p.attributeCount).associate { p.getAttributeName(it) to p.getAttributeValue(it) }
                    val n = Node(p.name, attrs)
                    stack.lastOrNull()?.children?.add(n)
                    if (root == null) root = n
                    stack.addLast(n)
                }
                XmlPullParser.TEXT -> stack.lastOrNull()?.textBuilder?.append(p.text)
                XmlPullParser.END_TAG -> stack.removeLastOrNull()
                XmlPullParser.END_DOCUMENT -> break
            }
        }
        return root ?: throw RestoreException("Empty file")
    }
}
