/* Game controller: owns the current deal and turns player actions into board changes,
   sounds, stats and saves. Same behaviour as the phone and Windows versions. */
(function () {
  'use strict';
  const E = Engine;
  const { Settings, Stats, Boards } = Store;

  const listeners = [];
  const G = {
    board: null,
    undoStack: [],
    redoStack: [],
    hintIds: new Set(),
    hintTarget: null,
    hintCard: null,      // the card the hint outlines (the first card of the run to move); null = tap the deck
    hintSeq: 0,          // bumps on every new hint so the star animation restarts
    foundIds: new Set(),
    showWin: false,
    movesStatus: 'normal',       // 'normal' | 'oneLeft' | 'none'
    onChange(f) { listeners.push(f); },
    get kind() { return this.board.kind; },
    get canUndo() { return this.undoStack.length > 0; },
    get canRedo() { return this.redoStack.length > 0; },
  };
  const notify = () => listeners.forEach((f) => f());

  let autoTimer = null, hintTimer = null, findTimer = null;
  let resumeAt = Date.now();

  const fresh = (kind, number) =>
    E.deal(kind, number || 1 + Math.floor(Math.random() * 999999), Settings.drawCount, Settings.spiderSuits);

  function init() {
    const kind = Settings.lastKind;
    G.board = Boards.load(kind) || fresh(kind);
    G.showWin = G.board.finished;
    updateMovesStatus(false);
  }

  function save() { Boards.save(G.board); }

  function switchTo(kind) {
    if (kind === G.board.kind) return;
    flushTime(); save();
    Settings.lastKind = kind;
    cancelTasks();
    G.board = Boards.load(kind) || fresh(kind);
    G.undoStack = []; G.redoStack = [];
    G.showWin = G.board.finished;
    updateMovesStatus(false);
    notify();
  }

  function newGame(number) {
    abandonIfNeeded();
    cancelTasks();
    G.board = fresh(G.board.kind, number);
    G.showWin = false;
    G.undoStack = []; G.redoStack = [];
    resumeAt = Date.now();
    Sound.play('newGame');
    updateMovesStatus(false);
    save(); notify();
  }

  /** Replays the same deal from the start without counting a loss. */
  function restart() {
    flushTime(); cancelTasks();
    const old = G.board;
    const b = E.deal(old.kind, old.gameNumber, old.drawCount, old.spiderSuits);
    b.started = old.started && !old.finished;
    b.elapsed = old.finished ? 0 : old.elapsed;
    b.hintsUsed = old.finished ? 0 : old.hintsUsed;
    G.board = b;
    G.showWin = false;
    G.undoStack = []; G.redoStack = [];
    Sound.play('newGame');
    updateMovesStatus(false);
    save(); notify();
  }

  function abandonIfNeeded() {
    const b = G.board;
    if (!b.started || b.finished) return;
    flushTime();
    Stats.recordLoss(b.kind, Math.floor(b.elapsed), b.moveCount, b.hintsUsed);
  }

  /** New Game and Restart ask first while a game is underway and hasn't been lost (or won). */
  function needsConfirmation() {
    const b = G.board;
    return b.started && !b.finished && !E.isWon(b) && G.movesStatus !== 'none';
  }

  // ---------------------------------------------------------------- actions
  function tapStock() {
    const b = E.clone(G.board);
    const r = E.tapStock(b);
    if (r === 'blocked') Sound.play('tick');
    else if (r === 'recycled') commit(b, 'recycle');
    else if (r === 'dealt') commit(b, 'draw');
  }

  function tapCard(id) {
    const loc = E.location(G.board, id);
    if (!loc) return;
    if (loc.pile === 's') { tapStock(); return; }
    if (loc.pile[0] === 'f' || !Settings.tapToMove) return;
    Sound.play('tick');                                   // the touch
    const m = E.smartMove(G.board, loc.pile, loc.index);
    if (!m) return;
    const b = E.clone(G.board);
    E.apply(b, m);
    commit(b, null);
    moveSounds(m.to[0] === 'f', 80);                        // lift, then land
  }

  function draggableRun(id) {
    if (G.board.finished) return null;
    const loc = E.location(G.board, id);
    if (!loc) return null;
    const run = E.movableRun(G.board, loc.pile, loc.index);
    return run ? run.map((c) => c.id) : null;
  }

  function drop(cardId, candidates) {
    const loc = E.location(G.board, cardId);
    if (!loc) return false;
    for (const dest of candidates) {
      const m = { from: loc.pile, index: loc.index, to: dest };
      if (!E.canApply(G.board, m)) continue;
      const b = E.clone(G.board);
      E.apply(b, m);
      commit(b, null);
      moveSounds(dest[0] === 'f', 0);
      return true;
    }
    return false;
  }

  function carryOver(target) {
    const t = E.clone(target);
    t.elapsed = G.board.elapsed; t.hintsUsed = G.board.hintsUsed; t.started = G.board.started;
    return t;
  }

  function undo() {
    if (!G.undoStack.length) return;
    cancelTasks(); flushTime();
    const prev = G.undoStack.pop();
    G.redoStack.push(G.board);
    G.board = carryOver(prev);
    updateMovesStatus(false);
    save(); notify();
  }

  function redo() {
    if (!G.redoStack.length) return;
    cancelTasks(); flushTime();
    const next = G.redoStack.pop();
    G.undoStack.push(G.board);
    G.board = carryOver(next);
    updateMovesStatus(true);
    save(); notify();
  }

  function hint() {
    if (G.board.finished) return;
    clearHint();
    G.board.hintsUsed++;
    const m = E.bestHint(G.board);
    if (m) {
      G.hintIds = new Set(E.pile(G.board, m.from).slice(m.index).map((c) => c.id));
      G.hintTarget = m.to;
    } else if ((G.board.kind === 'solitaire' && (G.board.stock.length || G.board.waste.length)) ||
               (G.board.kind === 'spider' && G.board.stock.length)) {
      G.hintTarget = 's';
    } else {
      return;
    }
    // Like the original: the hint stays up until the next move (or undo, new game…), with its own sound.
    G.hintCard = m ? E.pile(G.board, m.from)[m.index].id : null;
    G.hintSeq++;
    Sound.play('hint');
    notify();
  }

  function find(rank, suit) {
    clearTimeout(findTimer);
    G.foundIds = new Set(E.allCards(G.board).filter((c) => c.rank === rank && c.suit === suit).map((c) => c.id));
    notify();
    findTimer = setTimeout(() => { G.foundIds = new Set(); notify(); }, 2500);
  }

  // ---------------------------------------------------------------- commit + automatic moves
  /** The low plink as the card lifts, then the echoing plink as it lands (brighter on a foundation). */
  function moveSounds(toFoundation, liftDelay) {
    const lift = () => Sound.play('draw');
    if (liftDelay) setTimeout(lift, liftDelay); else lift();
    setTimeout(() => Sound.play(toFoundation ? 'foundation' : 'land'), liftDelay + 130);
  }

  function commit(newBoard, sound) {
    cancelTasks();
    const before = G.board;
    G.undoStack.push(before);
    if (G.undoStack.length > 1000) G.undoStack.shift();
    G.redoStack = [];
    G.board = newBoard;
    flushTime();
    if (!before.started && G.board.started) Stats.recordStart(G.board.kind, G.board.gameNumber);
    if (sound) Sound.play(sound);
    notify();
    runAutoMoves();
    save();
  }

  function runAutoMoves() {
    let flips = 0;   // deck turns since the last card went up (a safety stop; finishing always succeeds)
    const step = () => {
      autoTimer = null;
      const m = Settings.autoMove ? E.nextAutoMove(G.board) : null;
      if (m) {
        const b = E.clone(G.board);
        if (E.apply(b, m)) {
          G.board = b;
          flips = 0;
          Sound.play('foundation');
          notify();
          autoTimer = setTimeout(step, 120);
          return;
        }
      } else if (Settings.autoMove && E.wantsAutoFlip(G.board)) {
        // AUTO-FINISH WITH DECK (Dec 2026): nothing can go up right now, so turn the next deck card over.
        const b = E.clone(G.board);
        if (flips < 2 * (b.stock.length + b.waste.length) + 2 && E.autoFlip(b)) {
          G.board = b;
          flips++;
          Sound.play('draw');
          notify();
          autoTimer = setTimeout(step, 90);
          return;
        }
      }
      checkWin();
      updateMovesStatus(true);
      save(); notify();
    };
    const first = Settings.autoMove && (E.nextAutoMove(G.board) || E.wantsAutoFlip(G.board));
    autoTimer = setTimeout(step, first ? 120 : 0);
  }

  function checkWin() {
    if (!E.isWon(G.board) || G.board.finished) return;
    flushTime();
    G.board.finished = true;
    const b = G.board;
    Stats.recordWin(b.kind, b.gameNumber, Math.floor(b.elapsed), b.moveCount, b.hintsUsed);
    G.undoStack = []; G.redoStack = [];
    Sound.play('win');
    G.showWin = true;
    // Wait until the win screen has faded in and covers the game, so the new background is never seen early.
    setTimeout(() => Wallpaper.randomizeForWin(), 1000);
  }

  function updateMovesStatus(playSound) {
    let status = 'normal';
    if (!G.board.finished && !E.isWon(G.board)) {
      const n = E.usefulMoveCount(G.board);
      status = n === 0 ? 'none' : n === 1 ? 'oneLeft' : 'normal';
    }
    if (status === G.movesStatus) return;
    if (status === 'none' && playSound) Sound.play('lose', 0.7);
    G.movesStatus = status;
  }

  function cancelTasks() {
    clearTimeout(autoTimer); autoTimer = null;
    clearHint();
  }
  function clearHint() {
    clearTimeout(hintTimer); hintTimer = null;
    G.hintIds = new Set(); G.hintTarget = null; G.hintCard = null;
  }

  // ---------------------------------------------------------------- time
  function flushTime() {
    const now = Date.now();
    if (resumeAt == null || G.board.finished) { if (resumeAt == null) resumeAt = now; return; }
    // Ignore long idle gaps so leaving the tab open doesn't inflate the clock.
    G.board.elapsed += Math.min((now - resumeAt) / 1000, 120);
    resumeAt = now;
  }
  function pause() { flushTime(); resumeAt = null; save(); }
  function resume() { resumeAt = Date.now(); }

  function reloadAfterRestore() {
    cancelTasks();
    const kind = Settings.lastKind;
    G.board = Boards.load(kind) || fresh(kind);
    G.undoStack = []; G.redoStack = [];
    G.showWin = G.board.finished;
    resumeAt = Date.now();
    updateMovesStatus(false);
    notify();
  }

  // ---------------------------------------------------------------- overlay text
  function winLines() {
    const s = Stats.get(G.board.kind), b = G.board;
    return [
      'You Win!',
      E.KINDS[b.kind].title,
      `Total Won/Played: ${s.won}/${s.played}`,
      `Win Percentage: ${s.winPercentage.toFixed(2)}%`,
      `Today Won/Played: ${s.todayWon}/${s.todayPlayed}`,
      `Current Win Streak: ${s.currentWinStreak}`,
      `Best Win Streak: ${s.bestWinStreak}`,
      `Worst Lose Streak: ${s.worstLoseStreak}`,
      `Minutes Today: ${Math.floor(s.secondsToday / 60)}`,
      `Minutes Played: ${Math.floor(s.secondsPlayed / 60)}`,
      `Last Game Seconds: ${s.lastGameSeconds}`,
      `Fastest Game Seconds: ${s.fastestGameSeconds}`,
      `Last Game Total Moves: ${b.moveCount}`,
      `This Game Hints Used: ${b.hintsUsed}`,
      `Current Game #: ${E.KINDS[b.kind].prefix}${b.gameNumber}`,
    ];
  }
  function noMovesLines() {
    const s = Stats.get(G.board.kind);
    return ['No Moves Left', E.KINDS[G.board.kind].title, 'You Lose', `Total Won/Played: ${s.won}/${s.played}`,
      `Win Percentage: ${s.winPercentage.toFixed(2)}%`, 'Undo or Start a New Game'];
  }

  Object.assign(G, {
    init, save, switchTo, newGame, restart, tapStock, tapCard, draggableRun, drop, undo, redo, hint, find,
    pause, resume, reloadAfterRestore, winLines, noMovesLines, needsConfirmation, playPickup: () => Sound.play('tick'),
  });
  window.Game = G;
})();
