/* Tri — Smart Gallery Cleaner
   Tout se passe sur l'appareil : aucune photo n'est envoyée, copiée ou stockée.
   Seules les décisions (garder / supprimer) et quelques métadonnées légères sont mémorisées. */
'use strict';

/* =========================================================
   Utilitaires
   ========================================================= */
const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
function el(tag, props = {}, ...kids) {
  const e = document.createElement(tag);
  for (const [k, v] of Object.entries(props || {})) {
    if (v == null || v === false) continue;
    if (k === 'class') e.className = v;
    else if (k === 'text') e.textContent = v;
    else if (k === 'html') e.innerHTML = v;
    else if (k === 'style') e.style.cssText = v;
    else if (k.startsWith('on')) e.addEventListener(k.slice(2), v);
    else e.setAttribute(k, v === true ? '' : v);
  }
  for (const c of kids.flat(Infinity)) if (c != null && c !== false) e.append(c.nodeType ? c : document.createTextNode(c));
  return e;
}
const icon = (id, cls) => { const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'); if (cls) s.setAttribute('class', cls); const u = document.createElementNS('http://www.w3.org/2000/svg', 'use'); u.setAttribute('href', '#' + id); s.append(u); return s; };
const nf = new Intl.NumberFormat('fr-FR');
const num = n => nf.format(n);
function fmtSize(b) {
  if (b == null || isNaN(b)) return '—';
  const u = ['o', 'Ko', 'Mo', 'Go', 'To']; let i = 0;
  while (b >= 1000 && i < 4) { b /= 1000; i++; }
  const s = i < 2 ? String(Math.round(b)) : b < 10 ? b.toFixed(2) : b < 100 ? b.toFixed(1) : String(Math.round(b));
  return s.replace('.', ',') + ' ' + u[i];
}
const fmtDate = ms => ms ? new Date(ms).toLocaleDateString('fr-FR', { day: 'numeric', month: 'short', year: 'numeric' }) : '—';
const fmtDateLong = ms => ms ? new Date(ms).toLocaleString('fr-FR', { weekday: 'short', day: 'numeric', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : '—';
function fmtDur(s) {
  if (!s && s !== 0) return '';
  s = Math.round(s); const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60), x = s % 60;
  return (h ? h + ':' + String(m).padStart(2, '0') : m) + ':' + String(x).padStart(2, '0');
}
const plural = (n, a, b) => num(n) + ' ' + (n > 1 ? (b || a + 's') : a);
const MONTHS = ['janvier', 'février', 'mars', 'avril', 'mai', 'juin', 'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'];
const sleep = ms => new Promise(r => setTimeout(r, ms));
const isIOS = /iP(hone|ad|od)/.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1);
const isStandalone = matchMedia('(display-mode: standalone)').matches || navigator.standalone;
const mobile = () => matchMedia('(max-width: 860px)').matches;
function popcount(x) { x -= (x >>> 1) & 0x55555555; x = (x & 0x33333333) + ((x >>> 2) & 0x33333333); return (((x + (x >>> 4)) & 0x0F0F0F0F) * 0x01010101) >>> 24; }

/* =========================================================
   Stockage local (IndexedDB) — uniquement des petites données
   ========================================================= */
const DB = {
  db: null,
  open() {
    return new Promise((res) => {
      try {
        const r = indexedDB.open('tri-gallery', 1);
        r.onupgradeneeded = () => r.result.createObjectStore('kv');
        r.onsuccess = () => { this.db = r.result; res(); };
        r.onerror = () => res();
      } catch (e) { res(); }
    });
  },
  get(k) {
    return new Promise(res => {
      if (!this.db) return res(undefined);
      const t = this.db.transaction('kv').objectStore('kv').get(k);
      t.onsuccess = () => res(t.result); t.onerror = () => res(undefined);
    });
  },
  set(k, v) {
    return new Promise(res => {
      if (!this.db) return res();
      try { const t = this.db.transaction('kv', 'readwrite'); t.objectStore('kv').put(v, k); t.oncomplete = () => res(); t.onerror = () => res(); }
      catch (e) { res(); }
    });
  },
  del(k) { return new Promise(res => { if (!this.db) return res(); const t = this.db.transaction('kv', 'readwrite'); t.objectStore('kv').delete(k); t.oncomplete = () => res(); }); }
};

/* =========================================================
   Types de fichiers
   ========================================================= */
const PHOTO_EXT = new Set(['jpg', 'jpeg', 'png', 'heic', 'heif', 'webp', 'avif', 'bmp', 'tif', 'tiff', 'dng', 'cr2', 'cr3', 'nef', 'arw', 'raf', 'orf', 'rw2']);
const VIDEO_EXT = new Set(['mp4', 'mov', 'm4v', 'avi', 'mkv', 'webm', '3gp', 'mts', 'm2ts', 'wmv']);
const COMMON_EXT = new Set(['jpg', 'jpeg', 'png', 'heic', 'heif', 'mp4', 'mov', 'gif', 'webp', 'm4v']);
const TRASH_DIR = '_A_SUPPRIMER';
const RE_SHOT = /(screen ?shot|capture d.?[ée]cran|capture_\d|bildschirmfoto|captura de pantalla|schermata|^scr_|screenshot)/i;
const RE_REC = /(screen ?recording|enregistrement.{0,6}[ée]cran|rpreplay|screenrecord|screen_record)/i;
const BLUR_T = 40;         // variance du laplacien en dessous = probablement floue
const DARK_T = 18;         // luminosité moyenne en dessous = photo ratée (poche, noir)
const SIM_T = 8;           // distance de Hamming max entre empreintes = presque identiques
const HEAVY_VIDEO = 100e6; // vidéo « lourde »

/* =========================================================
   État
   ========================================================= */
const S = {
  items: [], byId: new Map(),
  root: null, rootName: '', rootKey: '', source: null, readOnly: true,
  dec: new Map(),       // id -> 'keep' | 'del' | 'fav'
  hist: [], undo: [],
  mode: 'heavy', filter: { type: 'all', sort: '', year: '', month: '' }, custom: null,
  queue: [], cur: 0, animating: false,
  view: 'home',
  meta: {}, groups: null, groupsDirty: true,
  dupExtra: new Set(), simExtra: new Set(), dupOf: new Map(),
};

/* =========================================================
   Sauvegarde de la progression
   ========================================================= */
let saveT = 0, metaT = 0;
function save() {
  clearTimeout(saveT);
  saveT = setTimeout(() => {
    if (!S.rootKey) return;
    DB.set('st:' + S.rootKey, { dec: [...S.dec], hist: S.hist.slice(-3000), mode: S.mode, filter: S.filter });
  }, 500);
}
function saveMeta() {
  clearTimeout(metaT);
  metaT = setTimeout(() => { if (S.rootKey) DB.set('meta:' + S.rootKey, S.meta); }, 2500);
}
function setDec(id, v) {
  if (v) S.dec.set(id, v); else S.dec.delete(id);
  save(); updateBadge();
}
function log(a, it) {
  S.hist.push({ t: Date.now(), id: it.id, n: it.name, s: it.size, a });
  if (S.hist.length > 3500) S.hist.splice(0, S.hist.length - 3000);
}

/* =========================================================
   Ouverture des fichiers
   ========================================================= */
function extOf(name) { const i = name.lastIndexOf('.'); return i > 0 ? name.slice(i + 1).toLowerCase() : ''; }
function kindOf(ext, type) {
  if (ext === 'gif') return 'gif';
  if (PHOTO_EXT.has(ext)) return 'photo';
  if (VIDEO_EXT.has(ext)) return 'video';
  if (type) { if (type.startsWith('image/')) return 'photo'; if (type.startsWith('video/')) return 'video'; }
  return null;
}
function makeItem(file, path, extra = {}) {
  const name = file.name;
  const ext = extOf(name) || (file.type.split('/')[1] || '').replace('quicktime', 'mov').replace('jpeg', 'jpg');
  const kind = kindOf(ext, file.type);
  if (!kind) return null;
  const id = path + '|' + file.size;
  const dir = path.includes('/') ? path.slice(0, path.lastIndexOf('/')) : '';
  return Object.assign({ id, name, path, dir, ext, kind, size: file.size, mtime: file.lastModified || 0, file, analyzed: false }, extra);
}

async function pickFolder() {
  try {
    const h = await window.showDirectoryPicker({ id: 'tri', mode: 'readwrite', startIn: 'pictures' });
    await openFolder(h);
  } catch (e) { if (e.name !== 'AbortError') toast('Impossible d\'ouvrir ce dossier : ' + e.message); }
}

async function openFolder(root) {
  if (/\.photoslibrary$/i.test(root.name)) {
    return sheetAlert('Bibliothèque Photos détectée', 'Pour ne pas abîmer ta bibliothèque Apple Photos, Tri ne la modifie jamais directement. Choisis plutôt un dossier normal (Images, Téléchargements, un export…). Pour ta galerie iPhone, utilise « Choisir des photos et vidéos » ou l\'app iPhone.');
  }
  showView('scan');
  $('#scanTitle').textContent = 'Lecture de « ' + root.name + ' »…';
  const items = [], skipped = [];
  let n = 0, last = 0;
  async function walk(dir, prefix) {
    const pending = [];
    for await (const [name, h] of dir.entries()) {
      if (name.startsWith('.') || name === TRASH_DIR) continue;
      if (h.kind === 'directory') {
        if (/\.(photoslibrary|app|aplibrary|lrlibrary)$/i.test(name)) { skipped.push(prefix + name); continue; }
        await walk(h, prefix + name + '/');
      } else if (kindOf(extOf(name))) {
        pending.push(h.getFile().then(f => {
          const it = makeItem(f, prefix + name, { fh: h, parent: dir });
          if (it) items.push(it);
          n++;
        }).catch(() => {}));
        if (pending.length >= 64) { await Promise.all(pending.splice(0)); }
        if (performance.now() - last > 120) { last = performance.now(); $('#scanText').textContent = plural(n, 'fichier trouvé', 'fichiers trouvés'); await sleep(0); }
      }
    }
    await Promise.all(pending);
  }
  try { await walk(root, ''); }
  catch (e) { toast('Erreur de lecture : ' + e.message); }
  await DB.set('lastRoot', { handle: root, name: root.name, count: items.length, t: Date.now() });
  await loadLibrary(items, { root, name: root.name, key: 'dir:' + root.name, source: 'folder', readOnly: false });
  if (skipped.length) toast(plural(skipped.length, 'bibliothèque ignorée', 'bibliothèques ignorées') + ' par sécurité (Photos, Lightroom…)');
}

async function resumeFolder() {
  const last = await DB.get('lastRoot');
  if (!last || !last.handle) return;
  try {
    let p = await last.handle.queryPermission({ mode: 'readwrite' });
    if (p !== 'granted') p = await last.handle.requestPermission({ mode: 'readwrite' });
    if (p !== 'granted') return toast('Autorisation refusée');
    await openFolder(last.handle);
  } catch (e) { toast('Ce dossier n\'est plus accessible. Choisis-le à nouveau.'); }
}

async function openFiles(fileList, append = false) {
  const files = [...fileList];
  if (!files.length) return;
  showView('scan');
  $('#scanTitle').textContent = 'Préparation…';
  const items = append ? S.items.slice() : [];
  const seen = new Set(items.map(i => i.id));
  const dirMode = files.some(f => f.webkitRelativePath);
  let n = 0;
  for (const f of files) {
    const path = f.webkitRelativePath || f.name;
    const it = makeItem(f, path);
    if (it && !seen.has(it.id)) { seen.add(it.id); items.push(it); }
    if (++n % 500 === 0) { $('#scanText').textContent = plural(n, 'fichier', 'fichiers'); await sleep(0); }
  }
  const name = dirMode ? (files[0].webkitRelativePath.split('/')[0] || 'Dossier') : 'Ma sélection';
  await loadLibrary(items, { root: null, name, key: dirMode ? 'ro:' + name : 'picker', source: dirMode ? 'dir-ro' : 'picker', readOnly: true });
}

async function loadLibrary(items, o) {
  if (AN.workers.length) stopAnalysis();
  S.items = items; S.byId = new Map(items.map(i => [i.id, i]));
  S.root = o.root; S.rootName = o.name; S.rootKey = o.key; S.source = o.source; S.readOnly = o.readOnly;
  S.undo = []; S.groups = null; S.groupsDirty = true;
  // Photos Live : même nom de base qu'une vidéo .mov dans le même dossier
  const bases = new Map();
  for (const it of items) { const k = it.dir + '/' + it.name.replace(/\.[^.]+$/, '').toLowerCase(); (bases.get(k) || bases.set(k, []).get(k)).push(it); }
  for (const g of bases.values()) if (g.length > 1 && g.some(i => i.kind === 'video') && g.some(i => i.kind === 'photo')) g.forEach(i => { i.live = true; });
  // Tailles identiques -> on calculera une empreinte pour trouver les doublons exacts
  const sizes = new Map();
  for (const it of items) sizes.set(it.size, (sizes.get(it.size) || 0) + 1);
  for (const it of items) it.needHash = sizes.get(it.size) > 1;
  const st = await DB.get('st:' + S.rootKey);
  S.dec = new Map(st && st.dec ? st.dec : []);
  S.hist = st && st.hist ? st.hist : [];
  if (st && st.mode && st.mode !== 'custom') { S.mode = st.mode; S.filter = Object.assign({ type: 'all', sort: '', year: '', month: '' }, st.filter); }
  S.meta = (await DB.get('meta:' + S.rootKey)) || {};
  for (const it of items) { const m = S.meta[it.id]; if (m && (!it.needHash || m.qh)) applyMeta(it, m, false); classify(it); }
  if (!items.length) {
    showView('home');
    return sheetAlert('Aucune photo ni vidéo', 'Ce choix ne contient aucun fichier photo ou vidéo reconnu.');
  }
  $('#tabbar').hidden = false; document.body.classList.remove('notabs');
  updateBadge();
  buildQueue();
  showView('swipe');
  startAnalysis();
}

/* =========================================================
   Classement automatique
   ========================================================= */
function classify(it) {
  it.date = it.cdate || it.mtime;
  it.shot = it.kind === 'photo' && (RE_SHOT.test(it.name) || (it.ext === 'png' && !it.make && !it.cdate));
  it.rec = it.kind === 'video' && RE_REC.test(it.name);
  it.blurry = it.kind === 'photo' && !it.shot && it.blur != null && it.blur < BLUR_T;
  it.dark = it.kind === 'photo' && !it.shot && it.lum != null && it.lum < DARK_T;
  it.other = !COMMON_EXT.has(it.ext);
}
function applyMeta(it, m, store = true) {
  if (m.w) { it.w = m.w; it.h = m.h; }
  if (m.dur) it.dur = m.dur;
  if (m.date) it.cdate = m.date;
  if (m.make) it.make = m.make;
  if (m.model) it.model = m.model;
  if (m.blur != null) it.blur = m.blur;
  if (m.lum != null) it.lum = m.lum;
  if (m.dh) it.dh = m.dh;
  if (m.qh) it.qh = m.qh;
  it.analyzed = true;
  if (store) {
    const c = {}; for (const k of ['w', 'h', 'dur', 'date', 'make', 'model', 'blur', 'lum', 'dh', 'qh']) if (m[k] != null) c[k] = m[k];
    S.meta[it.id] = c; saveMeta();
  }
  classify(it);
  S.groupsDirty = true;
}

/* =========================================================
   Analyse en arrière-plan (Web Workers)
   ========================================================= */
const AN = { workers: [], queue: [], done: 0, total: 0, mainQ: [], mainBusy: false, uiT: 0 };
function startAnalysis() {
  AN.queue = S.items.filter(i => !i.analyzed).sort((a, b) => b.size - a.size);
  AN.total = AN.queue.length; AN.done = 0;
  if (!AN.total) { finishAnalysis(); return; }
  const n = Math.max(1, Math.min(4, Math.floor((navigator.hardwareConcurrency || 4) / 2)));
  for (let i = 0; i < n; i++) spawnWorker();
  updateAnalysisUI();
}
function spawnWorker() {
  let w;
  try { w = new Worker('worker.js'); } catch (e) { return; }
  const slot = { w, cur: null, timer: 0 };
  w.onmessage = (e) => {
    clearTimeout(slot.timer);
    const it = S.byId.get(e.data.id);
    if (it) {
      if (e.data.noPixels && it.kind === 'photo') { applyMeta(it, e.data, false); it.analyzed = false; AN.mainQ.push({ it, m: e.data }); pumpMain(); }
      else applyMeta(it, e.data);
      if (it.kind === 'video' && !it.dur && it.analyzed) AN.mainQ.push({ it, m: e.data, video: true }), pumpMain();
    }
    AN.done++; slot.cur = null; pump(slot); scheduleUI();
  };
  w.onerror = () => { clearTimeout(slot.timer); AN.done++; slot.cur = null; pump(slot); };
  AN.workers.push(slot);
  pump(slot);
}
function pump(slot) {
  const it = AN.queue.shift();
  if (!it) { slot.w.terminate(); AN.workers = AN.workers.filter(s => s !== slot); if (!AN.workers.length && !AN.mainBusy && !AN.mainQ.length) finishAnalysis(); return; }
  slot.cur = it;
  slot.timer = setTimeout(() => { // fichier bloquant : on relance un worker
    slot.w.terminate(); AN.workers = AN.workers.filter(s => s !== slot); it.analyzed = true; AN.done++; spawnWorker();
  }, 30000);
  slot.w.postMessage({ id: it.id, file: it.file, ext: it.ext, kind: it.kind, needHash: it.needHash });
}
function stopAnalysis() { AN.workers.forEach(s => { clearTimeout(s.timer); s.w.terminate(); }); AN.workers = []; AN.queue = []; AN.mainQ = []; }
async function pumpMain() {
  if (AN.mainBusy) return;
  AN.mainBusy = true;
  while (AN.mainQ.length) {
    const { it, m, video } = AN.mainQ.shift();
    try {
      if (video) { const v = await videoMeta(it); if (v.dur) applyMeta(it, Object.assign({}, m, v)); }
      else { const p = await mainPixels(it); applyMeta(it, Object.assign({}, m, p)); }
    } catch (e) { it.analyzed = true; }
    scheduleUI();
    await sleep(10);
  }
  AN.mainBusy = false;
  if (!AN.workers.length) finishAnalysis();
}
function videoMeta(it) {
  return new Promise(res => {
    const v = document.createElement('video'); const url = URL.createObjectURL(it.file);
    const done = r => { clearTimeout(t); v.removeAttribute('src'); v.load(); URL.revokeObjectURL(url); res(r); };
    const t = setTimeout(() => done({}), 8000);
    v.preload = 'metadata'; v.muted = true;
    v.onloadedmetadata = () => done({ dur: isFinite(v.duration) ? v.duration : 0, w: v.videoWidth, h: v.videoHeight });
    v.onerror = () => done({});
    v.src = url;
  });
}
async function mainPixels(it) {
  const img = await loadImg(it.file);
  const W = 256, H = Math.max(8, Math.round(256 * img.naturalHeight / img.naturalWidth));
  const c = document.createElement('canvas'); c.width = W; c.height = H;
  const ctx = c.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(img, 0, 0, W, H);
  URL.revokeObjectURL(img.src);
  return Object.assign({ w: it.w || img.naturalWidth, h: it.h || img.naturalHeight }, pixelStats(ctx.getImageData(0, 0, W, H).data, W, H));
}
function loadImg(file) {
  return new Promise((res, rej) => { const i = new Image(); i.onload = () => res(i); i.onerror = () => { URL.revokeObjectURL(i.src); rej(new Error('decode')); }; i.src = URL.createObjectURL(file); });
}
function pixelStats(rgba, W, H) { // identique à worker.js
  const g = new Float32Array(W * H); let sum = 0;
  for (let i = 0, j = 0; i < g.length; i++, j += 4) { const v = 0.299 * rgba[j] + 0.587 * rgba[j + 1] + 0.114 * rgba[j + 2]; g[i] = v; sum += v; }
  let m = 0, m2 = 0, n = 0;
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) { const i = y * W + x; const l = g[i - 1] + g[i + 1] + g[i - W] + g[i + W] - 4 * g[i]; m += l; m2 += l * l; n++; }
  const cells = new Float32Array(72);
  for (let cy = 0; cy < 8; cy++) for (let cx = 0; cx < 9; cx++) {
    const x0 = Math.floor(cx * W / 9), x1 = Math.max(x0 + 1, Math.floor((cx + 1) * W / 9)), y0 = Math.floor(cy * H / 8), y1 = Math.max(y0 + 1, Math.floor((cy + 1) * H / 8));
    let s = 0, c = 0; for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) { s += g[y * W + x]; c++; } cells[cy * 9 + cx] = s / c;
  }
  let a = 0, b = 0, bit = 0;
  for (let cy = 0; cy < 8; cy++) for (let cx = 0; cx < 8; cx++) { const v = cells[cy * 9 + cx] > cells[cy * 9 + cx + 1] ? 1 : 0; if (bit < 32) a = (a | (v << bit)) >>> 0; else b = (b | (v << (bit - 32))) >>> 0; bit++; }
  return { blur: Math.round((n ? m2 / n - (m / n) ** 2 : 0) * 10) / 10, lum: Math.round(sum / g.length), dh: [a, b] };
}
function scheduleUI() { if (!AN.uiT) AN.uiT = setTimeout(() => { AN.uiT = 0; updateAnalysisUI(); }, 400); }
function updateAnalysisUI() {
  const box = $('#analysis');
  const running = AN.workers.length || AN.mainBusy || AN.mainQ.length;
  box.hidden = !running;
  if (running && AN.total) $('#analysisText').textContent = 'Analyse ' + Math.min(99, Math.floor(AN.done / AN.total * 100)) + ' %';
  renderModes();
  refreshCurrentCard();
  if (S.view === 'dash' && !S._dashT) S._dashT = setTimeout(() => { S._dashT = 0; if (S.view === 'dash') renderDash(); }, 3000);
}
function refreshCurrentCard() {
  if (S.view !== 'swipe') return;
  const card = $('#stage .card:not(.next)'); if (!card || !card._it) return;
  const it = card._it;
  const meta = card.querySelector('.card-meta');
  if (meta) meta.textContent = [fmtDate(it.date), it.w ? it.w + '×' + it.h : null, it.ext.toUpperCase()].filter(Boolean).join(' · ');
  const tags = tagsFor(it); let top = card.querySelector('.card-top');
  if (tags.length) { if (!top) { top = el('div', { class: 'card-top' }); card.append(top); } top.textContent = ''; top.append(...tags.map(([l, k]) => el('span', { class: 'tag ' + k, text: l }))); }
  if (!mobile()) renderInfo(it);
}
function finishAnalysis() {
  $('#analysis').hidden = true;
  computeGroups();
  renderModes();
  refreshCurrentCard();
  if (['smart', 'dash'].includes(S.view)) renderView(S.view);
  // Si le mode actuel dépend de l'analyse et que la file était vide, on la remplit
  if (S.view === 'swipe' && ['dupes', 'blurry', 'shots'].includes(S.mode) && !current()) { buildQueue(); renderSwipe(); }
  saveMeta();
}

