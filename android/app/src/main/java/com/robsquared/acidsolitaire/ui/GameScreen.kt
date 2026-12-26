package com.robsquared.acidsolitaire.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.round
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.robsquared.acidsolitaire.data.AppSettings
import com.robsquared.acidsolitaire.data.BuiltinWallpaper
import com.robsquared.acidsolitaire.data.WallpaperManager
import com.robsquared.acidsolitaire.data.WallpaperMode
import com.robsquared.acidsolitaire.game.GameController
import com.robsquared.acidsolitaire.game.MovesStatus
import com.robsquared.acidsolitaire.model.CardBack
import com.robsquared.acidsolitaire.model.CardStyle
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.PileRef
import kotlinx.coroutines.delay
import androidx.compose.ui.platform.LocalView
import androidx.compose.runtime.DisposableEffect
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.disabled
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import com.robsquared.acidsolitaire.game.Speech

private data class DragState(val ids: List<Int>, val offset: Offset)

@Composable
fun GameScreen(game: GameController, onMenu: () -> Unit) {
    // TalkBack announcements (moves, hints, wins) go through this screen's view.
    val view = LocalView.current
    DisposableEffect(view) {
        Speech.attach(view)
        onDispose { Speech.detach(view) }
    }
    var showSettings by remember { mutableStateOf(false) }
    var showFinder by remember { mutableStateOf(false) }
    var drag by remember { mutableStateOf<DragState?>(null) }
    // "Are you sure?" sheet for New Game and Restart: the button label and what it does.
    var confirm by remember { mutableStateOf<Pair<String, () -> Unit>?>(null) }
    val askNewGame: () -> Unit = {
        if (game.needsConfirmation) {
            confirm = "Deal A New Game" to { game.newGame() }
        } else {
            game.newGame()
        }
    }
    val askRestart: () -> Unit = {
        if (game.needsConfirmation) {
            confirm = "Restart Current Game" to { game.restart() }
        } else {
            game.restart()
        }
    }

    Box(Modifier.fillMaxSize()) {
        WallpaperBackground(game.settings, game.wallpaper, Modifier.fillMaxSize())

        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            BoxWithConstraints(Modifier.weight(1f).fillMaxWidth()) {
                val density = LocalDensity.current
                val w = constraints.maxWidth.toFloat()
                val h = constraints.maxHeight.toFloat()
                val topInset = with(density) { 26.dp.toPx() }
                val kind = game.kind
                val layout = remember(kind, w, h) { BoardLayout(kind, w, h, topInset, density.density) }
                val board = game.board
                val placements = remember(board, layout) { layout.placements(board) }
                val layoutState = rememberUpdatedState(layout)
                val placementsState = rememberUpdatedState(placements)

                Box(
                    Modifier
                        .fillMaxSize()
                        .pointerInput(Unit) {
                            awaitEachGesture {
                                val down = awaitFirstDown(requireUnconsumed = false)
                                val lay = layoutState.value
                                val pls = placementsState.value
                                val hit = pls.filter { it.rect.contains(down.position) }.maxByOrNull { it.z }
                                val ids = if (hit != null && hit.pile != PileRef.Stock) {
                                    game.draggableRun(hit.card.id) ?: emptyList()
                                } else emptyList()
                                val slop = 6.dp.toPx()
                                val tapDistance = 8.dp.toPx()
                                var total = Offset.Zero
                                var lifted = false
                                while (true) {
                                    val event = awaitPointerEvent()
                                    val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                    total = change.position - down.position
                                    if (!change.pressed) break
                                    if (!lifted && ids.isNotEmpty() && total.getDistance() > slop) {
                                        lifted = true
                                        game.playPickup()
                                    }
                                    if (lifted) {
                                        drag = DragState(ids, total)
                                        change.consume()
                                    }
                                }
                                when {
                                    total.getDistance() < tapDistance -> {
                                        drag = null
                                        if (hit != null) game.tapCard(hit.card.id)
                                        else if (lay.slotRect(PileRef.Stock).contains(down.position)) game.tapStock()
                                    }
                                    lifted -> {
                                        val lead = pls.firstOrNull { it.card.id == ids.first() }
                                        drag = null
                                        if (lead != null) {
                                            game.drop(ids.first(), lay.dropCandidates(lead.rect.translate(total), game.board))
                                        }
                                    }
                                    else -> drag = null
                                }
                            }
                        }
                ) {
                    Slots(game, layout)

                    val d = drag
                    for (p in placements) {
                        key(p.card.id) {
                            val dragIndex = d?.ids?.indexOf(p.card.id) ?: -1
                            BoardCard(
                                p = p,
                                dragOffset = if (dragIndex >= 0) d?.offset else null,
                                dragIndex = dragIndex,
                                style = game.settings.cardStyle,
                                back = game.settings.cardBack,
                                hinted = p.card.id == game.hintCardId,
                                peek = p.card.id in game.foundCardIds,
                                cornerRadius = layout.cardW * 0.09f,
                            )
                        }
                    }

                    game.hintTarget?.let { target ->
                        val r = if (target is PileRef.Tableau) {
                            val last = layout.tableauOffsets(board.tableau[target.index]).lastOrNull()
                            if (last != null) layout.cardRect(target.index, layout.tableauY + last) else layout.slotRect(target)
                        } else layout.slotRect(target)
                        // Sparkle Hint: stars fly from the card to move to where it goes.
                        val from = game.hintCardId?.let { id -> placements.firstOrNull { it.card.id == id }?.rect }
                        HintStars(game.hintSeq, from, r, layout.cardW, layout.cardH, Modifier.zIndex(20_000f))
                    }

                    // What TalkBack sees instead of the card pictures: one element per pile (BoardAccessibility.kt).
                    BoardAccessibilityLayer(game, layout, board, Modifier.zIndex(30_000f))
                }

                MessageBanners(game, Modifier.fillMaxSize())
            }

            GameToolbar(
                game, onMenu = onMenu, onNewGame = askNewGame, onRestart = askRestart,
                onInfo = { showSettings = true }, onFinder = { showFinder = true },
            )
        }

        // The win screen covers the whole screen, edge to edge, including the toolbar row.
        // Only the New Game button stays, in its usual spot.
        if (game.showWin) {
            WinOverlay(game.kind, game.winLines(), game)
            Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
                Box(Modifier.weight(1f))
                GameToolbar(game, onMenu = onMenu, onNewGame = { game.newGame() }, onRestart = {}, onInfo = {}, onFinder = {}, onlyNewGame = true)
            }
        }

        // The game's name drops in, letter by letter, whenever a game is opened.
        key(game.kind) {
            AnimatedTitle(
                game.kind.title,
                Modifier.align(Alignment.TopEnd).windowInsetsPadding(WindowInsets.safeDrawing).padding(top = 1.dp, end = 6.dp)
                    .clearAndSetSemantics { contentDescription = game.kind.title; heading() },
            )
        }

        confirm?.let { (label, action) ->
            ConfirmSheet(label, onConfirm = { confirm = null; action() }, onCancel = { confirm = null })
        }

        if (showSettings) {
            SettingsScreen(game) { showSettings = false }
        }
        if (showFinder) {
            CardFinderDialog(game) { showFinder = false }
        }
    }
}

