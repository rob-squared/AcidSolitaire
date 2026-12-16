package com.robsquared.acidsolitaire

import android.os.Bundle
import android.view.Window
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import com.robsquared.acidsolitaire.ui.SplashScreen
import kotlinx.coroutines.delay
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.viewmodel.compose.viewModel
import com.robsquared.acidsolitaire.game.GameController
import com.robsquared.acidsolitaire.ui.GameScreen
import com.robsquared.acidsolitaire.ui.MainMenu

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        WindowCompat.getInsetsController(window, window.decorView).apply {
            hide(WindowInsetsCompat.Type.statusBars())
            systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        }
        setContent { AcidSolitaireApp(window = window) }
    }
}

@Composable
fun AcidSolitaireApp(window: Window, game: GameController = viewModel()) {
    // Like the original, reopen straight into the last game when there is one.
    var showMenu by rememberSaveable { mutableStateOf(!game.hasSavedGame) }
    var showSplash by rememberSaveable { mutableStateOf(true) }

    LaunchedEffect(Unit) {
        delay(2400)
        showSplash = false
    }

    // Status bar on or off, from Settings (always off behind the launch screen).
    val statusBar = game.settings.showStatusBar && !showSplash
    LaunchedEffect(statusBar) {
        WindowCompat.getInsetsController(window, window.decorView).apply {
            if (statusBar) show(WindowInsetsCompat.Type.statusBars()) else hide(WindowInsetsCompat.Type.statusBars())
        }
    }

    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { game.pause() }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { game.resume() }

    BackHandler(enabled = !showMenu) {
        game.save()
        showMenu = true
    }

    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
        Crossfade(targetState = if (showSplash) 0 else if (showMenu) 1 else 2, animationSpec = tween(350), label = "screen") { screen ->
            if (screen == 0) {
                SplashScreen(Modifier.fillMaxSize())
            } else if (screen == 1) {
                MainMenu(game.sound) { kind ->
                    game.switchTo(kind)
                    showMenu = false
                }
            } else {
                GameScreen(game) {
                    game.save()
                    showMenu = true
                }
            }
        }
    }
}