/* =========================================================
   Doublons exacts et photos similaires
   ========================================================= */
function bestCmp(a, b) {
  const rank = it => ({ fav: 2, keep: 1 }[S.dec.get(it.id)] || 0);
  return rank(b) - rank(a) || ((b.w || 0) * (b.h || 0)) - ((a.w || 0) * (a.h || 0)) || (b.blur || 0) - (a.blur || 0) || b.size - a.size || (a.date || 0) - (b.date || 0) || a.path.length - b.path.length;
}
function computeGroups() {
  if (!S.groupsDirty && S.groups) return S.groups;
  const exact = [], similar = [];
  const sig = new Map();
  for (const it of S.items) if (it.qh) { const k = it.size + '_' + it.qh; (sig.get(k) || sig.set(k, []).get(k)).push(it); }
  S.dupExtra = new Set(); S.simExtra = new Set(); S.dupOf = new Map();
  for (const g of sig.values()) if (g.length > 1) {
    g.sort(bestCmp); exact.push(g);
    g.slice(1).forEach(x => { S.dupExtra.add(x.id); S.dupOf.set(x.id, g); });
    S.dupOf.set(g[0].id, g);
  }
  // Similaires : empreinte perceptuelle, 8 bandes de 8 bits (une bande identique garantie si distance <= 7)
  const ph = S.items.filter(it => it.dh && (it.kind === 'photo') && !S.dupExtra.has(it.id) && !it.shot && !(it.lum < 12));
  const parent = ph.map((_, i) => i);
  const find = i => { while (parent[i] !== i) { parent[i] = parent[parent[i]]; i = parent[i]; } return i; };
  const ham = (a, b) => popcount(a.dh[0] ^ b.dh[0]) + popcount(a.dh[1] ^ b.dh[1]);
  for (let band = 0; band < 8; band++) {
    const buckets = new Map();
    for (let i = 0; i < ph.length; i++) {
      const w = ph[i].dh[band >> 2]; const key = (w >>> ((band & 3) * 8)) & 0xff;
      (buckets.get(key) || buckets.set(key, []).get(key)).push(i);
    }
    for (const b of buckets.values()) {
      const L = Math.min(b.length, 600);
      for (let x = 0; x < L; x++) for (let y = x + 1; y < L; y++) {
        const i = b[x], j = b[y];
        if (find(i) !== find(j) && ham(ph[i], ph[j]) <= SIM_T) parent[find(i)] = find(j);
      }
    }
  }
  const comp = new Map();
  for (let i = 0; i < ph.length; i++) { const r = find(i); (comp.get(r) || comp.set(r, []).get(r)).push(ph[i]); }
  for (const g of comp.values()) if (g.length > 1) {
    g.sort(bestCmp);
    const ds = g.map(x => x.date || 0); g.burst = Math.max(...ds) - Math.min(...ds) < 90e3;
    similar.push(g);
    g.slice(1).forEach(x => { S.simExtra.add(x.id); S.dupOf.set(x.id, g); });
    S.dupOf.set(g[0].id, g);
  }
  const wasted = g => g.slice(1).reduce((s, x) => s + x.size, 0);
  exact.sort((a, b) => wasted(b) - wasted(a));
  similar.sort((a, b) => wasted(b) - wasted(a));
  S.groups = { exact, similar }; S.groupsDirty = false;
  return S.groups;
}