/**
 * "One Useful Move Left" (bottom) and "No Moves Left" (center). Kept in its own function so
 * AnimatedVisibility isn't resolved against the surrounding Column's scope.
 */
@Composable
private fun MessageBanners(game: GameController, modifier: Modifier = Modifier) {
    Box(modifier) {
        AnimatedVisibility(
            visible = game.movesStatus == MovesStatus.ONE_LEFT && !game.showWin,
            modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 6.dp),
            enter = slideInHorizontally { it } + fadeIn(),
            exit = slideOutHorizontally { -it } + fadeOut(),
        ) {
            MessageBand("One Useful Move Left")
        }

        AnimatedVisibility(
            visible = game.movesStatus == MovesStatus.NONE && !game.showWin,
            modifier = Modifier.align(Alignment.Center),
            enter = slideInHorizontally { it } + fadeIn(),
            exit = slideOutHorizontally { -it } + fadeOut(),
        ) {
            NoMovesBanner(game.noMovesLines())
        }
    }
}

@Composable
private fun Slots(game: GameController, layout: BoardLayout) {
    val b = game.board
    b.foundations.indices.forEach { SlotImage("slot_green", layout.slotRect(PileRef.Foundation(it)), 78f / 72f) }
    b.cells.indices.forEach { SlotImage("slot_yellow", layout.slotRect(PileRef.Cell(it)), 78f / 72f) }
    b.tableau.indices.forEach { SlotImage("slot_empty", layout.slotRect(PileRef.Tableau(it)), 1f, alpha = 0.55f) }
    if (b.kind == GameKind.SOLITAIRE && b.stock.isEmpty()) {
        SlotImage(
            if (b.waste.isEmpty()) "slot_empty" else "slot_recycle",
            layout.slotRect(PileRef.Stock), 81f / 72f,
            alpha = if (b.waste.isEmpty()) 0.4f else 1f,
        )
    }
}

