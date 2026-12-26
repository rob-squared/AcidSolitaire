@file:OptIn(ExperimentalMaterial3Api::class)

package com.robsquared.acidsolitaire.ui

import android.content.Intent
import android.net.Uri
import android.provider.Settings as AndroidSettings
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.robsquared.acidsolitaire.R
import com.robsquared.acidsolitaire.data.BackupXml
import com.robsquared.acidsolitaire.data.BuiltinWallpaper
import com.robsquared.acidsolitaire.data.GameStats
import com.robsquared.acidsolitaire.data.PhotoAlbum
import com.robsquared.acidsolitaire.data.SoundEffect
import com.robsquared.acidsolitaire.data.WallpaperMode
import com.robsquared.acidsolitaire.game.GameController
import com.robsquared.acidsolitaire.model.Card
import com.robsquared.acidsolitaire.model.CardStyle
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.Suit
import kotlinx.coroutines.launch
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import com.robsquared.acidsolitaire.model.CardBack
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected

private enum class Route(val title: String) {
    MAIN(""), STATS("Stats Details"), SELECT_GAME("Select Game"), UNFINISHED("Unfinished Games"),
    BACKGROUND("Background"), ALBUMS("Choose Album"), GENERAL("General"), ABOUT("About"), HELP("How to Play"),
}

/** The info-button screen: stats, game selection, settings, backup and about. */
@Composable
fun SettingsScreen(game: GameController, onClose: () -> Unit) {
    val stack = remember { mutableStateListOf(Route.MAIN) }
    val route = stack.last()
    fun push(r: Route) { stack.add(r) }
    fun pop() { if (stack.size > 1) stack.removeAt(stack.lastIndex) else onClose() }

    BackHandler { pop() }

    Surface(Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.surface) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text(if (route == Route.MAIN) game.kind.title else route.title) },
                    navigationIcon = {
                        if (route == Route.MAIN) {
                            TextButton(onClick = onClose) { Text("Done") }
                        } else {
                            IconButton(onClick = { pop() }) {
                                Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Back")
                            }
                        }
                    },
                    actions = {
                        if (route == Route.UNFINISHED) {
                            TextButton(
                                onClick = { game.stats.clearUnfinished(game.kind) },
                                enabled = game.stats.unfinished(game.kind).isNotEmpty(),
                            ) { Text("Clear") }
                        }
                    },
                )
            },
        ) { padding ->
            Box(Modifier.padding(padding).fillMaxSize()) {
                when (route) {
                    Route.MAIN -> MainSettings(game, ::push)
                    Route.STATS -> StatsDetails(game)
                    Route.SELECT_GAME -> SelectGame(game, onClose)
                    Route.UNFINISHED -> UnfinishedGames(game, onClose)
                    Route.BACKGROUND -> BackgroundSettings(game, ::push)
                    Route.ALBUMS -> AlbumPicker(game) { pop() }
                    Route.GENERAL -> GeneralSettings(game)
                    Route.ABOUT -> About()
                    Route.HELP -> HowToPlay()
                }
            }
        }
    }
}

// ------------------------------------------------------------------ shared pieces

@Composable
private fun SectionHeader(text: String) {
    Text(
        text.uppercase(),
        style = MaterialTheme.typography.labelMedium,
        color = MaterialTheme.colorScheme.primary,
        modifier = Modifier.padding(start = 16.dp, top = 20.dp, bottom = 6.dp).semantics { heading() },
    )
}

@Composable
private fun Footer(text: String) {
    Text(
        text,
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
    )
}

@Composable
private fun NavRow(title: String, subtitle: String? = null, icon: ImageBitmap? = null, trailing: String? = null, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Image(icon, contentDescription = null, modifier = Modifier.size(28.dp))
            Spacer(Modifier.width(12.dp))
        }
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            if (subtitle != null) {
                Text(subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        if (trailing != null) {
            Text(trailing, color = MaterialTheme.colorScheme.onSurfaceVariant, style = MaterialTheme.typography.bodyMedium)
        }
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun SwitchRow(title: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onChange(!checked) }.padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

@Composable
private fun <T> Segmented(options: List<Pair<T, String>>, selected: T, modifier: Modifier = Modifier, onSelect: (T) -> Unit) {
    SingleChoiceSegmentedButtonRow(modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)) {
        options.forEachIndexed { i, (value, label) ->
            SegmentedButton(
                selected = value == selected,
                onClick = { onSelect(value) },
                shape = SegmentedButtonDefaults.itemShape(index = i, count = options.size),
            ) { Text(label, maxLines = 1) }
        }
    }
}

@Composable
private fun ScrollPage(content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 24.dp), content = content)
}