/* =========================================================
   Modes et filtres
   ========================================================= */
const MODES = [
  { id: 'heavy', label: 'Les plus lourds', icon: 'i-weight', f: () => true, sort: 'size-desc' },
  { id: 'fast', label: 'Faire de la place', icon: 'i-bolt', f: it => it.size >= 3e6 || S.dupExtra.has(it.id) || S.simExtra.has(it.id), sort: 'gain' },
  { id: 'videos', label: 'Vidéos', icon: 'i-video', f: it => it.kind === 'video', sort: 'size-desc' },
  { id: 'shots', label: 'Captures d\'écran', icon: 'i-phone', f: it => it.shot || it.rec, sort: 'date-asc' },
  { id: 'dupes', label: 'Doublons', icon: 'i-twins', f: it => S.dupExtra.has(it.id) || S.simExtra.has(it.id), sort: 'group' },
  { id: 'blurry', label: 'Floues / ratées', icon: 'i-blur', f: it => it.blurry || it.dark, sort: 'size-desc' },
  { id: 'old', label: 'Les plus anciennes', icon: 'i-clock', f: it => it.kind !== 'video', sort: 'date-asc' },
  { id: 'all', label: 'Tout', icon: 'i-grid', f: () => true, sort: 'date-desc' },
];
const TYPES = [['all', 'Tout'], ['photo', 'Photos'], ['video', 'Vidéos'], ['shot', 'Captures d\'écran'], ['rec', 'Enreg. d\'écran'], ['live', 'Photos Live'], ['gif', 'GIF'], ['other', 'Autres formats']];
const SORTS = [['', 'Selon le mode'], ['size-desc', 'Plus lourds d\'abord'], ['size-asc', 'Plus légers d\'abord'], ['date-asc', 'Plus anciens d\'abord'], ['date-desc', 'Plus récents d\'abord'], ['res-desc', 'Résolution la plus haute'], ['res-asc', 'Résolution la plus basse'], ['dur-desc', 'Vidéos les plus longues'], ['name', 'Nom']];
function typeMatch(it, t) {
  switch (t) {
    case 'photo': return it.kind === 'photo' && !it.shot;
    case 'video': return it.kind === 'video' && !it.rec;
    case 'shot': return it.shot; case 'rec': return it.rec; case 'live': return it.live;
    case 'gif': return it.kind === 'gif'; case 'other': return it.other;
    default: return true;
  }
}
function filterFn() {
  const f = S.filter;
  const m = MODES.find(x => x.id === S.mode);
  const customSet = S.mode === 'custom' && S.custom ? new Set(S.custom.ids) : null;
  return it => {
    if (customSet ? !customSet.has(it.id) : (m && !m.f(it))) return false;
    if (!typeMatch(it, f.type)) return false;
    if (f.year || f.month !== '') {
      const d = new Date(it.date);
      if (f.year && d.getFullYear() !== +f.year) return false;
      if (f.month !== '' && f.month != null && d.getMonth() !== +f.month) return false;
    }
    return true;
  };
}
function sortFn(key) {
  switch (key) {
    case 'size-asc': return (a, b) => a.size - b.size;
    case 'date-asc': return (a, b) => (a.date || 0) - (b.date || 0);
    case 'date-desc': return (a, b) => (b.date || 0) - (a.date || 0);
    case 'res-desc': return (a, b) => (b.w || 0) * (b.h || 0) - (a.w || 0) * (a.h || 0) || b.size - a.size;
    case 'res-asc': return (a, b) => ((a.w || 9e9) * (a.h || 1)) - ((b.w || 9e9) * (b.h || 1));
    case 'dur-desc': return (a, b) => (b.dur || 0) - (a.dur || 0) || b.size - a.size;
    case 'name': return (a, b) => a.name.localeCompare(b.name, 'fr', { numeric: true });
    case 'gain': return (a, b) => (S.dupExtra.has(b.id) - S.dupExtra.has(a.id)) || b.size - a.size;
    case 'group': {
      computeGroups();
      const order = new Map(); let k = 0;
      for (const g of [...S.groups.exact, ...S.groups.similar]) for (const x of g) if (!order.has(x.id)) order.set(x.id, k++);
      return (a, b) => (order.get(a.id) ?? 1e9) - (order.get(b.id) ?? 1e9);
    }
    default: return (a, b) => b.size - a.size;
  }
}
function buildQueue(startId) {
  if (['dupes', 'fast'].includes(S.mode)) computeGroups();
  const m = MODES.find(x => x.id === S.mode);
  const key = S.filter.sort || (S.mode === 'custom' ? (S.custom && S.custom.sort) : m && m.sort) || 'size-desc';
  const f = filterFn();
  S.queue = S.items.filter(it => (!S.dec.has(it.id) || it.id === startId) && f(it)).sort(sortFn(key));
  S.cur = 0;
  if (startId) { const i = S.queue.findIndex(x => x.id === startId); if (i >= 0) { const [x] = S.queue.splice(i, 1); S.queue.unshift(x); } }
}
function current() { while (S.cur < S.queue.length && S.dec.has(S.queue[S.cur].id)) S.cur++; return S.queue[S.cur]; }
function peekNext() { let i = S.cur + 1; while (i < S.queue.length && S.dec.has(S.queue[i].id)) i++; return S.queue[i]; }
function remaining() { let n = 0, sz = 0; for (let i = S.cur; i < S.queue.length; i++) { const it = S.queue[i]; if (!S.dec.has(it.id)) { n++; sz += it.size; } } return { n, sz }; }
function modeCount(m) { let n = 0; for (const it of S.items) if (!S.dec.has(it.id) && m.f(it)) n++; return n; }

function renderModes() {
  if (!S.items.length) return;
  const box = $('#modes'); box.textContent = '';
  if (S.mode === 'custom' && S.custom) box.append(el('button', { class: 'chip on' }, icon('i-spark'), S.custom.label));
  for (const m of MODES) {
    const c = modeCount(m);
    box.append(el('button', { class: 'chip' + (S.mode === m.id ? ' on' : ''), onclick: () => setMode(m.id) }, icon(m.icon), m.label, el('span', { class: 'n', text: num(c) })));
  }
  const fb = $('#btnFilters'); const active = S.filter.type !== 'all' || S.filter.sort || S.filter.year || (S.filter.month !== '' && S.filter.month != null);
  fb.classList.toggle('on', !!active);
  if (S.view === 'swipe') updateCounter();
}
function setMode(id) {
  S.mode = id; S.custom = id === 'custom' ? S.custom : null;
  S.filter.sort = '';
  buildQueue(); save(); renderModes(); renderSwipe();
  const on = $('#modes .chip.on'); if (on) on.scrollIntoView({ inline: 'center', behavior: 'smooth', block: 'nearest' });
}
function startCustom(label, ids, sort = 'size-desc', startId) {
  S.custom = { label, ids, sort }; S.mode = 'custom';
  S.filter = { type: 'all', sort: '', year: '', month: '' };
  buildQueue(startId); showView('swipe'); renderModes();
}

function openFilters() {
  const f = Object.assign({}, S.filter);
  const years = [...new Set(S.items.map(i => new Date(i.date).getFullYear()))].filter(y => y > 1971).sort((a, b) => b - a);
  const typeOpts = el('div', { class: 'opts' });
  const paintTypes = () => { typeOpts.textContent = ''; for (const [k, l] of TYPES) typeOpts.append(el('button', { class: 'chip' + (f.type === k ? ' on' : ''), onclick: () => { f.type = k; paintTypes(); } }, l)); };
  paintTypes();
  const sortSel = el('select', { onchange: e => f.sort = e.target.value }, SORTS.map(([k, l]) => el('option', { value: k, selected: f.sort === k }, l)));
  const yearSel = el('select', { onchange: e => f.year = e.target.value }, el('option', { value: '' }, 'Toutes les années'), years.map(y => el('option', { value: y, selected: String(f.year) === String(y) }, String(y))));
  const monthSel = el('select', { onchange: e => f.month = e.target.value }, el('option', { value: '' }, 'Tous les mois'), MONTHS.map((m, i) => el('option', { value: i, selected: f.month !== '' && f.month != null && +f.month === i }, m)));
  openSheet(el('div', {},
    el('h3', { text: 'Filtres' }),
    el('p', { text: 'Affine ce que tu veux trier. Le mode choisi en haut reste actif.' }),
    el('div', { class: 'field' }, el('label', { class: 'lb', text: 'Type' }), typeOpts),
    el('div', { class: 'field' }, el('label', { class: 'lb', text: 'Ordre' }), sortSel),
    el('div', { class: 'field' }, el('label', { class: 'lb', text: 'Période' }), el('div', { class: 'row2' }, yearSel, monthSel)),
    el('div', { class: 'foot' },
      el('button', { class: 'btn', onclick: () => { S.filter = { type: 'all', sort: '', year: '', month: '' }; closeSheet(); buildQueue(); renderModes(); renderSwipe(); save(); } }, 'Réinitialiser'),
      el('button', { class: 'btn primary', onclick: () => { S.filter = f; closeSheet(); buildQueue(); renderModes(); renderSwipe(); save(); } }, 'Appliquer'))
  ));
}

/* =========================================================
   Médias (affichage + miniatures, en mémoire seulement)
   ========================================================= */
