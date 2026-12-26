package com.robsquared.acidsolitaire.game

import android.app.Application
import android.content.Context
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.robsquared.acidsolitaire.data.AppSettings
import com.robsquared.acidsolitaire.data.BackupXml
import com.robsquared.acidsolitaire.data.BoardJson
import com.robsquared.acidsolitaire.data.SoundEffect
import com.robsquared.acidsolitaire.data.SoundManager
import com.robsquared.acidsolitaire.data.StatsStore
import com.robsquared.acidsolitaire.data.WallpaperManager
import com.robsquared.acidsolitaire.model.accessibleMoves
import com.robsquared.acidsolitaire.model.describe
import com.robsquared.acidsolitaire.model.spokenChanges
import com.robsquared.acidsolitaire.model.spokenLocation
import com.robsquared.acidsolitaire.model.spokenName
import com.robsquared.acidsolitaire.model.Board
import com.robsquared.acidsolitaire.model.GameKind
import com.robsquared.acidsolitaire.model.Move
import com.robsquared.acidsolitaire.model.PileRef
import com.robsquared.acidsolitaire.model.Suit
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.random.Random

enum class MovesStatus { NORMAL, ONE_LEFT, NONE }

/** Owns the current deal and turns player actions into board changes, sounds, stats and saves. */
class GameController(app: Application) : AndroidViewModel(app) {
    val settings = AppSettings(app)
    val stats = StatsStore(app)
    val sound = SoundManager(app) { settings.volume }
    val wallpaper = WallpaperManager(app, settings)

    private val boardPrefs = app.getSharedPreferences("boards", Context.MODE_PRIVATE)

    var board by mutableStateOf(load(settings.lastKind) ?: fresh(settings.lastKind, null))
        private set
    /** The card the hint outlines (the first card of the run to move); null with a target means "deal from the deck". */
    var hintCardId by mutableStateOf<Int?>(null)
        private set
    /** Bumps on every new hint so the star animation restarts. */
    var hintSeq by mutableStateOf(0)
        private set
    var hintTarget by mutableStateOf<PileRef?>(null)
        private set
    var foundCardIds by mutableStateOf<Set<Int>>(emptySet())
        private set
    var showWin by mutableStateOf(false)
        private set
    var movesStatus by mutableStateOf(MovesStatus.NORMAL)
        private set

    private var undoStack by mutableStateOf<List<Board>>(emptyList())
    private var redoStack by mutableStateOf<List<Board>>(emptyList())
    val canUndo get() = undoStack.isNotEmpty()
    val canRedo get() = redoStack.isNotEmpty()
    val kind get() = board.kind

    private var autoJob: Job? = null
    private var findJob: Job? = null
    private var resumeAt: Long? = System.currentTimeMillis()

    init {
        showWin = board.finished
        updateMovesStatus(playSound = false)
    }

    // ---------------------------------------------------------------- lifecycle

    private fun fresh(kind: GameKind, number: Int?): Board =
        Board.deal(kind, number ?: Random.nextInt(1, 1_000_000), settings.drawCount, settings.spiderSuits)

    fun switchTo(kind: GameKind) {
        if (kind == board.kind) return
        flushTime()
        save()
        settings.lastKind = kind
        cancelTasks()
        board = load(kind) ?: fresh(kind, null)
        undoStack = emptyList()
        redoStack = emptyList()
        showWin = board.finished
        updateMovesStatus(playSound = false)
    }

    /** True when a game of the last-played type was saved (the app then reopens straight into it). */
    val hasSavedGame: Boolean get() = boardPrefs.contains(settings.lastKind.raw)

    fun newGame(number: Int? = null) {
        abandonIfNeeded()
        cancelTasks()
        board = fresh(board.kind, number)
        showWin = false
        undoStack = emptyList()
        redoStack = emptyList()
        resumeAt = System.currentTimeMillis()
        sound.play(SoundEffect.NEW_GAME)
        updateMovesStatus(playSound = false)
        save()
        Speech.say("New game. ${board.kind.title}, game ${board.kind.numberPrefix}${board.gameNumber}.")
    }

