/* Wires the page together: toolbar, Settings panel, Card Finder, keyboard shortcuts,
   saving when the tab is hidden, and the animation loop. */
(function () {
  'use strict';
  const E = Engine;
  const { Settings, Stats } = Store;
  const $ = (sel) => document.querySelector(sel);
  const LEGAL = 'robsquared\n\npresents\n\nAcidSolitaire Collection\n\nCopyright (C) 2026 robsquared';
  const PRIVACY_URL = 'https://sites.google.com/rob-squared.com/acidsolitaire/home';

  const IMAGES = [
    'card_back', 'cardback_saturn', 'cardback_starfield', 'cardback_crab', 'cardback_pickle', 'slot_green', 'slot_yellow', 'slot_empty', 'slot_recycle', 'sparkle', 'sparkle2', 'bg_starfield',
    'logo_solitaire', 'logo_freecell', 'logo_spider', 'logo_shadow', 'title_solitaire', 'title_freecell', 'title_spider',
    'title_collection', 'redmercury_logo',
  ];
  for (const pre of ['def', 'smp']) for (const s of E.SUITS) for (let r = 1; r <= 13; r++) IMAGES.push(`${pre}_${s}${r}`);

  let menuVisible = true;
  let deferredInstall = null;

  // ---------------------------------------------------------------- screens
  function showMenu(show) {
    menuVisible = show;
    $('#menu').classList.toggle('hidden', !show);
    $('#game').classList.toggle('hidden', show);
    if (show) Game.save(); else { Game.resume(); View.Board.dirty = true; measure(); View.Board.startTitle(); }
    Settings.set('reopenInGame', !show);
  }

  function measure() {
    const tb = $('#toolbar');
    View.Board.bottomInset = tb.offsetHeight;
    const probe = $('#safe-probe');
    View.Board.topSafe = probe ? parseFloat(getComputedStyle(probe).paddingTop) || 0 : 0;
    View.Board.dirty = true;
  }

  function refreshToolbar() {
    $('#toolbar').classList.toggle('win', Game.showWin);
    $('[data-act="undo"]').classList.toggle('dim', !Game.canUndo);
    $('[data-act="redo"]').classList.toggle('dim', !Game.canRedo);
  }

  // ---------------------------------------------------------------- toolbar
  const ACTIONS = {
    menu: () => showMenu(true),
    newGame: () => askNewGame(),
    restart: () => askRestart(),
    settings: () => openSettings(),
    finder: () => openFinder(),
    redo: () => Game.redo(),
    undo: () => Game.undo(),
    hint: () => Game.hint(),
  };

  // New Game and Restart ask first while a game is underway and hasn't been lost.
  let confirmAction = null;
  function ask(label, action) {
    if (!Game.needsConfirmation()) { action(); return; }
    confirmAction = action;
    $('#confirm-yes').textContent = label;
    $('#confirm').classList.remove('hidden');
    $('#confirm-yes').focus();
  }
  function closeConfirm(run) {
    $('#confirm').classList.add('hidden');
    const a = confirmAction;
    confirmAction = null;
    if (run && a) a();
  }
  const askNewGame = () => ask('Deal A New Game', () => Game.newGame());
  const askRestart = () => ask('Restart Current Game', () => Game.restart());

  /** A small copy of the pressed button floats up with the button's name. */
  function floatLabel(button) {
    const host = $('#floaters');
    const tb = $('#toolbar').getBoundingClientRect();
    const r = button.getBoundingClientRect();
    const el = document.createElement('div');
    el.className = 'floater';
    el.style.left = `${r.left + r.width / 2}px`;
    el.style.top = `${tb.top - 70}px`;
    const label = document.createElement('div');
    label.innerHTML = (button.dataset.label || '').split('|').map(esc).join('<br>');
    const pic = document.createElement('img');
    pic.src = button.querySelector('img').src;
    pic.alt = '';
    el.append(label, pic);
    host.appendChild(el);
    setTimeout(() => el.remove(), 1000);
  }

  // ---------------------------------------------------------------- settings panel
  const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const seg = (name, options, selected) => `<div class="seg" data-seg="${name}">` +
    options.map(([v, label]) => `<button type="button" data-v="${v}" class="${String(v) === String(selected) ? 'on' : ''}">${esc(label)}</button>`).join('') + '</div>';
  const toggle = (name, label, on) => `<label class="toggle"><span>${esc(label)}</span><input type="checkbox" data-toggle="${name}" ${on ? 'checked' : ''}><i></i></label>`;
  let selectKind = null;
  let statsKind = null;

  function openSettings() {
    selectKind = Game.kind;
    statsKind = Game.kind;
    $('#sheet-title').textContent = E.KINDS[Game.kind].title;
    renderSettings();
    $('#sheet').classList.remove('hidden');
    $('#sheet .sheet-body').scrollTop = 0;
  }
  function closeSettings() { $('#sheet').classList.add('hidden'); View.Board.dirty = true; }

  function renderSettings() {
    const s = Stats.get(Game.kind);
    const kindInfo = E.KINDS[Game.kind];
    const ds = Stats.get(statsKind);
    const unfinished = Stats.unfinished(Game.kind);
    const vol = Settings.volume;
    const mode = Settings.wallpaperMode;
    const isIOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
    const folderSupported = 'webkitdirectory' in document.createElement('input') && !isIOS;
    const standalone = window.ACID_NATIVE || window.matchMedia('(display-mode: standalone)').matches || navigator.standalone;

    $('#sheet .sheet-body').innerHTML = `
      <h3>Stats</h3>
      <div class="statcard">
        <div class="row"><div><div>Won</div><div>${s.won}</div></div><div class="r"><div>Played</div><div>${s.played}</div></div></div>
        <div class="c">Win Percentage</div>
        <div class="big">${Math.floor(s.winPercentage)}%</div>
      </div>
      <div class="statbar"><div><div>Game #</div><div>${kindInfo.prefix}${Game.board.gameNumber}</div></div><div class="r"><div>Win Streak</div><div>${s.currentWinStreak}</div></div></div>
      <details class="group"><summary>Stats Details</summary>
        ${seg('statsKind', E.KIND_LIST.map((k) => [k, E.KINDS[k].short]), statsKind)}
        <table class="stats">
          <tr><td>Win Percentage</td><td>${ds.winPercentage.toFixed(2)}%</td></tr>
          ${Stats.FIELDS.filter(([k]) => k !== 'todayStamp').map(([k, label]) => `<tr><td>${label}</td><td>${ds[k]}</td></tr>`).join('')}
        </table>
        <button type="button" class="link danger" data-do="resetStats">Reset ${E.KINDS[statsKind].short} Stats…</button>
      </details>

      <h3>Games</h3>
      <div class="group">
        <div class="label">Select game style, or play a specific game number</div>
        ${seg('selectKind', E.KIND_LIST.map((k) => [k, E.KINDS[k].short]), selectKind)}
        <button type="button" class="btn" data-do="playRandom">Play a Random ${E.KINDS[selectKind].short} Game</button>
        <div class="inline"><input id="gameNumber" type="text" inputmode="numeric" pattern="[0-9]*" placeholder="Game number" autocomplete="off"><button type="button" class="btn" data-do="playNumber">Play Game #</button></div>
        <div class="note">The same number deals the same cards on the web, iPhone, Android and Windows.</div>
      </div>
      <div class="group">
        <div class="label">Unfinished Games — replay lost games to boost win percentage</div>
        ${unfinished.length ? `<ul class="unfinished">${unfinished.map((n) => {
          const inProgress = n === Game.board.gameNumber && !Game.board.finished;
          return `<li><button type="button" class="link" data-play="${n}">Game #${kindInfo.prefix}${n}${inProgress ? ' <em>(in progress)</em>' : ''}</button><button type="button" class="x" data-remove="${n}" aria-label="Remove">✕</button></li>`;
        }).join('')}</ul><button type="button" class="link" data-do="clearUnfinished">Clear All</button>` : `<div class="note">No unfinished ${kindInfo.short} games.</div>`}
      </div>

      <h3>Background Image</h3>
      <div class="group">
        <div id="preview" class="preview"></div>
        <div class="walls">${Wallpaper.BUILTIN.map((w) => `
          <button type="button" class="wall ${mode === 'builtin' && Settings.builtinWallpaper === w.id ? 'on' : ''}" data-wall="${w.id}">
            <span style="background-image:url('img/${w.id.toLowerCase()}.png')"></span>${esc(w.title)}</button>`).join('')}
        </div>
        <div class="inline">
          <button type="button" class="btn" data-do="pickPhotos">Choose Photos…</button>
          ${folderSupported ? '<button type="button" class="btn" data-do="pickFolder">Choose a Folder…</button>' : ''}
        </div>
        <div class="note" id="wallStatus">${mode === 'album' ? `Using ${esc(Settings.get('albumTitle') || 'your pictures')} — a random picture each time.` : mode === 'photo' ? `Using ${esc(Settings.get('albumTitle') || 'your picture')}.` : 'Using a built-in background.'}</div>
        ${toggle('randomOnWin', 'New random background each time you win', Settings.randomOnWin)}
        <button type="button" class="link" data-do="shuffle" ${mode === 'photo' ? 'disabled' : ''}>Shuffle Now</button>
        <div class="note">Pick several photos${folderSupported ? ' or a whole folder' : ''} and the background is chosen at random from them. They're kept in this browser on this device.</div>
      </div>

      <h3>Game Sound</h3>
      <div class="group volume">
        <button type="button" class="mute" data-do="mute" aria-label="${vol < 0.005 ? 'Unmute' : 'Mute'}">${vol < 0.005 ? '🔇' : '🔊'}</button>
        <input type="range" id="volume" min="0" max="1" step="0.01" value="${vol}" aria-label="Volume">
        <span id="volLabel">${vol < 0.005 ? 'Muted' : Math.round(vol * 100) + '%'}</span>
      </div>

      <h3>General</h3>
      <div class="group">
        <div class="label">Solitaire draw</div>${seg('drawCount', [[1, 'Draw 1'], [3, 'Draw 3']], Settings.drawCount)}
        <div class="label">Spider suits</div>${seg('spiderSuits', [[1, '1 Suit'], [2, '2 Suits'], [4, '4 Suits']], Settings.spiderSuits)}
        <div class="note">Rule changes apply to your next new game.</div>
        <div class="label">Card style</div>${seg('cardStyle', [['default', 'Classic'], ['simple', 'Simple']], Settings.cardStyle)}
        <div class="cards">${[[3, 1], [2, 12], [1, 10], [0, 7]].map(([su, r]) => `<img src="img/${Settings.cardStyle === 'simple' ? 'smp' : 'def'}_${E.SUITS[su]}${r}.png" alt="">`).join('')}<img src="img/${Settings.cardBackImage}.png" alt=""></div>
        <div class="label">Card back</div>
        <div class="backs">${[['blue', 'Blue'], ['saturn', 'Saturn'], ['starfield', 'Starfield'], ['crab', 'Crab'], ['pickle', 'Pickle']].map(([id, name]) =>
          `<button type="button" class="back ${Settings.cardBack === id ? 'on' : ''}" data-back="${id}" aria-pressed="${Settings.cardBack === id}"><img src="img/${id === 'blue' ? 'card_back' : 'cardback_' + id}.png" alt=""><span>${name}</span></button>`).join('')}</div>
        ${toggle('tapToMove', 'Tap or click a card to move it automatically', Settings.tapToMove)}
        ${toggle('autoMove', 'Auto-move cards to the foundation', Settings.autoMove)}
        <div class="note">You can drag cards back off the foundation piles. A card you drag off stays where you put it and won't be auto-moved back.</div>
      </div>

      <h3>Backup &amp; Restore</h3>
      <div class="group">
        <div class="inline"><button type="button" class="btn" data-do="export">Export Backup (XML)</button><button type="button" class="btn" data-do="restore">Restore from Backup…</button></div>
        <div class="note">Saves your settings, stats, unfinished game list and games in progress. Backups also work with the iPhone, Mac, Android and Windows versions.</div>
      </div>

      ${standalone ? '' : `<h3>Install</h3><div class="group">
        ${deferredInstall ? '<button type="button" class="btn" data-do="install">Install as an App</button>' : ''}
        <div class="note">${isIOS ? 'On iPhone or iPad: tap the Share button, then “Add to Home Screen”. It opens full screen and works offline.' : deferredInstall ? 'Installs with its own icon and window, and works offline.' : 'In Chrome or Edge, use the install icon in the address bar (or the browser menu → Install). In Safari on a Mac: File → Add to Dock.'}</div>
      </div>`}

      <h3>About</h3>
      <div class="group about">
        <img src="icons/icon-192.png" alt="">
        <div><b>AcidSolitaire Collection</b><br><span class="note">Version 1.2</span><br><a href="${PRIVACY_URL}" target="_blank" rel="noopener">Privacy Policy</a></div>
      </div>
      <pre class="legal">${esc(LEGAL)}</pre>
      <div class="note">Keyboard: Ctrl/⌘+Z undo · Ctrl+Y or ⇧⌘Z redo · N new game · H hint · F card finder · Esc game collection</div>
      <button type="button" class="group navrow" data-do="help"><img src="img/icon_help.png" alt=""><span>How to Play</span><span class="chev">›</span></button>
    `;
    Object.assign($('#preview').style, Wallpaper.previewCss());
  }

  /** "How to Play": the rules of Klondike, Spider and Freecell (js/help.js), shown in the settings sheet. */
  function showHelp() {
    $('#sheet-title').textContent = 'How to Play';
    const html = (window.ACID_HELP || []).map((b) => {
      if (b.h) return `<h4 class="help-h">${b.game ? `<img src="img/logo_${b.game}.png" alt="">` : ''}<span>${esc(b.h)}</span></h4>`;
      if (b.p) return `<p>${esc(b.p)}</p>`;
      if (b.li) return `<li>${esc(b.li)}</li>`;
      return '';
    }).join('').replace(/(<li>.*?<\/li>)+/g, (m) => `<ul>${m}</ul>`);
    $('#sheet .sheet-body').innerHTML = `<button type="button" class="link back" data-do="helpBack">‹ Back</button><div class="help">${html}</div>`;
    $('#sheet .sheet-body').scrollTop = 0;
  }

  async function onSheetClick(e) {
    const t = e.target.closest('button, [data-seg] button');
    if (!t) return;
    const segEl = t.closest('[data-seg]');
    if (segEl) {
      const name = segEl.dataset.seg, v = t.dataset.v;
      if (name === 'statsKind') statsKind = v;
      else if (name === 'selectKind') selectKind = v;
      else if (name === 'drawCount') Settings.drawCount = +v;
      else if (name === 'spiderSuits') Settings.spiderSuits = +v;
      else if (name === 'cardStyle') Settings.cardStyle = v;
      renderSettings();
      return;
    }
    if (t.dataset.wall) { Wallpaper.useBuiltin(t.dataset.wall); setTimeout(renderSettings, 50); return; }
    if (t.dataset.back) { Settings.cardBack = t.dataset.back; renderSettings(); View.invalidate && View.invalidate(); return; }
    if (t.dataset.play) {
      const n = +t.dataset.play;
      if (!(n === Game.board.gameNumber && !Game.board.finished)) Game.newGame(n);
      closeSettings();
      return;
    }
    if (t.dataset.remove) { Stats.removeUnfinished(Game.kind, +t.dataset.remove); renderSettings(); return; }
    switch (t.dataset.do) {
      case 'help': showHelp(); return;
      case 'helpBack':
        $('#sheet-title').textContent = E.KINDS[Game.kind].title;
        renderSettings();
        $('#sheet .sheet-body').scrollTop = $('#sheet .sheet-body').scrollHeight;
        return;
      case 'resetStats':
        if (confirm(`Reset all ${E.KINDS[statsKind].short} stats? This can't be undone.`)) { Stats.reset(statsKind); renderSettings(); }
        break;
      case 'playRandom': play(null); break;
      case 'playNumber': {
        const n = parseInt($('#gameNumber').value, 10);
        if (n > 0) play(n); else $('#gameNumber').focus();
        break;
      }
      case 'clearUnfinished': Stats.clearUnfinished(Game.kind); renderSettings(); break;
      case 'pickPhotos': $('#pickPhotos').click(); break;
      case 'pickFolder': $('#pickFolder').click(); break;
      case 'shuffle': await Wallpaper.shuffle(); renderSettings(); break;
      case 'mute': {
        if (Settings.volume > 0.005) { Settings.set('volumeBeforeMute', Settings.volume); Settings.volume = 0; }
        else { Settings.volume = Math.max(parseFloat(Settings.get('volumeBeforeMute')) || 0.8, 0.2); Sound.play('tick'); }
        renderSettings();
        break;
      }
      case 'export': Backup.download(Backup.make(), Backup.fileName()); break;
      case 'restore': $('#pickBackup').click(); break;
      case 'install':
        if (deferredInstall) { deferredInstall.prompt(); deferredInstall = null; renderSettings(); }
        break;
    }
  }

  function play(number) {
    if (selectKind !== Game.kind) Game.switchTo(selectKind);
    Game.newGame(number);
    closeSettings();
  }

  async function pickedPictures(input, title) {
    const files = input.files;
    if (!files || !files.length) return;
    const status = $('#wallStatus');
    const n = await Wallpaper.usePictures(files, title, (i, total) => { if (status) status.textContent = `Preparing pictures… ${i + 1} of ${total}`; });
    input.value = '';
    if (!n) alert('No pictures were found there.');
    renderSettings();
  }

  // ---------------------------------------------------------------- card finder
  function openFinder() {
    const style = Settings.cardStyle;
    let html = '';
    for (let su = 0; su < 4; su++) for (let r = 1; r <= 13; r++) {
      const c = { suit: su, rank: r };
      html += `<button type="button" data-rank="${r}" data-suit="${su}" title="${E.rankName(r)}${E.SYMBOLS[su]}"><img src="img/${E.cardImage(c, style)}.png" alt="${E.rankName(r)} of ${E.SUITS[su]}"></button>`;
    }
    $('#finder .grid').innerHTML = html;
    $('#finder').classList.remove('hidden');
  }

  // ---------------------------------------------------------------- start
  async function start() {
    await View.loadImages(IMAGES);
    Game.init();
    Wallpaper.init($('#wallA'), $('#wallB'));
    View.Board.init($('#board'));
    View.Menu.init($('#menu'), (kind) => { Game.switchTo(kind); showMenu(false); });

    Game.onChange(refreshToolbar);
    refreshToolbar();

    $('#toolbar').addEventListener('click', (e) => {
      const b = e.target.closest('button[data-act]');
      if (b && ACTIONS[b.dataset.act]) { floatLabel(b); ACTIONS[b.dataset.act](); }
    });
    $('#confirm-yes').addEventListener('click', () => closeConfirm(true));
    $('#confirm-no').addEventListener('click', () => closeConfirm(false));
    $('#confirm').addEventListener('click', (e) => { if (e.target.id === 'confirm') closeConfirm(false); });
    $('#sheet-done').addEventListener('click', closeSettings);
    $('#sheet').addEventListener('click', (e) => { if (e.target.id === 'sheet') closeSettings(); else onSheetClick(e); });
    $('#sheet').addEventListener('input', (e) => {
      if (e.target.id === 'volume') {
        Settings.volume = parseFloat(e.target.value);
        const v = Settings.volume;
        $('#volLabel').textContent = v < 0.005 ? 'Muted' : Math.round(v * 100) + '%';
        $('[data-do="mute"]').textContent = v < 0.005 ? '🔇' : '🔊';
      }
    });
    $('#sheet').addEventListener('change', (e) => {
      if (e.target.id === 'volume') Sound.play('foundation');
      const tg = e.target.dataset && e.target.dataset.toggle;
      if (tg === 'randomOnWin') Settings.randomOnWin = e.target.checked;
      if (tg === 'tapToMove') Settings.tapToMove = e.target.checked;
      if (tg === 'autoMove') Settings.autoMove = e.target.checked;
    });
    $('#sheet').addEventListener('keydown', (e) => { if (e.key === 'Enter' && e.target.id === 'gameNumber') { e.preventDefault(); $('[data-do="playNumber"]').click(); } });

    $('#pickPhotos').addEventListener('change', (e) => pickedPictures(e.target, 'your photos'));
    $('#pickFolder').addEventListener('change', (e) => {
      const f = e.target.files && e.target.files[0];
      const folder = f && f.webkitRelativePath ? f.webkitRelativePath.split('/')[0] : (window.ACID_PICKED_FOLDER || 'your folder');
      pickedPictures(e.target, folder);
    });
    $('#pickBackup').addEventListener('change', async (e) => {
      const f = e.target.files && e.target.files[0];
      e.target.value = '';
      if (!f) return;
      if (!confirm('Replace your current settings, stats and saved games with this backup?')) return;
      try {
        Backup.restore(await f.text());
        Game.reloadAfterRestore();
        Wallpaper.show();
        alert('Backup restored.');
        closeSettings();
      } catch (err) {
        alert(err.message || "Couldn't restore that backup.");
      }
    });

    $('#finder').addEventListener('click', (e) => {
      const b = e.target.closest('button[data-rank]');
      if (b) { $('#finder').classList.add('hidden'); Game.find(+b.dataset.rank, +b.dataset.suit); return; }
      if (e.target.id === 'finder' || e.target.closest('[data-close]')) $('#finder').classList.add('hidden');
    });

    window.addEventListener('keydown', (e) => {
      if (!$('#confirm').classList.contains('hidden')) {
        if (e.key === 'Escape') closeConfirm(false);
        return;
      }
      if (!$('#sheet').classList.contains('hidden') || !$('#finder').classList.contains('hidden')) {
        if (e.key === 'Escape') { closeSettings(); $('#finder').classList.add('hidden'); }
        return;
      }
      if (menuVisible) return;
      const mod = e.ctrlKey || e.metaKey;
      const key = e.key.toLowerCase();
      if (mod && key === 'z' && e.shiftKey) { Game.redo(); e.preventDefault(); }
      else if (mod && key === 'z') { Game.undo(); e.preventDefault(); }
      else if (mod && key === 'y') { Game.redo(); e.preventDefault(); }
      else if (mod) return;
      else if (key === 'n' || e.key === 'F2') { askNewGame(); e.preventDefault(); }
      else if (key === 'r') { if (!Game.showWin) askRestart(); }
      else if (key === 'h') Game.hint();
      else if (key === 'f') openFinder();
      else if (e.key === 'Escape') showMenu(true);
    });

    window.addEventListener('resize', measure);
    document.addEventListener('visibilitychange', () => { if (document.hidden) Game.pause(); else Game.resume(); });
    window.addEventListener('pagehide', () => Game.pause());
    window.addEventListener('beforeinstallprompt', (e) => { e.preventDefault(); deferredInstall = e; });

    showMenu(Settings.get('reopenInGame') !== 'true');
    measure();
    $('#loading').remove();
    // The launch screen stays up for a moment, then fades into the game (whose title then drops in).
    setTimeout(() => {
      $('#splash').classList.add('fade');
      View.Board.startTitle();
      setTimeout(() => $('#splash').remove(), 400);
    }, 2400);

    const loop = (now) => {
      if (menuVisible) View.Menu.frame(now); else View.Board.frame(now);
      requestAnimationFrame(loop);
    };
    requestAnimationFrame(loop);

    if ('serviceWorker' in navigator && /^https?:$/.test(location.protocol)) {
      navigator.serviceWorker.register('sw.js').catch(() => { });
    }
  }

  start();
})();
