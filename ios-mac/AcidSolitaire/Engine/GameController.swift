import SwiftUI

/// Owns the current deal and turns player actions into board changes, sounds, stats and saves.
enum MovesStatus {
    case normal, oneLeft, none
}

@MainActor
final class GameController: ObservableObject {
    @Published private(set) var board: Board
    /// The card the hint outlines (the first card of the run to move); nil with a target means "deal from the deck".
    @Published private(set) var hintCardID: Int?
    @Published private(set) var hintTarget: PileRef?
    /// When the current hint appeared, so its stars start their loop from the beginning.
    @Published private(set) var hintStarted = Date()
    @Published private(set) var foundCardIDs: Set<Int> = []
    @Published var showWin = false
    @Published private(set) var movesStatus: MovesStatus = .normal
    @Published private var undoStack: [Board] = []
    @Published private var redoStack: [Board] = []

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var kind: GameKind { board.kind }

    private let settings = AppSettings.shared
    private let stats = StatsStore.shared
    private let sound = SoundManager.shared

    private var autoTask: Task<Void, Never>?
    private var findTask: Task<Void, Never>?
    private var resumeDate: Date? = Date()

    static let moveAnimation = Animation.easeOut(duration: 0.18)

    nonisolated static func storageKey(_ kind: GameKind) -> String { "board.v1.\(kind.rawValue)" }

    init() {
        let kind = AppSettings.shared.lastKind
        board = Self.load(kind) ?? Self.freshBoard(kind: kind, number: nil)
        showWin = board.finished
        updateMovesStatus(playSound: false)
    }

    // MARK: - Game lifecycle

    private static func freshBoard(kind: GameKind, number: Int?) -> Board {
        let s = AppSettings.shared
        return Board(kind: kind,
                     gameNumber: number ?? Int.random(in: 1...999_999),
                     drawCount: s.drawCount,
                     spiderSuits: s.spiderSuits)
    }

    func switchTo(_ kind: GameKind) {
        guard kind != board.kind else { return }
        flushTime()
        save()
        settings.lastKind = kind
        cancelTasks()
        board = Self.load(kind) ?? Self.freshBoard(kind: kind, number: nil)
        undoStack = []
        redoStack = []
        showWin = board.finished
        updateMovesStatus(playSound: false)
    }

    func newGame(number: Int? = nil, kind: GameKind? = nil) {
        abandonIfNeeded()
        let k = kind ?? board.kind
        if k != board.kind { settings.lastKind = k }
        cancelTasks()
        withAnimation(Self.moveAnimation) {
            board = Self.freshBoard(kind: k, number: number)
            showWin = false
        }
        undoStack = []
        redoStack = []
        resumeDate = Date()
        sound.play(.newGame)
        updateMovesStatus(playSound: false)
        save()
        Speech.say("New game. \(board.kind.title), game \(board.kind.numberPrefix)\(board.gameNumber).")
    }

    /// Replays the same deal from the start without counting a loss.
    func restart() {
        flushTime()
        cancelTasks()
        var b = Board(kind: board.kind, gameNumber: board.gameNumber,
                      drawCount: board.drawCount, spiderSuits: board.spiderSuits)
        b.started = board.started && !board.finished
        b.elapsed = board.finished ? 0 : board.elapsed
        b.hintsUsed = board.finished ? 0 : board.hintsUsed
        withAnimation(Self.moveAnimation) {
            board = b
            showWin = false
        }
        undoStack = []
        redoStack = []
        sound.play(.newGame)
        updateMovesStatus(playSound: false)
        save()
        Speech.say("Game restarted.")
    }

    private func abandonIfNeeded() {
        guard board.started, !board.finished else { return }
        flushTime()
        stats.recordLoss(kind: board.kind, seconds: Int(board.elapsed), moves: board.moveCount, hints: board.hintsUsed)
    }

    /// New Game and Restart ask first while a game is underway and hasn't been lost (or won).
    var needsConfirmation: Bool {
        board.started && !board.finished && !board.isWon && movesStatus != .none
    }

    // MARK: - Player actions