    /** Replays the same deal from the start without counting a loss. */
    fun restart() {
        flushTime()
        cancelTasks()
        val b = Board.deal(board.kind, board.gameNumber, board.drawCount, board.spiderSuits)
        b.started = board.started && !board.finished
        b.elapsed = if (board.finished) 0.0 else board.elapsed
        b.hintsUsed = if (board.finished) 0 else board.hintsUsed
        board = b
        showWin = false
        undoStack = emptyList()
        redoStack = emptyList()
        sound.play(SoundEffect.NEW_GAME)
        updateMovesStatus(playSound = false)
        save()
        Speech.say("Game restarted.")
    }

    private fun abandonIfNeeded() {
        if (!board.started || board.finished) return
        flushTime()
        stats.recordLoss(board.kind, board.elapsed.toInt(), board.moveCount, board.hintsUsed)
    }

    /** New Game and Restart ask first while a game is underway and hasn't been lost (or won). */
    val needsConfirmation: Boolean
        get() = board.started && !board.finished && !board.isWon && movesStatus != MovesStatus.NONE

    // ---------------------------------------------------------------- player actions

    fun tapStock() {
        val b = board.copy()
        when (b.tapStock()) {
            Board.StockResult.NOTHING -> Unit
            Board.StockResult.BLOCKED -> {
                sound.play(SoundEffect.TICK)
                Speech.say("You can't deal while a column is empty.")
            }
            Board.StockResult.RECYCLED -> commit(b, SoundEffect.RECYCLE, "Waste pile turned back into the deck.")
            Board.StockResult.DEALT -> {
                val top = b.waste.lastOrNull()
                val text = when {
                    b.kind == GameKind.SPIDER -> "Dealt a new row."
                    top == null -> ""
                    b.drawCount == 3 -> "Turned over 3 cards, ${top.spokenName} on top."
                    else -> "Turned over ${top.spokenName}."
                }
                commit(b, SoundEffect.DRAW, text)
            }
        }
    }

    fun tapCard(id: Int) {
        val (pile, index) = board.location(id) ?: return
        if (pile == PileRef.Stock) { cardHaptic(); tapStock(); return }
        if (pile.isFoundation || !settings.tapToMove) return
        cardHaptic()
        sound.play(SoundEffect.TICK)                                   // the touch
        val m = board.smartMove(pile, index) ?: return
        val text = board.describe(m)
        val b = board.copy()
        b.apply(m)
        commit(b, null, text)
        moveSounds(m.to.isFoundation, liftDelayMs = 80)
    }

    // ---------------------------------------------------------------- screen readers (BoardAccessibility.kt)

    /** Double-tap on a pile with TalkBack: deal from the deck, or make the most useful move from that pile. */
    fun accessibilityPlay(pile: PileRef) {
        if (board.finished) return
        if (pile == PileRef.Stock) { tapStock(); return }
        val moves = board.accessibleMoves(pile)
        val top = board.pile(pile).size - 1
        // A useful move if there is one, else what Tap to Move would do with the top card, else any legal move.
        val m = moves.firstOrNull { board.hintScore(it) > 0 }
            ?: (if (top >= 0) board.smartMove(pile, top) else null)
            ?: moves.firstOrNull()
        if (m == null) {
            sound.play(SoundEffect.TICK)
            Speech.say("No moves from ${board.spokenName(pile)}.")
            return
        }
        accessibilityMove(m)
    }

    /** A move picked from a pile's TalkBack actions menu. */
    fun accessibilityMove(m: Move) {
        if (board.finished || !board.canApply(m)) return
        val text = board.describe(m)
        val b = board.copy()
        b.apply(m)
        commit(b, null, text)
        moveSounds(m.to.isFoundation, liftDelayMs = 0)
    }

