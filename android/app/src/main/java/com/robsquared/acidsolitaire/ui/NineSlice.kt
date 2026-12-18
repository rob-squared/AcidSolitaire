package com.robsquared.acidsolitaire.ui

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Draws [image] behind the content, stretched to fit like the iPhone version's resizable images: the corners
 * stay their natural size (the cap insets, in image pixels = dp, since the original art is 1x) and only the
 * middle stretches. Used for the original yellow and orange stats boxes so every platform shows the same art.
 */
fun Modifier.nineSlice(image: ImageBitmap, left: Int, top: Int, right: Int, bottom: Int): Modifier = drawBehind {
    val w = size.width
    val h = size.height
    var dl = left.dp.toPx(); var dr = right.dp.toPx(); var dt = top.dp.toPx(); var db = bottom.dp.toPx()
    // if the box is smaller than its corners, shrink the corners to fit
    val sx = min(1f, w / (dl + dr)); dl *= sx; dr *= sx
    val sy = min(1f, h / (dt + db)); dt *= sy; db *= sy
    val srcX = intArrayOf(0, left, image.width - right, image.width)
    val srcY = intArrayOf(0, top, image.height - bottom, image.height)
    val dstX = floatArrayOf(0f, dl, w - dr, w)
    val dstY = floatArrayOf(0f, dt, h - db, h)
    for (row in 0..2) for (col in 0..2) {
        val sw = srcX[col + 1] - srcX[col]
        val sh = srcY[row + 1] - srcY[row]
        val x0 = dstX[col].roundToInt(); val x1 = dstX[col + 1].roundToInt()
        val y0 = dstY[row].roundToInt(); val y1 = dstY[row + 1].roundToInt()
        if (sw <= 0 || sh <= 0 || x1 <= x0 || y1 <= y0) continue
        drawImage(
            image,
            srcOffset = IntOffset(srcX[col], srcY[row]), srcSize = IntSize(sw, sh),
            dstOffset = IntOffset(x0, y0), dstSize = IntSize(x1 - x0, y1 - y0),
            filterQuality = FilterQuality.High,
        )
    }
}