    func tapStock() {
        var b = board
        switch b.tapStock() {
        case .nothing: return
        case .blocked:
            sound.play(.tick)
            Speech.say("You can't deal while a column is empty.")
        case .recycled:
            commit(b, sound: .recycle, announce: "Waste pile turned back into the deck.")
        case .dealt:
            let text: String
            if b.kind == .spider { text = "Dealt a new row." }
            else if let top = b.waste.last { text = (b.drawCount == 3 ? "Turned over 3 cards, " : "Turned over ") + top.spokenName + (b.drawCount == 3 ? " on top." : ".") }
            else { text = "" }
            commit(b, sound: .draw, announce: text)
        }
    }

    func tapCard(_ id: Int) {
        guard let loc = board.location(of: id) else { return }
        if loc.pile == .stock { Haptics.cardTouched(); tapStock(); return }
        guard !loc.pile.isFoundation, settings.tapToMove else { return }
        Haptics.cardTouched()
        sound.play(.tick)                                  // the touch
        if let m = board.smartMove(from: loc.pile, index: loc.index) {
            let text = board.describe(m)
            var b = board
            b.apply(m)
            commit(b, sound: nil, announce: text)
            moveSounds(toFoundation: m.to.isFoundation, liftDelay: 0.08)
        }
    }

    // MARK: - Screen readers (BoardAccessibility.swift)

    /// Double-tap on a pile with VoiceOver: deal from the deck, or make the most useful move from that pile.
    func accessibilityPlay(_ pile: PileRef) {
        guard !board.finished else { return }
        if pile == .stock { tapStock(); return }
        let moves = board.accessibleMoves(from: pile)
        let top = board.pile(pile).count - 1
        // A useful move if there is one, else what Tap to Move would do with the top card, else any legal move.
        guard let m = moves.first(where: { board.hintScore($0) > 0 })
                ?? (top >= 0 ? board.smartMove(from: pile, index: top) : nil)
                ?? moves.first else {
            sound.play(.tick)
            Speech.say("No moves from \(board.spokenName(pile)).")
            return
        }
        accessibilityMove(m)
    }

    /// A move picked from a pile's VoiceOver actions list.
    func accessibilityMove(_ m: Move) {
        guard !board.finished, board.canApply(m) else { return }
        let text = board.describe(m)
        var b = board
        b.apply(m)
        commit(b, sound: nil, announce: text)
        moveSounds(toFoundation: m.to.isFoundation, liftDelay: 0)
    }

    /// IDs of the cards that would be lifted by grabbing `id`, or nil if it can't be dragged.
    func draggableRun(for id: Int) -> [Int]? {
        guard !board.finished, let loc = board.location(of: id) else { return nil }
        return board.movableRun(from: loc.pile, index: loc.index)?.map(\.id)
    }

    /// Tries each candidate pile (best guess first). Returns true if the cards moved.
    @discardableResult
    func drop(cardID: Int, onto candidates: [PileRef]) -> Bool {
        guard let loc = board.location(of: cardID) else { return false }
        for dest in candidates {
            let m = Move(from: loc.pile, index: loc.index, to: dest)
            if board.canApply(m) {
                let text = board.describe(m)
                var b = board
                b.apply(m)
                commit(b, sound: nil, announce: text)
                moveSounds(toFoundation: dest.isFoundation, liftDelay: 0)
                return true
            }
        }
        return false
    }

    func playPickup() {
        Haptics.cardTouched()
        sound.play(.tick)
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        cancelTasks()
        flushTime()
        redoStack.append(board)
        withAnimation(Self.moveAnimation) { board = carryOver(into: prev) }
        updateMovesStatus(playSound: false)
        save()
        Speech.say("Undone.")
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        cancelTasks()
        flushTime()
        undoStack.append(board)
        withAnimation(Self.moveAnimation) { board = carryOver(into: next) }
        updateMovesStatus()
        save()
        Speech.say("Redone.")
    }

    /// Time, hints and the "started" flag aren't rolled back by undo/redo.
    private func carryOver(into target: Board) -> Board {
        var t = target
        t.elapsed = board.elapsed
        t.hintsUsed = board.hintsUsed
        t.started = board.started
        return t
    }

