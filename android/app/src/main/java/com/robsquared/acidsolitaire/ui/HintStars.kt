package com.robsquared.acidsolitaire.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Sparkle Hint, matched to a recording of the original: the card to move gets a thin green outline, and a
 * little group of yellow stars bursts from its top-left corner, flies over the cards in an arc and settles
 * into a glow on the top-left corner of where it goes. Loops until the next move.
 * The same numbers are used on iPhone, Windows, the web and Linux.
 */
object HintSpec {
    val GREEN = Color(0xFF33EE33)
    const val PERIOD = 1.1f
    const val FLIGHT = 0.55f
    const val LAG = 0.07f
    const val ARC = 2.2f
    val OFFSETS = floatArrayOf(0f, 0.14f, -0.12f)

    /** [glint]: drawn with the sparkle2 art, else sparkle. */
    data class Star(val glint: Boolean, val x: Float, val y: Float, val size: Float, val alpha: Float, val rotation: Float, val glow: Float)

    fun stars(t: Float, x0: Float, y0: Float, x1: Float, y1: Float, cw: Float, ch: Float): List<Star> {
        val tc = t % PERIOD
        val out = ArrayList<Star>(5)
        fun ease(u: Float) = u * u * (3 - 2 * u)
        // the burst at the card being moved
        if (tc < 0.25f) out += Star(false, x0, y0, cw * (0.3f + 0.5f * tc / 0.25f), 1 - tc / 0.25f, 0f, cw * 0.3f)
        val len = hypot(x1 - x0, y1 - y0)
        if (len > 1f) {
            // higher arcs for longer sideways trips; never above the top of the board
            val lift = min(ARC * ch, 0.6f * abs(x1 - x0) + 0.8f * ch)
            val cx = (x0 + x1) / 2
            val cy = max(0f, min(y0, y1) - lift)
            OFFSETS.forEachIndexed { k, off ->
                val u = (tc - k * LAG) / FLIGHT
                if (u < 0f || u > 1f) return@forEachIndexed
                val e = ease(u)
                val a = 1 - e
                val x = a * a * x0 + 2 * a * e * cx + e * e * x1
                val y = a * a * y0 + 2 * a * e * cy + e * e * y1
                val s = sin(PI.toFloat() * u) * off * cw          // spread out mid-flight, together at both ends
                out += Star(true, x - (y1 - y0) / len * s, y + (x1 - x0) / len * s,
                    cw * 0.42f * (0.85f + 0.25f * sin(tc * 25 + k * 2)), 1f, tc * 6 + k, cw * 0.32f)
            }
        }
        // the glow where it lands
        if (tc > 0.5f) {
            val a = if (tc < 0.6f) (tc - 0.5f) / 0.1f else max(0f, 1 - (tc - 0.6f) / 0.5f)
            out += Star(true, x1, y1, cw * 0.6f, a, tc * 3, cw * 0.5f)
        }
        return out
    }
}

/**
 * Draws the hint's flying stars from [from] (the card to move) to [to] (where it goes); no outline on the
 * destination. With [from] null the hint is "deal from the deck": the deck at [to] gets the green outline.
 */
@Composable
fun HintStars(seq: Int, from: Rect?, to: Rect, cardW: Float, cardH: Float, modifier: Modifier = Modifier) {
    var t by remember(seq) { mutableFloatStateOf(0f) }
    LaunchedEffect(seq) {
        val start = withFrameNanos { it }
        while (true) withFrameNanos { now -> t = (now - start) / 1_000_000_000f }
    }
    val star = sprite("sparkle")
    val glint = sprite("sparkle2")
    Canvas(modifier.fillMaxSize()) {
        val src = from ?: to
        if (from == null) {
            drawRoundRect(HintSpec.GREEN, to.topLeft, to.size, CornerRadius(cardW * 0.09f),
                style = Stroke(max(2.5f * density, cardW * 0.05f)))
        }
        val inset = cardW * 0.1f
        for (s in HintSpec.stars(t, src.left + inset, src.top + inset, to.left + inset, to.top + inset, cardW, cardH)) {
            if (s.alpha <= 0f) continue
            if (s.glow > 0f) {
                drawCircle(
                    Brush.radialGradient(listOf(Color(1f, 1f, 0.75f, 0.75f), Color(1f, 1f, 0.47f, 0f)), Offset(s.x, s.y), s.glow),
                    radius = s.glow, center = Offset(s.x, s.y), alpha = s.alpha,
                )
            }
            val img = if (s.glint) glint else star
            withTransform({ rotate(s.rotation * 180f / PI.toFloat(), Offset(s.x, s.y)) }) {
                val half = s.size / 2
                drawImage(img, IntOffset.Zero, IntSize(img.width, img.height),
                    IntOffset((s.x - half).toInt(), (s.y - half).toInt()), IntSize(s.size.toInt(), s.size.toInt()),
                    alpha = s.alpha, filterQuality = FilterQuality.High)
            }
        }
    }
}