@Composable
private fun SlotImage(name: String, rect: androidx.compose.ui.geometry.Rect, scale: Float, alpha: Float = 1f) {
    val density = LocalDensity.current
    val w = rect.width * scale
    val h = rect.height * scale
    Image(
        sprite(name), contentDescription = null,
        modifier = Modifier
            .offset { IntOffset((rect.center.x - w / 2).toInt(), (rect.center.y - h / 2).toInt()) }
            .size(with(density) { w.toDp() }, with(density) { h.toDp() }),
        contentScale = ContentScale.FillBounds,
        alpha = alpha,
        filterQuality = FilterQuality.High,
    )
}

@Composable
private fun BoardCard(
    p: CardPlacement,
    dragOffset: Offset?,
    dragIndex: Int,
    style: CardStyle,
    back: CardBack,
    hinted: Boolean,
    peek: Boolean,
    cornerRadius: Float,
) {
    val density = LocalDensity.current
    val dragging = dragOffset != null
    val target = p.rect.topLeft + (dragOffset ?: Offset.Zero)
    val anim = remember { Animatable(target, Offset.VectorConverter) }
    LaunchedEffect(target, dragging) {
        if (dragging) anim.snapTo(target)
        else anim.animateTo(target, tween(180, easing = FastOutSlowInEasing))
    }
    val face = p.card.faceUp || peek
    val shape = RoundedCornerShape(with(density) { cornerRadius.toDp() })

    Box(
        Modifier
            .zIndex(if (dragging) 10_000f + dragIndex else p.z)
            .offset { anim.value.round() }
            .size(with(density) { p.rect.width.toDp() }, with(density) { p.rect.height.toDp() })
            .graphicsLayer {
                val s = if (dragging) 1.06f else 1f
                scaleX = s
                scaleY = s
            }
            .then(if (dragging) Modifier.shadow(8.dp, shape) else Modifier)
    ) {
        Image(
            sprite(if (face) p.card.imageName(style) else back.imageName),
            contentDescription = null,   // TalkBack reads whole piles instead (BoardAccessibility.kt)
            modifier = Modifier.fillMaxSize(),
            contentScale = ContentScale.FillBounds,
            filterQuality = FilterQuality.High,
        )
        if (hinted) {
            val w = maxOf(2.5.dp, with(density) { (p.rect.width * 0.05f).toDp() })
            Box(Modifier.fillMaxSize().border(w, HintSpec.GREEN, shape))
        } else if (peek) {
            Box(Modifier.fillMaxSize().border(3.dp, Color(0xFFFF9900), shape))
        }
    }
}


// ------------------------------------------------------------------ toolbar

private data class Floater(val slot: Int, val image: String, val label: String, val id: Long = System.nanoTime())

/** The original eight-button bar: collection, new game, restart (green), info, card finder,
 *  redo (orange), undo (red), hint. Pressing a button magnifies it and floats a copy up with its name. */
