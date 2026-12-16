/* AcidSolitaire game engine: cards, seeded deals and rules for Solitaire, Freecell and Spider.
   Same rules and same shuffle as the iPhone, Android and Windows versions, so a game number
   deals the same cards everywhere. A board is a plain object that is also its saved JSON. */
(function (root) {
  'use strict';

  const SUITS = ['clubs', 'diamonds', 'hearts', 'spades'];      // raw values 0..3
  const SYMBOLS = ['♣', '♦', '♥', '♠'];
  const isRed = (c) => c.suit === 1 || c.suit === 2;
  const rankName = (r) => (r === 1 ? 'A' : r === 11 ? 'J' : r === 12 ? 'Q' : r === 13 ? 'K' : String(r));
  const cardImage = (c, style) => `${style === 'simple' ? 'smp' : 'def'}_${SUITS[c.suit]}${c.rank}`;

  const KINDS = {
    solitaire: { title: 'AcidSolitaire', short: 'Solitaire', columns: 7, prefix: 'S', salt: 0x51n, foundations: 4 },
    freecell: { title: 'AcidFreecell', short: 'Freecell', columns: 8, prefix: 'F', salt: 0xF3n, foundations: 4 },
    spider: { title: 'AcidSpider', short: 'Spider', columns: 10, prefix: 'P', salt: 0x5Dn, foundations: 8 },
  };
  const KIND_LIST = ['solitaire', 'freecell', 'spider'];

  // ---------------------------------------------------------------- SplitMix64 (64-bit, via BigInt)
  const MASK = (1n << 64n) - 1n;
  const GOLDEN = 0x9E3779B97F4A7C15n;
  function makeRng(seed) {
    let s = (seed + GOLDEN) & MASK;
    return function next() {
      s = (s + GOLDEN) & MASK;
      let z = s;
      z = ((z ^ (z >> 30n)) * 0xBF58476D1CE4E5B9n) & MASK;
      z = ((z ^ (z >> 27n)) * 0x94D049BB133111EBn) & MASK;
      return z ^ (z >> 31n);
    };
  }

  // ---------------------------------------------------------------- piles
  // Pile references are short strings: 's' stock, 'w' waste, 'f0'.. foundations, 't0'.. tableau, 'c0'.. cells.
  const pk = (p) => p[0];
  const pi = (p) => +p.slice(1);
  const isF = (p) => p[0] === 'f';
  const isT = (p) => p[0] === 't';
  const isC = (p) => p[0] === 'c';

  function deal(kind, gameNumber, drawCount = 1, spiderSuits = 1) {
    const info = KINDS[kind];
    const seed = (BigInt.asUintN(64, BigInt(gameNumber)) * 1000003n + info.salt) & MASK;
    const next = makeRng(seed);
    const deck = [];
    let id = 0;
    if (kind === 'spider') {
      const suits = spiderSuits === 4 ? [0, 1, 2, 3] : spiderSuits === 2 ? [3, 2] : [3];
      for (let d = 0; d < 8 / suits.length; d++)
        for (const s of suits) for (let r = 1; r <= 13; r++) deck.push({ id: id++, suit: s, rank: r, faceUp: false });
    } else {
      for (let s = 0; s < 4; s++) for (let r = 1; r <= 13; r++) deck.push({ id: id++, suit: s, rank: r, faceUp: false });
    }
    for (let i = deck.length - 1; i > 0; i--) {
      const j = Number(next() % BigInt(i + 1));
      const t = deck[i]; deck[i] = deck[j]; deck[j] = t;
    }
    const b = {
      kind, gameNumber, drawCount, spiderSuits,
      stock: [], waste: [],
      foundations: Array.from({ length: info.foundations }, () => []),
      tableau: Array.from({ length: info.columns }, () => []),
      cells: [],
      moveCount: 0, hintsUsed: 0, elapsed: 0, started: false, finished: false, noAutoMove: [],
    };
    if (kind === 'solitaire') {
      let idx = 0;
      for (let col = 0; col < 7; col++)
        for (let row = 0; row <= col; row++) { const c = deck[idx++]; c.faceUp = row === col; b.tableau[col].push(c); }
      b.stock = deck.slice(idx);
    } else if (kind === 'freecell') {
      b.cells = [null, null, null, null];
      deck.forEach((c, i) => { c.faceUp = true; b.tableau[i % 8].push(c); });
    } else {
      for (let i = 0; i < 54; i++) b.tableau[i % 10].push(deck[i]);
      b.stock = deck.slice(54);
      normalize(b);
    }
    return b;
  }

  const clone = (b) => JSON.parse(JSON.stringify(b));

  function pile(b, p) {
    switch (pk(p)) {
      case 's': return b.stock;
      case 'w': return b.waste;
      case 'f': return b.foundations[pi(p)];
      case 't': return b.tableau[pi(p)];
      default: { const c = b.cells[pi(p)]; return c ? [c] : []; }
    }
  }

  function setPile(b, p, cards) {
    switch (pk(p)) {
      case 's': b.stock = cards; break;
      case 'w': b.waste = cards; break;
      case 'f': b.foundations[pi(p)] = cards; break;
      case 't': b.tableau[pi(p)] = cards; break;
      default: b.cells[pi(p)] = cards.length ? cards[0] : null;
    }
  }

  function allPiles(b) {
    const out = ['s', 'w'];
    b.foundations.forEach((_, i) => out.push('f' + i));
    b.tableau.forEach((_, i) => out.push('t' + i));
    b.cells.forEach((_, i) => out.push('c' + i));
    return out;
  }

  function location(b, id) {
    for (const p of allPiles(b)) {
      const i = pile(b, p).findIndex((c) => c.id === id);
      if (i >= 0) return { pile: p, index: i };
    }
    return null;
  }

  const allCards = (b) => [...b.stock, ...b.waste, ...b.foundations.flat(), ...b.tableau.flat(), ...b.cells.filter(Boolean)];

  // ---------------------------------------------------------------- rules
  function isValidSequence(b, run) {
    for (let i = 1; i < run.length; i++) {
      const a = run[i - 1], c = run[i];
      if (c.rank !== a.rank - 1) return false;
      if (b.kind === 'spider') { if (a.suit !== c.suit) return false; }
      else if (isRed(a) === isRed(c)) return false;
    }
    return true;
  }

  function movableRun(b, p, index) {
    const cards = pile(b, p);
    if (index < 0 || index >= cards.length) return null;
    switch (pk(p)) {
      case 's': return null;
      case 'w': case 'c': return index === cards.length - 1 ? [cards[index]] : null;
      case 'f': return b.kind !== 'spider' && index === cards.length - 1 ? [cards[index]] : null;
      default: {
        const run = cards.slice(index);
        return run.every((c) => c.faceUp) && isValidSequence(b, run) ? run : null;
      }
    }
  }

  function maxFreecellRun(b, toEmptyColumn) {
    const free = b.cells.filter((c) => !c).length;
    let empty = b.tableau.filter((t) => t.length === 0).length;
    if (toEmptyColumn) empty--;
    return (free + 1) * (1 << Math.max(0, empty));
  }

  function canPlace(b, run, dest, source) {
    if (!run || !run.length || dest === source) return false;
    const first = run[0];
    const target = pile(b, dest);
    const top = target.length ? target[target.length - 1] : null;
    switch (pk(dest)) {
      case 's': case 'w': return false;
      case 'c': return b.kind === 'freecell' && run.length === 1 && !b.cells[pi(dest)];
      case 'f':
        if (b.kind === 'spider' || run.length !== 1) return false;
        return top ? top.suit === first.suit && first.rank === top.rank + 1 : first.rank === 1;
      default:
        if (top) {
          if (!top.faceUp || first.rank !== top.rank - 1) return false;
          if (b.kind !== 'spider' && isRed(top) === isRed(first)) return false;
        } else if (b.kind === 'solitaire' && first.rank !== 13) {
          return false;
        }
        return b.kind !== 'freecell' || run.length <= maxFreecellRun(b, target.length === 0);
    }
  }

  function canApply(b, m) {
    const run = movableRun(b, m.from, m.index);
    return !!run && canPlace(b, run, m.to, m.from);
  }

  /** Applies a move in place (call on a clone). Returns true if it moved. */
  function apply(b, m) {
    const run = movableRun(b, m.from, m.index);
    if (!run || !canPlace(b, run, m.to, m.from)) return false;
    setPile(b, m.from, pile(b, m.from).slice(0, m.index));
    setPile(b, m.to, pile(b, m.to).concat(run));
    if (isF(m.from) && !b.noAutoMove.includes(run[0].id)) b.noAutoMove.push(run[0].id);
    if (isF(m.to)) b.noAutoMove = b.noAutoMove.filter((id) => id !== run[0].id);
    b.moveCount++;
    b.started = true;
    normalize(b);
    return true;
  }

  /** Returns 'dealt', 'recycled', 'blocked' or 'nothing'. */
  function tapStock(b) {
    if (b.kind === 'solitaire') {
      if (!b.stock.length) {
        if (!b.waste.length) return 'nothing';
        b.stock = b.waste.slice().reverse().map((c) => ({ ...c, faceUp: false }));
        b.waste = [];
        b.moveCount++; b.started = true;
        return 'recycled';
      }
      const n = Math.min(b.drawCount, b.stock.length);
      for (let i = 0; i < n; i++) { const c = b.stock.pop(); c.faceUp = true; b.waste.push(c); }
      b.moveCount++; b.started = true;
      return 'dealt';
    }
    if (b.kind === 'spider') {
      if (!b.stock.length) return 'nothing';
      if (b.tableau.some((t) => !t.length)) return 'blocked';
      for (let i = 0; i < b.tableau.length && b.stock.length; i++) { const c = b.stock.pop(); c.faceUp = true; b.tableau[i].push(c); }
      b.moveCount++; b.started = true;
      normalize(b);
      return 'dealt';
    }
    return 'nothing';
  }

  function flipTops(b) {
    for (const col of b.tableau) if (col.length && !col[col.length - 1].faceUp) col[col.length - 1] = { ...col[col.length - 1], faceUp: true };
  }

  /** Flips exposed cards and, in Spider, clears completed King-to-Ace runs. */
  function normalize(b) {
    flipTops(b);
    if (b.kind !== 'spider') return;
    let found = true;
    while (found) {
      found = false;
      for (let i = 0; i < b.tableau.length; i++) {
        const col = b.tableau[i];
        if (col.length < 13) continue;
        const run = col.slice(col.length - 13);
        if (run[0].rank !== 13 || !run.every((c) => c.faceUp) || !isValidSequence(b, run)) continue;
        const slot = b.foundations.findIndex((f) => !f.length);
        if (slot < 0) continue;
        b.foundations[slot] = run.reverse();
        b.tableau[i] = col.slice(0, col.length - 13);
        flipTops(b);
        found = true;
      }
    }
  }

  const isWon = (b) => b.foundations.every((f) => f.length === 13);

  // ---------------------------------------------------------------- auto-move
  function foundationTop(b, suit) {
    const f = b.foundations.find((x) => x.length && x[0].suit === suit);
    return f ? f.length : 0;
  }

  function isSafeToAutoMove(b, c) {
    if (c.rank <= 2) return true;
    return [0, 1, 2, 3].filter((s) => (s === 1 || s === 2) !== isRed(c)).every((s) => foundationTop(b, s) >= c.rank - 1);
  }

  function foundationTarget(b, card, source) {
    for (let i = 0; i < b.foundations.length; i++) if (canPlace(b, [card], 'f' + i, source)) return 'f' + i;
    return null;
  }

  function canAutoFinish(b) {
    // AUTO-FINISH WITH DECK (Dec 2026): Solitaire now finishes by itself as soon as no face-down cards are left
    // in the columns, even with cards still in the deck/waste. To undo, add back `!b.stock.length && !b.waste.length &&`
    // here, restore the plain noAutoMove check in nextAutoMove, and drop autoFlip/wantsAutoFlip (+ their use in game.js).
    if (b.kind === 'solitaire') return b.tableau.every((t) => t.every((c) => c.faceUp));
    if (b.kind === 'freecell') return b.tableau.every((t) => t.every((c, i) => i === 0 || t[i - 1].rank > c.rank));
    return false;
  }

  /** Next card that should fly to a foundation by itself; skips cards the player dragged off one. */
  function nextAutoMove(b) {
    if (b.kind === 'spider') return null;
    const finishing = canAutoFinish(b);
    const sources = [];
    if (b.kind === 'solitaire') sources.push('w');
    b.cells.forEach((_, i) => sources.push('c' + i));
    b.tableau.forEach((_, i) => sources.push('t' + i));
    let best = null, bestRank = Infinity;
    for (const s of sources) {
      const cards = pile(b, s);
      if (!cards.length) continue;
      const c = cards[cards.length - 1];
      // While finishing, cards the player dragged back down off a top stack go back up too (AUTO-FINISH WITH DECK).
      if (!c.faceUp || (!finishing && b.noAutoMove.includes(c.id))) continue;
      if (!finishing && !isSafeToAutoMove(b, c)) continue;
      const dest = foundationTarget(b, c, s);
      if (!dest) continue;
      const m = { from: s, index: cards.length - 1, to: dest };
      if (!finishing) return m;
      if (c.rank < bestRank) { best = m; bestRank = c.rank; }
    }
    return best;
  }

  /** AUTO-FINISH WITH DECK: while Solitaire is finishing itself, is there deck/waste left to turn over? */
  function wantsAutoFlip(b) {
    return b.kind === 'solitaire' && canAutoFinish(b) && (b.stock.length > 0 || b.waste.length > 0);
  }

  /** AUTO-FINISH WITH DECK: turns one deck card over (one at a time, whatever the draw setting, so every card
   *  comes up), or turns the waste back into the deck when the deck is empty. Not counted as a move. */
  function autoFlip(b) {
    if (!wantsAutoFlip(b)) return false;
    if (b.stock.length) { const c = b.stock.pop(); c.faceUp = true; b.waste.push(c); return true; }
    b.stock = b.waste.slice().reverse().map((c) => ({ ...c, faceUp: false }));
    b.waste = [];
    return true;
  }

  // ---------------------------------------------------------------- tap to move
  function smartMove(b, s, index) {
    const run = movableRun(b, s, index);
    if (!run) return null;
    if (run.length === 1 && b.kind !== 'spider' && !isF(s)) {
      const f = foundationTarget(b, run[0], s);
      if (f) return { from: s, index, to: f };
    }
    let best = null, bestScore = -Infinity;
    b.tableau.forEach((col, i) => {
      const d = 't' + i;
      if (!canPlace(b, run, d, s)) return;
      if (!col.length && isT(s) && index === 0) return;
      let score = col.length ? 10 : 1;
      if (b.kind === 'spider' && col.length && col[col.length - 1].suit === run[0].suit) score += 10;
      if (score > bestScore) { best = { from: s, index, to: d }; bestScore = score; }
    });
    if (best) return best;
    if (b.kind === 'freecell' && run.length === 1 && !isC(s)) {
      const free = b.cells.findIndex((c) => !c);
      if (free >= 0) return { from: s, index, to: 'c' + free };
    }
    return null;
  }

  // ---------------------------------------------------------------- hints
  function allMoves(b) {
    const sources = [];
    if (b.kind === 'solitaire' && b.waste.length) sources.push(['w', b.waste.length - 1]);
    b.cells.forEach((c, i) => { if (c) sources.push(['c' + i, 0]); });
    b.tableau.forEach((col, i) => col.forEach((c, j) => { if (c.faceUp && movableRun(b, 't' + i, j)) sources.push(['t' + i, j]); }));
    const dests = [];
    b.foundations.forEach((_, i) => dests.push('f' + i));
    b.tableau.forEach((_, i) => dests.push('t' + i));
    b.cells.forEach((_, i) => dests.push('c' + i));
    const out = [];
    for (const [s, idx] of sources) {
      const run = movableRun(b, s, idx);
      if (!run) continue;
      for (const d of dests) if (canPlace(b, run, d, s)) out.push({ from: s, index: idx, to: d });
    }
    return out;
  }

  function hintScore(b, m) {
    const src = pile(b, m.from);
    const first = src[m.index];
    if (isF(m.to)) return 100;
    if (isC(m.to)) return 2;
    if (!isT(m.to)) return 0;
    const target = b.tableau[pi(m.to)];
    const top = target.length ? target[target.length - 1] : null;
    if (!isT(m.from)) return target.length ? 60 : 40;
    const revealsHidden = m.index > 0 && !src[m.index - 1].faceUp;
    // Moving cards off a face-up card that can then go up to a foundation (e.g. shifting a run from one
    // red 7 onto the other red 7 to free the first one) is real progress too.
    const freesFoundationCard = m.index > 0 && src[m.index - 1].faceUp && b.kind !== 'spider'
      && !!foundationTarget(b, src[m.index - 1], m.from);
    const emptiesColumn = m.index === 0;
    if (!target.length && emptiesColumn) return -1;
    let s;
    if (revealsHidden) s = 80;
    else if (freesFoundationCard) s = 70;
    // In Solitaire only a king can use an empty column, so emptying one helps only if a king is waiting.
    else if (emptiesColumn && (b.kind !== 'solitaire' || kingWaiting(b))) s = 50;
    else if (b.kind === 'spider' && top && top.suit === first.suit && src[m.index - 1].suit !== first.suit) s = 45;
    else return -1;
    if (b.kind === 'spider' && top && top.suit === first.suit) s += 15;
    if (!target.length) s -= 30;
    return s;
  }

  /** Solitaire: is there a king that would gain from an empty column (in the stock/waste, or on face-down cards)? */
  function kingWaiting(b) {
    if ([...b.stock, ...b.waste].some((c) => c.rank === 13)) return true;
    return b.tableau.some((t) => t.some((c, i) => i > 0 && c.rank === 13 && c.faceUp && !t[i - 1].faceUp));
  }

  function bestHint(b) {
    let best = null, bestScore = 0;
    for (const m of allMoves(b)) { const s = hintScore(b, m); if (s > bestScore) { best = m; bestScore = s; } }
    return best;
  }

  /** How many different cards can still make progress ("One Useful Move Left" / "No Moves Left"). */
  function usefulMoveCount(b) {
    const movable = new Set();
    for (const m of allMoves(b)) if (hintScore(b, m) > 0) movable.add(pile(b, m.from)[m.index].id);
    if (b.kind === 'solitaire') {
      for (const c of [...b.stock, ...b.waste]) {
        const card = { ...c, faceUp: true };
        if (foundationTarget(b, card, 'w') || b.tableau.some((_, i) => canPlace(b, [card], 't' + i, 'w'))) movable.add(c.id);
      }
      return movable.size;
    }
    if (b.kind === 'spider') {
      const canDeal = b.stock.length > 0 && b.tableau.every((t) => t.length);
      return movable.size + (canDeal ? 1 : 0);
    }
    return movable.size;
  }

  /** Accepts a saved board (from this app or an iPhone/Android/Windows backup) or returns null. */
  function validate(o) {
    try {
      if (!o || !KINDS[o.kind]) return null;
      const info = KINDS[o.kind];
      const cards = (a) => (Array.isArray(a) ? a.filter(Boolean).map((c) => ({ id: c.id | 0, suit: c.suit | 0, rank: c.rank | 0, faceUp: !!c.faceUp })) : []);
      const b = {
        kind: o.kind, gameNumber: o.gameNumber | 0, drawCount: o.drawCount === 3 ? 3 : 1, spiderSuits: [1, 2, 4].includes(o.spiderSuits) ? o.spiderSuits : 1,
        stock: cards(o.stock), waste: cards(o.waste),
        foundations: (o.foundations || []).map(cards), tableau: (o.tableau || []).map(cards),
        cells: (o.cells || []).map((c) => (c ? cards([c])[0] : null)),
        moveCount: o.moveCount | 0, hintsUsed: o.hintsUsed | 0, elapsed: +o.elapsed || 0,
        started: !!o.started, finished: !!o.finished, noAutoMove: Array.isArray(o.noAutoMove) ? o.noAutoMove.map((x) => x | 0) : [],
      };
      if (b.foundations.length !== info.foundations || b.tableau.length !== info.columns) return null;
      if (b.kind === 'freecell' && b.cells.length !== 4) return null;
      return b;
    } catch (e) { return null; }
  }

  const Engine = {
    SUITS, SYMBOLS, KINDS, KIND_LIST, isRed, rankName, cardImage,
    deal, clone, pile, location, allCards, movableRun, canPlace, canApply, apply, tapStock,
    isWon, nextAutoMove, wantsAutoFlip, autoFlip, smartMove, allMoves, hintScore, bestHint, usefulMoveCount, validate, maxFreecellRun,
  };
  if (typeof module !== 'undefined' && module.exports) module.exports = Engine;
  else root.Engine = Engine;
})(typeof window !== 'undefined' ? window : globalThis);