private fun toast(context: android.content.Context, text: String) =
    Toast.makeText(context, text, Toast.LENGTH_SHORT).show()

// ------------------------------------------------------------------ main page

@Composable
private fun MainSettings(game: GameController, push: (Route) -> Unit) {
    val context = LocalContext.current
    var pendingRestore by remember { mutableStateOf<ByteArray?>(null) }
    var volumeBeforeMute by remember { mutableFloatStateOf(0.8f) }

    val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("text/xml")) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        runCatching {
            context.contentResolver.openOutputStream(uri)?.use { it.write(game.makeBackup()) }
        }.onSuccess { toast(context, "Backup saved.") }
            .onFailure { toast(context, it.message ?: "Couldn't save the backup.") }
    }
    val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@rememberLauncherForActivityResult
        pendingRestore = runCatching { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } }.getOrNull()
        if (pendingRestore == null) toast(context, "Couldn't read that file.")
    }

    ScrollPage {
        SectionHeader("Stats")
        StatsCard(game)
        NavRow("Stats Details") { push(Route.STATS) }

        SectionHeader("Games")
        NavRow("Select Game", "Select game style, or play a specific game number") { push(Route.SELECT_GAME) }
        NavRow("Unfinished Games", "Replay lost games to boost win percentage") { push(Route.UNFINISHED) }

        SectionHeader("Settings")
        NavRow("Select Background Image") { push(Route.BACKGROUND) }

        val volume = game.settings.volume
        Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Game Sound", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                Text(if (volume < 0.005f) "Muted" else "${(volume * 100).toInt()}%", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = {
                    if (volume > 0.005f) {
                        volumeBeforeMute = volume
                        game.settings.volume = 0f
                    } else {
                        game.settings.volume = maxOf(volumeBeforeMute, 0.2f)
                        game.sound.play(SoundEffect.TICK)
                    }
                }) {
                    Icon(
                        if (volume < 0.005f) Icons.AutoMirrored.Filled.VolumeOff else Icons.AutoMirrored.Filled.VolumeUp,
                        contentDescription = if (volume < 0.005f) "Unmute" else "Mute",
                    )
                }
                Slider(
                    value = volume,
                    onValueChange = { game.settings.volume = it },
                    onValueChangeFinished = { game.sound.play(SoundEffect.FOUNDATION) },
                    modifier = Modifier.weight(1f).semantics { contentDescription = "Volume" },
                )
            }
        }
        SwitchRow("Haptic Feedback", game.settings.haptics) { game.settings.haptics = it }

        NavRow("General", icon = sprite("icon_general")) { push(Route.GENERAL) }

        SectionHeader("Backup & Restore")
        NavRow("Export Backup (XML)") { exporter.launch(BackupXml.suggestedFileName()) }
        NavRow("Restore from Backup…") {
            importer.launch(arrayOf("text/xml", "application/xml", "text/plain", "application/octet-stream", "*/*"))
        }
        Footer("Saves your settings, stats, unfinished game list and games in progress to an XML file. Backups work with the iPhone version too.")

        SectionHeader("Other Stuff")
        NavRow("About", icon = sprite("icon_about")) { push(Route.ABOUT) }
        NavRow("How to Play", icon = sprite("icon_help")) { push(Route.HELP) }
    }

    pendingRestore?.let { data ->
        AlertDialog(
            onDismissRequest = { pendingRestore = null },
            title = { Text("Restore Backup?") },
            text = { Text("Replace your current settings, stats and saved games with this backup?") },
            confirmButton = {
                TextButton(onClick = {
                    pendingRestore = null
                    try {
                        game.restoreBackup(data)
                        toast(context, "Backup restored.")
                    } catch (e: Exception) {
                        toast(context, e.message ?: "Couldn't restore that backup.")
                    }
                }) { Text("Restore") }
            },
            dismissButton = { TextButton(onClick = { pendingRestore = null }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun StatsCard(game: GameController) {
    val s = game.stats.stats(game.kind)
    val gray = Color(0xFF8C8C8C)
    // Read as one sentence instead of separate numbers.
    Column(
        Modifier.padding(horizontal = 12.dp).clearAndSetSemantics {
            contentDescription = "Won ${s.won} of ${s.played} games, ${s.winPercentage.toInt()} percent. " +
                "Game number ${game.kind.numberPrefix}${game.board.gameNumber}. Current win streak ${s["currentWinStreak"]}."
        }
    ) {
        // The original yellow box art, stretched like the iPhone version (same look on every platform).
        // heightIn(min=…) rather than a fixed height, so larger system text grows the box instead of crowding it.
        Box(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 190.dp)
                .nineSlice(sprite("box_yellow"), 24, 24, 24, 24)
                .padding(horizontal = 18.dp, vertical = 10.dp),
            contentAlignment = Alignment.Center,
        ) {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                Row(Modifier.fillMaxWidth()) {
                    Column(Modifier.weight(1f)) {
                        Text("Won", color = gray, fontSize = 22.sp)
                        Text("${s.won}", color = gray, fontSize = 22.sp)
                    }
                    Column(horizontalAlignment = Alignment.End) {
                        Text("Played", color = gray, fontSize = 22.sp)
                        Text("${s.played}", color = gray, fontSize = 22.sp)
                    }
                }
                Text("Win Percentage", color = gray, fontSize = 22.sp)
                Text("${s.winPercentage.toInt()}%", color = gray, fontSize = 60.sp, fontWeight = FontWeight.Medium)
            }
        }
        Spacer(Modifier.height(6.dp))
        // The original orange box art. Equal padding above and below, centred, and free to grow with the text size.
        Row(
            Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp)
                .nineSlice(sprite("box_orange"), 18, 14, 18, 14)
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text("Game #", color = Color.White, fontWeight = FontWeight.SemiBold)
                Text("${game.kind.numberPrefix}${game.board.gameNumber}", color = Color.White, fontWeight = FontWeight.SemiBold)
            }
            Column(horizontalAlignment = Alignment.End) {
                Text("Win Streak", color = Color.White, fontWeight = FontWeight.SemiBold)
                Text("${s["currentWinStreak"]}", color = Color.White, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

// ------------------------------------------------------------------ stats details

@Composable
private fun StatsDetails(game: GameController) {
    var kind by remember { mutableStateOf(game.kind) }
    var confirmReset by remember { mutableStateOf(false) }
    val s = game.stats.stats(kind)
    ScrollPage {
        Segmented(GameKind.entries.map { it to it.shortTitle }, kind) { kind = it }
        StatRow("Win Percentage", "%.2f%%".format(s.winPercentage))
        for ((key, label) in GameStats.fields) {
            if (key != "todayStamp") StatRow(label, s[key].toString())
        }
        Spacer(Modifier.height(16.dp))
        TextButton(onClick = { confirmReset = true }, modifier = Modifier.padding(horizontal = 8.dp)) {
            Text("Reset ${kind.shortTitle} Stats", color = MaterialTheme.colorScheme.error)
        }
    }
    if (confirmReset) {
        AlertDialog(
            onDismissRequest = { confirmReset = false },
            title = { Text("Reset Stats?") },
            text = { Text("Reset all ${kind.shortTitle} stats? This can't be undone.") },
            confirmButton = {
                TextButton(onClick = { game.stats.reset(kind); confirmReset = false }) { Text("Reset") }
            },
            dismissButton = { TextButton(onClick = { confirmReset = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun StatRow(label: String, value: String) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
        Text(label, modifier = Modifier.weight(1f))
        Text(value, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    HorizontalDivider(Modifier.padding(start = 16.dp))
}

// ------------------------------------------------------------------ games

@Composable
private fun SelectGame(game: GameController, close: () -> Unit) {
    var kind by remember { mutableStateOf(game.kind) }
    var number by remember { mutableStateOf("") }

    fun play(n: Int?) {
        if (kind != game.kind) game.switchTo(kind)
        game.newGame(n)
        close()
    }

    ScrollPage {
        SectionHeader("Game Style")
        Segmented(GameKind.entries.map { it to it.shortTitle }, kind) { kind = it }
        OutlinedButton(onClick = { play(null) }, modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
            Text("Play a Random ${kind.shortTitle} Game")
        }

        SectionHeader("Specific Game")
        OutlinedTextField(
            value = number,
            onValueChange = { v -> number = v.filter { it.isDigit() }.take(9) },
            label = { Text("Game number") },
            singleLine = true,
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp),
        )
        Button(
            onClick = { play(number.toIntOrNull()) },
            enabled = number.toIntOrNull() != null,
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp),
        ) { Text("Play Game #${number.ifEmpty { "…" }}") }
        Footer("The same number always deals the same cards — on Android and iPhone — so you can replay a game or challenge a friend.")
    }
}

@Composable
private fun UnfinishedGames(game: GameController, close: () -> Unit) {
    val list = game.stats.unfinished(game.kind)
    if (list.isEmpty()) {
        Text(
            "No unfinished ${game.kind.shortTitle} games.",
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(16.dp),
        )
        return
    }
    LazyColumn(Modifier.fillMaxSize()) {
        items(list, key = { it }) { n ->
            val inProgress = n == game.board.gameNumber && !game.board.finished
            Row(
                Modifier
                    .fillMaxWidth()
                    .clickable {
                        if (!inProgress) game.newGame(n)
                        close()
                    }
                    .padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Game #${game.kind.numberPrefix}$n", modifier = Modifier.weight(1f))
                if (inProgress) Text("In progress", color = MaterialTheme.colorScheme.onSurfaceVariant)
                IconButton(onClick = { game.stats.removeUnfinished(game.kind, n) }) {
                    Icon(Icons.Filled.Delete, contentDescription = "Remove")
                }
            }
            HorizontalDivider(Modifier.padding(start = 16.dp))
        }
    }
}

// ------------------------------------------------------------------ background

@Composable
private fun BackgroundSettings(game: GameController, push: (Route) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val settings = game.settings
    val wallpaper = game.wallpaper
    var showDenied by remember { mutableStateOf(false) }

    val photoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch { wallpaper.usePhoto(uri) }
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        if (result.values.any { it }) push(Route.ALBUMS) else showDenied = true
    }

    ScrollPage {
        Box(
            Modifier.padding(16.dp).fillMaxWidth().height(180.dp).clip(RoundedCornerShape(12.dp)),
            contentAlignment = Alignment.Center,
        ) {
            WallpaperBackground(settings, wallpaper, Modifier.fillMaxSize())
            if (wallpaper.isLoading) CircularProgressIndicator(color = Color.White)
        }

        SectionHeader("Built-in")
        for (w in BuiltinWallpaper.all) {
            Row(
                Modifier.fillMaxWidth().clickable { wallpaper.useBuiltin(w.id) }.padding(horizontal = 16.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Image(
                    sprite(w.drawableName), contentDescription = null,
                    modifier = Modifier.size(44.dp).clip(RoundedCornerShape(6.dp)), contentScale = ContentScale.Crop,
                )
                Spacer(Modifier.width(12.dp))
                Text(w.title, modifier = Modifier.weight(1f))
                if (settings.wallpaperMode == WallpaperMode.BUILTIN && settings.builtinWallpaper == w.id) {
                    Icon(Icons.Filled.Check, contentDescription = "Selected", tint = MaterialTheme.colorScheme.primary)
                }
            }
        }

        SectionHeader("Your Photos")
        NavRow("Choose a Photo…", trailing = if (settings.wallpaperMode == WallpaperMode.PHOTO) "✓ " else null) {
            photoPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        }
        NavRow(
            "Choose an Album…",
            trailing = if (settings.wallpaperMode == WallpaperMode.ALBUM) "✓ ${settings.albumTitle} " else null,
        ) {
            if (wallpaper.hasPhotoAccess()) push(Route.ALBUMS) else permission.launch(wallpaper.readPermissions())
        }
        Footer("Pick a whole album and the background is chosen at random from its photos.")

        Spacer(Modifier.height(8.dp))
        SwitchRow("New Random Background on Win", settings.randomWallpaperOnWin) { settings.randomWallpaperOnWin = it }
        TextButton(
            onClick = { scope.launch { wallpaper.shuffle() } },
            enabled = settings.wallpaperMode != WallpaperMode.PHOTO,
            modifier = Modifier.padding(horizontal = 8.dp),
        ) { Text("Shuffle Now") }
        Footer(
            if (settings.wallpaperMode == WallpaperMode.ALBUM)
                "Each time you win, a different photo from \"${settings.albumTitle}\" becomes the background."
            else
                "Each time you win, the background changes to a different one. Choose an album to shuffle through your own photos."
        )
    }

    if (showDenied) {
        AlertDialog(
            onDismissRequest = { showDenied = false },
            title = { Text("Photos Access Needed") },
            text = { Text("Allow access to your photos to use an album as the background.") },
            confirmButton = {
                TextButton(onClick = {
                    showDenied = false
                    context.startActivity(
                        Intent(AndroidSettings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
                    )
                }) { Text("Open Settings") }
            },
            dismissButton = { TextButton(onClick = { showDenied = false }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun AlbumPicker(game: GameController, done: () -> Unit) {
    val scope = rememberCoroutineScope()
    val albums by produceState<List<PhotoAlbum>?>(initialValue = null) { value = game.wallpaper.loadAlbums() }
    val list = albums
    when {
        list == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
        list.isEmpty() -> Text("No albums with photos were found.", modifier = Modifier.padding(16.dp))
        else -> LazyColumn(Modifier.fillMaxSize()) {
            items(list, key = { it.id }) { album ->
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clickable {
                            scope.launch {
                                game.wallpaper.useAlbum(album)
                                done()
                            }
                        }
                        .padding(horizontal = 16.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    AlbumThumb(game, album)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(album.title)
                        Text("${album.count} photos", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    if (game.settings.wallpaperMode == WallpaperMode.ALBUM && game.settings.albumIdentifier == album.id) {
                        Icon(Icons.Filled.Check, contentDescription = "Selected", tint = MaterialTheme.colorScheme.primary)
                    }
                }
            }
        }
    }
}

@Composable
private fun AlbumThumb(game: GameController, album: PhotoAlbum) {
    val thumb by produceState<ImageBitmap?>(initialValue = null, album.id) { value = game.wallpaper.thumbnail(album) }
    Box(Modifier.size(56.dp).clip(RoundedCornerShape(6.dp)).background(Color.Gray.copy(alpha = 0.25f))) {
        thumb?.let { Image(it, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop) }
    }
}

// ------------------------------------------------------------------ general

private val sampleCards = listOf(
    Card(0, Suit.SPADES, 1, true),
    Card(1, Suit.HEARTS, 12, true),
    Card(2, Suit.DIAMONDS, 10, true),
    Card(3, Suit.CLUBS, 7, true),
)

@Composable
private fun GeneralSettings(game: GameController) {
    val s = game.settings
    ScrollPage {
        SectionHeader("Rules")
        Text("Solitaire Draw", modifier = Modifier.padding(horizontal = 16.dp))
        Segmented(listOf(1 to "Draw 1", 3 to "Draw 3"), s.drawCount) { s.drawCount = it }
        Text("Spider Suits", modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))
        Segmented(listOf(1 to "1 Suit", 2 to "2 Suits", 4 to "4 Suits"), s.spiderSuits) { s.spiderSuits = it }
        Footer("Rule changes apply to your next new game.")

        SectionHeader("Cards")
        Segmented(CardStyle.entries.map { it to it.title }, s.cardStyle) { s.cardStyle = it }
        Row(
            Modifier.fillMaxWidth().padding(vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
        ) {
            for (c in sampleCards) {
                Image(
                    sprite(c.imageName(s.cardStyle)), contentDescription = null,
                    modifier = Modifier.size(54.dp, 75.dp), contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.High,
                )
            }
            Image(sprite(s.cardBack.imageName), contentDescription = null, modifier = Modifier.size(54.dp, 75.dp), contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.High)
        }
        CardBackPicker(s.cardBack) { s.cardBack = it }

        SectionHeader("Moving Cards")
        SwitchRow("Tap to Move", s.tapToMove) { s.tapToMove = it }
        SwitchRow("Auto-Move to Foundation", s.autoMoveToFoundation) { s.autoMoveToFoundation = it }
        Footer("You can drag cards back off the foundation piles. A card you drag off stays where you put it and won't be auto-moved back.")

        SectionHeader("Display")
        SwitchRow("Status Bar", s.showStatusBar) { s.showStatusBar = it }
        Footer("Shows the time and battery along the top of the screen while you play.")
    }
}

// ------------------------------------------------------------------ about

@Composable
private fun About() {
    val context = LocalContext.current
    val version = remember {
        runCatching { context.packageManager.getPackageInfo(context.packageName, 0).versionName }.getOrNull() ?: ""
    }
    val legal = remember {
        runCatching { context.resources.openRawResource(R.raw.legal).bufferedReader().use { it.readText() } }.getOrDefault("")
    }
    ScrollPage {
        Column(Modifier.fillMaxWidth().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Image(sprite("logo_solitaire"), contentDescription = null, modifier = Modifier.size(110.dp))
            Spacer(Modifier.height(12.dp))
            Text("AcidSolitaire Collection", style = MaterialTheme.typography.titleLarge)
            Text("Version $version", color = MaterialTheme.colorScheme.onSurfaceVariant)
            val uriHandler = LocalUriHandler.current
            TextButton(onClick = { uriHandler.openUri("https://sites.google.com/rob-squared.com/acidsolitaire/home") }) {
                Text("Privacy Policy")
            }
            Spacer(Modifier.height(8.dp))
            Text(
                legal, style = MaterialTheme.typography.bodySmall, textAlign = TextAlign.Center,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

// ------------------------------------------------------------------ how to play

/** "How to Play": the rules of Klondike, Spider and Freecell, from res/raw/help.json (the same text every platform shows). */
@Composable
private fun HowToPlay() {
    val context = LocalContext.current
    val blocks = remember {
        runCatching {
            val id = context.resources.getIdentifier("help", "raw", context.packageName)
            val arr = org.json.JSONArray(context.resources.openRawResource(id).bufferedReader().use { it.readText() })
            List(arr.length()) { arr.getJSONObject(it) }
        }.getOrDefault(emptyList())
    }
    ScrollPage {
        Column(Modifier.padding(horizontal = 20.dp)) {
            blocks.forEachIndexed { i, b ->
                when {
                    b.has("h") -> Row(
                        Modifier.padding(top = if (i == 0) 12.dp else 22.dp, bottom = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        if (b.has("game")) {
                            Image(sprite("logo_" + b.getString("game")), contentDescription = null, modifier = Modifier.size(44.dp))
                            Spacer(Modifier.width(12.dp))
                        }
                        Text(b.getString("h"), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.semantics { heading() })
                    }
                    b.has("p") -> Text(b.getString("p"), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(vertical = 4.dp))
                    b.has("li") -> Row(Modifier.padding(start = 4.dp, top = 3.dp, bottom = 3.dp)) {
                        Text("•", style = MaterialTheme.typography.bodyMedium)
                        Spacer(Modifier.width(8.dp))
                        Text(b.getString("li"), style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }
    }
}

/** Card Back: the five backs as small cards with their names; the chosen one has a ring. */
@Composable
private fun CardBackPicker(selected: CardBack, onSelect: (CardBack) -> Unit) {
    Text("Card Back", modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 8.dp))
    Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 8.dp)) {
        for (back in CardBack.entries) {
            val on = back == selected
            Column(
                Modifier
                    .weight(1f)
                    .clickable(role = Role.RadioButton) { onSelect(back) }
                    .semantics { this.selected = on },
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Image(
                    sprite(back.imageName), contentDescription = null,
                    modifier = Modifier
                        .border(3.dp, if (on) MaterialTheme.colorScheme.primary else Color.Transparent, RoundedCornerShape(7.dp))
                        .padding(3.dp)
                        .size(44.dp, 61.dp),
                    contentScale = ContentScale.FillBounds, filterQuality = FilterQuality.High,
                )
                Text(back.title, style = MaterialTheme.typography.labelSmall, modifier = Modifier.padding(top = 4.dp))
            }
        }
    }
}
