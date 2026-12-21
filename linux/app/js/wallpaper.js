/* Game background: a built-in texture, or random pictures you chose (a few photos or a whole folder).
   Chosen pictures are shrunk to screen size and kept in the browser's IndexedDB, so they're still
   there next visit. Two stacked layers cross-fade when the picture changes. */
(function () {
  'use strict';
  const BUILTIN = [
    { id: 'bg_galaxy', title: 'Spiral Galaxy', tiled: false },
    { id: 'bg_ocean', title: 'Ocean', tiled: false },
    { id: 'bg_beach', title: 'Beach', tiled: false },
    { id: 'bg_felt', title: 'Green Felt', tiled: false },
    { id: 'bg_marbles', title: 'Glass Marbles', tiled: false },
  ];
  const named = (id) => BUILTIN.find((w) => w.id === id) || BUILTIN.find((w) => w.id === 'bg_felt');
  const S = () => Store.Settings;
  const MAX_PICTURES = 300;
  const MAX_SIDE = 2000;

  // ---------------------------------------------------------------- IndexedDB
  let dbPromise = null;
  function db() {
    if (!dbPromise) {
      dbPromise = new Promise((ok, fail) => {
        const req = indexedDB.open('acidsolitaire', 1);
        req.onupgradeneeded = () => req.result.createObjectStore('photos', { keyPath: 'id' });
        req.onsuccess = () => ok(req.result);
        req.onerror = () => fail(req.error);
      });
    }
    return dbPromise;
  }
  async function tx(mode, fn) {
    const d = await db();
    return new Promise((ok, fail) => {
      const t = d.transaction('photos', mode);
      const store = t.objectStore('photos');
      let result;
      Promise.resolve(fn(store)).then((r) => { result = r; });
      t.oncomplete = () => ok(result);
      t.onerror = () => fail(t.error);
    });
  }
  const reqP = (r) => new Promise((ok, fail) => { r.onsuccess = () => ok(r.result); r.onerror = () => fail(r.error); });
  const listIds = () => tx('readonly', (s) => reqP(s.getAllKeys()));
  const getPhoto = (id) => tx('readonly', (s) => reqP(s.get(id)));
  const clearAll = () => tx('readwrite', (s) => reqP(s.clear()));
  const putPhoto = (rec) => tx('readwrite', (s) => reqP(s.put(rec)));

  // ---------------------------------------------------------------- display
  let layerA, layerB, aOnTop = false, currentUrl = null, lastKey = null;
  const listeners = [];

  function setLayer(css) {
    const top = aOnTop ? layerB : layerA;
    const bottom = aOnTop ? layerA : layerB;
    aOnTop = !aOnTop;
    Object.assign(top.style, css);
    top.style.zIndex = 1;
    bottom.style.zIndex = 0;
    top.style.transition = 'none';
    top.style.opacity = 0;
    void top.offsetWidth;
    top.style.transition = 'opacity 0.6s ease';
    top.style.opacity = 1;
  }

  async function show() {
    const mode = S().wallpaperMode;
    if (mode !== 'builtin') {
      const id = S().get('currentPhoto');
      if (id && id !== lastKey) {
        try {
          const rec = await getPhoto(id);
          if (rec && rec.blob) {
            const url = URL.createObjectURL(rec.blob);
            setLayer({ backgroundImage: `url("${url}")`, backgroundSize: 'cover', backgroundRepeat: 'no-repeat', backgroundPosition: 'center' });
            if (currentUrl) setTimeout(((u) => () => URL.revokeObjectURL(u))(currentUrl), 1000);
            currentUrl = url;
            lastKey = id;
            listeners.forEach((f) => f());
            return;
          }
        } catch (e) { /* fall through to built-in */ }
      } else if (id && id === lastKey) {
        return;
      }
    }
    const w = named(S().builtinWallpaper);
    const key = 'builtin:' + w.id;
    if (key === lastKey) return;
    lastKey = key;
    setLayer(w.tiled
      ? { backgroundImage: `url("img/${w.id.toLowerCase()}.png")`, backgroundSize: 'auto', backgroundRepeat: 'repeat', backgroundPosition: '0 0' }
      : { backgroundImage: `url("img/${w.id.toLowerCase()}.png")`, backgroundSize: 'cover', backgroundRepeat: 'no-repeat', backgroundPosition: 'center' });
    listeners.forEach((f) => f());
  }

  // ---------------------------------------------------------------- choosing
  function useBuiltin(id) {
    S().builtinWallpaper = id;
    S().wallpaperMode = 'builtin';
    show();
  }

  /** Shrinks a picture file to at most MAX_SIDE pixels (keeping the camera's rotation) and returns a JPEG blob. */
  function shrink(file) {
    return new Promise((ok) => {
      const url = URL.createObjectURL(file);
      const img = new Image();
      img.onload = () => {
        const scale = Math.min(1, MAX_SIDE / Math.max(img.naturalWidth, img.naturalHeight));
        const w = Math.max(1, Math.round(img.naturalWidth * scale));
        const h = Math.max(1, Math.round(img.naturalHeight * scale));
        const c = document.createElement('canvas');
        c.width = w; c.height = h;
        c.getContext('2d').drawImage(img, 0, 0, w, h);
        URL.revokeObjectURL(url);
        c.toBlob((b) => ok(b), 'image/jpeg', 0.85);
      };
      img.onerror = () => { URL.revokeObjectURL(url); ok(null); };
      img.src = url;
    });
  }

  /**
   * Stores the chosen pictures and switches to them. One picture = that picture;
   * several (or a folder) = a random one now and, if enabled, a new one after each win.
   * Returns the number of pictures kept.
   */
  async function usePictures(files, title, onProgress) {
    let list = Array.from(files).filter((f) => /^image\//.test(f.type) || /\.(jpe?g|png|gif|webp|bmp|heic|avif)$/i.test(f.name));
    if (!list.length) return 0;
    if (list.length > MAX_PICTURES) {
      list = list.sort(() => Math.random() - 0.5).slice(0, MAX_PICTURES);
    }
    const kept = [];
    for (let i = 0; i < list.length; i++) {
      if (onProgress) onProgress(i, list.length);
      const blob = await shrink(list[i]);
      if (blob) kept.push({ id: 'p' + i + '_' + Date.now().toString(36), name: list[i].name, blob });
    }
    if (!kept.length) return 0;
    await clearAll();
    for (const rec of kept) await putPhoto(rec);
    S().set('albumTitle', kept.length === 1 ? kept[0].name : title);
    S().set('albumIdentifier', kept.length === 1 ? '' : 'web-pictures');
    S().wallpaperMode = kept.length === 1 ? 'photo' : 'album';
    S().set('currentPhoto', kept[Math.floor(Math.random() * kept.length)].id);
    lastKey = null;
    await show();
    return kept.length;
  }

  async function shuffle() {
    const mode = S().wallpaperMode;
    if (mode === 'album') {
      try {
        let ids = await listIds();
        if (ids.length > 1) ids = ids.filter((id) => id !== S().get('currentPhoto'));
        if (ids.length) S().set('currentPhoto', ids[Math.floor(Math.random() * ids.length)]);
      } catch (e) { }
    } else if (mode === 'builtin') {
      const others = BUILTIN.filter((w) => w.id !== S().builtinWallpaper);
      S().builtinWallpaper = others[Math.floor(Math.random() * others.length)].id;
    }
    await show();
  }

  async function randomizeForWin() { if (S().randomOnWin) await shuffle(); }

  async function count() { try { return (await listIds()).length; } catch (e) { return 0; } }

  /** CSS for drawing the current background inside another element (the Settings preview). */
  function previewCss() {
    const top = aOnTop ? layerA : layerB;
    return top ? { backgroundImage: top.style.backgroundImage, backgroundSize: top.style.backgroundSize, backgroundRepeat: top.style.backgroundRepeat, backgroundPosition: top.style.backgroundPosition } : {};
  }

  function init(a, b) {
    layerA = a; layerB = b;
    // Restored backups from other devices may point at photos that aren't stored here.
    show().then(async () => {
      if (S().wallpaperMode !== 'builtin' && (await count()) === 0) { S().wallpaperMode = 'builtin'; lastKey = null; show(); }
    });
  }

  window.Wallpaper = { BUILTIN, init, show, useBuiltin, usePictures, shuffle, randomizeForWin, count, previewCss, onChange: (f) => listeners.push(f) };
})();
