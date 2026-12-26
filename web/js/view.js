/* Drawing and touch/mouse handling for the board and the game-collection menu.
   Everything is drawn on <canvas> elements so cards can glide, and so the banners
   and win screen (fireworks + stats crawl) look like the original. */
(function () {
  'use strict';
  const E = Engine;
  const HINT_GREEN = '#33ee33';
  const FONT = 'Futura, "Futura PT", "Century Gothic", "URW Gothic", "Avenir Next", "Trebuchet MS", "Segoe UI", Roboto, sans-serif';

  // Shared timing and geometry for the effects copied from the original app.
  // The iPhone, Android and Windows versions use the same numbers.
  const FX = {
    titleStagger: 0.09, titleDuration: 0.6,
    titleOffset(p) { if (p <= 0) return -1.3; if (p >= 1) return 0; return -1.3 * Math.exp(-3.6 * p) * Math.cos(1.5 * Math.PI * p); },
    tickerSlot: 2.6, tickerSlide: 0.4, tickerPause: 1.4,
    tickerOffset(j, t) {
      const s = j * this.tickerSlot;
      if (t < s || t > s + this.tickerSlot + this.tickerSlide) return null;
      const e = Math.min(Math.max((t - s) / this.tickerSlide, 0), 1);
      const x = Math.min(Math.max((t - s - this.tickerSlot) / this.tickerSlide, 0), 1);
      return (1 - (1 - (1 - e) * (1 - e))) * 0.75 - x * x * 0.75;
    },
    tickerCycle(n) { return n * this.tickerSlot + this.tickerSlide + this.tickerPause; },
    horizon: 0.52, dMin: 0.6, dStart: 3.8, dFar: 4.2, gap: 0.7, speed: 1.0, font: 0.075, dragScale: 2.2, relax: 0.7,
    crawlCycle(n) { return n * this.gap + (this.dFar - this.dMin); },
    // Sparkle Hint, matched to a recording of the original: the card to move gets a thin green outline, and
    // a little group of yellow stars bursts from its top-left corner, flies over the cards in an arc and
    // settles into a glow on the top-left corner of where it goes. Loops until the next move.
    hintPeriod: 1.1, hintFlight: 0.55, hintLag: 0.07, hintArc: 2.2,
    hintOffsets: [0, 0.14, -0.12],
    hintStars(t, x0, y0, x1, y1, cw, ch) {
      const tc = t % this.hintPeriod, out = [];
      const ease = (u) => u * u * (3 - 2 * u);
      // the burst at the card being moved
      if (tc < 0.25) out.push({ img: 'sparkle', x: x0, y: y0, size: cw * (0.3 + 0.5 * tc / 0.25), alpha: 1 - tc / 0.25, rot: 0, glow: cw * 0.3 });
      if (Math.hypot(x1 - x0, y1 - y0) > 1) {
        // higher arcs for longer sideways trips; never above the top of the board
        const lift = Math.min(this.hintArc * ch, 0.6 * Math.abs(x1 - x0) + 0.8 * ch);
        const cx = (x0 + x1) / 2, cy = Math.max(0, Math.min(y0, y1) - lift);
        const len = Math.hypot(x1 - x0, y1 - y0);
        this.hintOffsets.forEach((off, k) => {
          const u = (tc - k * this.hintLag) / this.hintFlight;
          if (u < 0 || u > 1) return;
          const e = ease(u), a = 1 - e;
          const x = a * a * x0 + 2 * a * e * cx + e * e * x1, y = a * a * y0 + 2 * a * e * cy + e * e * y1;
          const s = Math.sin(Math.PI * u) * off * cw;      // spread out mid-flight, together at both ends
          out.push({ img: 'sparkle2', x: x + (-(y1 - y0) / len) * s, y: y + ((x1 - x0) / len) * s,
            size: cw * 0.42 * (0.85 + 0.25 * Math.sin(tc * 25 + k * 2)), alpha: 1, rot: tc * 6 + k, glow: cw * 0.32 });
        });
      }
      // the glow where it lands
      if (tc > 0.5) {
        const a = tc < 0.6 ? (tc - 0.5) / 0.1 : Math.max(0, 1 - (tc - 0.6) / 0.5);
        out.push({ img: 'sparkle2', x: x1, y: y1, size: cw * 0.6, alpha: a, rot: tc * 3, glow: cw * 0.5 });
      }
      return out;
    },
    crawlDistance(i, scroll, n) {
      const c = this.crawlCycle(n);
      let v = (this.dStart - this.dMin + i * this.gap - scroll) % c;
      if (v < 0) v += c;
      return this.dMin + v;
    },
  };

  /** One random fact (from js/facts.js), broken into short phrases for the win-screen ticker. */
  function factPhrases() {
    const all = window.ACID_FACTS || [];
    if (!all.length) return ['Thanks For Playing'];
    const f = all[Math.floor(Math.random() * all.length)];
    const out = [`${f.c} Fact`];
    let cur = '';
    for (const w of f.t.split(' ')) {
      if (!cur) cur = w;
      else if (cur.length + 1 + w.length <= 20) cur += ' ' + w;
      else { out.push(cur); cur = w; }
    }
    if (cur) out.push(cur);
    return out;
  }

  // ---------------------------------------------------------------- images
  const IMG = {};
  function loadImages(names) {
    return Promise.all(names.map((n) => new Promise((ok) => {
      const img = new Image();
      img.onload = () => ok();
      img.onerror = () => ok();
      img.src = `img/${n.toLowerCase()}.png`;
      IMG[n] = img;
    })));
  }
  const img = (n) => IMG[n];

  function roundRect(ctx, x, y, w, h, r) {
    ctx.beginPath();
    if (ctx.roundRect) { ctx.roundRect(x, y, w, h, r); return; }
    ctx.moveTo(x + r, y); ctx.arcTo(x + w, y, x + w, y + h, r); ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r); ctx.arcTo(x, y, x + w, y, r); ctx.closePath();
  }

  function text(ctx, s, size, x, y, opts = {}) {
    ctx.font = `${opts.weight || 600} ${size}px ${FONT}`;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    const maxW = opts.maxWidth || 0;
    let scale = 1;
    if (maxW) { const w = ctx.measureText(s).width; if (w > maxW) scale = maxW / w; }
    ctx.save();
    ctx.translate(x, y);
    if (scale < 1) ctx.scale(scale, scale);
    ctx.fillStyle = opts.shadow || 'rgba(0,0,0,0.75)';
    ctx.fillText(s, 1, 2);
    ctx.fillStyle = opts.color || '#fff';
    ctx.fillText(s, 0, 0);
    ctx.restore();
  }

  function fitCanvas(canvas) {
    const dpr = Math.min(window.devicePixelRatio || 1, 3);
    const w = canvas.clientWidth, h = canvas.clientHeight;
    if (canvas.width !== Math.round(w * dpr) || canvas.height !== Math.round(h * dpr)) {
      canvas.width = Math.round(w * dpr);
      canvas.height = Math.round(h * dpr);
    }
    const ctx = canvas.getContext('2d');
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    return { ctx, w, h };
  }

  // ---------------------------------------------------------------- layout (same proportions as the apps)
  function makeLayout(kind, width, height, topInset) {
    const n = E.KINDS[kind].columns;
    const gap = Math.max(2, width * 0.008);
    let w = (width - 8 - (n - 1) * gap) / n;
    w = Math.max(10, Math.min(w, 130, (height - topInset) / 5.2 * 0.72));
    const L = { kind, width, height, gap, cardW: w, cardH: w * 100 / 72, topY: topInset };
    L.originX = (width - (n * w + (n - 1) * gap)) / 2;
    L.tableauY = topInset + L.cardH + gap * 3;
    L.colX = (i) => L.originX + i * (L.cardW + L.gap);
    L.rect = (col, y) => ({ x: L.colX(col), y, w: L.cardW, h: L.cardH });
    L.slot = (p) => {
      const k = p[0], i = +p.slice(1);
      if (kind === 'solitaire') { if (k === 'f') return L.rect(i, L.topY); if (k === 'w') return L.rect(5, L.topY); if (k === 's') return L.rect(6, L.topY); }
      if (kind === 'freecell') { if (k === 'c') return L.rect(i, L.topY); if (k === 'f') return L.rect(4 + i, L.topY); }
      if (kind === 'spider') { if (k === 'f') return L.rect(i, L.topY); if (k === 's') return L.rect(9, L.topY); }
      if (k === 't') return L.rect(i, L.tableauY);
      return null;
    };
    L.offsets = (cards) => {
      if (!cards.length) return [];
      const down = L.cardH * 0.13, up = L.cardH * (kind === 'spider' ? 0.26 : 0.30);
      const steps = [];
      for (let i = 0; i < cards.length - 1; i++) steps.push(cards[i].faceUp ? up : down);
      const needed = steps.reduce((a, b) => a + b, 0);
      const available = height - L.tableauY - L.cardH - 6;
      const f = needed > available && needed > 0 ? Math.max(available / needed, 0.12) : 1;
      const out = [0];
      let y = 0;
      for (const s of steps) { y += s * f; out.push(y); }
      return out;
    };
    L.placements = (b) => {
      const out = [];
      const sr = L.slot('s');
      b.stock.forEach((c, i) => out.push({ card: c, pile: 's', index: i, r: sr, z: i }));
      const wr = L.slot('w');
      const fan = b.drawCount > 1 ? Math.min(3, b.waste.length) : 1;
      b.waste.forEach((c, i) => {
        const fromTop = b.waste.length - 1 - i;
        const r = fromTop < fan ? { ...wr, x: wr.x - fromTop * L.cardW * 0.32 } : wr;
        out.push({ card: c, pile: 'w', index: i, r, z: 300 + i });
      });
      b.foundations.forEach((f, fi) => { const r = L.slot('f' + fi); f.forEach((c, i) => out.push({ card: c, pile: 'f' + fi, index: i, r, z: 600 + i })); });
      b.cells.forEach((c, ci) => { if (c) out.push({ card: c, pile: 'c' + ci, index: 0, r: L.slot('c' + ci), z: 900 }); });
      b.tableau.forEach((col, ci) => {
        const offs = L.offsets(col);
        col.forEach((c, i) => out.push({ card: c, pile: 't' + ci, index: i, r: L.rect(ci, L.tableauY + offs[i]), z: 100 + i }));
      });
      return out;
    };
    L.dropRect = (p, b) => {
      if (p[0] !== 't') {
        const r = L.slot(p);
        return r ? { x: r.x - gap / 2, y: r.y - gap, w: r.w + gap, h: r.h + gap * 2 } : null;
      }
      const i = +p.slice(1);
      const offs = L.offsets(b.tableau[i]);
      const bottom = L.tableauY + (offs.length ? offs[offs.length - 1] : 0) + L.cardH;
      const y = L.tableauY - gap;
      return { x: L.colX(i) - gap / 2, y, w: L.cardW + gap, h: Math.max(bottom, L.tableauY + L.cardH) - y + L.cardH * 0.5 };
    };
    L.dropCandidates = (dragged, b) => {
      const piles = [...b.foundations.map((_, i) => 'f' + i), ...b.tableau.map((_, i) => 't' + i), ...b.cells.map((_, i) => 'c' + i)];
      const area = L.cardW * L.cardH;
      const cx = dragged.x + dragged.w / 2, cy = dragged.y + dragged.h / 2;
      const scored = [];
      for (const p of piles) {
        const r = L.dropRect(p, b);
        if (!r) continue;
        const ox = Math.min(r.x + r.w, dragged.x + dragged.w) - Math.max(r.x, dragged.x);
        const oy = Math.min(r.y + r.h, dragged.y + dragged.h) - Math.max(r.y, dragged.y);
        if (ox <= 0 || oy <= 0) continue;
        let score = ox * oy;
        if (cx >= r.x && cx <= r.x + r.w && cy >= r.y && cy <= r.y + r.h) score += area;
        if (score > area * 0.08) scored.push([p, score]);
      }
      return scored.sort((a, b2) => b2[1] - a[1]).map((s) => s[0]);
    };
    return L;
  }

  // ---------------------------------------------------------------- board view
  const Board = {
    canvas: null,
    bottomInset: 0,           // toolbar height
    topSafe: 0,
    pos: new Map(),           // card id -> {x, y} currently drawn
    layout: null,
    layoutBoard: null,
    placements: [],
    drag: null,               // {ids, dx, dy, lifted, downX, downY, hitId, pointerId}
    time: 0,
    lastFrame: 0,
    oneLeft: 0, noMoves: 0, noMovesShownAt: 0, noMovesWasVisible: false,
    winShownAt: -1, lastBurst: -1,
    titleStart: -10, titleKind: null,
    crawlScroll: 0, crawlVel: 0.75, crawlDrag: null, phrases: [],
    dirty: true,

    /** Drops the game's name in, letter by letter (when a game is opened). */
    startTitle() { this.titleStart = this.time; this.titleKind = Game.kind; this.dirty = true; },

    init(canvas) {
      this.canvas = canvas;
      canvas.addEventListener('pointerdown', (e) => this.down(e));
      canvas.addEventListener('pointermove', (e) => this.move(e));
      canvas.addEventListener('pointerup', (e) => this.up(e));
      canvas.addEventListener('pointercancel', () => { this.drag = null; this.crawlDrag = null; this.dirty = true; });
      Game.onChange(() => { this.dirty = true; });
      Store.Settings.onChange(() => { this.dirty = true; });
    },

    boardHeight() { return Math.max(100, this.canvas.clientHeight - this.bottomInset); },

    ensureLayout() {
      const w = Math.max(100, this.canvas.clientWidth), h = this.boardHeight();
      const top = this.topSafe + 26;
      const L = this.layout;
      if (!L || L.kind !== Game.kind || L.width !== w || L.height !== h || L.topY !== top) {
        this.layout = makeLayout(Game.kind, w, h, top);
        this.layoutBoard = null;
      }
      if (this.layoutBoard !== Game.board) {
        this.placements = this.layout.placements(Game.board);
        this.layoutBoard = Game.board;
      }
      return this.layout;
    },

    frame(now) {
      const dt = this.lastFrame ? Math.min((now - this.lastFrame) / 1000, 0.1) : 0.016;
      this.lastFrame = now;
      this.time += dt;
      this.ensureLayout();
      let active = this.dirty;

      // cards glide toward their places
      const k = 1 - Math.exp(-dt * 18);
      const d = this.drag;
      for (const p of this.placements) {
        let tx = p.r.x, ty = p.r.y;
        const dragged = d && d.lifted && d.ids.includes(p.card.id);
        if (dragged) { tx += d.dx; ty += d.dy; }
        const cur = this.pos.get(p.card.id);
        if (!cur) { this.pos.set(p.card.id, { x: tx, y: ty }); active = true; continue; }
        const ddx = tx - cur.x, ddy = ty - cur.y;
        if (Math.abs(ddx) < 0.3 && Math.abs(ddy) < 0.3) { if (ddx || ddy) { cur.x = tx; cur.y = ty; active = true; } continue; }
        if (dragged) { cur.x = tx; cur.y = ty; } else { cur.x += ddx * k; cur.y += ddy * k; }
        active = true;
      }

      // message bands
      const oneLeft = Game.movesStatus === 'oneLeft' && !Game.showWin;
      const noMoves = Game.movesStatus === 'none' && !Game.showWin;
      if (noMoves && !this.noMovesWasVisible) this.noMovesShownAt = this.time;
      this.noMovesWasVisible = noMoves;
      this.oneLeftVisible = oneLeft;
      this.noMovesVisible = noMoves;
      active = this.step('oneLeft', oneLeft, dt) || active;
      active = this.step('noMoves', noMoves, dt) || active;
      if (this.noMoves > 0) active = true;

      // win screen
      if (this.titleKind !== Game.kind) this.startTitle();
      const titleLen = E.KINDS[Game.kind].title.length;
      if (this.time - this.titleStart < titleLen * FX.titleStagger + FX.titleDuration + 0.1) active = true;

      if (Game.showWin) {
        if (this.winShownAt < 0) {
          this.winShownAt = this.time; this.lastBurst = -1;
          this.crawlScroll = 0; this.crawlVel = FX.speed; this.crawlDrag = null;
          this.phrases = factPhrases();
        }
        if (!this.crawlDrag) {
          this.crawlVel = FX.speed + (this.crawlVel - FX.speed) * Math.exp(-dt / FX.relax);
          this.crawlScroll += this.crawlVel * dt;
        }
        const burst = Math.floor((this.time - this.winShownAt) / 0.8);
        if (burst !== this.lastBurst) { this.lastBurst = burst; if (burst > 0) Sound.play('firework', 0.5); }
        active = true;
      } else {
        this.winShownAt = -1;
      }
      if (Game.hintIds.size || Game.foundIds.size || Game.hintTarget) active = true;

      if (active) { this.draw(); this.dirty = false; }
    },

    step(name, visible, dt) {
      const target = visible ? 1 : 0;
      if (Math.abs(this[name] - target) < 0.001) { this[name] = target; return false; }
      const s = dt / 0.4;
      this[name] = visible ? Math.min(1, this[name] + s) : Math.max(0, this[name] - s);
      return true;
    },

    draw() {
      const { ctx, w, h } = fitCanvas(this.canvas);
      const L = this.layout;
      const b = Game.board;
      const style = Store.Settings.cardStyle;
      ctx.clearRect(0, 0, w, h);

      // empty slots
      const slot = (name, r, scale, alpha = 1) => {
        if (!r) return;
        const sw = r.w * scale, sh = r.h * scale;
        ctx.globalAlpha = alpha;
        ctx.drawImage(img(name), r.x + r.w / 2 - sw / 2, r.y + r.h / 2 - sh / 2, sw, sh);
        ctx.globalAlpha = 1;
      };
      b.foundations.forEach((_, i) => slot('slot_green', L.slot('f' + i), 78 / 72));
      b.cells.forEach((_, i) => slot('slot_yellow', L.slot('c' + i), 78 / 72));
      b.tableau.forEach((_, i) => slot('slot_empty', L.slot('t' + i), 1, 0.55));
      if (b.kind === 'solitaire' && !b.stock.length) slot(b.waste.length ? 'slot_recycle' : 'slot_empty', L.slot('s'), 81 / 72, b.waste.length ? 1 : 0.4);

      // cards
      const d = this.drag;
      const radius = L.cardW * 0.09;
      const order = this.placements.slice().sort((a, c) => {
        const za = d && d.lifted && d.ids.includes(a.card.id) ? 10000 + d.ids.indexOf(a.card.id) : a.z;
        const zc = d && d.lifted && d.ids.includes(c.card.id) ? 10000 + d.ids.indexOf(c.card.id) : c.z;
        return za - zc;
      });
      for (const p of order) {
        const at = this.pos.get(p.card.id) || p.r;
        const peek = Game.foundIds.has(p.card.id);
        const face = p.card.faceUp || peek;
        const dragging = d && d.lifted && d.ids.includes(p.card.id);
        if (dragging) {
          ctx.fillStyle = 'rgba(0,0,0,0.35)';
          roundRect(ctx, at.x + 3, at.y + 5, p.r.w, p.r.h, radius);
          ctx.fill();
        }
        ctx.drawImage(img(face ? E.cardImage(p.card, style) : Store.Settings.cardBackImage), at.x, at.y, p.r.w, p.r.h);
        if (Game.hintCard === p.card.id) {
          ctx.lineWidth = Math.max(2.5, p.r.w * 0.05); ctx.strokeStyle = HINT_GREEN;
          roundRect(ctx, at.x, at.y, p.r.w, p.r.h, radius); ctx.stroke();
        } else if (peek) {
          ctx.lineWidth = 3; ctx.strokeStyle = '#f90';
          ctx.shadowColor = '#f90'; ctx.shadowBlur = 10;
          roundRect(ctx, at.x, at.y, p.r.w, p.r.h, radius); ctx.stroke();
          ctx.shadowBlur = 0;
        }
      }

      // Sparkle Hint: stars fly from the card to move to where it goes (no outline on the destination).
      if (Game.hintTarget) {
        if (this.hintSeqSeen !== Game.hintSeq) { this.hintSeqSeen = Game.hintSeq; this.hintStart = this.time; }
        const t = Game.hintTarget;
        let r = L.slot(t);
        if (t[0] === 't' && b.tableau[+t.slice(1)].length) {
          const offs = L.offsets(b.tableau[+t.slice(1)]);
          r = L.rect(+t.slice(1), L.tableauY + offs[offs.length - 1]);
        }
        let from = null;
        if (Game.hintCard != null) {
          const p = this.placements.find((q) => q.card.id === Game.hintCard);
          if (p) from = this.pos.get(p.card.id) || p.r;
        } else if (r) {
          // "deal from the deck": outline the deck itself
          ctx.lineWidth = Math.max(2.5, L.cardW * 0.05); ctx.strokeStyle = HINT_GREEN;
          roundRect(ctx, r.x, r.y, r.w, r.h, radius); ctx.stroke();
          from = r;
        }
        if (r && from) {
          const inset = L.cardW * 0.1;
          const stars = FX.hintStars(this.time - this.hintStart, from.x + inset, from.y + inset, r.x + inset, r.y + inset, L.cardW, L.cardH);
          for (const s of stars) this.star(ctx, s);
        }
      }

      // message bands
      const bh = this.boardHeight();
      if (this.oneLeft > 0) this.band(ctx, w, 'One Useful Move Left', bh - 58, this.oneLeft, this.oneLeftVisible);
      if (this.noMoves > 0) {
        const lines = Game.noMovesLines();
        const pages = Math.max(1, Math.ceil(lines.length / 2));
        const t = this.time - this.noMovesShownAt;
        const page = Math.floor(t / 2.4) % pages;
        const prev = (page - 1 + pages) % pages;
        const turn = t < 2.4 ? 1 : Math.min(1, (t % 2.4) / 0.5);
        const line = (i) => lines[i] || '';
        this.band(ctx, w, line(page * 2), bh / 2 - 53, this.noMoves, this.noMovesVisible, line(prev * 2), turn);
        this.band(ctx, w, line(page * 2 + 1), bh / 2 + 1, this.noMoves, this.noMovesVisible, line(prev * 2 + 1), turn);
      }

      if (Game.showWin && this.winShownAt >= 0) this.drawWin(ctx, w, h, this.time - this.winShownAt);
      this.drawTitle(ctx, w);
    },

    /** The game's name in the top-right corner; each letter drops in and bounces into place. */
    drawTitle(ctx, w) {
      const s = E.KINDS[Game.kind].title;
      const fs = 19;
      const t = this.time - this.titleStart;
      ctx.save();
      ctx.font = `500 ${fs}px ${FONT}`;
      ctx.textAlign = 'left';
      ctx.textBaseline = 'alphabetic';
      const widths = [...s].map((ch) => ctx.measureText(ch).width);
      let x = w - 6 - widths.reduce((a, c) => a + c, 0);
      const base = this.topSafe + 19;
      [...s].forEach((ch, i) => {
        const p = (t - i * FX.titleStagger) / FX.titleDuration;
        if (p > 0) {
          const y = base + FX.titleOffset(p) * fs;
          ctx.fillStyle = 'rgba(0,0,0,0.7)';
          ctx.fillText(ch, x + 1, y + 1);
          ctx.fillStyle = '#fff';
          ctx.fillText(ch, x, y);
        }
        x += widths[i];
      });
      ctx.restore();
    },

    /** One hint star (see FX.hintStars): a soft yellow glow with the original star art on top. */
    star(ctx, s) {
      if (s.alpha <= 0) return;
      ctx.save();
      ctx.globalAlpha = s.alpha;
      if (s.glow > 0) {
        const g = ctx.createRadialGradient(s.x, s.y, 0, s.x, s.y, s.glow);
        g.addColorStop(0, 'rgba(255,255,190,0.75)'); g.addColorStop(1, 'rgba(255,255,120,0)');
        ctx.fillStyle = g;
        ctx.fillRect(s.x - s.glow, s.y - s.glow, s.glow * 2, s.glow * 2);
      }
      ctx.translate(s.x, s.y);
      ctx.rotate(s.rot);
      ctx.drawImage(img(s.img), -s.size / 2, -s.size / 2, s.size, s.size);
      ctx.restore();
    },

    band(ctx, w, s, y, progress, showing, previous, turn) {
      const ease = (t) => 1 - Math.pow(1 - Math.min(1, Math.max(0, t)), 3);
      const slide = (1 - ease(progress)) * w * (showing ? 1 : -1);
      ctx.save();
      ctx.globalAlpha = progress;
      ctx.translate(slide, 0);
      ctx.fillStyle = 'rgba(77,77,77,0.55)';
      ctx.fillRect(0, y, w, 52);
      ctx.beginPath(); ctx.rect(0, y, w, 52); ctx.clip();
      const cy = y + 27;
      if (previous != null && turn < 1 && previous !== s) {
        const e = ease(turn);
        text(ctx, previous, 25, w / 2 - e * w, cy, { maxWidth: w - 24, weight: 500 });
        text(ctx, s, 25, w / 2 + (1 - e) * w, cy, { maxWidth: w - 24, weight: 500 });
      } else {
        text(ctx, s, 25, w / 2, cy, { maxWidth: w - 24, weight: 500 });
      }
      ctx.restore();
    },

    // ------------------------------------------------------------ win screen
    /** Starfield above a blue floor; the stats slide toward you along the floor, a fact ticks across the top. */
    drawWin(ctx, w, h, t) {
      ctx.save();
      ctx.globalAlpha = Math.min(1, t / 0.6);
      const horizon = h * FX.horizon;
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, w, h);
      const g = ctx.createLinearGradient(0, horizon, 0, h);
      g.addColorStop(0, '#08084d'); g.addColorStop(1, '#171794');
      ctx.fillStyle = g;
      ctx.fillRect(0, horizon, w, h - horizon);
      const sf = img('bg_starfield');
      if (sf && sf.naturalWidth) {
        const s = Math.max(w / sf.naturalWidth, h / sf.naturalHeight);
        const a = ctx.globalAlpha;
        ctx.globalAlpha = a * 0.75;
        ctx.globalCompositeOperation = 'screen';
        ctx.drawImage(sf, (w - sf.naturalWidth * s) / 2, (h - sf.naturalHeight * s) / 2, sf.naturalWidth * s, sf.naturalHeight * s);
        ctx.globalCompositeOperation = 'source-over';
        ctx.globalAlpha = a;
      }
      this.fireworks(ctx, w, h, t);
      const a = ctx.globalAlpha;
      ctx.globalAlpha = a * 0.4;
      ctx.drawImage(img('logo_' + Game.kind), 12, this.topSafe + 56, 64, 64);
      ctx.globalAlpha = a;
      this.crawl(ctx, w, h);
      this.ticker(ctx, w, t);
      ctx.restore();
    },

    /** Each stats line lies on the floor and slides from the horizon toward you, growing as it comes. */
    crawl(ctx, w, h) {
      const lines = Game.winLines();
      const horizon = h * FX.horizon, floor = h - horizon;
      ctx.save();
      ctx.textAlign = 'center';
      ctx.textBaseline = 'alphabetic';
      lines.forEach((s, i) => {
        const d = FX.crawlDistance(i, this.crawlScroll, lines.length);
        if (d > FX.dFar) return;
        const y = horizon + floor / d;
        const fs = h * FX.font / d * (i < 2 ? 1.15 : 1);
        if (y - fs > h + fs) return;
        ctx.globalAlpha = Math.min(Math.max((FX.dFar - d) / 1.0, 0), 1);
        // Drawn at one fixed size and scaled, so the line keeps its exact shape as it grows
        // (re-laying it out at every size makes it shimmy sideways).
        const k = fs / 100;
        ctx.save();
        ctx.translate(w / 2, y);
        ctx.scale(k, k);
        ctx.font = `500 100px ${FONT}`;
        ctx.fillStyle = '#fff';
        ctx.fillText(s, 0, 0);
        ctx.restore();
      });
      ctx.restore();
    },

    /** The fact, a phrase at a time: each slides in from the right, holds, then slides off to the left. */
    ticker(ctx, w, t) {
      const ph = this.phrases;
      if (!ph.length) return;
      const tc = t % FX.tickerCycle(ph.length);
      const fs = Math.min(Math.max(w * 0.05, 15), 26);
      const y = this.topSafe + 45;
      ctx.save();
      ctx.font = `500 ${fs}px ${FONT}`;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillStyle = '#c2c2c2';
      ph.forEach((s, j) => {
        const x = FX.tickerOffset(j, tc);
        if (x != null) ctx.fillText(s, w / 2 + x * w, y);
      });
      ctx.restore();
    },

    fireworks(ctx, w, h, t) {
      const COLORS = ['255,0,0', '255,255,0', '0,255,0', '0,255,255', '255,102,204', '255,153,0', '153,51,255', '255,255,255'];
      const interval = 0.8, life = 1.9;
      const newest = Math.floor(t / interval);
      const oldest = Math.max(0, newest - Math.floor(life / interval) - 1);
      ctx.save();
      ctx.globalCompositeOperation = 'lighter';
      for (let burst = oldest; burst <= newest; burst++) {
        const age = t - burst * interval;
        if (age < 0 || age >= life) continue;
        let seed = (burst * 7919 + 13) >>> 0;
        const r01 = () => { seed = (Math.imul(seed, 1103515245) + 12345) >>> 0; return ((seed >>> 8) % 1000) / 1000; };
        const ox = w * (0.15 + 0.7 * r01()), oy = h * (0.12 + 0.4 * r01());
        const color = COLORS[Math.floor(r01() * COLORS.length) % COLORS.length];
        const speed = Math.min(w, h) * (0.22 + 0.12 * r01());
        const fade = 1 - age / life;
        const s = 9 * (0.5 + fade);
        for (let p = 0; p < 36; p++) {
          const a = p / 36 * Math.PI * 2;
          const x = ox + Math.cos(a) * speed * age, y = oy + Math.sin(a) * speed * age + 60 * age * age;
          const grad = ctx.createRadialGradient(x, y, 0, x, y, s);
          grad.addColorStop(0, `rgba(${color},${fade})`);
          grad.addColorStop(1, `rgba(${color},0)`);
          ctx.fillStyle = grad;
          ctx.fillRect(x - s, y - s, s * 2, s * 2);
        }
      }
      ctx.restore();
    },

    // ------------------------------------------------------------ input
    point(e) { const r = this.canvas.getBoundingClientRect(); return { x: e.clientX - r.left, y: e.clientY - r.top }; },

    down(e) {
      if (e.button !== undefined && e.button !== 0) return;
      e.preventDefault();
      if (Game.showWin) {
        // Drag up or down to scrub the stats back and forth.
        this.crawlDrag = { y: this.point(e).y, t: performance.now(), vel: 0, pointerId: e.pointerId };
        try { this.canvas.setPointerCapture(e.pointerId); } catch (err) { }
        return;
      }
      this.ensureLayout();
      const pt = this.point(e);
      const hits = this.placements.filter((p) => pt.x >= p.r.x && pt.x <= p.r.x + p.r.w && pt.y >= p.r.y && pt.y <= p.r.y + p.r.h);
      const hit = hits.sort((a, c) => c.z - a.z)[0];
      const ids = hit && hit.pile !== 's' ? Game.draggableRun(hit.card.id) || [] : [];
      this.drag = { ids, dx: 0, dy: 0, lifted: false, downX: pt.x, downY: pt.y, hitId: hit ? hit.card.id : null, pointerId: e.pointerId };
      try { this.canvas.setPointerCapture(e.pointerId); } catch (err) { }
    },

    move(e) {
      const cd = this.crawlDrag;
      if (cd && e.pointerId === cd.pointerId) {
        const y = this.point(e).y, now = performance.now();
        const floor = this.canvas.clientHeight * (1 - FX.horizon);
        const ds = (y - cd.y) / floor * FX.dragScale;
        const dt = Math.max((now - cd.t) / 1000, 0.001);
        this.crawlScroll += ds;
        cd.vel = cd.vel * 0.6 + (ds / dt) * 0.4;
        cd.y = y; cd.t = now;
        return;
      }
      const d = this.drag;
      if (!d || e.pointerId !== d.pointerId) return;
      const pt = this.point(e);
      d.dx = pt.x - d.downX; d.dy = pt.y - d.downY;
      if (!d.lifted && d.ids.length && Math.hypot(d.dx, d.dy) > 6) { d.lifted = true; Game.playPickup(); }
      if (d.lifted) this.dirty = true;
    },

    up(e) {
      const cd = this.crawlDrag;
      if (cd && e.pointerId === cd.pointerId) {
        this.crawlDrag = null;
        this.crawlVel = Math.min(Math.max(cd.vel, -8), 8);
        return;
      }
      const d = this.drag;
      if (!d || e.pointerId !== d.pointerId) return;
      this.drag = null;
      this.dirty = true;
      const pt = this.point(e);
      const dx = pt.x - d.downX, dy = pt.y - d.downY;
      const L = this.ensureLayout();
      if (Math.hypot(dx, dy) < 8) {
        if (d.hitId != null) Game.tapCard(d.hitId);
        else {
          const s = L.slot('s');
          if (s && d.downX >= s.x && d.downX <= s.x + s.w && d.downY >= s.y && d.downY <= s.y + s.h) Game.tapStock();
        }
        return;
      }
      if (!d.lifted) return;
      const lead = this.placements.find((p) => p.card.id === d.ids[0]);
      // leave the cards where the finger let go so they glide to the new spot (or back)
      for (const id of d.ids) {
        const p = this.placements.find((q) => q.card.id === id);
        if (p) this.pos.set(id, { x: p.r.x + dx, y: p.r.y + dy });
      }
      if (lead) Game.drop(d.ids[0], L.dropCandidates({ x: lead.r.x + dx, y: lead.r.y + dy, w: lead.r.w, h: lead.r.h }, Game.board));
    },
  };

  // ---------------------------------------------------------------- menu
  const Menu = {
    canvas: null,
    time: 0,
    lastFrame: 0,
    pressed: null,
    pressedAt: 0,
    selecting: false,
    onSelect: null,

    init(canvas, onSelect) {
      this.canvas = canvas;
      this.onSelect = onSelect;
      canvas.addEventListener('pointerup', (e) => this.click(e));
    },

    logoSize(w, h) { return Math.min(w * 0.44, h * 0.24, 260); },
    logos(d) {
      return [['spider', 0, -0.38 * d, true, 1], ['solitaire', -0.5 * d, 0.42 * d, false, -1], ['freecell', 0.5 * d, 0.42 * d, false, 0.5]];
    },

    frame(now) {
      const dt = this.lastFrame ? Math.min((now - this.lastFrame) / 1000, 0.1) : 0.016;
      this.lastFrame = now;
      this.time += dt;
      const { ctx, w, h } = fitCanvas(this.canvas);
      ctx.fillStyle = '#000';
      ctx.fillRect(0, 0, w, h);
      this.cardWall(ctx, w, h);

      const glow = ctx.createRadialGradient(w / 2, 0, 0, w / 2, 0, h * 0.9);
      glow.addColorStop(0, 'rgba(255,255,255,0.35)');
      glow.addColorStop(0.5, 'rgba(255,255,255,0)');
      glow.addColorStop(1, 'rgba(0,0,0,0.55)');
      ctx.fillStyle = glow;
      ctx.fillRect(0, 0, w, h);

      const title = img('title_collection');
      if (title.naturalWidth) {
        const tw = Math.min(w * 0.8, 420), th = tw * title.naturalHeight / title.naturalWidth;
        ctx.drawImage(title, (w - tw) / 2, Board.topSafe + 24, tw, th);
      }
      const rm = img('redmercury_logo');
      if (rm.naturalWidth) {
        const rw = Math.min(w * 0.86, 334), rh = rw * rm.naturalHeight / rm.naturalWidth;   // image is trimmed to the logo, so this centres it
        ctx.globalAlpha = 0.85;
        ctx.drawImage(rm, (w - rw) / 2, h - rh - 20, rw, rh);
        ctx.globalAlpha = 1;
      }

      const d = this.logoSize(w, h);
      for (const [kind, lx, ly, above, phase] of this.logos(d)) {
        const bob = Math.sin(this.time * Math.PI / 2.2) * 4 * phase;
        const cx = w / 2 + lx, cy = h / 2 + ly + bob;
        let scale = 1;
        if (this.pressed === kind) scale = 1 + 0.15 * Math.sin(Math.min(1, (this.time - this.pressedAt) / 0.15) * Math.PI / 2);
        ctx.save();
        ctx.translate(cx, cy);
        ctx.scale(scale, scale);
        const sd = d * 1.17;
        ctx.drawImage(img('logo_shadow'), -sd / 2 + d * 0.03, -sd / 2 + d * 0.05, sd, sd);
        ctx.drawImage(img('logo_' + kind), -d / 2, -d / 2, d, d);
        const label = img('title_' + kind);
        if (label.naturalWidth) {
          const lh = d * 0.14, lw = label.naturalWidth * lh / label.naturalHeight;
          ctx.shadowColor = 'rgba(0,0,0,0.95)';
          ctx.shadowBlur = 6;
          ctx.drawImage(label, -lw / 2, above ? -d / 2 - lh - 2 : d / 2 + 2, lw, lh);
          ctx.drawImage(label, -lw / 2, above ? -d / 2 - lh - 2 : d / 2 + 2, lw, lh);
          ctx.shadowBlur = 0;
        }
        ctx.restore();
      }
    },

    cardWall(ctx, w, h) {
      const cardW = Math.min(Math.max(w / 3.4, 90), 210), cardH = cardW * 1.4, gap = 8;
      const rowH = cardH + gap, colW = cardW + gap;
      const cols = Math.floor(w / colW) + 3, rows = Math.floor(h / rowH) + 3;
      const vy = 14, vx = 6;
      const shiftY = (this.time * vy) % rowH, shiftX = (this.time * vx) % colW;
      const rowBase = Math.floor(this.time * vy / rowH), colBase = Math.floor(this.time * vx / colW);
      ctx.font = `300 ${cardH * 0.36}px ${FONT}`;
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.lineWidth = 3;
      for (let r = 0; r < rows; r++) {
        for (let c = 0; c < cols; c++) {
          const seed = (r + rowBase) * 31 + (c + colBase) * 7;
          const n = ((Math.imul(seed, 2654435761 | 0) % 52) + 52) % 52;
          const suit = Math.floor(n / 13), rank = (n % 13) + 1;
          const x = c * colW - shiftX - colW, y = r * rowH - shiftY - rowH;
          ctx.fillStyle = '#fff';
          roundRect(ctx, x, y, cardW, cardH, cardW * 0.07);
          ctx.fill();
          ctx.strokeStyle = '#000';
          ctx.stroke();
          ctx.fillStyle = suit === 1 || suit === 2 ? '#f2331a' : '#000';
          ctx.fillText(E.rankName(rank) + E.SYMBOLS[suit], x + cardW / 2, y + cardH / 2);
        }
      }
    },

    click(e) {
      if (this.selecting) return;
      const r = this.canvas.getBoundingClientRect();
      const x = e.clientX - r.left, y = e.clientY - r.top;
      const w = this.canvas.clientWidth, h = this.canvas.clientHeight, d = this.logoSize(w, h);
      // front-most first: Freecell and Solitaire overlap Spider
      for (const [kind, lx, ly] of this.logos(d).slice().reverse()) {
        if (Math.hypot(x - (w / 2 + lx), y - (h / 2 + ly)) <= d / 2) {
          this.selecting = true;
          this.pressed = kind;
          this.pressedAt = this.time;
          setTimeout(() => { this.pressed = null; this.selecting = false; this.onSelect(kind); }, 250);
          return;
        }
      }
    },
  };

  window.View = { loadImages, img, Board, Menu };
})();
