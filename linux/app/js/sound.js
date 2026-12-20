/* The original sound effects, played at the global volume from Settings.
   Uses Web Audio when the page is served from a web server; falls back to <audio> elements
   when opened straight from a file. Browsers only allow sound after the first tap or key press. */
(function () {
  'use strict';
  const FILES = {
    // Matched against a recording of the original. A card move is three tones: the high tick when you touch it,
    // the low plink as it lifts, then an echoing plink as it lands (the brighter one on a foundation).
    // Dealing from the stock is the low plink alone; a new deal is the start riff alone.
    tick: 'tapplinktrimmed', draw: 'tapplinklow', land: 'tapplinkechoattenuated', foundation: 'homeplinkecho16bit44khztrimmed',
    hint: 'reversetapplinkecho', recycle: 'tapreverseechorecycle_tuned', newGame: 'startriff_tuned', win: 'winsong2_tuned',
    lose: 'losesongquicktweaked_tuned', firework: 'fireworksexplosion',
  };
  // The Linux build ships Ogg Vorbis copies (always playable there); browsers use MP3.
  const EXT = window.ACID_SOUND_EXT || 'mp3';

  let ctx = null;
  const buffers = {};
  const fallback = {};
  let loading = null;

  function unlock() {
    try {
      if (!ctx) {
        const AC = window.AudioContext || window.webkitAudioContext;
        if (AC) ctx = new AC();
      }
      if (ctx && ctx.state === 'suspended') ctx.resume();
    } catch (e) { ctx = null; }
    if (!loading) loading = load();
  }

  async function load() {
    for (const [name, file] of Object.entries(FILES)) {
      const url = `snd/${file}.${EXT}`;
      try {
        // Opened straight from disk (file://): browsers block fetch there, so use <audio> instead.
        if (!ctx || location.protocol === 'file:') throw new Error('use <audio>');
        const res = await fetch(url);
        if (!res.ok) throw new Error('fetch failed');
        const data = await res.arrayBuffer();
        buffers[name] = await new Promise((ok, fail) => ctx.decodeAudioData(data, ok, fail));
      } catch (e) {
        fallback[name] = [0, 1, 2, 3].map(() => { const a = new Audio(url); a.preload = 'auto'; return a; });
      }
    }
  }

  function play(name, scale = 1) {
    const v = Store.Settings.volume * scale;
    if (v <= 0.001) return;
    if (ctx && buffers[name]) {
      const src = ctx.createBufferSource();
      const gain = ctx.createGain();
      gain.gain.value = v;
      src.buffer = buffers[name];
      src.connect(gain).connect(ctx.destination);
      src.start();
      return;
    }
    const list = fallback[name];
    if (!list) return;
    const a = list.find((x) => x.paused || x.ended) || list[0];
    try { a.volume = v; a.currentTime = 0; a.play().catch(() => { }); } catch (e) { }
  }

  ['pointerdown', 'keydown', 'touchend'].forEach((ev) => window.addEventListener(ev, unlock, { capture: true, passive: true }));
  window.Sound = { play, unlock };
})();
