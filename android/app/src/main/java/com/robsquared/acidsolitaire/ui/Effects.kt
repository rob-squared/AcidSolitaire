package com.robsquared.acidsolitaire.ui

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectVerticalDragGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.json.JSONArray
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min

/**
 * Shared timing and geometry for the effects copied from the original app.
 * The iPhone, Windows, web and Linux versions use the same numbers so they all move alike.
 */
object EffectSpec {
    // Title letters drop in one at a time and bounce into place.
    const val TITLE_STAGGER = 0.09f
    const val TITLE_DURATION = 0.6f

    /** Vertical offset, in font sizes, for a letter [p] (0..1) through its drop. */
    fun titleOffset(p: Float): Float = when {
        p <= 0f -> -1.3f
        p >= 1f -> 0f
        else -> (-1.3 * exp(-3.6 * p) * cos(1.5 * PI * p)).toFloat()
    }

    // Fact ticker: each phrase slides in from the right, holds, then slides out to the left.
    const val TICKER_SLOT = 2.6f
    const val TICKER_SLIDE = 0.4f
    const val TICKER_PAUSE = 1.4f

    /** Horizontal offset, in widths, of phrase [j] at [t] seconds into the cycle, or null when it's off screen. */
    fun tickerOffset(j: Int, t: Float): Float? {
        val s = j * TICKER_SLOT
        if (t < s || t > s + TICKER_SLOT + TICKER_SLIDE) return null
        val e = ((t - s) / TICKER_SLIDE).coerceIn(0f, 1f)
        val x = ((t - s - TICKER_SLOT) / TICKER_SLIDE).coerceIn(0f, 1f)
        val easeOut = 1f - (1f - e) * (1f - e)
        return (1f - easeOut) * 0.75f - x * x * 0.75f
    }

    fun tickerCycle(count: Int) = count * TICKER_SLOT + TICKER_SLIDE + TICKER_PAUSE

    // Win crawl: lines lie on a floor and slide toward you from the horizon.
    const val HORIZON = 0.52f
    const val D_MIN = 0.6f
    const val D_START = 3.8f
    const val D_FAR = 4.2f
    const val GAP = 0.7f
    const val SPEED = 1.0f
    const val FONT = 0.075f
    const val DRAG_SCALE = 2.2f
    const val RELAX = 0.7f

    fun crawlCycle(count: Int) = count * GAP + (D_FAR - D_MIN)

    fun crawlDistance(i: Int, scroll: Float, count: Int): Float {
        val c = crawlCycle(count)
        var v = (D_START - D_MIN + i * GAP - scroll) % c
        if (v < 0) v += c
        return D_MIN + v
    }
}

/** The 500 facts shown on the win screen; one is picked at random for each win. */
object FactLibrary {
    private var all: List<Pair<String, String>>? = null

    private fun load(context: Context): List<Pair<String, String>> = all ?: runCatching {
        val res = context.resources.getIdentifier("facts", "raw", context.packageName)
        val text = context.resources.openRawResource(res).bufferedReader().use { it.readText() }
        val arr = JSONArray(text)
        List(arr.length()) { i -> arr.getJSONObject(i).let { it.getString("c") to it.getString("t") } }
    }.getOrDefault(emptyList()).also { all = it }

    fun randomPhrases(context: Context): List<String> {
        val f = load(context).randomOrNull() ?: return listOf("Thanks For Playing")
        return listOf("${f.first} Fact") + chunk(f.second)
    }

    /** Greedy word wrap into phrases of at most [max] characters. */
    fun chunk(text: String, max: Int = 20): List<String> {
        val out = ArrayList<String>()
        var cur = ""
        for (w in text.split(' ').filter { it.isNotEmpty() }) {
            cur = when {
                cur.isEmpty() -> w
                cur.length + 1 + w.length <= max -> "$cur $w"
                else -> { out += cur; w }
            }
        }
        if (cur.isNotEmpty()) out += cur
        return out
    }
}

/** The original used Futura; Android doesn't ship it, so this is the plain sans-serif. */
val AcidFont = FontFamily.SansSerif

// ------------------------------------------------------------------ title

/** The game's name in the top-right corner; each letter drops in and bounces into place. */
@Composable
fun AnimatedTitle(text: String, modifier: Modifier = Modifier, fontSize: Float = 18f) {
    val total = text.length * EffectSpec.TITLE_STAGGER + EffectSpec.TITLE_DURATION
    var t by remember(text) { mutableFloatStateOf(0f) }
    LaunchedEffect(text) {
        val start = withFrameNanos { it }
        while (t < total) withFrameNanos { now -> t = (now - start) / 1_000_000_000f }
    }
    val done = t >= total
    val density = LocalDensity.current
    val sizePx = with(density) { fontSize.sp.toPx() }
    Row(modifier) {
        text.forEachIndexed { i, ch ->
            val p = (t - i * EffectSpec.TITLE_STAGGER) / EffectSpec.TITLE_DURATION
            Text(
                ch.toString(),
                style = TextStyle(
                    color = Color.White, fontSize = fontSize.sp, fontFamily = AcidFont,
                    shadow = Shadow(Color.Black.copy(alpha = 0.7f), Offset(1f, 1.5f), 3f),
                ),
                modifier = Modifier.graphicsLayer {
                    translationY = if (done) 0f else EffectSpec.titleOffset(p) * sizePx
                    alpha = if (done || p > 0f) 1f else 0f
                },
            )
        }
    }
}

// ------------------------------------------------------------------ fact ticker