const mediaCache = new Map();
function mediaUrl(it) {
  if (mediaCache.has(it.id)) { const u = mediaCache.get(it.id); mediaCache.delete(it.id); mediaCache.set(it.id, u); return u; }
  const u = URL.createObjectURL(it.file); mediaCache.set(it.id, u);
  while (mediaCache.size > 10) { const [k, v] = mediaCache.entries().next().value; mediaCache.delete(k); URL.revokeObjectURL(v); }
  return u;
}
const thumbCache = new Map(); const thumbWait = []; let thumbActive = 0;
function loadThumb(it) {
  if (thumbCache.has(it.id)) return Promise.resolve(thumbCache.get(it.id));
  return new Promise((res, rej) => { thumbWait.push({ it, res, rej }); pumpThumbs(); });
}
async function pumpThumbs() {
  while (thumbActive < 4 && thumbWait.length) {
    const job = thumbWait.pop(); // le plus récent d'abord (ce qui est à l'écran)
    if (thumbCache.has(job.it.id)) { job.res(thumbCache.get(job.it.id)); continue; }
    thumbActive++;
    makeThumb(job.it).then(u => {
      thumbCache.set(job.it.id, u);
      while (thumbCache.size > 600) { const [k, v] = thumbCache.entries().next().value; thumbCache.delete(k); URL.revokeObjectURL(v); }
      job.res(u);
    }).catch(job.rej).finally(() => { thumbActive--; pumpThumbs(); });
  }
}
function canvasToUrl(c) { return new Promise((res, rej) => c.toBlob(b => b ? res(URL.createObjectURL(b)) : rej(new Error('blob')), 'image/jpeg', .72)); }
async function makeThumb(it) {
  const T = 260;
  if (it.kind === 'video') {
    return await new Promise((res, rej) => {
      const v = document.createElement('video'); const url = URL.createObjectURL(it.file);
      let doneF = false;
      const fin = (u, err) => { if (doneF) return; doneF = true; clearTimeout(t); v.removeAttribute('src'); v.load(); URL.revokeObjectURL(url); u ? res(u) : rej(err || new Error('video')); };
      const t = setTimeout(() => fin(null), 9000);
      v.muted = true; v.playsInline = true; v.preload = 'auto';
      v.onloadeddata = () => { try { v.currentTime = Math.min(1, (v.duration || 2) / 3); } catch (e) { fin(null, e); } };
      v.onseeked = async () => {
        try {
          const r = v.videoWidth / v.videoHeight || 1; const c = document.createElement('canvas');
          c.width = r >= 1 ? T : Math.round(T * r); c.height = r >= 1 ? Math.round(T / r) : T;
          c.getContext('2d').drawImage(v, 0, 0, c.width, c.height); fin(await canvasToUrl(c));
        } catch (e) { fin(null, e); }
      };
      v.onerror = () => fin(null);
      v.src = url;
    });
  }
  let src;
  try { src = await createImageBitmap(it.file, { resizeWidth: T, resizeHeight: it.w && it.h ? Math.max(1, Math.round(T * it.h / it.w)) : T, resizeQuality: 'medium' }); }
  catch (e) { src = await loadImg(it.file); }
  const w = src.width || src.naturalWidth, h = src.height || src.naturalHeight; const r = w / h;
  const c = document.createElement('canvas');
  c.width = r >= 1 ? T : Math.round(T * r); c.height = r >= 1 ? Math.round(T / r) : T;
  c.getContext('2d').drawImage(src, 0, 0, c.width, c.height);
  if (src.close) src.close(); else URL.revokeObjectURL(src.src);
  return canvasToUrl(c);
}
const thumbIO = new IntersectionObserver(entries => {
  for (const e of entries) if (e.isIntersecting) {
    const d = e.target; thumbIO.unobserve(d);
    const img = d.querySelector('img');
    loadThumb(d._it).then(u => { img.onload = () => img.classList.add('ok'); img.src = u; })
      .catch(() => { img.remove(); d.append(el('div', { class: 'fi' }, icon(d._it.kind === 'video' ? 'i-video' : 'i-photo'))); });
  }
}, { rootMargin: '400px' });
function thumbEl(it, cls = 'th', style) {
  const d = el('div', { class: cls, style }, el('img', { alt: '', decoding: 'async' }));
  if (it.kind === 'video') d.append(el('span', { class: 'vi', text: it.dur ? fmtDur(it.dur) : 'Vidéo' }));
  d._it = it; thumbIO.observe(d);
  return d;
}

/* =========================================================
   Écran de tri (swipe)
   ========================================================= */
