package com.robsquared.acidsolitaire.data

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

enum class SoundEffect(val resName: String) {
    // Matched against a recording of the original. A card move is three tones: the high tick when you touch it,
    // the low plink as it lifts, then an echoing plink as it lands (the brighter one on a foundation).
    // Dealing from the stock is the low plink alone; a new deal is the start riff alone.
    TICK("tapplinktrimmed"),
    HINT("reversetapplinkecho"),
    DRAW("tapplinklow"),
    LAND("tapplinkechoattenuated"),
    FOUNDATION("homeplinkecho16bit44khztrimmed"),
    RECYCLE("tapreverseechorecycle_tuned"),
    NEW_GAME("startriff_tuned"),
    WIN("winsong2_tuned"),
    LOSE("losesongquicktweaked_tuned"),
    FIREWORK("fireworksexplosion"),
}

/** Plays the original sound effects at the global volume chosen in Settings. */
class SoundManager(context: Context, private val volume: () -> Float) {
    private val pool: SoundPool = SoundPool.Builder()
        .setMaxStreams(10)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_GAME)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
        )
        .build()

    private val ids = HashMap<SoundEffect, Int>()

    init {
        for (e in SoundEffect.entries) {
            val res = context.resources.getIdentifier(e.resName, "raw", context.packageName)
            if (res != 0) ids[e] = pool.load(context, res, 1)
        }
    }

    private val handler = android.os.Handler(android.os.Looper.getMainLooper())

    fun playAfter(effect: SoundEffect, millis: Long) {
        handler.postDelayed({ play(effect) }, millis)
    }

    fun play(effect: SoundEffect, volumeScale: Float = 1f) {
        val v = volume() * volumeScale
        if (v <= 0.001f) return
        val id = ids[effect] ?: return
        pool.play(id, v, v, 1, 0, 1f)
    }
}