/** The fact, a phrase at a time: each slides in from the right, holds, then slides off to the left. */
@Composable
fun FactTicker(phrases: List<String>, modifier: Modifier = Modifier) {
    val t by rememberSeconds()
    val measurer = rememberTextMeasurer()
    Canvas(modifier) {
        val tc = t % EffectSpec.tickerCycle(phrases.size)
        val fs = (size.width * 0.05f).coerceIn(15.sp.toPx(), 26.sp.toPx())
        val style = TextStyle(color = Color(0xFFC2C2C2), fontSize = fs.toSp(), fontFamily = AcidFont)
        phrases.forEachIndexed { j, s ->
            val x = EffectSpec.tickerOffset(j, tc) ?: return@forEachIndexed
            val layout = measurer.measure(s, style)
            drawText(layout, topLeft = Offset(size.width / 2 + x * size.width - layout.size.width / 2, size.height / 2 - layout.size.height / 2))
        }
    }
}

// ------------------------------------------------------------------ win crawl

/** Each stats line lies on a floor and slides from the horizon toward you, growing as it comes.
 *  Drag up or down to scrub it back and forth. */
@Composable
fun WinCrawl(lines: List<String>, modifier: Modifier = Modifier) {
    var scroll by remember { mutableFloatStateOf(0f) }
    var velocity by remember { mutableFloatStateOf(EffectSpec.SPEED) }
    var dragging by remember { mutableFloatStateOf(0f) }        // 1 while a finger is down
    var dragVelocity by remember { mutableFloatStateOf(0f) }
    var lastDragNanos by remember { mutableFloatStateOf(0f) }

    LaunchedEffect(Unit) {
        var last = withFrameNanos { it }
        while (true) {
            withFrameNanos { now ->
                val dt = min((now - last) / 1_000_000_000f, 0.1f)
                last = now
                if (dragging == 0f) {
                    velocity = EffectSpec.SPEED + (velocity - EffectSpec.SPEED) * exp(-dt / EffectSpec.RELAX)
                    scroll += velocity * dt
                }
            }
        }
    }

    val measurer = rememberTextMeasurer()
    val layouts = remember(lines) {
        lines.map { measurer.measure(it, TextStyle(color = Color.White, fontSize = BASE_SP.sp, fontFamily = AcidFont), softWrap = false) }
    }
    Canvas(
        modifier.pointerInput(Unit) {
            detectVerticalDragGestures(
                onDragStart = { dragging = 1f; dragVelocity = 0f; lastDragNanos = System.nanoTime().toFloat() },
                onDragEnd = { dragging = 0f; velocity = dragVelocity.coerceIn(-8f, 8f) },
                onDragCancel = { dragging = 0f },
            ) { change, dy ->
                change.consume()
                val floor = size.height * (1 - EffectSpec.HORIZON)
                val ds = dy / max(floor, 1f) * EffectSpec.DRAG_SCALE
                val now = System.nanoTime().toFloat()
                val dt = max((now - lastDragNanos) / 1_000_000_000f, 0.001f)
                lastDragNanos = now
                scroll += ds
                dragVelocity = dragVelocity * 0.6f + ds / dt * 0.4f
            }
        }
    ) {
        val h = size.height
        val basePx = BASE_SP.sp.toPx()
        val horizon = h * EffectSpec.HORIZON
        val floor = h - horizon
        lines.forEachIndexed { i, s ->
            val d = EffectSpec.crawlDistance(i, scroll, lines.size)
            if (d > EffectSpec.D_FAR) return@forEachIndexed
            val y = horizon + floor / d
            val fs = h * EffectSpec.FONT / d * (if (i < 2) 1.15f else 1f)
            if (y - fs > h + fs) return@forEachIndexed
            val alpha = ((EffectSpec.D_FAR - d) / 1.0f).coerceIn(0f, 1f)
            // Laid out once at a fixed size and scaled, so the line keeps its exact shape as it grows
            // (re-laying it out at every size makes it shimmy sideways).
            val layout = layouts[i]
            val k = fs / basePx
            withTransform({
                translate(size.width / 2, y)
                scale(k, k, pivot = Offset.Zero)
            }) {
                drawText(layout, alpha = alpha, topLeft = Offset(-layout.size.width / 2f, -layout.firstBaseline))
            }
        }
    }
}

private const val BASE_SP = 100f

// ------------------------------------------------------------------ splash

/** The launch screen: the AcidSolitaire logo at the top, the collection badge in the bottom-right corner. */
@Composable
fun SplashScreen(modifier: Modifier = Modifier) {
    BoxWithConstraints(modifier.background(Color.Black)) {
        val w = maxWidth.value
        val h = maxHeight.value
        val u = min(w / 640f, h / 1136f)
        Image(
            sprite("splash_logo"), contentDescription = "AcidSolitaire",
            modifier = Modifier
                .offset { IntOffset((((w - 640 * u) / 2 + 84 * u).dp).roundToPx(), ((h * 0.18f).dp).roundToPx()) }
                .size((464 * u).dp, (140 * u).dp),
            contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.High,
        )
        Image(
            sprite("splash_collection"), contentDescription = "AcidSolitaire Collection",
            modifier = Modifier
                .offset { IntOffset(((w - 608 * u).dp).roundToPx(), ((h - 247 * u).dp).roundToPx()) }
                .size((608 * u).dp, (247 * u).dp),
            contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.High,
        )
        Box(Modifier.fillMaxSize())
    }
}
