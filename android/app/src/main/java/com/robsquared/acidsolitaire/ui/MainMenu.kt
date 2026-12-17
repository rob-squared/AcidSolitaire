package com.robsquared.acidsolitaire.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.robsquared.acidsolitaire.data.SoundEffect
import com.robsquared.acidsolitaire.data.SoundManager
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.Suit
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Collection screen: drifting wall of giant cards with the three game logos. */
@Composable
fun MainMenu(sound: SoundManager, onSelect: (GameKind) -> Unit) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = maxWidth
        val h = maxHeight
        val d: Dp = minOf(w * 0.44f, h * 0.24f, 260.dp)

        CardWall(Modifier.fillMaxSize())
        Box(
            Modifier.fillMaxSize().background(
                Brush.radialGradient(
                    0f to Color.White.copy(alpha = 0.35f), 0.5f to Color.Transparent, 1f to Color.Black.copy(alpha = 0.55f),
                    center = Offset(constraints.maxWidth / 2f, 0f),
                    radius = constraints.maxHeight * 0.9f,
                )
            )
        )

        Column(Modifier.fillMaxSize(), horizontalAlignment = Alignment.CenterHorizontally) {
            Image(
                sprite("title_collection"), contentDescription = "AcidSolitaire Collection",
                modifier = Modifier.padding(top = 40.dp).widthIn(max = minOf(w * 0.8f, 420.dp)).fillMaxWidth(),
                contentScale = ContentScale.FillWidth, filterQuality = FilterQuality.High,
            )
            Box(Modifier.weight(1f))
            Image(
                sprite("redmercury_logo"), contentDescription = "AcidSolitaire",
                modifier = Modifier.padding(bottom = 28.dp).widthIn(max = minOf(w * 0.45f, 230.dp)).fillMaxWidth(),
                contentScale = ContentScale.FillWidth, alpha = 0.85f,
            )
        }

        Box(Modifier.fillMaxSize()) {
            val center = Modifier.align(Alignment.Center)
            MenuLogo(GameKind.SPIDER, d, d * 0f, d * -0.38f, titleAbove = true, phase = 1f, sound, onSelect, center)
            MenuLogo(GameKind.SOLITAIRE, d, d * -0.5f, d * 0.42f, titleAbove = false, phase = -1f, sound, onSelect, center)
            MenuLogo(GameKind.FREECELL, d, d * 0.5f, d * 0.42f, titleAbove = false, phase = 0.5f, sound, onSelect, center)
        }
    }
}

@Composable
private fun MenuLogo(
    kind: GameKind, d: Dp, x: Dp, y: Dp, titleAbove: Boolean, phase: Float,
    sound: SoundManager, onSelect: (GameKind) -> Unit, modifier: Modifier = Modifier,
) {
    val scope = rememberCoroutineScope()
    val scale = remember { Animatable(1f) }
    val bob by rememberInfiniteTransition(label = "bob")
        .animateFloat(-1f, 1f, infiniteRepeatable(tween(2200), RepeatMode.Reverse), label = "bobValue")

    Column(
        modifier = modifier
            .offset(x, y + (4 * bob * phase).dp)
            .graphicsLayer {
                scaleX = scale.value
                scaleY = scale.value
            }
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                role = Role.Button,
                onClickLabel = "Play ${kind.title}",
            ) {
                scope.launch {
                    scale.animateTo(1.15f, spring(dampingRatio = 0.5f, stiffness = 600f))
                    delay(80)
                    scale.snapTo(1f)
                    onSelect(kind)
                }
            },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (titleAbove) MenuTitle(kind, d)
        Box(contentAlignment = Alignment.Center) {
            Image(
                sprite("logo_shadow"), contentDescription = null,
                modifier = Modifier.size(d * 1.17f).offset(d * 0.03f, d * 0.05f),
            )
            Image(
                sprite(kind.logoImage), contentDescription = kind.title,
                modifier = Modifier.size(d), filterQuality = FilterQuality.High,
            )
        }
        if (!titleAbove) MenuTitle(kind, d)
    }
}

@Composable
private fun MenuTitle(kind: GameKind, d: Dp) {
    Image(
        sprite(kind.titleTextImage), contentDescription = null,
        modifier = Modifier.height(d * 0.14f), contentScale = ContentScale.FillHeight,
    )
}

/** Slowly drifting grid of oversized playing cards drawn on a canvas. */
@Composable
private fun CardWall(modifier: Modifier = Modifier) {
    val measurer = rememberTextMeasurer(cacheSize = 64)
    val t by rememberSeconds()
    val density = LocalDensity.current
    Canvas(modifier.background(Color.Black)) {
        val cardW = maxOf(size.width / 3.4f, 90.dp.toPx())
        val cardH = cardW * 1.4f
        val gap = 8.dp.toPx()
        val rowH = cardH + gap
        val colW = cardW + gap
        val cols = (size.width / colW).toInt() + 3
        val rows = (size.height / rowH).toInt() + 3
        val vy = 14.dp.toPx()
        val vx = 6.dp.toPx()
        val shiftY = (t * vy) % rowH
        val shiftX = (t * vx) % colW
        val rowBase = (t * vy / rowH).toInt()
        val colBase = (t * vx / colW).toInt()
        val corner = CornerRadius(cardW * 0.07f)
        val style = TextStyle(fontSize = with(density) { (cardH * 0.36f).toSp() }, fontWeight = FontWeight.Light)

        for (r in 0 until rows) for (c in 0 until cols) {
            val seed = (r + rowBase) * 31L + (c + colBase) * 7L
            val n = (((seed * 2_654_435_761L) % 52) + 52) % 52
            val suit = Suit.entries[(n / 13).toInt()]
            val rank = (n % 13).toInt() + 1
            val label = when (rank) { 1 -> "A"; 11 -> "J"; 12 -> "Q"; 13 -> "K"; else -> rank.toString() } + suit.symbol
            val x = c * colW - shiftX - colW
            val y = r * rowH - shiftY - rowH
            drawRoundRect(Color.White, Offset(x, y), Size(cardW, cardH), corner)
            drawRoundRect(Color.Black, Offset(x, y), Size(cardW, cardH), corner, style = Stroke(3.dp.toPx()))
            val color = if (suit.isRed) Color(0xFFF2331A) else Color.Black
            val layout = measurer.measure(label, style.copy(color = color))
            drawText(
                layout,
                topLeft = Offset(x + (cardW - layout.size.width) / 2, y + (cardH - layout.size.height) / 2),
            )
        }
    }
}
