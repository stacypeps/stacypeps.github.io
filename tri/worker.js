/* Smart Gallery Cleaner — analyse en arrière-plan (100 % local).
   Lit uniquement les en-têtes des fichiers (EXIF / MP4) + une miniature 256 px.
   Ne modifie jamais rien, ne copie rien. */
'use strict';

function parseTiff(d, off) {
  const r = {};
  if (off + 8 > d.length) return r;
  const le = d[off] === 0x49;
  const u16 = o => le ? (d[o] | d[o + 1] << 8) : (d[o] << 8 | d[o + 1]);
  const u32 = o => (le ? (d[o] | d[o + 1] << 8 | d[o + 2] << 16 | d[o + 3] << 24)
                       : (d[o] << 24 | d[o + 1] << 16 | d[o + 2] << 8 | d[o + 3])) >>> 0;
  const str = (cnt, vo) => {
    const p = cnt > 4 ? off + u32(vo) : vo; let s = '';
    for (let i = 0; i < cnt && p + i < d.length; i++) { const c = d[p + i]; if (!c) break; s += String.fromCharCode(c); }
    return s.trim();
  };
  const num = (ty, vo) => ty === 3 ? u16(vo) : u32(vo);
  const ifd = (rel, cb) => {
    const a = off + rel; if (rel < 8 || a + 2 > d.length) return;
    const n = u16(a); if (n > 512) return;
    for (let i = 0; i < n; i++) { const e = a + 2 + i * 12; if (e + 12 > d.length) break; cb(u16(e), u16(e + 2), u32(e + 4), e + 8); }
  };
  let ex = 0, dt = '', dt0 = '';
  ifd(u32(off + 4), (t, ty, c, vo) => {
    if (t === 0x112) r.orient = u16(vo);
    else if (t === 0x10F) r.make = str(c, vo);
    else if (t === 0x110) r.model = str(c, vo);
    else if (t === 0x8769) ex = u32(vo);
    else if (t === 0x132) dt0 = str(c, vo);
  });
  if (ex) ifd(ex, (t, ty, c, vo) => {
    if (t === 0x9003) dt = str(c, vo);
    else if (t === 0xA002) r.ew = num(ty, vo);
    else if (t === 0xA003) r.eh = num(ty, vo);
  });
  const m = (dt || dt0).match(/(\d{4}):(\d{2}):(\d{2})[ T](\d{2}):(\d{2}):(\d{2})/);
  if (m && +m[1] > 1971) {
    const t = new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5], +m[6]).getTime();
    if (t > 0) r.date = t;
  }
  return r;
}

function parseJpeg(d) {
  let r = {};
  if (d[0] !== 0xFF || d[1] !== 0xD8) return r;
  let p = 2;
  while (p + 9 < d.length) {
    if (d[p] !== 0xFF) { p++; continue; }
    const m = d[p + 1];
    if (m === 0xFF) { p++; continue; }
    if (m === 0xD8 || m === 0x01 || (m >= 0xD0 && m <= 0xD7)) { p += 2; continue; }
    const len = (d[p + 2] << 8) | d[p + 3];
    if (m === 0xE1 && d[p + 4] === 0x45 && d[p + 5] === 0x78 && d[p + 6] === 0x69 && d[p + 7] === 0x66) {
      r = Object.assign(parseTiff(d, p + 10), r);
    } else if ((m >= 0xC0 && m <= 0xC3) || (m >= 0xC5 && m <= 0xC7) || (m >= 0xC9 && m <= 0xCB) || (m >= 0xCD && m <= 0xCF)) {
      r.h = (d[p + 5] << 8) | d[p + 6]; r.w = (d[p + 7] << 8) | d[p + 8];
      break;
    }
    if (m === 0xDA) break;
    p += 2 + len;
  }
  return r;
}

function findBytes(d, pat, from = 0) {
  outer: for (let i = from; i <= d.length - pat.length; i++) {
    for (let j = 0; j < pat.length; j++) if (d[i + j] !== pat[j]) continue outer;
    return i;
  }
  return -1;
}

function parseHeic(d) {
  let r = {};
  // Dimensions : plus grande boîte « ispe » (la 1re est souvent une tuile 512x512)
  const ispe = [0x69, 0x73, 0x70, 0x65];
  let i = 0, best = 0;
  while ((i = findBytes(d, ispe, i)) >= 0 && i + 16 <= d.length) {
    const w = (d[i + 8] << 24 | d[i + 9] << 16 | d[i + 10] << 8 | d[i + 11]) >>> 0;
    const h = (d[i + 12] << 24 | d[i + 13] << 16 | d[i + 14] << 8 | d[i + 15]) >>> 0;
    if (w * h > best && w < 30000 && h < 30000) { best = w * h; r.w = w; r.h = h; }
    i += 4;
  }
  // EXIF : « Exif\0\0 » suivi d'un en-tête TIFF
  const ex = findBytes(d, [0x45, 0x78, 0x69, 0x66, 0, 0]);
  if (ex >= 0) {
    const t = ex + 6;
    if ((d[t] === 0x4D && d[t + 1] === 0x4D) || (d[t] === 0x49 && d[t + 1] === 0x49)) r = Object.assign(parseTiff(d, t), r);
  }
  return r;
}