    /** IDs of the cards that would be lifted by grabbing [id], or null if it can't be dragged. */
    fun draggableRun(id: Int): List<Int>? {
        if (board.finished) return null
        val (pile, index) = board.location(id) ?: return null
        return board.movableRun(pile, index)?.map { it.id }
    }

    /** Tries each candidate pile, best guess first. Returns true if the cards moved. */
    fun drop(cardId: Int, candidates: List<PileRef>): Boolean {
        val (pile, index) = board.location(cardId) ?: return false
        for (dest in candidates) {
            val m = Move(pile, index, dest)
            if (board.canApply(m)) {
                val text = board.describe(m)
                val b = board.copy()
                b.apply(m)
                commit(b, null, text)
                moveSounds(dest.isFoundation, liftDelayMs = 0)
                return true
            }
        }
        return false
    }

    fun playPickup() {
        cardHaptic()
        sound.play(SoundEffect.TICK)
    }

    private val vibrator: Vibrator? =
        if (Build.VERSION.SDK_INT >= 31) app.getSystemService(VibratorManager::class.java)?.defaultVibrator
        else @Suppress("DEPRECATION") app.getSystemService(Vibrator::class.java)

    /** The light tap you feel when touching a card (Settings › Haptic Feedback turns it off). */
    private fun cardHaptic() {
        if (!settings.haptics) return
        val v = vibrator ?: return
        if (!v.hasVibrator()) return
        runCatching { v.vibrate(VibrationEffect.createPredefined(VibrationEffect.EFFECT_TICK)) }   // the lightest built-in tick
    }

    fun undo() {
        val prev = undoStack.lastOrNull() ?: return
        cancelTasks()
        flushTime()
        undoStack = undoStack.dropLast(1)
        redoStack = redoStack + board
        board = carryOver(prev)
        updateMovesStatus(playSound = false)
        save()
        Speech.say("Undone.")
    }

    fun redo() {
        val next = redoStack.lastOrNull() ?: return
        cancelTasks()
        flushTime()
        redoStack = redoStack.dropLast(1)
        undoStack = undoStack + board
        board = carryOver(next)
        updateMovesStatus()
        save()
        Speech.say("Redone.")
    }

    /** Time, hints and the "started" flag aren't rolled back by undo/redo. */
    private fun carryOver(target: Board): Board = target.copy().also {
        it.elapsed = board.elapsed
        it.hintsUsed = board.hintsUsed
        it.started = board.started
    }

    fun hint() {
        if (board.finished) return
        clearHint()
        val b = board.copy()
        b.hintsUsed++
        board = b
        val m = board.bestHint()
        when {
            m != null -> {
                hintCardId = board.pile(m.from)[m.index].id
                hintTarget = m.to
                Speech.say("Hint: move ${board.describe(m)}.")
            }
            (board.kind == GameKind.SOLITAIRE && (board.stock.isNotEmpty() || board.waste.isNotEmpty())) ||
                (board.kind == GameKind.SPIDER && board.stock.isNotEmpty()) -> {
                hintTarget = PileRef.Stock
                Speech.say(
                    when {
                        board.kind == GameKind.SPIDER -> "Hint: deal a new row from the deck."
                        board.stock.isEmpty() -> "Hint: turn the waste pile back over."
                        else -> "Hint: turn over a card from the deck."
                    }
                )
            }
            else -> {
                Speech.say("No hints. There are no useful moves.")
                return
            }
        }
        // Like the original: the hint stays up until the next move (or undo, new game…), with its own sound.
        hintSeq++
        sound.play(SoundEffect.HINT)
    }

