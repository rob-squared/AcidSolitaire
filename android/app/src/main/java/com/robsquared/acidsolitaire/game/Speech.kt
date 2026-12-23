package com.robsquared.acidsolitaire.game

import android.view.View
import android.view.accessibility.AccessibilityManager
import java.lang.ref.WeakReference

/**
 * Speaks short messages through TalkBack (moves, deals, hints, wins). Does nothing when TalkBack is off.
 * The game screen attaches its view while it is showing.
 */
object Speech {
    private var view: WeakReference<View>? = null

    fun attach(v: View) { view = WeakReference(v) }
    fun detach(v: View) { if (view?.get() === v) view = null }

    val isOn: Boolean
        get() {
            val v = view?.get() ?: return false
            val am = v.context.getSystemService(AccessibilityManager::class.java) ?: return false
            return am.isEnabled && am.isTouchExplorationEnabled
        }

    fun say(text: String) {
        if (text.isBlank() || !isOn) return
        val v = view?.get() ?: return
        @Suppress("DEPRECATION")
        v.postDelayed({ v.announceForAccessibility(text) }, 150)
    }
}
