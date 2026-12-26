/* Settings, stats and saved games, kept in the browser's localStorage.
   Keys and values match the iPhone/Android/Windows apps so XML backups move between them. */
(function () {
  'use strict';
  const PREFIX = 'acidsolitaire.';

  function read(key, fallback) {
    try { const v = localStorage.getItem(PREFIX + key); return v == null ? fallback : JSON.parse(v); }
    catch (e) { return fallback; }
  }
  function write(key, value) {
    try { localStorage.setItem(PREFIX + key, JSON.stringify(value)); } catch (e) { /* storage full or blocked */ }
  }

  // ---------------------------------------------------------------- settings
  const DEFAULTS = {
    volume: '0.8', drawCount: '1', spiderSuits: '1', cardStyle: 'default', cardBack: 'blue', tapToMove: 'true',
    autoMoveToFoundation: 'true', wallpaperMode: 'builtin', builtinWallpaper: 'bg_felt',
    albumIdentifier: '', albumTitle: '', randomWallpaperOnWin: 'false', lastKind: 'solitaire',
    // web only (not exported)
    currentPhoto: '', reopenInGame: 'false',
  };
  const SHARED = ['volume', 'drawCount', 'spiderSuits', 'cardStyle', 'cardBack', 'tapToMove', 'autoMoveToFoundation',
    'wallpaperMode', 'builtinWallpaper', 'albumIdentifier', 'albumTitle', 'randomWallpaperOnWin', 'lastKind'];

  const values = Object.assign({}, DEFAULTS, read('settings', {}));
  const listeners = [];

  const Settings = {
    get(k) { return values[k] != null ? String(values[k]) : DEFAULTS[k]; },
    set(k, v) {
      v = String(v);
      if (values[k] === v) return;
      values[k] = v;
      write('settings', values);
      listeners.forEach((f) => f(k));
    },
    onChange(f) { listeners.push(f); },

    get volume() { const v = parseFloat(this.get('volume')); return isNaN(v) ? 0.8 : Math.min(1, Math.max(0, v)); },
    set volume(v) { this.set('volume', Math.round(Math.min(1, Math.max(0, v)) * 1000) / 1000); },
    get drawCount() { return this.get('drawCount') === '3' ? 3 : 1; },
    set drawCount(v) { this.set('drawCount', v === 3 ? 3 : 1); },
    get spiderSuits() { const n = +this.get('spiderSuits'); return [1, 2, 4].includes(n) ? n : 1; },
    set spiderSuits(v) { this.set('spiderSuits', v); },
    get cardStyle() { return this.get('cardStyle') === 'simple' ? 'simple' : 'default'; },
    set cardStyle(v) { this.set('cardStyle', v); },
    // The picture on the back of the cards. Blue is the original.
    get cardBack() { const v = this.get('cardBack'); return ['blue', 'saturn', 'starfield', 'crab', 'pickle'].includes(v) ? v : 'blue'; },
    set cardBack(v) { this.set('cardBack', v); },
    get cardBackImage() { return this.cardBack === 'blue' ? 'card_back' : 'cardback_' + this.cardBack; },
    get tapToMove() { return this.get('tapToMove') === 'true'; },
    set tapToMove(v) { this.set('tapToMove', !!v); },
    get autoMove() { return this.get('autoMoveToFoundation') === 'true'; },
    set autoMove(v) { this.set('autoMoveToFoundation', !!v); },
    get wallpaperMode() { const m = this.get('wallpaperMode'); return m === 'photo' || m === 'album' ? m : 'builtin'; },
    set wallpaperMode(v) { this.set('wallpaperMode', v); },
    // The original four backgrounds were replaced; a saved old one becomes the closest new one.
    get builtinWallpaper() {
      const v = this.get('builtinWallpaper');
      return ({ bg_starfield: 'bg_galaxy', bg_water: 'bg_ocean', bg_circuitBoard: 'bg_felt', bg_pinstripes: 'bg_felt' })[v] || v;
    },
    set builtinWallpaper(v) { this.set('builtinWallpaper', v); },
    get randomOnWin() { return this.get('randomWallpaperOnWin') === 'true'; },
    set randomOnWin(v) { this.set('randomWallpaperOnWin', !!v); },
    get lastKind() { const k = this.get('lastKind'); return Engine.KINDS[k] ? k : 'solitaire'; },
    set lastKind(v) { this.set('lastKind', v); },

    exportValues() {
      const out = {};
      SHARED.forEach((k) => { out[k] = this.get(k); });
      return out;
    },
    importValues(v) {
      const ok = {
        volume: (x) => !isNaN(parseFloat(x)),
        drawCount: (x) => x === '1' || x === '3',
        spiderSuits: (x) => ['1', '2', '4'].includes(x),
        cardStyle: (x) => x === 'default' || x === 'simple',
        cardBack: (x) => ['blue', 'saturn', 'starfield', 'crab', 'pickle'].includes(x),
        tapToMove: (x) => x === 'true' || x === 'false',
        autoMoveToFoundation: (x) => x === 'true' || x === 'false',
        randomWallpaperOnWin: (x) => x === 'true' || x === 'false',
        wallpaperMode: (x) => ['builtin', 'photo', 'album'].includes(x),
        lastKind: (x) => !!Engine.KINDS[x],
      };
      SHARED.forEach((k) => {
        if (v[k] == null) return;
        if (ok[k] && !ok[k](v[k])) return;
        this.set(k, v[k]);
      });
    },
  };

  // ---------------------------------------------------------------- stats
  const FIELDS = [
    ['played', 'Games Played'], ['won', 'Games Won'], ['currentWinStreak', 'Current Win Streak'],
    ['bestWinStreak', 'Best Win Streak'], ['currentLoseStreak', 'Current Lose Streak'], ['worstLoseStreak', 'Worst Lose Streak'],
    ['secondsPlayed', 'Seconds Played'], ['lastGameSeconds', 'Last Game Seconds'], ['fastestGameSeconds', 'Fastest Game Seconds'],
    ['totalMoves', 'Total Moves'], ['hintsUsed', 'Hints Used'], ['todayPlayed', 'Today Played'], ['todayWon', 'Today Won'],
    ['secondsToday', 'Seconds Today'], ['todayStamp', 'Today Stamp'],
  ];

  let statsData = read('stats', { stats: {}, unfinished: {} });
  if (!statsData.stats) statsData.stats = {};
  if (!statsData.unfinished) statsData.unfinished = {};

  const todayStamp = () => { const d = new Date(); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); };

  const Stats = {
    FIELDS,
    get(kind) {
      const s = Object.assign({}, statsData.stats[kind] || {});
      FIELDS.forEach(([k]) => { if (typeof s[k] !== 'number') s[k] = 0; });
      if (s.todayStamp !== todayStamp()) { s.todayStamp = todayStamp(); s.todayPlayed = 0; s.todayWon = 0; s.secondsToday = 0; }
      s.winPercentage = s.played ? (s.won / s.played) * 100 : 0;
      return s;
    },
    unfinished(kind) { return (statsData.unfinished[kind] || []).slice(); },
    update(kind, change) {
      const s = this.get(kind);
      change(s);
      delete s.winPercentage;
      statsData.stats[kind] = s;
      this.persist();
    },
    recordStart(kind, number) {
      this.update(kind, (s) => { s.played++; s.todayPlayed++; });
      statsData.unfinished[kind] = [number, ...this.unfinished(kind).filter((n) => n !== number)].slice(0, 200);
      this.persist();
    },
    recordWin(kind, number, seconds, moves, hints) {
      this.update(kind, (s) => {
        s.won++; s.todayWon++; s.currentWinStreak++;
        s.bestWinStreak = Math.max(s.bestWinStreak, s.currentWinStreak);
        s.currentLoseStreak = 0;
        s.secondsPlayed += seconds; s.secondsToday += seconds; s.lastGameSeconds = seconds;
        if (!s.fastestGameSeconds || seconds < s.fastestGameSeconds) s.fastestGameSeconds = seconds;
        s.totalMoves += moves; s.hintsUsed += hints;
      });
      this.removeUnfinished(kind, number);
    },
    recordLoss(kind, seconds, moves, hints) {
      this.update(kind, (s) => {
        s.currentWinStreak = 0; s.currentLoseStreak++;
        s.worstLoseStreak = Math.max(s.worstLoseStreak, s.currentLoseStreak);
        s.secondsPlayed += seconds; s.secondsToday += seconds; s.lastGameSeconds = seconds;
        s.totalMoves += moves; s.hintsUsed += hints;
      });
    },
    removeUnfinished(kind, number) { statsData.unfinished[kind] = this.unfinished(kind).filter((n) => n !== number); this.persist(); },
    clearUnfinished(kind) { statsData.unfinished[kind] = []; this.persist(); },
    reset(kind) { statsData.stats[kind] = {}; this.persist(); },
    replaceAll(stats, unfinished) { statsData = { stats, unfinished }; this.persist(); },
    persist() { write('stats', statsData); },
  };

  // ---------------------------------------------------------------- saved games
  const Boards = {
    load(kind) { const b = Engine.validate(read('board.' + kind, null)); return b && b.kind === kind ? b : null; },
    save(b) { write('board.' + b.kind, b); },
    raw(kind) { const v = read('board.' + kind, null); return v ? JSON.stringify(v) : null; },
    saveRaw(kind, json) { try { const b = Engine.validate(JSON.parse(json)); if (b && b.kind === kind) write('board.' + kind, b); } catch (e) { } },
  };

  window.Store = { Settings, Stats, Boards };
})();