function parsePng(d) {
  if (d[0] !== 0x89 || d[1] !== 0x50) return {};
  const be = o => (d[o] << 24 | d[o + 1] << 16 | d[o + 2] << 8 | d[o + 3]) >>> 0;
  const r = { w: be(16), h: be(20) };
  const ex = findBytes(d, [0x65, 0x58, 0x49, 0x66]); // chunk eXIf
  if (ex > 0) Object.assign(r, parseTiff(d, ex + 4), { w: r.w, h: r.h });
  return r;
}

function parseGif(d) { return (d[0] === 0x47 && d[1] === 0x49) ? { w: d[6] | d[7] << 8, h: d[8] | d[9] << 8 } : {}; }

function parseWebp(d) {
  const tag = String.fromCharCode(d[12], d[13], d[14], d[15]);
  if (tag === 'VP8 ') return { w: (d[26] | d[27] << 8) & 0x3fff, h: (d[28] | d[29] << 8) & 0x3fff };
  if (tag === 'VP8L') return { w: 1 + (((d[22] & 0x3F) << 8) | d[21]), h: 1 + (((d[24] & 0xF) << 10) | (d[23] << 2) | ((d[22] & 0xC0) >> 6)) };
  if (tag === 'VP8X') return { w: 1 + (d[24] | d[25] << 8 | d[26] << 16), h: 1 + (d[27] | d[28] << 8 | d[29] << 16) };
  return {};
}

async function parseMp4(file) {
  const r = {};
  let pos = 0, moov = null;
  const size = file.size;
  for (let n = 0; n < 200 && pos + 8 <= size; n++) {
    const hd = new DataView(await file.slice(pos, pos + 16).arrayBuffer());
    let len = hd.getUint32(0), hl = 8;
    const type = String.fromCharCode(hd.getUint8(4), hd.getUint8(5), hd.getUint8(6), hd.getUint8(7));
    if (len === 1 && hd.byteLength >= 16) { len = Number(hd.getBigUint64(8)); hl = 16; }
    else if (len === 0) len = size - pos;
    if (len < 8) break;
    if (type === 'moov') {
      if (len > 80e6) break;
      moov = new Uint8Array(await file.slice(pos + hl, pos + len).arrayBuffer());
      break;
    }
    pos += len;
  }
  if (!moov) return r;
  const d = moov;
  const dv = new DataView(d.buffer, d.byteOffset, d.byteLength);
  const i = findBytes(d, [0x6D, 0x76, 0x68, 0x64]); // mvhd
  if (i >= 0) {
    const v = d[i + 4];
    let created, ts, dur;
    if (v === 1) { created = Number(dv.getBigUint64(i + 8)); ts = dv.getUint32(i + 24); dur = Number(dv.getBigUint64(i + 28)); }
    else { created = dv.getUint32(i + 8); ts = dv.getUint32(i + 16); dur = dv.getUint32(i + 20); }
    if (ts > 0) r.dur = dur / ts;
    const ms = (created - 2082844800) * 1000;
    if (ms > Date.UTC(1971, 0, 1) && ms < Date.now() + 864e5) r.date = ms;
  }
  // Pistes : plus grande largeur/hauteur de « tkhd »
  let k = 0, best = 0;
  while ((k = findBytes(d, [0x74, 0x6B, 0x68, 0x64], k)) >= 0) {
    const v = d[k + 4];
    const mo = v === 1 ? k + 4 + 4 + 32 + 16 : k + 4 + 4 + 20 + 16; // début de la matrice
    const wo = mo + 36;
    if (wo + 8 <= d.length) {
      let w = dv.getUint32(wo) >>> 16, h = dv.getUint32(wo + 4) >>> 16;
      const a = dv.getInt32(mo);
      if (a === 0) [w, h] = [h, w]; // rotation 90°
      if (w * h > best) { best = w * h; r.w = w; r.h = h; }
    }
    k += 4;
  }
  // Date Apple (com.apple.quicktime.creationdate) si présente : plus fiable que mvhd
  const ap = findBytes(d, Array.from('com.apple.quicktime.creationdate', c => c.charCodeAt(0)));
  if (ap >= 0) {
    const txt = new TextDecoder().decode(d.subarray(ap, Math.min(d.length, ap + 400)));
    const m = txt.match(/(\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:[+-]\d{4}|Z)?)/);
    if (m) {
      const iso = m[1].replace(/([+-]\d{2})(\d{2})$/, '$1:$2');
      const t = Date.parse(iso);
      if (t > 0) r.date = t;
    }
  }
  return r;
}