    fun find(rank: Int, suit: Suit) {
        findJob?.cancel()
        foundCardIds = board.allCards.filter { it.rank == rank && it.suit == suit }.map { it.id }.toSet()
        if (Speech.isOn) {
            board.allCards.firstOrNull { it.rank == rank && it.suit == suit }?.let { card ->
                val places = foundCardIds.map { board.spokenLocation(it) }
                Speech.say("${card.spokenName} is " + places.joinToString(", and another is ") + ".")
            }
        }
        findJob = viewModelScope.launch {
            delay(2500)
            foundCardIds = emptySet()
        }
    }

    // ---------------------------------------------------------------- commit + automatic moves

    /** The low plink as the card lifts, then the echoing plink as it lands (brighter on a foundation). */
    private fun moveSounds(toFoundation: Boolean, liftDelayMs: Long) {
        if (liftDelayMs > 0) sound.playAfter(SoundEffect.DRAW, liftDelayMs) else sound.play(SoundEffect.DRAW)
        sound.playAfter(if (toFoundation) SoundEffect.FOUNDATION else SoundEffect.LAND, liftDelayMs + 130)
    }

    private fun commit(newBoard: Board, effect: SoundEffect?, announce: String? = null) {
        cancelTasks()
        val before = board
        undoStack = (undoStack + before).takeLast(1000)
        redoStack = emptyList()
        board = newBoard
        flushTime()
        if (!before.started && board.started) stats.recordStart(board.kind, board.gameNumber)
        if (effect != null) sound.play(effect)
        if (Speech.isOn) Speech.say(listOf(announce.orEmpty(), board.spokenChanges(before)).filter { it.isNotEmpty() }.joinToString(". "))
        runAutoMoves()
        save()
    }

    private fun runAutoMoves() {
        autoJob = viewModelScope.launch {
            var flips = 0   // deck turns since the last card went up (a safety stop; finishing always succeeds)
            val spoken = mutableListOf<String>()   // cards that went up, read out once at the end
            while (settings.autoMoveToFoundation) {
                val m = board.nextAutoMove()
                if (m != null) {
                    delay(120)
                    val before = board
                    val name = board.pile(m.from)[m.index].spokenName
                    val b = board.copy()
                    if (!b.apply(m)) break
                    board = b
                    sound.play(SoundEffect.FOUNDATION)
                    spoken += name
                    b.spokenChanges(before).takeIf { it.isNotEmpty() }?.let { spoken += it }
                    flips = 0
                } else if (board.wantsAutoFlip && flips < 2 * (board.stock.size + board.waste.size) + 2) {
                    // AUTO-FINISH WITH DECK (Dec 2026): nothing can go up right now, so turn the next deck card over.
                    delay(90)
                    val b = board.copy()
                    if (!b.autoFlip()) break
                    board = b
                    sound.play(SoundEffect.DRAW)
                    flips++
                } else {
                    break
                }
            }
            if (spoken.isNotEmpty() && !board.isWon) {
                Speech.say(if (spoken.size > 6) "Cards moved to the foundations." else "To the foundation: " + spoken.joinToString(", ") + ".")
            }
            checkWin()
            updateMovesStatus()
            save()
        }
    }

    private fun checkWin() {
        if (!board.isWon || board.finished) return
        flushTime()
        val b = board.copy()
        b.finished = true
        board = b
        stats.recordWin(b.kind, b.gameNumber, b.elapsed.toInt(), b.moveCount, b.hintsUsed)
        undoStack = emptyList()
        redoStack = emptyList()
        sound.play(SoundEffect.WIN)
        showWin = true
        Speech.say(winLines().take(4).joinToString(". ") + ".")
        // Wait until the win screen has faded in and covers the game, so the new background is never seen early.
        viewModelScope.launch {
            delay(1000)
            wallpaper.randomizeForWin()
        }
        save()
    }

