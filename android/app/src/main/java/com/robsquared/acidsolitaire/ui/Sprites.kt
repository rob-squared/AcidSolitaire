package com.robsquared.acidsolitaire.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext

/** Loads the original art by name (cards, buttons, logos) once and keeps it in memory. */
object Sprites {
    private val cache = HashMap<String, ImageBitmap>()

    fun get(context: Context, name: String): ImageBitmap = cache.getOrPut(name) {
        val res = context.resources.getIdentifier(name.lowercase(), "drawable", context.packageName)
        val opts = BitmapFactory.Options().apply { inScaled = false }
        val bmp = if (res != 0) BitmapFactory.decodeResource(context.resources, res, opts) else null
        (bmp ?: Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)).asImageBitmap()
    }
}

@Composable
fun sprite(name: String): ImageBitmap {
    val context = LocalContext.current
    return remember(name) { Sprites.get(context, name) }
}

/** Seconds since this composable first appeared, updated every frame. */
@Composable
fun rememberSeconds(): State<Float> {
    val t = remember { mutableFloatStateOf(0f) }
    LaunchedEffect(Unit) {
        val start = withFrameNanos { it }
        while (true) {
            withFrameNanos { now -> t.floatValue = (now - start) / 1_000_000_000f }
        }
    }
    return t
}