async function quickHash(file) {
  const CH = 1 << 20;
  let buf;
  if (file.size <= CH * 2) buf = await file.arrayBuffer();
  else {
    const a = new Uint8Array(await file.slice(0, CH).arrayBuffer());
    const b = new Uint8Array(await file.slice(file.size - CH).arrayBuffer());
    const c = new Uint8Array(a.length + b.length); c.set(a); c.set(b, a.length); buf = c.buffer;
  }
  const dg = new Uint8Array(await crypto.subtle.digest('SHA-256', buf));
  let s = ''; for (let i = 0; i < 12; i++) s += dg[i].toString(16).padStart(2, '0');
  return s;
}

/* Netteté (variance du laplacien), luminosité, empreinte perceptuelle (dHash 64 bits) */
function pixelStats(rgba, W, H) {
  const g = new Float32Array(W * H);
  let sum = 0;
  for (let i = 0, j = 0; i < g.length; i++, j += 4) { const v = 0.299 * rgba[j] + 0.587 * rgba[j + 1] + 0.114 * rgba[j + 2]; g[i] = v; sum += v; }
  const lum = sum / g.length;
  let m = 0, m2 = 0, n = 0;
  for (let y = 1; y < H - 1; y++) for (let x = 1; x < W - 1; x++) {
    const i = y * W + x;
    const l = g[i - 1] + g[i + 1] + g[i - W] + g[i + W] - 4 * g[i];
    m += l; m2 += l * l; n++;
  }
  const blur = n ? (m2 / n - (m / n) ** 2) : 0;
  // dHash 9x8 par moyennes de blocs
  const cells = new Float32Array(72);
  for (let cy = 0; cy < 8; cy++) for (let cx = 0; cx < 9; cx++) {
    const x0 = Math.floor(cx * W / 9), x1 = Math.max(x0 + 1, Math.floor((cx + 1) * W / 9));
    const y0 = Math.floor(cy * H / 8), y1 = Math.max(y0 + 1, Math.floor((cy + 1) * H / 8));
    let s = 0, c = 0;
    for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) { s += g[y * W + x]; c++; }
    cells[cy * 9 + cx] = s / c;
  }
  let a = 0, b = 0, bit = 0;
  for (let cy = 0; cy < 8; cy++) for (let cx = 0; cx < 8; cx++) {
    const v = cells[cy * 9 + cx] > cells[cy * 9 + cx + 1] ? 1 : 0;
    if (bit < 32) a = (a | (v << bit)) >>> 0; else b = (b | (v << (bit - 32))) >>> 0;
    bit++;
  }
  return { blur: Math.round(blur * 10) / 10, lum: Math.round(lum), dh: [a, b] };
}

async function pixels(file, w, h) {
  if (typeof OffscreenCanvas === 'undefined') return { needPixels: true };
  const ratio = (w && h) ? h / w : 1;
  const W = 256, H = Math.max(8, Math.min(1024, Math.round(256 * ratio)));
  let bmp;
  try { bmp = await createImageBitmap(file, { resizeWidth: W, resizeHeight: H, resizeQuality: 'low' }); }
  catch (e) { bmp = await createImageBitmap(file); }
  const out = {};
  if (!w && bmp.width > W + 1) { out.w = bmp.width; out.h = bmp.height; }
  const c = new OffscreenCanvas(W, H);
  const ctx = c.getContext('2d', { willReadFrequently: true });
  ctx.drawImage(bmp, 0, 0, W, H);
  bmp.close && bmp.close();
  return Object.assign(out, pixelStats(ctx.getImageData(0, 0, W, H).data, W, H));
}

self.onmessage = async (e) => {
  const { id, file, ext, kind, needHash } = e.data;
  const out = { id };
  try {
    if (kind === 'video') {
      if (/^(mp4|mov|m4v|3gp)$/.test(ext)) Object.assign(out, await parseMp4(file));
    } else {
      const head = new Uint8Array(await file.slice(0, ext === 'heic' || ext === 'heif' ? 768 * 1024 : 256 * 1024).arrayBuffer());
      let meta = {};
      if (ext === 'jpg' || ext === 'jpeg') meta = parseJpeg(head);
      else if (ext === 'heic' || ext === 'heif' || ext === 'avif') meta = parseHeic(head);
      else if (ext === 'png') meta = parsePng(head);
      else if (ext === 'gif') meta = parseGif(head);
      else if (ext === 'webp') meta = parseWebp(head);
      if (!meta.w && meta.ew) { meta.w = meta.ew; meta.h = meta.eh; }
      if (meta.orient >= 5 && meta.orient <= 8 && meta.w) [meta.w, meta.h] = [meta.h, meta.w];
      delete meta.ew; delete meta.eh;
      Object.assign(out, meta);
      try { Object.assign(out, await pixels(file, out.w, out.h)); }
      catch (err) { out.noPixels = true; }
    }
    if (needHash) out.qh = await quickHash(file);
  } catch (err) {
    out.error = String(err && err.message || err);
  }
  self.postMessage(out);
};
