/* XML backup and restore in the same format as the iPhone, Android and Windows apps:
   settings, stats, unfinished game lists and games in progress. */
(function () {
  'use strict';
  const ROOT = 'AcidSolitaireBackup';
  const esc = (s) => String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&apos;');
  const b64encode = (s) => btoa(String.fromCharCode(...new TextEncoder().encode(s)));
  const b64decode = (s) => new TextDecoder().decode(Uint8Array.from(atob(s), (c) => c.charCodeAt(0)));

  function make() {
    const { Settings, Stats, Boards } = Store;
    let x = '<?xml version="1.0" encoding="UTF-8"?>\n';
    x += `<${ROOT} version="1" created="${esc(new Date().toISOString().replace(/\.\d+Z$/, 'Z'))}">\n`;
    x += '  <Settings>\n';
    const settings = Settings.exportValues();
    Object.keys(settings).sort().forEach((k) => { x += `    <Setting key="${esc(k)}" value="${esc(settings[k])}"/>\n`; });
    x += '  </Settings>\n  <Stats>\n';
    for (const kind of Engine.KIND_LIST) {
      const s = Stats.get(kind);
      x += `    <Game kind="${kind}"` + Stats.FIELDS.map(([k]) => ` ${k}="${s[k] | 0}"`).join('') + '/>\n';
    }
    x += '  </Stats>\n  <Unfinished>\n';
    for (const kind of Engine.KIND_LIST) x += `    <Game kind="${kind}" numbers="${Stats.unfinished(kind).join(',')}"/>\n`;
    x += '  </Unfinished>\n  <SavedGames>\n';
    for (const kind of Engine.KIND_LIST) {
      const json = Boards.raw(kind);
      if (json) x += `    <Game kind="${kind}">${b64encode(json)}</Game>\n`;
    }
    x += `  </SavedGames>\n</${ROOT}>\n`;
    return x;
  }

  function download(text, name) {
    const blob = new Blob([text], { type: 'application/xml' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = name;
    document.body.appendChild(a);
    a.click();
    setTimeout(() => { URL.revokeObjectURL(a.href); a.remove(); }, 2000);
  }

  function fileName() {
    const d = new Date();
    const p = (n) => String(n).padStart(2, '0');
    return `AcidSolitaire Backup ${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}.xml`;
  }

  /** Parses a backup and applies it. Throws an Error with a readable message if it isn't one. */
  function restore(text) {
    const doc = new DOMParser().parseFromString(text, 'application/xml');
    if (doc.getElementsByTagName('parsererror').length) throw new Error("The file couldn't be read as XML.");
    const root = doc.documentElement;
    if (!root || root.nodeName !== ROOT) throw new Error("This isn't an AcidSolitaire backup file.");
    const kids = (el, name) => (el ? Array.from(el.children).filter((c) => c.nodeName === name) : []);
    const section = (name) => kids(root, name)[0];

    const settings = {};
    kids(section('Settings'), 'Setting').forEach((s) => {
      const k = s.getAttribute('key'), v = s.getAttribute('value');
      if (k != null && v != null) settings[k] = v;
    });

    const stats = {};
    kids(section('Stats'), 'Game').forEach((g) => {
      const kind = g.getAttribute('kind');
      if (!Engine.KINDS[kind]) return;
      const vals = {};
      Store.Stats.FIELDS.forEach(([k]) => { const n = parseInt(g.getAttribute(k), 10); if (!isNaN(n)) vals[k] = n; });
      stats[kind] = vals;
    });

    const unfinished = {};
    kids(section('Unfinished'), 'Game').forEach((g) => {
      const kind = g.getAttribute('kind');
      if (!Engine.KINDS[kind]) return;
      unfinished[kind] = (g.getAttribute('numbers') || '').split(',').map((s) => parseInt(s, 10)).filter((n) => !isNaN(n));
    });

    const boards = {};
    kids(section('SavedGames'), 'Game').forEach((g) => {
      const kind = g.getAttribute('kind');
      if (!Engine.KINDS[kind]) return;
      try {
        const json = b64decode(g.textContent.trim());
        const b = Engine.validate(JSON.parse(json));
        if (b && b.kind === kind) boards[kind] = JSON.stringify(b);
      } catch (e) { /* skip a bad entry */ }
    });

    Store.Settings.importValues(settings);
    Store.Stats.replaceAll(stats, unfinished);
    Object.entries(boards).forEach(([kind, json]) => Store.Boards.saveRaw(kind, json));
  }

  window.Backup = { make, download, fileName, restore };
})();