    func hint() {
        guard !board.finished else { return }
        clearHint()
        board.hintsUsed += 1
        if let m = board.bestHint() {
            hintCardID = board.pile(m.from)[m.index].id
            hintTarget = m.to
            Speech.say("Hint: move " + board.describe(m) + ".")
        } else if (board.kind == .solitaire && !(board.stock.isEmpty && board.waste.isEmpty))
                    || (board.kind == .spider && !board.stock.isEmpty) {
            hintTarget = .stock
            Speech.say(board.kind == .spider ? "Hint: deal a new row from the deck."
                       : board.stock.isEmpty ? "Hint: turn the waste pile back over." : "Hint: turn over a card from the deck.")
        } else {
            Speech.say("No hints. There are no useful moves.")
            return
        }
        // Like the original: the hint stays up until the next move (or undo, new game…), with its own sound.
        hintStarted = Date()
        sound.play(.hint)
    }

    func find(rank: Int, suit: Suit) {
        findTask?.cancel()
        let ids = board.allCards.filter { $0.rank == rank && $0.suit == suit }.map(\.id)
        withAnimation { foundCardIDs = Set(ids) }
        if Speech.isOn, let card = board.allCards.first(where: { $0.rank == rank && $0.suit == suit }) {
            let places = ids.map { board.spokenLocation(of: $0) }
            Speech.say("\(card.spokenName) is " + places.joined(separator: ", and another is ") + ".")
        }
        findTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            withAnimation { self?.foundCardIDs = [] }
        }
    }

    // MARK: - Commit + automatic moves

    /// The low plink as the card lifts, then the echoing plink as it lands (brighter on a foundation).
    private func moveSounds(toFoundation: Bool, liftDelay: TimeInterval) {
        if liftDelay > 0 { sound.play(.draw, after: liftDelay) } else { sound.play(.draw) }
        sound.play(toFoundation ? .foundation : .land, after: liftDelay + 0.13)
    }

    private func commit(_ newBoard: Board, sound effect: SoundEffect?, announce: String? = nil) {
        cancelTasks()
        let before = board
        undoStack.append(before)
        if undoStack.count > 1000 { undoStack.removeFirst(undoStack.count - 1000) }
        redoStack.removeAll()
        withAnimation(Self.moveAnimation) { board = newBoard }
        flushTime()
        if !before.started && board.started {
            stats.recordStart(kind: board.kind, number: board.gameNumber)
        }
        if let effect { sound.play(effect) }
        if Speech.isOn {
            let parts = [announce ?? "", board.spokenChanges(since: before)].filter { !$0.isEmpty }
            Speech.say(parts.joined(separator: ". "))
        }
        runAutoMoves()
        save()
    }

    private func runAutoMoves() {
        autoTask = Task { [weak self] in
            guard let self else { return }
            var flips = 0   // deck turns since the last card went up (a safety stop; finishing always succeeds)
            var spoken: [String] = []   // cards that went up, read out once at the end
            while self.settings.autoMoveToFoundation {
                if let m = self.board.nextAutoMove() {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    if Task.isCancelled { return }
                    var b = self.board
                    let before = b
                    let name = b.pile(m.from)[m.index].spokenName
                    guard b.apply(m) else { break }
                    withAnimation(Self.moveAnimation) { self.board = b }
                    self.sound.play(.foundation)
                    spoken.append(name)
                    let changes = b.spokenChanges(since: before)
                    if !changes.isEmpty { spoken.append(changes) }
                    flips = 0
                } else if self.board.wantsAutoFlip,
                          flips < 2 * (self.board.stock.count + self.board.waste.count) + 2 {
                    // AUTO-FINISH WITH DECK (Dec 2026): nothing can go up right now, so turn the next deck card over.
                    try? await Task.sleep(nanoseconds: 90_000_000)
                    if Task.isCancelled { return }
                    var b = self.board
                    guard b.autoFlip() else { break }
                    withAnimation(Self.moveAnimation) { self.board = b }
                    self.sound.play(.draw)
                    flips += 1
                } else {
                    break
                }
            }
            if Task.isCancelled { return }
            if !spoken.isEmpty, !self.board.isWon {
                Speech.say(spoken.count > 6 ? "Cards moved to the foundations." : "To the foundation: " + spoken.joined(separator: ", ") + ".")
            }
            self.checkWin()
            self.updateMovesStatus()
            self.save()
        }
    }

    private func checkWin() {
        guard board.isWon, !board.finished else { return }
        flushTime()
        board.finished = true
        stats.recordWin(kind: board.kind, number: board.gameNumber,
                        seconds: Int(board.elapsed), moves: board.moveCount, hints: board.hintsUsed)
        undoStack = []
        redoStack = []
        sound.play(.win)
        withAnimation(.easeIn(duration: 0.6)) { showWin = true }
        Speech.say(winLines().prefix(4).joined(separator: ". ") + ".")
        // Wait until the win screen has faded in and covers the game, so the new background is never seen early.
        Task {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            await WallpaperManager.shared.randomizeForWin()
        }
        save()
    }

    private func updateMovesStatus(playSound: Bool = true) {
        let status: MovesStatus
        if board.finished || board.isWon {
            status = .normal
        } else {
            switch board.usefulMoveCount() {
            case 0: status = .none
            case 1: status = .oneLeft
            default: status = .normal
            }
        }
        guard status != movesStatus else { return }
        if status == .none && playSound { sound.play(.lose, volumeScale: 0.7) }
        if status == .oneLeft { Speech.say("One useful move left.") }
        if status == .none { Speech.say("No useful moves left. Undo, or start a new game.") }
        withAnimation(.easeInOut(duration: 0.45)) { movesStatus = status }
    }

    func noMovesLines() -> [String] {
        let s = stats.stats(for: board.kind)
        return [
            "No Moves Left", board.kind.title,
            "You Lose", "Total Won/Played: \(s.won)/\(s.played)",
            String(format: "Win Percentage: %.2f%%", s.winPercentage), "Undo or Start a New Game",
        ]
    }

    private func cancelTasks() {
        autoTask?.cancel()
        autoTask = nil
        clearHint()
    }

    private func clearHint() {
        hintCardID = nil
        hintTarget = nil
    }

    // MARK: - Time + persistence

    private func flushTime() {
        guard let r = resumeDate, !board.finished else { resumeDate = resumeDate ?? Date(); return }
        let now = Date()
        // Ignore long idle gaps so leaving the phone on the table doesn't inflate the clock.
        board.elapsed += min(now.timeIntervalSince(r), 120)
        resumeDate = now
    }

    func pause() {
        flushTime()
        resumeDate = nil
        save()
    }

    func resume() {
        resumeDate = Date()
    }

    func save() {
        if let data = try? JSONEncoder().encode(board) {
            UserDefaults.standard.set(data, forKey: Self.storageKey(board.kind))
        }
    }

    private static func load(_ kind: GameKind) -> Board? {
        guard let data = UserDefaults.standard.data(forKey: storageKey(kind)) else { return nil }
        return try? JSONDecoder().decode(Board.self, from: data)
    }

    func reloadAfterRestore() {
        cancelTasks()
        let kind = settings.lastKind
        board = Self.load(kind) ?? Self.freshBoard(kind: kind, number: nil)
        undoStack = []
        redoStack = []
        showWin = board.finished
        resumeDate = Date()
        updateMovesStatus(playSound: false)
    }

    // MARK: - Stats lines for the win screen

    func winLines() -> [String] {
        let s = stats.stats(for: board.kind)
        return [
            "You Win!",
            board.kind.title,
            "Total Won/Played: \(s.won)/\(s.played)",
            String(format: "Win Percentage: %.2f%%", s.winPercentage),
            "Today Won/Played: \(s.todayWon)/\(s.todayPlayed)",
            "Current Win Streak: \(s.currentWinStreak)",
            "Best Win Streak: \(s.bestWinStreak)",
            "Worst Lose Streak: \(s.worstLoseStreak)",
            "Minutes Today: \(s.secondsToday / 60)",
            "Minutes Played: \(s.secondsPlayed / 60)",
            "Last Game Seconds: \(s.lastGameSeconds)",
            "Fastest Game Seconds: \(s.fastestGameSeconds)",
            "Last Game Total Moves: \(board.moveCount)",
            "This Game Hints Used: \(board.hintsUsed)",
            "Current Game #: \(board.kind.numberPrefix)\(board.gameNumber)",
        ]
    }
}