function tagsFor(it) {
  const t = [];
  if (it.kind === 'video') t.push(['Vidéo' + (it.dur ? ' · ' + fmtDur(it.dur) : ''), '']);
  if (it.kind === 'gif') t.push(['GIF', '']);
  if (it.shot) t.push(['Capture d\'écran', 'blue']);
  if (it.rec) t.push(['Enregistrement d\'écran', 'blue']);
  if (it.live) t.push(['Live', '']);
  if (S.dupExtra.has(it.id)) t.push(['Doublon exact', 'red']);
  else if (S.simExtra.has(it.id)) t.push([S.dupOf.get(it.id) && S.dupOf.get(it.id).burst ? 'Rafale' : 'Presque identique', 'red']);
  if (it.blurry) t.push(['Floue', 'red']);
  if (it.dark) t.push(['Très sombre', 'red']);
  if (it.kind === 'video' && it.size >= HEAVY_VIDEO) t.push(['Très lourde', 'red']);
  return t;
}
function buildCard(it, isNext) {
  const c = el('div', { class: 'card' });
  c._it = it;
  const showPh = (msg) => { c.querySelectorAll('img,video').forEach(x => x.remove()); c.prepend(el('div', { class: 'ph' }, el('div', {}, icon(it.kind === 'video' ? 'i-video' : 'i-photo'), el('div', { text: msg })))); };
  if (it.kind === 'video') {
    if (isNext) {
      const img = el('img', { alt: '' }); c.append(img);
      loadThumb(it).then(u => img.src = u).catch(() => {});
    } else {
      const v = el('video', { playsinline: true, muted: true, loop: true, autoplay: true, preload: 'auto' });
      v.muted = true; v.src = mediaUrl(it);
      v.onerror = () => showPh('Aperçu indisponible pour ce format (.' + it.ext + '). Les infos restent fiables.');
      c.append(v);
      const bar = el('div', { class: 'vbar' }, el('i'));
      const playBtn = el('button', { class: 'vbtn', title: 'Lecture / pause (Espace)', onclick: (e) => { e.stopPropagation(); v.paused ? v.play() : v.pause(); } }, icon('i-pause'));
      const sndBtn = el('button', { class: 'vbtn', title: 'Son', onclick: (e) => { e.stopPropagation(); v.muted = !v.muted; sndBtn.firstChild.firstChild.setAttribute('href', v.muted ? '#i-mute' : '#i-sound'); } }, icon('i-mute'));
      v.onplay = () => playBtn.firstChild.firstChild.setAttribute('href', '#i-pause');
      v.onpause = () => playBtn.firstChild.firstChild.setAttribute('href', '#i-play');
      v.ontimeupdate = () => { if (v.duration) bar.firstChild.style.width = (v.currentTime / v.duration * 100) + '%'; };
      c.append(bar, el('div', { class: 'vctl' }, sndBtn, playBtn));
      c._video = v;
    }
  } else {
    const u = mediaUrl(it);
    c.append(el('div', { class: 'bg', style: `background-image:url("${u}")` }));
    const img = el('img', { alt: it.name, decoding: 'async', src: u });
    img.onerror = () => showPh(/heic|heif/.test(it.ext) ? 'Ce navigateur ne sait pas afficher le HEIC. Ouvre Tri dans Safari pour voir l\'aperçu. Les infos restent fiables.' : 'Aperçu indisponible pour ce format (.' + it.ext + ').');
    c.append(img);
  }
  const tags = tagsFor(it);
  if (tags.length) c.append(el('div', { class: 'card-top' }, tags.map(([l, k]) => el('span', { class: 'tag ' + k, text: l }))));
  const meta = [fmtDate(it.date), it.w ? it.w + '×' + it.h : null, it.ext.toUpperCase()].filter(Boolean).join(' · ');
  c.append(el('div', { class: 'card-bottom' }, el('div', { class: 'card-size', text: fmtSize(it.size) }), el('div', { class: 'card-meta', text: meta })));
  if (!isNext) c.append(el('div', { class: 'stamp keep', text: 'Garder' }), el('div', { class: 'stamp del', text: 'Supprimer' }), el('div', { class: 'stamp fav', text: 'Favori' }));
  return c;
}
function renderSwipe(enterFrom) {
  const stage = $('#stage'); if (!stage) return;
  stage.querySelectorAll('video').forEach(v => { v.pause(); v.removeAttribute('src'); v.load(); });
  stage.textContent = '';
  const it = current();
  updateCounter();
  $('#actUndo').disabled = !S.undo.length;
  if (!it) {
    $('#actDel').disabled = $('#actKeep').disabled = $('#actFav').disabled = true;
    stage.append(emptyState()); renderInfo(null); return;
  }
  $('#actDel').disabled = $('#actKeep').disabled = $('#actFav').disabled = false;
  const nx = peekNext();
  if (nx) { const n = buildCard(nx, true); n.classList.add('next'); stage.append(n); }
  const c = buildCard(it, false); stage.append(c);
  attachDrag(c, it);
  if (enterFrom) {
    c.style.transform = enterFrom === 'left' ? 'translateX(-130%) rotate(-18deg)' : enterFrom === 'up' ? 'translateY(-120%)' : 'translateX(130%) rotate(18deg)';
    c.getBoundingClientRect(); c.classList.add('back'); c.style.transform = '';
  }
  renderInfo(it);
  // Pré-chargement des 2 suivants
  let k = 0; for (let i = S.cur + 1; i < S.queue.length && k < 2; i++) { const x = S.queue[i]; if (!S.dec.has(x.id) && x.kind !== 'video') { const im = new Image(); im.src = mediaUrl(x); k++; } }
}
function emptyState() {
  const total = S.items.length, decided = S.items.filter(i => S.dec.has(i.id)).length;
  const pend = pendingItems();
  const anyLeft = S.items.some(i => !S.dec.has(i.id));
  return el('div', { class: 'empty' },
    el('div', { class: 'big', text: anyLeft ? '✨' : '🎉' }),
    el('h2', { text: anyLeft ? 'Rien à trier ici' : 'Tout est trié !' }),
    el('p', { text: anyLeft ? 'Ce mode est terminé. Essaie un autre mode en haut, ou change les filtres.' : `Tu as trié ${num(decided)} fichiers sur ${num(total)}.` }),
    pend.length ? el('button', { class: 'btn danger', onclick: () => showView('trash') }, icon('i-trash'), `Voir la corbeille · ${fmtSize(pend.reduce((s, i) => s + i.size, 0))}`) : null,
    anyLeft && S.mode !== 'heavy' ? el('button', { class: 'btn', onclick: () => setMode('heavy') }, 'Trier les plus lourds') : null
  );
}
function updateCounter() {
  const r = remaining();
  const decided = S.items.reduce((n, i) => n + (S.dec.has(i.id) ? 1 : 0), 0);
  $('#counter').innerHTML = '';
  $('#counter').append(el('b', { text: num(r.n) }), ' à trier · ' + fmtSize(r.sz));
  $('#progressBar').style.width = (S.items.length ? decided / S.items.length * 100 : 0) + '%';
}
function infoContent(it) {
  const d = it.cdate ? 'Prise de vue' : 'Date du fichier';
  const mp = it.w ? ' · ' + (it.w * it.h / 1e6).toFixed(1).replace('.', ',') + ' Mpx' : '';
  const kv = [
    ['Poids', fmtSize(it.size)],
    [d, fmtDateLong(it.date)],
    ['Résolution', it.w ? it.w + ' × ' + it.h + mp : (it.analyzed ? '—' : 'analyse…')],
    ['Format', it.ext.toUpperCase()],
    it.kind === 'video' ? ['Durée', it.dur ? fmtDur(it.dur) : '—'] : null,
    it.make || it.model ? ['Appareil', [it.make, it.model].filter(Boolean).join(' ').replace(/^Apple Apple/, 'Apple')] : null,
    it.kind === 'photo' && it.blur != null ? ['Netteté', it.blurry ? 'Floue' : it.blur < BLUR_T * 3 ? 'Correcte' : 'Nette'] : null,
  ].filter(Boolean);
  const why = [];
  const g = S.dupOf.get(it.id);
  if (S.dupExtra.has(it.id)) why.push(['i-twins', `Copie exacte d'un autre fichier (${g.length} exemplaires). Supprimer celle-ci ne perd rien.`]);
  else if (S.simExtra.has(it.id)) why.push(['i-twins', `${g.burst ? 'Rafale' : 'Presque identique'} : ${g.length} photos se ressemblent. La meilleure est conservée en vert dans Suggestions.`]);
  if (it.blurry) why.push(['i-blur', 'Photo probablement floue.']);
  if (it.dark) why.push(['i-moon', 'Photo presque noire (prise par erreur ?).']);
  if (it.shot) why.push(['i-phone', 'Capture d\'écran : souvent inutile après coup.']);
  if (it.kind === 'video' && it.size >= HEAVY_VIDEO) why.push(['i-weight', 'Vidéo très lourde.']);
  const box = el('div', {},
    el('h3', { text: it.name }), el('div', { class: 'path', text: it.dir ? S.rootName + '/' + it.dir : S.rootName }),
    el('dl', { class: 'kv' }, kv.map(([k, v]) => [el('dt', { text: k }), el('dd', { text: v })])));
  if (why.length) {
    const w = el('div', { class: 'why' }, why.map(([i, t]) => el('div', { class: 'why-item' }, icon(i), el('span', { text: t }))));
    if (g) w.append(el('div', { class: 'dupe-strip' }, g.slice(0, 8).filter(x => x !== it).map(x => thumbEl(x))));
    box.append(w);
  }
  return box;
}
function renderInfo(it) {
  const box = $('#info'); box.textContent = '';
  if (!it) { box.append(el('div', { class: 'blank' }, el('p', { text: 'Rien à afficher.' }))); return; }
  box.append(infoContent(it));
}
function attachDrag(card, it) {
  let sx = 0, sy = 0, dx = 0, dy = 0, t0 = 0, drag = false, pid = null;
  const stK = card.querySelector('.stamp.keep'), stD = card.querySelector('.stamp.del'), stF = card.querySelector('.stamp.fav');
  const nxt = () => card.parentNode && card.parentNode.querySelector('.card.next');
  card.addEventListener('pointerdown', e => {
    if (S.animating || e.button > 0 || e.target.closest('.vctl')) return;
    pid = e.pointerId; sx = e.clientX; sy = e.clientY; dx = dy = 0; t0 = performance.now(); drag = true;
    card.classList.remove('back'); card.setPointerCapture(pid);
  });
  card.addEventListener('pointermove', e => {
    if (!drag || e.pointerId !== pid) return;
    dx = e.clientX - sx; dy = e.clientY - sy;
    card.style.transform = `translate(${dx}px,${dy}px) rotate(${dx * 0.05}deg)`;
    const k = Math.max(0, Math.min(1, dx / 110)), d = Math.max(0, Math.min(1, -dx / 110)), f = Math.abs(dx) < 70 ? Math.max(0, Math.min(1, (-dy - 30) / 110)) : 0;
    stK.style.opacity = k; stD.style.opacity = d; stF.style.opacity = f;
    const n = nxt(); if (n) { const p = Math.min(1, Math.max(Math.abs(dx), -dy) / 220); n.style.transform = `scale(${.94 + .06 * p}) translateY(${14 - 14 * p}px)`; n.style.opacity = .55 + .45 * p; n.style.filter = `brightness(${.7 + .3 * p})`; }
  });
  const end = e => {
    if (!drag || e.pointerId !== pid) return;
    drag = false;
    const dt = Math.max(1, performance.now() - t0), vx = dx / dt;
    if (Math.abs(dx) < 6 && Math.abs(dy) < 6) { card.style.transform = ''; return onTap(card, it); }
    if (dx > 110 || (vx > .5 && dx > 40)) return decide('keep', [dx, dy]);
    if (dx < -110 || (vx < -.5 && dx < -40)) return decide('del', [dx, dy]);
    if (dy < -120 && Math.abs(dx) < 90) return decide('fav', [dx, dy]);
    card.classList.add('back'); card.style.transform = ''; stK.style.opacity = stD.style.opacity = stF.style.opacity = 0;
    const n = nxt(); if (n) { n.style.transform = n.style.opacity = n.style.filter = ''; }
  };
  card.addEventListener('pointerup', end); card.addEventListener('pointercancel', end);
}
function onTap(card, it) {
  if (card._video) { const v = card._video; v.paused ? v.play() : v.pause(); return; }
  if (mobile()) openSheet(el('div', {}, infoContent(it), el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Fermer'))));
}
function decide(action, from) {
  if (S.animating) return;
  const it = current(); if (!it) return;
  const prev = S.dec.get(it.id);
  setDec(it.id, action);
  S.undo.push({ id: it.id, prev, qi: S.cur });
  if (S.undo.length > 500) S.undo.shift();
  log(action, it);
  const card = $('#stage .card:not(.next)');
  if (!card) { renderSwipe(); return; }
  S.animating = true;
  if (card._video) card._video.pause();
  const st = card.querySelector('.stamp.' + action); if (st) st.style.opacity = 1;
  const [dx, dy] = from || [0, 0];
  const W = window.innerWidth;
  card.classList.add('fly');
  card.style.transform = action === 'keep' ? `translate(${W + Math.max(0, dx)}px,${dy}px) rotate(28deg)`
    : action === 'del' ? `translate(${-W + Math.min(0, dx)}px,${dy}px) rotate(-28deg)`
    : `translate(${dx}px,${-window.innerHeight * 1.1}px)`;
  card.style.opacity = '0.2';
  const n = card.parentNode.querySelector('.card.next');
  if (n) { n.style.transform = n.style.opacity = n.style.filter = ''; n.classList.add('promote'); }
  setTimeout(() => { S.animating = false; S.cur++; renderSwipe(); }, from ? 220 : 260);
}
function undo() {
  if (S.animating) return;
  const u = S.undo.pop(); if (!u) return toast('Rien à annuler');
  const it = S.byId.get(u.id); if (!it) return;
  const was = S.dec.get(u.id);
  setDec(u.id, u.prev);
  log('undo', it);
  if (S.queue[u.qi] && S.queue[u.qi].id === u.id) S.cur = u.qi;
  else { S.queue.splice(S.cur, 0, it); }
  renderSwipe(was === 'del' ? 'left' : was === 'fav' ? 'up' : 'right');
}

/* =========================================================
   Stockage (tableau de bord)
   ========================================================= */
const CATS = [
  ['photo', 'Photos', 'var(--c-photo)', it => it.kind === 'photo' && !it.shot && !it.other],
  ['video', 'Vidéos', 'var(--c-video)', it => it.kind === 'video' && !it.rec],
  ['shot', 'Captures d\'écran', 'var(--c-shot)', it => it.shot],
  ['rec', 'Enreg. d\'écran', 'var(--c-rec)', it => it.rec],
  ['gif', 'GIF', 'var(--c-gif)', it => it.kind === 'gif'],
  ['other', 'Autres formats', 'var(--c-other)', it => it.kind === 'photo' && !it.shot && it.other],
];
function pendingItems() { return S.items.filter(i => S.dec.get(i.id) === 'del'); }
function sumSize(a) { return a.reduce((s, i) => s + i.size, 0); }
function suggestionSets() {
  computeGroups();
  const und = it => !S.dec.has(it.id);
  return {
    exact: S.items.filter(i => S.dupExtra.has(i.id) && und(i)),
    similar: S.items.filter(i => S.simExtra.has(i.id) && und(i)),
    blurry: S.items.filter(i => (i.blurry || i.dark) && und(i)),
    shots: S.items.filter(i => (i.shot || i.rec) && und(i)),
    heavy: S.items.filter(i => i.kind === 'video' && i.size >= HEAVY_VIDEO && und(i)),
  };
}
function ring(p) {
  const r = 36, C = 2 * Math.PI * r;
  return el('div', { html: `<svg class="ring" viewBox="0 0 86 86"><circle class="t" cx="43" cy="43" r="${r}"/><circle class="f" cx="43" cy="43" r="${r}" stroke-dasharray="${C}" stroke-dashoffset="${C * (1 - p)}"/><text x="43" y="43">${Math.round(p * 100)}%</text></svg>` });
}
function tip(e, html) { const t = $('#tooltip'); t.innerHTML = html; t.hidden = false; const x = Math.min(window.innerWidth - t.offsetWidth - 8, e.clientX + 12); t.style.left = x + 'px'; t.style.top = (e.clientY - t.offsetHeight - 12) + 'px'; }
function untip() { $('#tooltip').hidden = true; }
function renderDash() {
  const box = $('#dash'); box.textContent = '';
  const it = S.items;
  const photos = it.filter(i => i.kind !== 'video'), videos = it.filter(i => i.kind === 'video');
  const total = sumSize(it), decided = it.filter(i => S.dec.has(i.id)).length;
  const pend = pendingItems(), pendSz = sumSize(pend);
  const sg = suggestionSets();
  const sugSz = sumSize([...new Set([...sg.exact, ...sg.similar, ...sg.blurry, ...sg.shots])]);
  const inner = el('div', { class: 'page-inner' });
  inner.append(el('div', { class: 'page-head' },
    el('div', {}, el('h2', { text: 'Stockage' }), el('p', { text: `${S.rootName} · ${plural(it.length, 'fichier')} · ${fmtSize(total)}` })),
    el('div', { class: 'btns' }, el('button', { class: 'btn primary', onclick: () => { setMode('fast'); showView('swipe'); } }, icon('i-bolt'), 'Faire de la place'))));
  const kp = el('div', { class: 'kpis' },
    el('div', { class: 'kpi hero' }, ring(it.length ? decided / it.length : 0),
      el('div', {}, el('div', { class: 'l', text: 'Récupérable' }), el('div', { class: 'v', text: fmtSize(pendSz + sugSz) }),
        el('div', { class: 's', text: `${fmtSize(pendSz)} déjà en corbeille · ${fmtSize(sugSz)} suggérés` }))),
    el('div', { class: 'kpi' }, el('div', { class: 'l', text: 'Photos' }), el('div', { class: 'v', text: num(photos.length) }), el('div', { class: 's', text: `${fmtSize(sumSize(photos))} · moy. ${fmtSize(photos.length ? sumSize(photos) / photos.length : 0)}` })),
    el('div', { class: 'kpi' }, el('div', { class: 'l', text: 'Vidéos' }), el('div', { class: 'v', text: num(videos.length) }), el('div', { class: 's', text: `${fmtSize(sumSize(videos))} · moy. ${fmtSize(videos.length ? sumSize(videos) / videos.length : 0)}` })));
  inner.append(kp);

  // Où récupérer de la place
  const rec = el('div', { class: 'reclaim' });
  const addRec = (ic, color, title, sub, size, fn) => (size > 0 || ic === 'i-trash') && rec.append(el('button', { onclick: fn }, el('span', { class: 'ic', style: `color:${color}` }, icon(ic)), el('span', { class: 't' }, el('b', { text: title }), el('span', { text: sub })), el('span', { class: 'v', text: fmtSize(size) })));
  addRec('i-trash', 'var(--del)', 'En attente de suppression', plural(pend.length, 'fichier'), pendSz, () => showView('trash'));
  addRec('i-twins', 'var(--fav)', 'Doublons exacts', plural(sg.exact.length, 'copie') + ' en trop', sumSize(sg.exact), () => openSmart('exact'));
  addRec('i-twins', 'var(--fav)', 'Photos presque identiques', plural(sg.similar.length, 'photo'), sumSize(sg.similar), () => openSmart('similar'));
  addRec('i-blur', 'var(--fav)', 'Floues ou ratées', plural(sg.blurry.length, 'photo'), sumSize(sg.blurry), () => openSmart('blurry'));
  addRec('i-phone', 'var(--fav)', 'Captures et enregistrements d\'écran', plural(sg.shots.length, 'fichier'), sumSize(sg.shots), () => openSmart('shots'));
  addRec('i-video', 'var(--fav)', 'Vidéos de plus de 100 Mo', plural(sg.heavy.length, 'vidéo'), sumSize(sg.heavy), () => openSmart('heavy'));
  if (AN.workers.length) rec.append(el('div', { class: 'sub', style: 'padding:6px 12px;color:var(--text3);font-size:12.5px', text: 'Analyse en cours : ces chiffres vont encore augmenter.' }));

  // Répartition par type
  const cats = CATS.map(([k, l, c, f]) => { const a = it.filter(f); return { k, l, c, n: a.length, s: sumSize(a) }; }).filter(x => x.n);
  const stack = el('div', { class: 'stack' }, cats.map(x => el('i', { style: `width:${x.s / total * 100}%;background:${x.c}`, onmousemove: e => tip(e, `<b>${x.l}</b>${fmtSize(x.s)} · ${num(x.n)} fichiers`), onmouseleave: untip })));
  const legend = el('div', { class: 'legend' }, cats.map(x => el('div', {}, el('span', { class: 'sw', style: `background:${x.c}` }), x.l, el('span', { class: 'lv', text: fmtSize(x.s) }))));

  inner.append(el('div', { class: 'grid2' },
    el('div', { class: 'card-box' }, el('h3', { text: 'Où récupérer de la place' }), el('div', { class: 'sub', text: 'Rien n\'est supprimé automatiquement : tu vérifies tout.' }), rec),
    el('div', { class: 'card-box' }, el('h3', { text: 'Répartition' }), el('div', { class: 'sub', text: 'Espace occupé par type de fichier' }), stack, legend, yearChart())));

  // Top 20
  const top = [...it].sort((a, b) => b.size - a.size).slice(0, 20);
  inner.append(el('div', { class: 'card-box' }, el('h3', { text: 'Les 20 fichiers les plus lourds' }), el('div', { class: 'sub', text: `Ils pèsent ${fmtSize(sumSize(top))} à eux seuls. Touche un fichier pour le trier.` }),
    el('div', { class: 'rows' }, top.map((x, i) => el('div', { class: 'row', onclick: () => startCustom('Les 20 plus lourds', top.map(t => t.id), 'size-desc', x.id) },
      el('span', { class: 'rk', text: i + 1 }), thumbEl(x), el('div', { class: 'nm' }, el('b', { text: x.name }), el('span', { text: [fmtDate(x.date), x.kind === 'video' && x.dur ? fmtDur(x.dur) : null, x.w ? x.w + '×' + x.h : null].filter(Boolean).join(' · ') })),
      el('span', { class: 'st' }, statusMini(x)), el('span', { class: 'sz', text: fmtSize(x.size) }))))));
  box.append(inner);
}
function statusMini(x) { const d = S.dec.get(x.id); return d ? el('span', { class: 'mini ' + d, text: { del: 'Corbeille', keep: 'Gardé', fav: 'Favori' }[d] }) : el('span'); }
function yearChart() {
  const by = new Map();
  for (const i of S.items) { const y = new Date(i.date).getFullYear(); if (y > 1971) { const v = by.get(y) || { s: 0, n: 0 }; v.s += i.size; v.n++; by.set(y, v); } }
  let ys = [...by.keys()].sort((a, b) => a - b);
  if (ys.length > 16) ys = ys.slice(-16);
  if (!ys.length) return el('div');
  const max = Math.max(...ys.map(y => by.get(y).s));
  const wrap = el('div', { style: 'margin-top:22px' }, el('h3', { text: 'Par année', style: 'font-size:14px;margin-bottom:2px' }), el('div', { class: 'sub', text: 'Touche une année pour la trier' }));
  wrap.append(el('div', { class: 'bars' }, ys.map(y => { const v = by.get(y); return el('div', { class: 'b', onclick: () => { S.mode = 'all'; S.custom = null; S.filter = { type: 'all', sort: 'size-desc', year: String(y), month: '' }; buildQueue(); showView('swipe'); renderModes(); }, onmousemove: e => tip(e, `<b>${y}</b>${fmtSize(v.s)} · ${num(v.n)} fichiers`), onmouseleave: untip }, el('i', { style: `height:${Math.max(1, v.s / max * 100)}%` })); })));
  wrap.append(el('div', { class: 'bars-x' }, ys.map(y => el('span', { text: ys.length > 8 ? "'" + String(y).slice(2) : String(y) }))));
  return wrap;
}

/* =========================================================
   Suggestions (doublons, similaires, floues, captures, vidéos lourdes)
   ========================================================= */
let smartTab = 'exact', smartLimit = 30;
function openSmart(tab) { smartTab = tab; smartLimit = 30; showView('smart'); }
function toggleDel(it, node) {
  const d = S.dec.get(it.id);
  if (d === 'fav') return toast('C\'est un favori : il est protégé.');
  if (d === 'del') { setDec(it.id, null); log('restore', it); } else { setDec(it.id, 'del'); log('del', it); }
  if (node) paintGi(node, it);
}
function paintGi(node, it) { const d = S.dec.get(it.id); node.classList.toggle('sel', d === 'del'); node.classList.toggle('kept', d === 'keep' || d === 'fav'); }
function gi(it, opts = {}) {
  const n = el('div', { class: 'gi', title: it.name + ' · ' + fmtSize(it.size) },
    thumbEl(it),
    el('div', { class: 'cap' }, el('b', { text: fmtSize(it.size) }), el('span', { text: opts.dateCap ? fmtDateLong(it.date) : fmtDate(it.date) })),
    S.dec.get(it.id) === 'fav' ? el('span', { class: 'favm' }, icon('i-star')) : (opts.best ? el('span', { class: 'best', text: 'Meilleure' }) : null),
    el('span', { class: 'mark' }, icon('i-x')));
  paintGi(n, it);
  n.addEventListener('click', () => opts.onclick ? opts.onclick(it, n) : toggleDel(it, n));
  return n;
}
function renderSmart() {
  const box = $('#smart'); box.textContent = '';
  const g = computeGroups(); const sg = suggestionSets();
  const inner = el('div', { class: 'page-inner' });
  inner.append(el('div', { class: 'page-head' }, el('div', {}, el('h2', { text: 'Suggestions' }), el('p', { text: 'Tri a repéré ces fichiers. Rien n\'est supprimé : touche une photo pour la mettre à la corbeille (rouge) ou l\'en sortir.' }))));
  if (AN.workers.length || AN.mainBusy) inner.append(el('div', { class: 'callout' }, icon('i-info'), el('div', { text: `Analyse en cours (${AN.total ? Math.floor(AN.done / AN.total * 100) : 0} %). Les suggestions se complètent au fur et à mesure.` })));
  const tabs = [['exact', 'Doublons exacts', g.exact.length], ['similar', 'Presque identiques', g.similar.length], ['blurry', 'Floues / ratées', sg.blurry.length], ['shots', 'Captures d\'écran', sg.shots.length], ['heavy', 'Vidéos lourdes', sg.heavy.length]];
  inner.append(el('div', { class: 'seg' }, tabs.map(([k, l, n]) => el('button', { class: 'chip' + (smartTab === k ? ' on' : ''), onclick: () => { smartTab = k; smartLimit = 30; renderSmart(); } }, l, el('span', { class: 'n', text: num(n) })))));
  if (smartTab === 'exact' || smartTab === 'similar') {
    const groups = (smartTab === 'exact' ? g.exact : g.similar);
    if (!groups.length) inner.append(blank(smartTab === 'exact' ? 'Aucun doublon exact trouvé.' : 'Aucune série de photos presque identiques.'));
    else {
      const extras = groups.flatMap(x => x.slice(1)).filter(x => S.dec.get(x.id) !== 'fav');
      inner.append(el('div', { class: 'sticky-bar' },
        el('div', { class: 'txt' }, el('b', { text: plural(groups.length, 'groupe') }), ' · ', el('b', { text: fmtSize(sumSize(extras)) }), ' récupérables'),
        el('div', { style: 'display:flex;gap:8px;flex-wrap:wrap' },
          el('button', { class: 'btn sm', onclick: () => startCustom(smartTab === 'exact' ? 'Doublons exacts' : 'Presque identiques', extras.map(x => x.id), 'group') }, icon('i-cards'), 'Trier en swipant'),
          el('button', { class: 'btn sm danger', onclick: () => confirmBulk(extras, smartTab === 'exact' ? 'Garder un exemplaire de chaque doublon ?' : 'Garder la meilleure photo de chaque série ?', 'La meilleure version (plus grande résolution, la plus nette) est gardée. Les autres vont dans la corbeille de Tri : tu pourras encore tout vérifier et restaurer.') }, 'Garder la meilleure partout'))));
      for (const grp of groups.slice(0, smartLimit)) {
        const gal = el('div', { class: 'gallery' }, grp.map((x, i) => gi(x, { best: i === 0 })));
        inner.append(el('div', { class: 'group' },
          el('div', { class: 'group-h' }, el('div', {}, el('b', { text: smartTab === 'exact' ? `${grp.length} copies identiques` : (grp.burst ? `Rafale de ${grp.length} photos` : `${grp.length} photos similaires`) }), el('span', { text: ' · ' + fmtDate(grp[0].date) + ' · ' + fmtSize(sumSize(grp.slice(1))) + ' récupérables' })),
            el('button', { class: 'btn sm', onclick: () => { grp.slice(1).forEach(x => { if (S.dec.get(x.id) !== 'fav' && S.dec.get(x.id) !== 'del') { setDec(x.id, 'del'); log('del', x); } }); if (S.dec.get(grp[0].id) !== 'fav') { setDec(grp[0].id, 'keep'); log('keep', grp[0]); } $$('.gi', gal).forEach((n, i) => paintGi(n, grp[i])); } }, 'Garder la meilleure')),
          gal));
      }
      if (groups.length > smartLimit) inner.append(el('div', { class: 'more-btn' }, el('button', { class: 'btn', onclick: () => { smartLimit += 30; renderSmart(); } }, `Afficher plus (${num(groups.length - smartLimit)} restants)`)));
    }
  } else {
    const list = (smartTab === 'blurry' ? S.items.filter(i => i.blurry || i.dark) : smartTab === 'shots' ? S.items.filter(i => i.shot || i.rec) : S.items.filter(i => i.kind === 'video' && i.size >= HEAVY_VIDEO)).sort((a, b) => b.size - a.size);
    const labels = { blurry: 'Floues / ratées', shots: 'Captures d\'écran', heavy: 'Vidéos lourdes' };
    if (!list.length) inner.append(blank('Rien trouvé dans cette catégorie.'));
    else {
      const und = list.filter(i => !S.dec.has(i.id));
      inner.append(el('div', { class: 'sticky-bar' },
        el('div', { class: 'txt' }, el('b', { text: plural(list.length, 'fichier') }), ' · ', el('b', { text: fmtSize(sumSize(list)) })),
        el('div', { style: 'display:flex;gap:8px;flex-wrap:wrap' },
          el('button', { class: 'btn sm', onclick: () => startCustom(labels[smartTab], und.map(x => x.id), smartTab === 'shots' ? 'date-asc' : 'size-desc') }, icon('i-cards'), 'Trier en swipant'),
          el('button', { class: 'btn sm danger', onclick: () => confirmBulk(und, `Mettre ${plural(und.length, 'fichier')} à la corbeille ?`, 'Ils vont dans la corbeille de Tri, pas encore supprimés. Les favoris ne sont jamais touchés.') }, 'Tout mettre à la corbeille'))));
      const gal = el('div', { class: 'gallery' }, list.slice(0, smartLimit * 4).map(x => gi(x)));
      inner.append(gal);
      if (list.length > smartLimit * 4) inner.append(el('div', { class: 'more-btn' }, el('button', { class: 'btn', onclick: () => { smartLimit += 30; renderSmart(); } }, 'Afficher plus')));
    }
  }
  box.append(inner);
}
function blank(t) { return el('div', { class: 'blank' }, el('div', { class: 'big', text: '👌' }), el('div', { text: t })); }
function confirmBulk(list, title, text) {
  const l = list.filter(x => S.dec.get(x.id) !== 'fav' && S.dec.get(x.id) !== 'del');
  if (!l.length) return toast('Déjà fait');
  openSheet(el('div', {}, el('h3', { text: title }), el('div', { class: 'big-num', text: fmtSize(sumSize(l)) }), el('p', { text: plural(l.length, 'fichier') + '. ' + text }),
    el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Annuler'),
      el('button', { class: 'btn danger', onclick: () => {
        const groups = computeGroups();
        l.forEach(x => { setDec(x.id, 'del'); log('del', x); });
        for (const g of [...groups.exact, ...groups.similar]) if (l.includes(g[1]) && !S.dec.has(g[0].id)) setDec(g[0].id, 'keep');
        closeSheet(); renderView(S.view);
        toast(`${plural(l.length, 'fichier')} dans la corbeille`, 'Annuler', () => { l.forEach(x => setDec(x.id, null)); renderView(S.view); });
      } }, 'Mettre à la corbeille'))));
}

/* =========================================================
   Corbeille (suppression sécurisée)
   ========================================================= */
let trashLimit = 120;
function renderTrash() {
  const box = $('#trash'); box.textContent = '';
  const pend = pendingItems().sort(S.readOnly ? (a, b) => (b.date || 0) - (a.date || 0) : (a, b) => b.size - a.size);
  const sz = sumSize(pend);
  const inner = el('div', { class: 'page-inner' });
  const btns = el('div', { class: 'btns' });
  if (pend.length) {
    btns.append(el('button', { class: 'btn', onclick: () => confirmRestoreAll(pend) }, icon('i-restore'), 'Tout restaurer'));
    if (S.readOnly) {
      btns.append(el('button', { class: 'btn', onclick: () => exportList(pend) }, icon('i-share'), 'Exporter la liste'));
      btns.append(el('button', { class: 'btn danger', onclick: () => confirmManualDone(pend) }, icon('i-check'), 'J\'ai tout supprimé'));
    } else {
      btns.append(el('button', { class: 'btn', onclick: () => runDelete(pend, 'move') }, icon('i-folder'), 'Déplacer dans « ' + TRASH_DIR + ' »'));
      btns.append(el('button', { class: 'btn danger', onclick: () => runDelete(pend, 'delete') }, icon('i-trash'), 'Supprimer définitivement'));
    }
  }
  inner.append(el('div', { class: 'page-head' }, el('div', {}, el('h2', { text: 'Corbeille' }), el('p', { text: pend.length ? `${plural(pend.length, 'fichier')} · ${fmtSize(sz)} à libérer` : 'Vide' })), btns));
  if (!pend.length) { inner.append(blank('Rien dans la corbeille. Swipe à gauche pour y mettre des fichiers.')); box.append(inner); return; }
  if (S.readOnly) {
    inner.append(el('div', { class: 'callout warn' }, icon('i-info'), el('div', { html:
      (isIOS ? '<b>Sur iPhone, Apple interdit aux sites web de supprimer des photos.</b> ' : '<b>Ce mode est en lecture seule</b> (fichiers choisis un par un). ') +
      'Tri a fait le plus long : trouver quoi supprimer. Pour finir :<ol>' +
      (isIOS ? '<li>Ouvre <b>Photos</b>, onglet Bibliothèque, vue <b>Toutes les photos</b>.</li><li>Touche <b>Sélectionner</b>, puis touche les photos ci-dessous (elles sont classées par date, comme dans Photos).</li><li>Touche la corbeille. Elles restent 30 jours dans « Supprimés récemment ».</li><li>Reviens ici et touche <b>J\'ai tout supprimé</b>.</li>'
        : '<li>Ouvre le dossier dans ton gestionnaire de fichiers.</li><li>Supprime les fichiers listés (bouton « Exporter la liste »).</li><li>Ou, sur ordinateur, utilise Chrome ou Edge avec « Ouvrir un dossier » : Tri pourra supprimer lui-même.</li>') +
      '</ol>' })));
  } else {
    inner.append(el('div', { class: 'callout' }, icon('i-lock'), el('div', { html: '<b>Recommandé : « Déplacer dans ' + TRASH_DIR + ' »</b>. Les fichiers sont rangés dans un dossier à part (rien n\'est perdu). Vérifie-le, puis supprime ce dossier toi-même. <b>« Supprimer définitivement »</b> efface sans passer par la corbeille de l\'ordinateur.' })));
  }
  const gal = el('div', { class: 'gallery' }, pend.slice(0, trashLimit).map(x => gi(x, { dateCap: S.readOnly, onclick: (it, n) => trashItemSheet(it, n) })));
  inner.append(gal);
  if (pend.length > trashLimit) inner.append(el('div', { class: 'more-btn' }, el('button', { class: 'btn', onclick: () => { trashLimit += 240; renderTrash(); } }, `Afficher plus (${num(pend.length - trashLimit)})`)));
  box.append(inner);
}
function trashItemSheet(it, node) {
  const url = it.kind === 'video' ? null : mediaUrl(it);
  openSheet(el('div', {},
    url ? el('img', { src: url, style: 'width:100%;max-height:46vh;object-fit:contain;border-radius:14px;background:#000;margin-bottom:14px' }) : el('video', { src: mediaUrl(it), controls: true, playsinline: true, style: 'width:100%;max-height:46vh;border-radius:14px;background:#000;margin-bottom:14px' }),
    el('h3', { text: fmtDateLong(it.date) }), el('p', { text: `${it.name} · ${fmtSize(it.size)}${it.w ? ' · ' + it.w + '×' + it.h : ''}` }),
    el('div', { class: 'foot' },
      el('button', { class: 'btn keep', onclick: () => { setDec(it.id, 'keep'); log('restore', it); closeSheet(); renderTrash(); toast('Restaurée : elle sera gardée'); } }, icon('i-restore'), 'Restaurer'),
      S.readOnly ? el('button', { class: 'btn danger', onclick: () => { markRemoved([it]); closeSheet(); renderTrash(); } }, icon('i-check'), 'Supprimée dans Photos') : el('button', { class: 'btn', onclick: closeSheet }, 'Fermer'))));
}
function confirmRestoreAll(pend) {
  openSheet(el('div', {}, el('h3', { text: 'Tout restaurer ?' }), el('p', { text: plural(pend.length, 'fichier') + ' redeviendront « à trier ».' }),
    el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Annuler'),
      el('button', { class: 'btn primary', onclick: () => { pend.forEach(x => { setDec(x.id, null); log('restore', x); }); closeSheet(); renderTrash(); buildQueue(); toast('Tout est restauré'); } }, 'Restaurer'))));
}
function exportList(pend) {
  const lines = pend.map(x => `${fmtDateLong(x.date)}\t${x.path}\t${fmtSize(x.size)}`);
  const text = `Tri — ${pend.length} fichiers à supprimer (${fmtSize(sumSize(pend))})\n\n` + lines.join('\n');
  if (navigator.share && mobile()) { navigator.share({ title: 'Fichiers à supprimer', text }).catch(() => {}); return; }
  const a = el('a', { href: URL.createObjectURL(new Blob([text], { type: 'text/plain' })), download: 'tri-a-supprimer.txt' }); a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 4000);
}
function confirmManualDone(pend) {
  openSheet(el('div', {}, el('h3', { text: 'Tu les as supprimées dans Photos ?' }), el('p', { text: `Tri va les retirer de sa liste (${plural(pend.length, 'fichier')}, ${fmtSize(sumSize(pend))}). Cela ne supprime rien sur ton téléphone.` }),
    el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Pas encore'),
      el('button', { class: 'btn danger', onclick: () => { markRemoved(pend); closeSheet(); renderTrash(); toast(`${fmtSize(sumSize(pend))} libérés 🎉`); } }, 'Oui, c\'est fait'))));
}
function markRemoved(list, label = 'deleted') {
  for (const x of list) { log(label, x); S.dec.delete(x.id); S.byId.delete(x.id); delete S.meta[x.id]; }
  const gone = new Set(list.map(x => x.id));
  S.items = S.items.filter(x => !gone.has(x.id)); S.queue = S.queue.filter(x => !gone.has(x.id)); S.cur = Math.min(S.cur, S.queue.length);
  S.undo = S.undo.filter(u => !gone.has(u.id));
  S.groupsDirty = true; save(); saveMeta(); updateBadge(); renderModes();
}
function runDelete(pend, how) {
  const total = sumSize(pend);
  const perm = how === 'delete';
  const chk = el('input', { type: 'checkbox' });
  const go = el('button', { class: 'btn danger', disabled: perm }, perm ? 'Supprimer définitivement' : 'Déplacer');
  chk.onchange = () => go.disabled = !chk.checked;
  openSheet(el('div', {},
    el('h3', { text: perm ? 'Suppression définitive' : 'Déplacer dans « ' + TRASH_DIR + ' »' }),
    el('div', { class: 'big-num', text: fmtSize(total) }),
    el('p', { text: perm ? `${plural(pend.length, 'fichier')} seront effacés de ton disque. Ils ne passeront pas par la corbeille de l'ordinateur. C'est irréversible.` : `${plural(pend.length, 'fichier')} seront rangés dans le dossier « ${TRASH_DIR} » à la racine de « ${S.rootName} ». Rien n'est perdu : vérifie, puis supprime ce dossier toi-même.` }),
    perm ? el('label', { class: 'check' }, chk, el('span', { text: 'J\'ai vérifié la liste et je veux effacer ces fichiers pour toujours.' })) : null,
    el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Annuler'), go)));
  go.onclick = async () => {
    // Vérifie l'autorisation d'écriture avant de commencer
    try { if ((await S.root.queryPermission({ mode: 'readwrite' })) !== 'granted' && (await S.root.requestPermission({ mode: 'readwrite' })) !== 'granted') { closeSheet(); return toast('Autorisation d\'écriture refusée'); } }
    catch (e) { closeSheet(); return toast('Dossier inaccessible'); }
    const bar = el('i'); const txt = el('p', { text: 'Préparation…' });
    openSheet(el('div', {}, el('h3', { text: perm ? 'Suppression…' : 'Déplacement…' }), el('div', { class: 'pbar' }, bar), txt), true);
    const ok = [], fail = [];
    let trash = null; const journal = [];
    if (!perm) trash = await S.root.getDirectoryHandle(TRASH_DIR, { create: true });
    for (let i = 0; i < pend.length; i++) {
      const it = pend[i];
      txt.textContent = `${i + 1} / ${pend.length} · ${it.name}`;
      bar.style.width = ((i + 1) / pend.length * 100) + '%';
      try {
        // Sécurité : le fichier doit être exactement celui qu'on a vu (même taille)
        const f = await it.fh.getFile();
        if (f.size !== it.size) throw new Error('le fichier a changé depuis l\'analyse');
        if (perm) await it.parent.removeEntry(it.name);
        else { const nm = await moveFile(it, trash, f); journal.push(`${it.path}\t→ ${TRASH_DIR}/${nm}`); }
        ok.push(it);
      } catch (e) { fail.push([it, e.message || String(e)]); }
      if (i % 10 === 0) await sleep(0);
    }
    if (journal.length) {
      try {
        const jh = await trash.getFileHandle(`journal-${new Date().toISOString().slice(0, 19).replace(/[:T]/g, '-')}.txt`, { create: true });
        const w = await jh.createWritable(); await w.write('Fichiers déplacés par Tri (chemin d\'origine → nouvel emplacement)\n\n' + journal.join('\n') + '\n'); await w.close();
      } catch (e) { /* journal facultatif */ }
    }
    markRemoved(ok, perm ? 'deleted' : 'moved');
    openSheet(el('div', {},
      el('h3', { text: fail.length ? 'Terminé, avec des erreurs' : 'Terminé 🎉' }),
      el('div', { class: 'big-num', text: fmtSize(sumSize(ok)) }),
      el('p', { text: `${plural(ok.length, 'fichier')} ${perm ? 'supprimé' + (ok.length > 1 ? 's' : '') : 'déplacé' + (ok.length > 1 ? 's' : '') + ' dans « ' + TRASH_DIR + ' »'}.` + (fail.length ? ` ${plural(fail.length, 'fichier')} n'a pas pu être traité et reste dans la corbeille de Tri.` : '') }),
      fail.length ? el('div', { style: 'max-height:160px;overflow:auto;font-size:12.5px;color:var(--text2);margin-bottom:10px' }, fail.slice(0, 50).map(([it, m]) => el('div', { text: `${it.path} : ${m}` }))) : null,
      el('div', { class: 'foot' }, el('button', { class: 'btn primary', onclick: () => { closeSheet(); renderTrash(); } }, 'OK'))));
  };
}
async function uniqueName(dir, name) {
  const dot = name.lastIndexOf('.'); const base = dot > 0 ? name.slice(0, dot) : name, ext = dot > 0 ? name.slice(dot) : '';
  for (let i = 1; i < 10000; i++) {
    const n = i === 1 ? name : `${base} (${i})${ext}`;
    try { await dir.getFileHandle(n); } catch (e) { if (e.name === 'NotFoundError' || e.name === 'TypeMismatchError') return n; throw e; }
  }
  throw new Error('nom indisponible');
}
async function moveFile(it, trash, f) {
  const nm = await uniqueName(trash, it.name);
  if (typeof it.fh.move === 'function') {
    try { await it.fh.move(trash, nm); return nm; } catch (e) { /* on passe à la copie */ }
  }
  const dst = await trash.getFileHandle(nm, { create: true });
  const w = await dst.createWritable();
  await f.stream().pipeTo(w);
  const check = await dst.getFile();
  if (check.size !== f.size) { try { await trash.removeEntry(nm); } catch (e) {} throw new Error('copie incomplète, original conservé'); }
  await it.parent.removeEntry(it.name); // l'original n'est retiré qu'après vérification de la copie
  return nm;
}

/* =========================================================
   Plus (source, historique, réglages)
   ========================================================= */
async function renderMore() {
  const box = $('#more'); box.textContent = '';
  const inner = el('div', { class: 'page-inner', style: 'max-width:760px' });
  inner.append(el('div', { class: 'page-head' }, el('div', {}, el('h2', { text: 'Plus' }))));
  const src = el('div', { class: 'card-box settings' }, el('h3', { text: 'Source' }),
    el('div', { class: 'item' }, el('div', {}, el('b', { text: S.rootName }), el('span', { text: `${plural(S.items.length, 'fichier')} · ${fmtSize(sumSize(S.items))} · ${S.readOnly ? 'lecture seule' : 'accès complet'}` })),
      el('button', { class: 'btn sm', onclick: () => { stopAnalysis(); showView('home'); } }, 'Changer')),
    S.source === 'picker' ? el('div', { class: 'item' }, el('div', {}, el('b', { text: 'Ajouter d\'autres photos' }), el('span', { text: 'Ajoute un nouveau lot à ta sélection actuelle.' })), el('button', { class: 'btn sm', onclick: () => { $('#fileInput').dataset.append = '1'; $('#fileInput').click(); } }, 'Ajouter')) : null);
  inner.append(src);

  const counts = { keep: 0, del: 0, fav: 0 }; for (const v of S.dec.values()) counts[v]++;
  const freed = S.hist.filter(h => h.a === 'deleted' || h.a === 'moved').reduce((s, h) => s + (h.s || 0), 0);
  inner.append(el('div', { class: 'kpis', style: 'margin-top:14px' },
    el('div', { class: 'kpi' }, el('div', { class: 'l', text: 'Gardés' }), el('div', { class: 'v', text: num(counts.keep) })),
    el('div', { class: 'kpi' }, el('div', { class: 'l', text: 'Favoris' }), el('div', { class: 'v', text: num(counts.fav) })),
    el('div', { class: 'kpi' }, el('div', { class: 'l', text: 'En corbeille' }), el('div', { class: 'v', text: num(counts.del) })),
    el('div', { class: 'kpi' }, el('div', { class: 'l', text: 'Libéré' }), el('div', { class: 'v', text: fmtSize(freed) }))));

  const favs = S.items.filter(i => S.dec.get(i.id) === 'fav');
  if (favs.length) inner.append(el('div', { class: 'card-box' }, el('h3', { text: 'Favoris (toujours gardés)' }), el('div', { class: 'sub', text: 'Ils ne seront jamais proposés à la suppression. Touche pour retirer des favoris.' }),
    el('div', { class: 'gallery' }, favs.slice(0, 60).map(x => gi(x, { onclick: () => { setDec(x.id, 'keep'); log('keep', x); renderMore(); } })))));

  const A = { keep: ['Gardé', 'keep'], del: ['Corbeille', 'del'], fav: ['Favori', 'fav'], restore: ['Restauré', ''], undo: ['Annulé', ''], deleted: ['Supprimé', 'del'], moved: ['Déplacé', 'del'] };
  const hist = S.hist.slice(-300).reverse();
  inner.append(el('div', { class: 'card-box' }, el('h3', { text: 'Historique des décisions' }), el('div', { class: 'sub', text: hist.length ? 'Les 300 dernières actions' : 'Aucune décision pour l\'instant.' }),
    el('div', { class: 'list-plain' }, hist.map(h => el('div', { class: 'hist-row' },
      el('span', { class: 'when', text: new Date(h.t).toLocaleString('fr-FR', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' }) }),
      el('span', { class: 'mini ' + ((A[h.a] || [])[1] || ''), text: (A[h.a] || [h.a])[0] }),
      el('span', { class: 'nm', text: h.n }), el('span', { class: 'sz', text: fmtSize(h.s) }))))));

  inner.append(el('div', { class: 'card-box' }, el('h3', { text: 'Raccourcis clavier' }),
    el('div', { class: 'keys' }, [['←', 'Corbeille'], ['→', 'Garder'], ['↑ ou F', 'Favori (toujours garder)'], ['Z ou ↓', 'Annuler'], ['Espace', 'Lecture / pause vidéo'], ['I', 'Détails'], ['1 à 8', 'Changer de mode']].map(([k, v]) => [el('span', {}, el('kbd', { text: k })), el('span', { text: v })]))));

  let est = '';
  try { const e = await navigator.storage.estimate(); est = fmtSize(e.usage || 0); } catch (e) {}
  inner.append(el('div', { class: 'card-box settings' }, el('h3', { text: 'Confidentialité et stockage' }),
    el('div', { class: 'item' }, el('div', {}, el('b', { text: '100 % sur ton appareil' }), el('span', { text: 'Aucune photo n\'est envoyée sur Internet ni copiée. Tri garde seulement tes décisions et quelques infos (taille, date, empreinte).' }))),
    el('div', { class: 'item' }, el('div', {}, el('b', { text: 'Espace utilisé par Tri' }), el('span', { text: (est || 'quelques Mo') + ' (l\'app + tes décisions).' }))),
    el('div', { class: 'item' }, el('div', {}, el('b', { text: 'Effacer mes décisions' }), el('span', { text: 'Remet tout à zéro pour cette source. Ne touche à aucune photo.' })),
      el('button', { class: 'btn sm danger', onclick: () => openSheet(el('div', {}, el('h3', { text: 'Tout remettre à zéro ?' }), el('p', { text: 'Toutes tes décisions et l\'historique de cette source seront effacés. Aucune photo n\'est touchée.' }),
        el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Annuler'), el('button', { class: 'btn danger', onclick: async () => { S.dec.clear(); S.hist = []; S.undo = []; save(); closeSheet(); buildQueue(); updateBadge(); renderModes(); renderMore(); toast('Décisions effacées'); } }, 'Effacer')))) }, 'Effacer'))));
  box.append(inner);
}

/* =========================================================
   Navigation, feuilles, toasts
   ========================================================= */
function showView(v) {
  if (S.view === 'swipe' && v !== 'swipe') $$('#stage video').forEach(x => x.pause());
  S.view = v;
  $$('.view').forEach(x => x.classList.toggle('active', x.id === 'view-' + v));
  $$('.tab').forEach(t => t.classList.toggle('on', t.dataset.view === v));
  const tabs = !['home', 'scan'].includes(v) && S.items.length;
  $('#tabbar').hidden = !tabs; document.body.classList.toggle('notabs', !tabs);
  untip();
  renderView(v);
}
function renderView(v) {
  if (v === 'swipe') { renderModes(); renderSwipe(); }
  else if (v === 'dash') renderDash();
  else if (v === 'smart') renderSmart();
  else if (v === 'trash') renderTrash();
  else if (v === 'more') renderMore();
  else if (v === 'home') renderHome();
}
function updateBadge() {
  let n = 0; for (const v of S.dec.values()) if (v === 'del') n++;
  const b = $('#trashBadge'); b.hidden = !n; b.textContent = n > 999 ? '999+' : n;
}
let sheetLocked = false;
function openSheet(content, locked = false) {
  sheetLocked = locked;
  const s = $('#sheet'); s.textContent = ''; s.append(content); s.hidden = false; $('#sheetBackdrop').hidden = false;
}
function closeSheet() { $('#sheet').hidden = true; $('#sheetBackdrop').hidden = true; $('#sheet').textContent = ''; sheetLocked = false; }
function sheetAlert(t, p) { openSheet(el('div', {}, el('h3', { text: t }), el('p', { text: p }), el('div', { class: 'foot' }, el('button', { class: 'btn primary', onclick: closeSheet }, 'OK')))); }
function toast(msg, action, fn) {
  const t = el('div', { class: 'toast' }, el('span', { text: msg }));
  if (action) t.append(el('button', { onclick: () => { fn(); t.remove(); } }, action));
  $('#toasts').append(t);
  setTimeout(() => { t.style.transition = 'opacity .3s'; t.style.opacity = 0; setTimeout(() => t.remove(), 300); }, action ? 5000 : 2800);
}

async function renderHome() {
  const fsOK = 'showDirectoryPicker' in window;
  $('#btnPickFolder').hidden = !fsOK;
  const note = $('#homeNote'); note.textContent = '';
  if (isIOS) note.append(el('div', { class: 'callout' }, icon('i-info'), el('div', { html: '<b>Sur iPhone</b> : choisis tes photos par lots (par exemple un mois, ou tes vidéos). Tri trouve les plus lourdes, les doublons et les floues. La suppression se termine dans l\'app Photos, car Apple bloque cette action pour les sites web.' })));
  else if (!fsOK) note.append(el('div', { class: 'callout' }, icon('i-info'), el('div', { html: 'Pour que Tri puisse <b>supprimer lui-même</b> les fichiers d\'un dossier, ouvre-le dans <b>Chrome</b> ou <b>Edge</b> sur ordinateur. Ici, tu peux trier en lecture seule.' })));
  const last = fsOK ? await DB.get('lastRoot') : null;
  const r = $('#btnResume');
  if (last && last.handle) { r.hidden = false; r.textContent = ''; r.append(icon('i-restore'), `Reprendre « ${last.name} »`); }
  else r.hidden = true;
  $('#installHint').hidden = !(isIOS && !isStandalone);
  $('#btnPickFiles').lastChild.textContent = isIOS || !fsOK ? 'Choisir des photos et vidéos' : 'Choisir des fichiers';
}

/* =========================================================
   Démarrage
   ========================================================= */
function bind() {
  $('#btnPickFiles').onclick = () => { $('#fileInput').dataset.append = ''; $('#fileInput').click(); };
  $('#btnPickFolder').onclick = pickFolder;
  $('#btnResume').onclick = resumeFolder;
  $('#fileInput').onchange = e => { const app = e.target.dataset.append === '1' && S.source === 'picker'; openFiles(e.target.files, app); e.target.value = ''; };
  $('#dirInput').onchange = e => { openFiles(e.target.files); e.target.value = ''; };
  $$('.tab').forEach(t => t.onclick = () => showView(t.dataset.view));
  $('#actDel').onclick = () => decide('del');
  $('#actKeep').onclick = () => decide('keep');
  $('#actFav').onclick = () => decide('fav');
  $('#actUndo').onclick = undo;
  $('#btnFilters').onclick = openFilters;
  $('#sheetBackdrop').onclick = () => { if (!sheetLocked) closeSheet(); };
  document.addEventListener('keydown', e => {
    if (e.target.matches('input,select,textarea')) return;
    if (!$('#sheet').hidden) { if (e.key === 'Escape' && !sheetLocked) closeSheet(); return; }
    if (S.view !== 'swipe') return;
    const k = e.key;
    if (k === 'ArrowLeft' || k === 'Backspace' || k === 'Delete') { e.preventDefault(); decide('del'); }
    else if (k === 'ArrowRight' || k === 'Enter') { e.preventDefault(); decide('keep'); }
    else if (k === 'ArrowUp' || k === 'f' || k === 'F') { e.preventDefault(); decide('fav'); }
    else if (k === 'ArrowDown' || k === 'z' || k === 'Z') { e.preventDefault(); undo(); }
    else if (k === ' ') { e.preventDefault(); const v = $('#stage .card:not(.next) video'); if (v) v.paused ? v.play() : v.pause(); }
    else if (k === 'i' || k === 'I') { const it = current(); if (it) openSheet(el('div', {}, infoContent(it), el('div', { class: 'foot' }, el('button', { class: 'btn', onclick: closeSheet }, 'Fermer')))); }
    else if (/^[1-8]$/.test(k)) setMode(MODES[+k - 1].id);
  });
  window.addEventListener('beforeunload', () => { if (S.rootKey) { DB.set('st:' + S.rootKey, { dec: [...S.dec], hist: S.hist.slice(-3000), mode: S.mode, filter: S.filter }); } });
  document.addEventListener('visibilitychange', () => { if (document.hidden && S.rootKey) { DB.set('st:' + S.rootKey, { dec: [...S.dec], hist: S.hist.slice(-3000), mode: S.mode, filter: S.filter }); DB.set('meta:' + S.rootKey, S.meta); } });
}
(async function init() {
  document.body.classList.add('notabs');
  await DB.open();
  bind();
  showView('home');
  if ('serviceWorker' in navigator && (location.protocol === 'https:' || location.hostname === 'localhost')) navigator.serviceWorker.register('sw.js').catch(() => {});
  if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
})();