@Composable
private fun GameToolbar(
    game: GameController,
    onMenu: () -> Unit,
    onNewGame: () -> Unit,
    onRestart: () -> Unit,
    onInfo: () -> Unit,
    onFinder: () -> Unit,
    onlyNewGame: Boolean = false,   // win screen: other slots stay empty so New Game lines up
) {
    val h = onlyNewGame
    var floater by remember { mutableStateOf<Floater?>(null) }
    fun tap(slot: Int, image: String, label: String, action: () -> Unit): () -> Unit = {
        floater = Floater(slot, image, label)
        action()
    }
    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val slotW = (maxWidth - 8.dp) / 8
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp, vertical = 4.dp)) {
            ToolButton("btn_asc", "Game Collection", hidden = h, onClick = tap(0, "btn_asc", "Game\nCollection", onMenu))
            ToolButton("btn_newgame", "New Game", onClick = tap(1, "btn_newgame", "New\nGame", onNewGame))
            ToolButton("btn_restart", "Restart Current Game", hidden = h, onClick = tap(2, "btn_restart", "Restart\nGame", onRestart))
            ToolButton("btn_info", "Settings and Stats", hidden = h, onClick = tap(3, "btn_info", "Settings", onInfo))
            ToolButton("btn_cardfinder", "Card Finder", hidden = h, onClick = tap(4, "btn_cardfinder", "Card\nFinder", onFinder))
            // Note: the original art names are swapped — "btn_redo" is the orange arrow and "btn_undo" the red one.
            ToolButton("btn_redo", "Redo Move", dimmed = !game.canRedo, hidden = h, onClick = tap(5, "btn_redo", "Redo\nMove") { game.redo() })
            ToolButton("btn_undo", "Undo Move", dimmed = !game.canUndo, hidden = h, onClick = tap(6, "btn_undo", "Undo\nMove") { game.undo() })
            ToolButton("btn_hint", "Sparkle Hint", hidden = h, onClick = tap(7, "btn_hint", "Sparkle\nHint") { game.hint() })
        }
        // matchParentSize: the floating label is drawn over the bar without ever changing its size,
        // so the buttons never move.
        Box(Modifier.matchParentSize()) {
            floater?.let { f ->
                key(f.id) {
                    FloatingLabel(
                        f.image, f.label,
                        Modifier
                            .offset(x = 4.dp + slotW * (f.slot + 0.5f) - 40.dp, y = (-64).dp)
                            .wrapContentSize(unbounded = true)
                            .width(80.dp),
                    ) { if (floater?.id == f.id) floater = null }
                }
            }
        }
    }
}

/** A small copy of the pressed button that rises and fades, with the button's name above it. */
@Composable
private fun FloatingLabel(image: String, label: String, modifier: Modifier, onDone: () -> Unit) {
    val progress = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        progress.animateTo(1f, tween(1000, easing = LinearEasing))
        onDone()
    }
    val density = LocalDensity.current
    Column(
        modifier.graphicsLayer {
            val p = progress.value
            translationY = -with(density) { 44.dp.toPx() } * p * p
            alpha = 1f - p * p
        },
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            label,
            style = TextStyle(
                color = Color.White, fontSize = 13.sp, fontFamily = AcidFont, textAlign = TextAlign.Center, lineHeight = 14.sp,
                shadow = Shadow(Color.Black, Offset(0f, 1f), 4f),
            ),
        )
        Image(sprite(image), contentDescription = null, modifier = Modifier.size(34.dp), filterQuality = FilterQuality.High)
    }
}

@Composable
private fun RowScope.ToolButton(
    image: String,
    label: String,
    dimmed: Boolean = false,
    hidden: Boolean = false,
    onClick: () -> Unit,
) {
    if (hidden) {
        // Keep the slot so the visible buttons stay in place, but show nothing and take no taps.
        Box(Modifier.weight(1f).height(58.dp))
        return
    }
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    Box(
        Modifier
            .weight(1f)
            .height(58.dp)
            .zIndex(if (pressed) 1f else 0f)
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            // Greyed-out Undo/Redo: TalkBack says "disabled" (the button itself still looks and works the same).
            .semantics { if (dimmed) disabled() },
        contentAlignment = Alignment.Center,
    ) {
        Image(
            sprite(image), contentDescription = label,
            modifier = Modifier
                .size(54.dp)
                .graphicsLayer {
                    // Dock-style press: the button swells while it's held.
                    val s = if (pressed) 1.3f else 1f
                    scaleX = s
                    scaleY = s
                    transformOrigin = TransformOrigin(0.5f, 1f)
                    alpha = if (dimmed) 0.45f else 1f
                },
            filterQuality = FilterQuality.High,
        )
    }
}