    private fun updateMovesStatus(playSound: Boolean = true) {
        val status = if (board.finished || board.isWon) MovesStatus.NORMAL else when (board.usefulMoveCount()) {
            0 -> MovesStatus.NONE
            1 -> MovesStatus.ONE_LEFT
            else -> MovesStatus.NORMAL
        }
        if (status == movesStatus) return
        if (status == MovesStatus.NONE && playSound) sound.play(SoundEffect.LOSE, 0.7f)
        if (status == MovesStatus.ONE_LEFT) Speech.say("One useful move left.")
        if (status == MovesStatus.NONE) Speech.say("No useful moves left. Undo, or start a new game.")
        movesStatus = status
    }

    private fun cancelTasks() {
        autoJob?.cancel()
        autoJob = null
        clearHint()
    }

    private fun clearHint() {
        hintCardId = null
        hintTarget = null
    }

    // ---------------------------------------------------------------- time + persistence

    private fun flushTime() {
        val r = resumeAt
        val now = System.currentTimeMillis()
        if (r == null || board.finished) { resumeAt = r ?: now; return }
        // Ignore long idle gaps so leaving the phone on the table doesn't inflate the clock.
        board.elapsed += minOf((now - r) / 1000.0, 120.0)
        resumeAt = now
    }

    fun pause() {
        flushTime()
        resumeAt = null
        save()
    }

    fun resume() {
        resumeAt = System.currentTimeMillis()
    }

    fun save() {
        boardPrefs.edit().putString(board.kind.raw, BoardJson.encode(board)).apply()
    }

    private fun load(kind: GameKind): Board? =
        boardPrefs.getString(kind.raw, null)?.let { BoardJson.decode(it) }?.takeIf { it.kind == kind }

    // ---------------------------------------------------------------- backup

    fun makeBackup(): ByteArray {
        save()
        val saved = GameKind.entries.mapNotNull { k -> boardPrefs.getString(k.raw, null)?.let { k to it } }.toMap()
        return BackupXml.make(settings, stats, saved)
    }

    /** Throws [BackupXml.RestoreException] if the file isn't a valid backup. */
    fun restoreBackup(data: ByteArray) {
        val r = BackupXml.parse(data)
        settings.importValues(r.settings)
        stats.replaceAll(r.stats, r.unfinished)
        val e = boardPrefs.edit()
        for ((k, json) in r.boards) e.putString(k.raw, json)
        e.apply()
        cancelTasks()
        board = load(settings.lastKind) ?: fresh(settings.lastKind, null)
        undoStack = emptyList()
        redoStack = emptyList()
        showWin = board.finished
        resumeAt = System.currentTimeMillis()
        updateMovesStatus(playSound = false)
        viewModelScope.launch { wallpaper.shuffle() }
    }

    // ---------------------------------------------------------------- text for overlays

    fun winLines(): List<String> {
        val s = stats.stats(board.kind)
        return listOf(
            "You Win!",
            board.kind.title,
            "Total Won/Played: ${s.won}/${s.played}",
            "Win Percentage: %.2f%%".format(s.winPercentage),
            "Today Won/Played: ${s["todayWon"]}/${s["todayPlayed"]}",
            "Current Win Streak: ${s["currentWinStreak"]}",
            "Best Win Streak: ${s["bestWinStreak"]}",
            "Worst Lose Streak: ${s["worstLoseStreak"]}",
            "Minutes Today: ${s["secondsToday"] / 60}",
            "Minutes Played: ${s["secondsPlayed"] / 60}",
            "Last Game Seconds: ${s["lastGameSeconds"]}",
            "Fastest Game Seconds: ${s["fastestGameSeconds"]}",
            "Last Game Total Moves: ${board.moveCount}",
            "This Game Hints Used: ${board.hintsUsed}",
            "Current Game #: ${board.kind.numberPrefix}${board.gameNumber}",
        )
    }

    fun noMovesLines(): List<String> {
        val s = stats.stats(board.kind)
        return listOf(
            "No Moves Left", board.kind.title,
            "You Lose", "Total Won/Played: ${s.won}/${s.played}",
            "Win Percentage: %.2f%%".format(s.winPercentage), "Undo or Start a New Game",
        )
    }
}
