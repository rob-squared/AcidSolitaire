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
        case .blocked: sound.play(.tick)
        case .recycled: commit(b, sound: .recycle)
        case .dealt: commit(b, sound: .draw)
        }
    }

    func tapCard(_ id: Int) {
        guard let loc = board.location(of: id) else { return }
        if loc.pile == .stock { Haptics.cardTouched(); tapStock(); return }
        guard !loc.pile.isFoundation, settings.tapToMove else { return }
        Haptics.cardTouched()
        sound.play(.tick)                                  // the touch
        if let m = board.smartMove(from: loc.pile, index: loc.index) {
            var b = board
            b.apply(m)
            commit(b, sound: nil)
            moveSounds(toFoundation: m.to.isFoundation, liftDelay: 0.08)
        }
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
                var b = board
                b.apply(m)
                commit(b, sound: nil)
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
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        cancelTasks()
        flushTime()
        undoStack.append(board)
        withAnimation(Self.moveAnimation) { board = carryOver(into: next) }
        updateMovesStatus()
        save()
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
        } else if (board.kind == .solitaire && !(board.stock.isEmpty && board.waste.isEmpty))
                    || (board.kind == .spider && !board.stock.isEmpty) {
            hintTarget = .stock
        } else {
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

    private func commit(_ newBoard: Board, sound effect: SoundEffect?) {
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
        runAutoMoves()
        save()
    }

    private func runAutoMoves() {
        autoTask = Task { [weak self] in
            guard let self else { return }
            var flips = 0   // deck turns since the last card went up (a safety stop; finishing always succeeds)
            while self.settings.autoMoveToFoundation {
                if let m = self.board.nextAutoMove() {
                    try? await Task.sleep(nanoseconds: 120_000_000)
                    if Task.isCancelled { return }
                    var b = self.board
                    guard b.apply(m) else { break }
                    withAnimation(Self.moveAnimation) { self.board = b }
                    self.sound.play(.foundation)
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
        Task { await WallpaperManager.shared.randomizeForWin() }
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