/** "Are you sure?" sheet like the original's: the action in red, Cancel underneath. */
@Composable
private fun ConfirmSheet(label: String, onConfirm: () -> Unit, onCancel: () -> Unit) {
    BackHandler(onBack = onCancel)
    Box(
        Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.35f))
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onCancel),
        contentAlignment = Alignment.BottomCenter,
    ) {
        Column(
            Modifier.windowInsetsPadding(WindowInsets.safeDrawing).padding(8.dp).widthIn(max = 420.dp).fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            SheetButton(label, Color(0xFFE5352B), Color(0xF0F5F5FA), FontWeight.Normal, onConfirm)
            SheetButton("Cancel", Color(0xFF0A66D8), Color.White, FontWeight.SemiBold, onCancel)
        }
    }
}

@Composable
private fun SheetButton(text: String, color: Color, background: Color, weight: FontWeight, onClick: () -> Unit) {
    Box(
        Modifier
            .fillMaxWidth()
            .background(background, RoundedCornerShape(13.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 17.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, color = color, fontSize = 20.sp, fontWeight = weight)
    }
}

// ------------------------------------------------------------------ messages

private val bandColor = Color(0x8C4D4D4D)
private val bandText = TextStyle(
    color = Color.White,
    fontSize = 26.sp,
    fontWeight = FontWeight.Medium,
    textAlign = TextAlign.Center,
    shadow = Shadow(Color.Black.copy(alpha = 0.75f), Offset(0f, 2f), 4f),
)

/** Plain see-through gray band with one line of white text that slides in when it changes. */
@Composable
fun MessageBand(text: String, modifier: Modifier = Modifier) {
    Box(
        modifier.fillMaxWidth().height(52.dp).background(bandColor).clipToBounds(),
        contentAlignment = Alignment.Center,
    ) {
        AnimatedContent(
            targetState = text,
            transitionSpec = {
                (slideInHorizontally { it } + fadeIn()) togetherWith (slideOutHorizontally { -it } + fadeOut())
            },
            label = "band",
        ) { t ->
            Text(t, style = bandText, maxLines = 1, softWrap = false, modifier = Modifier.padding(horizontal = 12.dp))
        }
    }
}

/** Centered two-line message shown when the game is stuck. Pages through its lines two at a time. */
@Composable
private fun NoMovesBanner(lines: List<String>) {
    var page by remember { mutableIntStateOf(0) }
    val pages = maxOf(1, (lines.size + 1) / 2)
    LaunchedEffect(lines) {
        while (true) {
            delay(2400)
            page = (page + 1) % pages
        }
    }
    Column {
        MessageBand(lines.getOrElse(page * 2) { "" })
        Box(Modifier.height(2.dp))
        MessageBand(lines.getOrElse(page * 2 + 1) { "" })
    }
}

// ------------------------------------------------------------------ background

@Composable
fun WallpaperBackground(settings: AppSettings, wallpaper: WallpaperManager, modifier: Modifier = Modifier) {
    val photo = wallpaper.photo
    val key: Any = if (settings.wallpaperMode != WallpaperMode.BUILTIN && photo != null) photo else settings.builtinWallpaper
    Box(modifier.background(Color.Black).clipToBounds()) {
        Crossfade(targetState = key, animationSpec = tween(600), label = "wallpaper") { k ->
            if (k is androidx.compose.ui.graphics.ImageBitmap) {
                Image(k, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            } else {
                val w = BuiltinWallpaper.named(k as String)
                val bmp = sprite(w.drawableName)
                if (w.tiled) {
                    val brush = remember(bmp) { ShaderBrush(ImageShader(bmp, TileMode.Repeated, TileMode.Repeated)) }
                    Canvas(Modifier.fillMaxSize()) { drawRect(brush) }
                } else {
                    Image(bmp, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                }
            }
        }
    }
}
