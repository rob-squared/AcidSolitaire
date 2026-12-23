package com.robsquared.acidsolitaire.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.robsquared.acidsolitaire.data.SoundEffect
import com.robsquared.acidsolitaire.game.GameController
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.SeededGenerator
import kotlinx.coroutines.delay
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading

private const val BURST_INTERVAL = 0.8f
private const val BURST_LIFE = 1.9f

/** "You Win!" screen: a starfield above a blue floor, with the stats sliding toward you along the floor
 *  (drag up or down to scrub them back and forth) and a random fact ticking across the top. */
@Composable
fun WinOverlay(kind: GameKind, lines: List<String>, game: GameController) {
    val context = LocalContext.current
    val phrases = remember { FactLibrary.randomPhrases(context) }
    LaunchedEffect(Unit) {
        while (true) {
            delay((BURST_INTERVAL * 1000).toLong())
            game.sound.play(SoundEffect.FIREWORK, 0.5f)
        }
    }
    // The stats crawl and fact ticker are drawn as pictures; TalkBack gets them as text.
    Box(
        Modifier.fillMaxSize().clipToBounds().background(Color.Black)
            .clearAndSetSemantics { contentDescription = (lines + phrases).joinToString(". "); heading() }
    ) {
        Image(
            sprite("bg_starfield"), contentDescription = null,
            modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop, alpha = 0.9f,
        )
        // The blue floor, from the horizon down.
        Canvas(Modifier.fillMaxSize()) {
            val top = size.height * EffectSpec.HORIZON
            drawRect(
                Brush.verticalGradient(listOf(Color(0xE108084D), Color(0xE1171794)), startY = top, endY = size.height),
                topLeft = Offset(0f, top), size = Size(size.width, size.height - top),
            )
        }
        Fireworks(Modifier.fillMaxSize())
        Image(
            sprite(kind.logoImage), contentDescription = null, alpha = 0.4f,
            modifier = Modifier.align(Alignment.TopStart).windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(start = 12.dp, top = 56.dp).size(64.dp),
        )
        WinCrawl(lines, Modifier.fillMaxSize())
        FactTicker(
            phrases,
            Modifier.align(Alignment.TopCenter).windowInsetsPadding(WindowInsets.safeDrawing)
                .padding(top = 28.dp).fillMaxWidth().height(34.dp),
        )
    }
}

/** Particle fireworks drawn with the original firework sprite. */
@Composable
private fun Fireworks(modifier: Modifier = Modifier) {
    val spot = sprite("firework_spot")
    val t by rememberSeconds()
    val colors = remember {
        listOf(Color.Red, Color.Yellow, Color.Green, Color.Cyan, Color(0xFFFF66CC), Color(0xFFFF9900), Color(0xFF9933FF), Color.White)
    }
    Canvas(modifier) {
        val newest = (t / BURST_INTERVAL).toInt()
        val oldest = maxOf(0, newest - (BURST_LIFE / BURST_INTERVAL).toInt() - 1)
        val gravity = 60.dp.toPx()
        for (burst in oldest..newest) {
            val age = t - burst * BURST_INTERVAL
            if (age < 0f || age >= BURST_LIFE) continue
            val rng = SeededGenerator((burst.toLong() * 7919L).toULong())
            fun r01() = (rng.next() % 1000uL).toFloat() / 1000f
            val ox = size.width * (0.15f + 0.7f * r01())
            val oy = size.height * (0.12f + 0.4f * r01())
            val color = colors[(rng.next() % colors.size.toULong()).toInt()]
            val speed = min(size.width, size.height) * (0.22f + 0.12f * r01())
            val fade = 1f - age / BURST_LIFE
            val s = 18.dp.toPx() * (0.5f + fade)
            for (p in 0 until 36) {
                val angle = p / 36.0 * 2 * Math.PI
                val x = ox + (cos(angle) * speed * age).toFloat()
                val y = oy + (sin(angle) * speed * age).toFloat() + gravity * age * age
                drawImage(
                    image = spot,
                    srcOffset = IntOffset.Zero,
                    srcSize = IntSize(spot.width, spot.height),
                    dstOffset = IntOffset((x - s / 2).toInt(), (y - s / 2).toInt()),
                    dstSize = IntSize(s.toInt(), s.toInt()),
                    alpha = fade,
                    colorFilter = ColorFilter.tint(color, BlendMode.Modulate),
                    blendMode = BlendMode.Plus,
                )
            }
        }
    }
}
