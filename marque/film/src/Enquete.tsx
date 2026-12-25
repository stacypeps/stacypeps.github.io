import {Audio} from '@remotion/media';
import * as THREE from 'three';
import {RoomEnvironment} from 'three/examples/jsm/environments/RoomEnvironment.js';
import {useEffect, useLayoutEffect, useRef, useState} from 'react';
import {AbsoluteFill, continueRender, delayRender, Easing, interpolate, random, staticFile, useCurrentFrame} from 'remotion';
import {POLICE} from './Marque';

// Un seul décor en 3D : un tableau d'enquête de 60 unités de long. 1 unité = la largeur d'une photo. Temps en secondes, calés sur la voix.
const W = 1080, H = 1920, C = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const expo = Easing.bezier(0.12, 1, 0.2, 1), entre = Easing.bezier(0.7, 0, 0.15, 1), fuite = Easing.in(Easing.cubic), ressort = Easing.bezier(0.2, 1.8, 0.4, 1), droit = (x: number) => x;
const k = (t: number, a: number, b: number, x: number, y: number, e: (n: number) => number = expo) => interpolate(t, [a, b], [x, y], {...C, easing: e});
const amorti = (t: number, a: number, f = 9, d = 7) => (t < a ? 0 : Math.exp(-(t - a) * d) * Math.sin((t - a) * f * 6.283));
const J = '#FFD60A', R = '#D8261C';
type V3 = [number, number, number];
export const X = {tel: 0, ticket: 8, plats: 16, flou: 24, pouce: 32, scene: 42, video: 52, dossier: 62};
export const T = {craque: 3.02, n1: 3.6, n2: 5.5, n3: 8.0, suspect: 10.0, pouce: 11.0, noir: 11.72, drop: 12.1875, g: 13.98, d: 15.12, j1: 15.99, j2: 16.46, g2: 16.93, video: 17.45, presse: 19.16, leve: 19.78, prive: 21.15, ferme: 23.2, tampon: 24.84, fin: 26.6};

const toile = (w: number, h: number, dessin: (c: CanvasRenderingContext2D) => void) => {
  const e = document.createElement('canvas'); e.width = w; e.height = h; dessin(e.getContext('2d')!);
  const x = new THREE.CanvasTexture(e); x.colorSpace = THREE.SRGBColorSpace; x.anisotropy = 16; return x;
};
const ecrit = (c: CanvasRenderingContext2D, s: string, x: number, y: number, taille: number, police: string, coul: string, a: CanvasTextAlign = 'center', poids = 700, max?: number) => { c.font = `${poids} ${taille}px ${police}`; c.fillStyle = coul; c.textAlign = a; c.fillText(s, x, y, max); };
const MACHINE = '"American Typewriter"', MAIN = '"Bradley Hand"';
const arrondi = (w: number, h: number, r: number) => { const s = new THREE.Shape(), x = w / 2, y = h / 2; s.moveTo(-x + r, -y).lineTo(x - r, -y).absarc(x - r, -y + r, r, -Math.PI / 2, 0, false).lineTo(x, y - r).absarc(x - r, y - r, r, 0, Math.PI / 2, false).lineTo(-x + r, y).absarc(-x + r, y - r, r, Math.PI / 2, Math.PI, false).lineTo(-x, -y + r).absarc(-x + r, -y + r, r, Math.PI, Math.PI * 1.5, false); return s; };
const plaque = (w: number, h: number, r: number) => { const g = new THREE.ShapeGeometry(arrondi(w, h, r), 12), p = g.attributes.position, u = g.attributes.uv; for (let i = 0; i < p.count; i++) u.setXY(i, p.getX(i) / w + 0.5, p.getY(i) / h + 0.5); return g; };
const feuille = (w: number, h: number, c = 0.05, seg = 14) => { const g = new THREE.PlaneGeometry(w, h, seg, seg), p = g.attributes.position; for (let i = 0; i < p.count; i++) { const x = p.getX(i) / w, y = p.getY(i) / h; p.setZ(i, c * (4 * x * x + (0.5 - y) * (0.5 - y) * 1.6)); } g.computeVertexNormals(); return g; };

const charge = async () => {
  await Promise.all([document.fonts.load(`800 80px ${POLICE}`), document.fonts.load(`600 80px ${POLICE}`)]);
  const noms = ['Ticket', 'Doigt', 'Assiette', 'Floue', 'Parking', 'Poche', 'Trottoir', 'Meteo', 'Plafond', 'Mer', 'Montagne'];
  const img: Record<string, HTMLImageElement> = {};
  await Promise.all([...noms.map((n) => [n, `${n}.jpg`]), ['Wifi', 'Wifi.png'], ...[0, 1, 2, 3, 4].map((i) => [`ui${i}`, `ui${i}.png`])].map(async ([n, f]) => { const i = new Image(); i.src = staticFile(f); await i.decode(); img[n] = i; }));
  return img;
};

const monter = (cv: HTMLCanvasElement, img: Record<string, HTMLImageElement>) => {
  const rd = new THREE.WebGLRenderer({canvas: cv, preserveDrawingBuffer: true, antialias: false, powerPreference: 'high-performance'});
  rd.setSize(W, H, false); rd.setPixelRatio(1); rd.shadowMap.enabled = true; rd.shadowMap.type = THREE.PCFShadowMap; rd.toneMapping = THREE.NoToneMapping;
  const sc = new THREE.Scene(); sc.background = new THREE.Color(0x050403);
  const pm = new THREE.PMREMGenerator(rd); sc.environment = pm.fromScene(new RoomEnvironment(), 0.04).texture;
  const mat = (o: THREE.MeshStandardMaterialParameters) => new THREE.MeshStandardMaterial({roughness: 0.75, metalness: 0, ...o});
  const mesh = (g: THREE.BufferGeometry, m: THREE.Material | THREE.Material[], p: THREE.Object3D = sc, ombre = true) => { const o = new THREE.Mesh(g, m); o.castShadow = ombre; o.receiveShadow = true; p.add(o); return o; };
  const groupe = (p: THREE.Object3D = sc) => { const g = new THREE.Group(); p.add(g); return g; };
  const couvre = (c: CanvasRenderingContext2D, i: HTMLImageElement, x: number, y: number, w: number, h: number, haut = 0.5) => { const s = Math.max(w / i.width, h / i.height), sw = w / s, sh = h / s; c.drawImage(i, (i.width - sw) / 2, (i.height - sh) * haut, sw, sh, x, y, w, h); };

  // ---- le tableau en liège
  const grains = (coul: boolean) => toile(1024, 1024, (c) => { c.fillStyle = coul ? '#8d603a' : '#808080'; c.fillRect(0, 0, 1024, 1024); for (let i = 0; i < 26000; i++) { const x = random(`a${i}`) * 1024, y = random(`b${i}`) * 1024, r = 1 + random(`c${i}`) ** 3 * 8, v = random(`d${i}`); c.fillStyle = coul ? `hsla(${26 + v * 10},${34 + v * 14}%,${v < 0.22 ? 17 : 30 + v * 20}%,.42)` : `rgba(${v < 0.22 ? '0,0,0' : v > 0.6 ? '255,255,255' : '120,120,120'},.35)`; for (const dx of [0, -1024, 1024]) { c.beginPath(); c.ellipse(x + dx, y, r, r * (0.4 + random(`e${i}`) * 0.6), v * 6, 0, 7); c.fill(); } } });
  const lc = grains(true), lb = grains(false); lb.colorSpace = THREE.NoColorSpace; for (const x of [lc, lb]) { x.wrapS = x.wrapT = THREE.RepeatWrapping; x.repeat.set(33, 11); }
  mesh(new THREE.PlaneGeometry(110, 36), mat({map: lc, bumpMap: lb, bumpScale: 3, roughness: 0.95, envMapIntensity: 0.25}), sc, false).position.set(31, 0, 0);

  // ---- photos, étiquettes, punaises
  const VRAC = ['Ticket', 'Doigt', 'Assiette', 'Wifi', 'Floue', 'Parking', 'Poche', 'Trottoir', 'Meteo', 'Plafond', 'Mer', 'Montagne'];
  const tirage = (n: string, leg = '') => mat({side: THREE.DoubleSide, roughness: 0.42, envMapIntensity: 0.5, map: toile(720, 880, (c) => { c.fillStyle = '#f1ede3'; c.fillRect(0, 0, 720, 880); couvre(c, img[n], 40, 40, 640, 690, n === 'Wifi' ? 0.1 : 0.5); if (leg) { ecrit(c, leg, 360, 818, 74, MAIN, '#1c2b63', 'center', 700, 640); } })});
  const GP = feuille(1, 1.222), mats = Object.fromEntries(VRAC.map((n) => [n, tirage(n)]));
  const gt = new THREE.SphereGeometry(0.062, 24, 16), gc = new THREE.CylinderGeometry(0.03, 0.05, 0.09, 20).rotateX(Math.PI / 2), ga = new THREE.CylinderGeometry(0.008, 0.004, 0.12, 8).rotateX(Math.PI / 2);
  const punaise = (p: THREE.Object3D, x: number, y: number, z = 0.02, coul = R) => { const g = groupe(p), m = mat({color: coul, roughness: 0.18, envMapIntensity: 1.2}); mesh(gt, m, g).position.z = 0.17; mesh(gc, m, g).position.z = 0.1; mesh(ga, mat({color: '#ccc', metalness: 1, roughness: 0.2}), g).position.z = 0.03; g.position.set(x, y, z); return g; };
  const etiquette = (n: string, l1: string, l2: string, x: number, y: number, r: number) => { const g = groupe(); mesh(feuille(1.5, 0.86, 0.035), mat({side: THREE.DoubleSide, roughness: 0.85, envMapIntensity: 0.25, map: toile(900, 516, (c) => { c.fillStyle = J; c.fillRect(0, 0, 900, 516); c.fillStyle = '#111'; c.fillRect(0, 0, 300, 516); ecrit(c, n, 150, 372, 330, POLICE, J, 'center', 800); ecrit(c, 'PIÈCE N° ' + n, 336, 112, 50, MACHINE, '#111', 'left', 700, 530); ecrit(c, l1, 336, 270, 128, POLICE, '#111', 'left', 800, 530); ecrit(c, l2, 336, 400, 128, POLICE, '#111', 'left', 800, 530); })}), g).position.z = 0.02; punaise(g, 0, 0.36, 0.02, '#1b1b1b'); g.position.set(x, y, 0.1); g.rotation.z = r; return g; };

  // ---- téléphone : la photo du dessus est un vrai objet, elle peut sortir de l'écran
  const LT = 1.32, HT = 2.868, U = 0.001;
  const corps = new THREE.ExtrudeGeometry(arrondi(LT + 0.05, HT + 0.05, 0.215), {depth: 0.1, bevelEnabled: true, bevelSize: 0.022, bevelThickness: 0.022, bevelSegments: 6, curveSegments: 20}); corps.translate(0, 0, -0.122);
  const ecran = plaque(LT, HT, 0.19), GCARTE = plaque(1.248, 1.802, 0.05), CARTE: V3 = [0, (1434 - 408 - 901) * U, 0.012];
  const lum = (map: THREE.Texture, v = 0.92) => new THREE.MeshBasicMaterial({map, color: new THREE.Color(v, v, v), side: THREE.DoubleSide});
  const telephone = () => { const g = groupe(); mesh(corps, mat({color: '#2b2b2e', metalness: 0.9, roughness: 0.28, envMapIntensity: 1.3}), g); const e = mesh(ecran, lum(lc), g, false); e.position.z = 0.003; const ile = mesh(plaque(0.37, 0.108, 0.054), new THREE.MeshBasicMaterial({color: 0}), g, false); ile.position.set(0, HT / 2 - 0.09, 0.01); return {g, e, ile}; };
  const ui = [0, 1, 2, 3, 4].map((i) => lum(toile(1320, 2868, (c) => { c.drawImage(img[`ui${i}`], 0, 0); c.fillStyle = '#000'; c.fillRect(30, 400, 1260, 1818); })));
  const pleinEcran = lum(toile(1320, 2868, (c) => c.drawImage(img.ui4, 0, 0)));
  const mos = toile(660, 2640, (c) => { c.fillStyle = '#000'; c.fillRect(0, 0, 660, 2640); for (let i = 0; i < 36; i++) couvre(c, img[VRAC[(i * 5 + ((i / 3) | 0)) % 12]], (i % 3) * 221, ((i / 3) | 0) * 220, 217, 216, 0.3); }); mos.wrapS = mos.wrapT = THREE.RepeatWrapping; mos.repeat.set(1, 0.543);

  // 0. le téléphone retrouvé
  const t0 = telephone(); t0.e.material = lum(mos);
  const e0 = groupe(); mesh(feuille(1.7, 0.62, 0.03), mat({side: THREE.DoubleSide, map: toile(1020, 372, (c) => { c.fillStyle = '#efe6cf'; c.fillRect(0, 0, 1020, 372); c.strokeStyle = '#111'; c.lineWidth = 8; c.strokeRect(24, 24, 972, 324); ecrit(c, 'RETROUVÉ À', 60, 108, 54, MACHINE, '#111', 'left'); ecrit(c, '23 h 12', 510, 294, 200, MACHINE, R, 'center', 700, 880); })}), e0); punaise(e0, -0.7, 0.2); punaise(e0, 0.7, 0.2); e0.position.set(0.12, 2.0, 0.24); e0.rotation.z = -0.06;
  const p0 = [punaise(sc, -0.5, 1.62, 0.02), punaise(sc, 0.62, -1.6, 0.02)];
  const eclat = Array.from({length: 46}, (_, i) => { const m = mesh(GP, mats[VRAC[i % 12]]), a = random(`x${i}`) * 6.283, d = 1.5 + random(`y${i}`) * 3.4; return {m, a, d, r: (random(`z${i}`) - 0.5) * 1.6, v: 0.5 + random(`v${i}`) * 0.5, q: random(`q${i}`) * 0.22, s: 0.55 + random(`s${i}`) * 0.35}; });

  // 1. le ticket qui se déroule
  const LK = 5.6, gk = new THREE.PlaneGeometry(1.15, 1, 1, 220);
  const kt = mesh(gk, mat({side: THREE.DoubleSide, roughness: 0.55, map: toile(690, 3360, (c) => { c.fillStyle = '#f7f4ec'; c.fillRect(0, 0, 690, 3360); ecrit(c, 'MERCI', 345, 190, 150, MACHINE, '#222'); ecrit(c, 'DE VOTRE VISITE', 345, 262, 50, MACHINE, '#222'); const l = ['PAIN 1,20', 'LAIT 1,05', 'PILES 6,90', 'BANANES 2,14', 'CHIPS 2,35', 'CAFÉ 4,80', 'ÉPONGES 1,99', 'CHIPS 2,35', 'SAC 0,15', 'CHIPS 2,35', 'BEURRE 2,80', 'CHIPS 2,35', 'SAVON 1,70', 'CHIPS 2,35', 'RIZ 2,10', 'CHIPS 2,35']; l.forEach((s, i) => { const [a, b] = s.split(' '); ecrit(c, a, 50, 400 + i * 128, 72, MACHINE, '#2b2b2b', 'left', 400); ecrit(c, b, 640, 400 + i * 128, 72, MACHINE, '#2b2b2b', 'right', 400); }); c.fillStyle = '#222'; c.fillRect(50, 2440, 590, 6); ecrit(c, 'TOTAL', 60, 2572, 66, MACHINE, '#111', 'left'); ecrit(c, '38,93', 630, 2572, 84, MACHINE, '#111', 'right'); ecrit(c, 'le 14/02/2023', 345, 2720, 66, MACHINE, '#222', 'center', 400); c.lineWidth = 12; c.strokeStyle = R; c.beginPath(); c.ellipse(345, 2555, 330, 120, -0.04, 0, 6.5); c.stroke(); ecrit(c, 'pourquoi ??', 345, 2900, 130, MAIN, R); for (let i = 0; i < 60; i++) { c.fillStyle = '#222'; c.fillRect(90 + i * 8.6, 3010, 2 + random(`k${i}`) * 5, 180); } })})); kt.frustumCulled = false; kt.position.set(X.ticket, 2.35, 0.05); punaise(sc, X.ticket - 0.4, 2.22); punaise(sc, X.ticket + 0.4, 2.22);
  const derouler = (u: number) => { const p = gk.attributes.position; for (let j = 0; j <= 220; j++) { const s = (j / 220) * LK; let y = -s, z = 0.02 + 0.03 * Math.sin(s * 2.3); if (s > u) { const L = s - u, tot = Math.max(0.01, LK - u), r0 = 0.09 + 0.05 * Math.sqrt(tot), r = r0 - (r0 - 0.06) * (L / tot), a = L / ((r0 + r) / 2); y = -u - r * Math.sin(a); z = 0.02 + r0 - r * Math.cos(a); } for (let i = 0; i < 2; i++) p.setXYZ(j * 2 + i, (i - 0.5) * 1.15, y, z); } p.needsUpdate = true; gk.computeVertexNormals(); };
  const et1 = etiquette('1', 'Ticket', 'de caisse', X.ticket - 0.15, 3.05, 0.05);

  // 2. quatorze fois la même assiette
  const LEG = ['belle assiette', 'la même', 'encore', 'de plus près', 'encore', 'au cas où', 'encore !', 'floue', 'encore', 'elle refroidit', 'encore…', 'la dernière', 'non, celle-là', 'bon appétit'];
  const plats = LEG.map((l, i) => { const g = groupe(), m = mesh(GP, tirage('Assiette', l), g); m.position.z = 0.02; const p = punaise(g, 0, 0.5); const c = i % 3, r = (i / 3) | 0; return {g, p, x: X.plats + (i > 11 ? (i - 12) * 1.1 - 0.55 : (c - 1) * 1.06) + (random(`px${i}`) - 0.5) * 0.12, y: 2.1 - r * 1.28 + (random(`py${i}`) - 0.5) * 0.1, r: (random(`pr${i}`) - 0.5) * 0.28, t: 5.86 + i * 0.12}; });
  const et2 = etiquette('2', 'Assiette', '× 14', X.plats - 0.1, 3.3, -0.04);

  // 3. on sait pas
  const fl = groupe(); mesh(feuille(2, 2.444, 0.08), tirage('Floue', '?'), fl); fl.position.set(X.flou, 0.1, 0.07); punaise(sc, X.flou, 0.1, 0.12);
  const et3 = etiquette('3', 'On sait', 'pas', X.flou, 2.0, 0.05);
  const post = (s: string, x: number, y: number, r: number) => { const m = mesh(feuille(0.72, 0.72, 0.09), mat({side: THREE.DoubleSide, map: toile(400, 400, (c) => { c.fillStyle = '#ffe97a'; c.fillRect(0, 0, 400, 400); s.split('|').forEach((q, i, a) => ecrit(c, q, 200, 225 + (i - (a.length - 1) / 2) * 96, 92, MAIN, '#1c2b63', 'center', 700, 370)); })})); m.position.set(x, y, 0.2); m.rotation.z = r; return m; };
  const posts = [post('un chat ?', X.flou - 0.72, -1.3, 0.12), post('un pied ?', X.flou + 0.05, -1.55, -0.08), post('la Lune ?', X.flou + 0.75, -1.25, 0.1)];

  // 4. le suspect
  const pc = groupe(); mesh(feuille(2.6, 3.4, 0.05), mat({side: THREE.DoubleSide, roughness: 0.4, map: toile(1300, 1700, (c) => {
    c.fillStyle = '#efeadf'; c.fillRect(0, 0, 1300, 1700); c.save(); c.beginPath(); c.rect(50, 50, 1200, 1600); c.clip(); let g = c.createLinearGradient(0, 0, 0, 1650); g.addColorStop(0, '#c9cfd2'); g.addColorStop(1, '#8f979c'); c.fillStyle = g; c.fillRect(50, 50, 1200, 1600);
    for (let i = 0; i < 9; i++) { c.fillStyle = '#3a4044'; c.fillRect(50, 150 + i * 150, 1200, i % 2 ? 3 : 7); if (!(i % 2)) { ecrit(c, `${8 - i / 1} cm`, 80, 136 + i * 150, 58, MACHINE, '#3a4044', 'left'); ecrit(c, `${8 - i} cm`, 1220, 136 + i * 150, 58, MACHINE, '#3a4044', 'right'); } }
    const peau = (x: number, y: number, R0: number) => { const q = c.createRadialGradient(x, y, 20, x + 60, y + 120, R0); q.addColorStop(0, '#ffdcc4'); q.addColorStop(0.5, '#eda683'); q.addColorStop(1, '#a9583d'); return q; };
    const forme = (x: () => void, f: string | CanvasGradient) => { c.beginPath(); x(); c.closePath(); c.fillStyle = f; c.fill(); };
    c.shadowColor = '#0009'; c.shadowBlur = 60; c.shadowOffsetX = 36; c.shadowOffsetY = 20;
    // la main fermée, puis le pouce levé, vu côté ongle
    forme(() => { c.moveTo(300, 1700); c.bezierCurveTo(250, 1300, 270, 1060, 420, 1000); c.lineTo(960, 960); c.bezierCurveTo(1130, 960, 1160, 1120, 1130, 1700); }, peau(560, 1040, 800));
    for (let i = 0; i < 3; i++) { c.fillStyle = peau(1000, 960 + i * 185, 330); c.beginPath(); c.roundRect(640, 930 + i * 185, 500, 176, 88); c.fill(); }
    forme(() => { c.moveTo(330, 1400); c.bezierCurveTo(330, 1120, 420, 960, 400, 760); c.bezierCurveTo(385, 600, 350, 480, 372, 350); c.bezierCurveTo(395, 215, 480, 160, 570, 168); c.bezierCurveTo(690, 178, 760, 280, 752, 430); c.bezierCurveTo(745, 580, 730, 660, 750, 800); c.bezierCurveTo(775, 960, 790, 1120, 720, 1400); }, peau(520, 420, 900));
    c.shadowColor = 'transparent'; let og = c.createLinearGradient(440, 200, 690, 520); og.addColorStop(0, '#fff1ea'); og.addColorStop(0.5, '#f9cdbd'); og.addColorStop(1, '#e5a18c'); c.fillStyle = og; c.strokeStyle = '#b4674c'; c.lineWidth = 7; c.beginPath(); c.moveTo(446, 320); c.bezierCurveTo(455, 215, 520, 200, 572, 203); c.bezierCurveTo(650, 208, 690, 270, 684, 345); c.lineTo(668, 480); c.bezierCurveTo(650, 565, 480, 555, 462, 470); c.closePath(); c.fill(); c.stroke();
    c.fillStyle = '#fffaf6'; c.beginPath(); c.moveTo(446, 320); c.bezierCurveTo(455, 215, 520, 200, 572, 203); c.bezierCurveTo(650, 208, 690, 270, 684, 345); c.bezierCurveTo(650, 262, 480, 252, 446, 320); c.fill(); c.fillStyle = '#ffffff99'; c.beginPath(); c.ellipse(520, 380, 14, 70, 0.08, 0, 7); c.fill();
    c.strokeStyle = '#94482f88'; c.lineWidth = 9; c.lineCap = 'round'; for (const [y, l] of [[735, 95], [765, 125], [798, 105], [832, 70]]) { c.beginPath(); c.moveTo(572 - l, y); c.quadraticCurveTo(572, y + 26, 572 + l, y - 6); c.stroke(); }
    // son empreinte, relevée à l'encre
    c.save(); c.translate(985, 520); c.rotate(0.09); c.shadowColor = '#0007'; c.shadowBlur = 24; c.fillStyle = '#f6f1e4'; c.fillRect(-165, -215, 330, 430); c.shadowColor = 'transparent'; c.strokeStyle = '#16181c'; c.lineWidth = 7; for (let i = 0; i < 9; i++) { c.beginPath(); c.ellipse(0, -10 - i * 2, 9 + i * 12, 13 + i * 16, 0, 0.3 * (i % 3), 6.0 - 0.25 * (i % 2)); c.stroke(); } ecrit(c, 'EMPREINTE', 0, 188, 42, MACHINE, R); c.restore(); c.restore();
    c.save(); c.translate(650, 1370); c.rotate(-0.03); c.fillStyle = '#15171a'; c.fillRect(-520, -190, 1040, 380); c.strokeStyle = '#fff'; c.lineWidth = 8; c.strokeRect(-500, -170, 1000, 340); ecrit(c, 'SUSPECT N° 1', 0, -90, 62, MACHINE, '#fff'); ecrit(c, 'TON POUCE', 0, 60, 158, POLICE, J, 'center', 800, 940); ecrit(c, '12 000 photos à son actif', 0, 138, 54, MACHINE, '#fff', 'center', 400, 940); c.restore(); })}), pc); pc.position.set(X.pouce, 0, 0.06); punaise(sc, X.pouce, 1.55, 0.1);

  // le fil rouge qui relie les pièces
  const PTS: V3[] = [[X.tel + 0.62, -1.6, 0.2], [X.ticket - 0.4, 2.22, 0.2], [X.plats - 1.06, 2.6, 0.2], [X.flou, 0.1, 0.27], [X.pouce, 1.55, 0.25]], FT = [[3.42, 3.8], [5.3, 5.72], [7.82, 8.2], [9.98, 10.95]];
  const mf = mat({color: '#e0170f', roughness: 0.8, emissive: '#5a0503'});
  const fils = FT.map(([a, b], i) => { const p = new THREE.Vector3(...PTS[i]), q = new THREE.Vector3(...PTS[i + 1]), m = p.clone().lerp(q, 0.5); m.y -= 0.35; m.z += 0.05; const g = new THREE.TubeGeometry(new THREE.QuadraticBezierCurve3(p, m, q), 90, 0.018, 8); return {m: mesh(g, mf), n: g.index!.count, a, b}; });

  // 5. la scène du tri : rubalise + téléphone
  const bande = (txt: string, l: number, h: number, pas = h * 4.9) => { const n = Math.round(l / pas), t = toile(1800, 310, (c) => { c.fillStyle = J; c.fillRect(0, 0, 1800, 310); ecrit(c, txt, 60, 232, 230, POLICE, '#111', 'left', 800, 1340); c.fillStyle = '#111'; for (let i = 0; i < 4; i++) { c.beginPath(); c.moveTo(1470 + i * 80, 310); c.lineTo(1510 + i * 80, 310); c.lineTo(1590 + i * 80, 0); c.lineTo(1550 + i * 80, 0); c.fill(); } }); t.wrapS = THREE.RepeatWrapping; t.repeat.x = n; const g = new THREE.PlaneGeometry(l, h, 90, 1), p = g.attributes.position; for (let i = 0; i < p.count; i++) p.setZ(i, 0.05 * Math.sin(p.getX(i) * 2.2) + 0.02 * Math.sin(p.getX(i) * 7)); g.computeVertexNormals(); const m = mesh(g, mat({map: t, side: THREE.DoubleSide, roughness: 0.32, envMapIntensity: 0.7})); return m; };
  const rub = ([[1.75, 0.13, 0.3], [0.1, -0.2, 0.5], [-1.75, 0.16, 0.25]] as V3[]).map(([y, r, z], i) => ({m: bande('BAZARDE', 17.64, 0.72), y, r, z, s: i % 2 ? 1 : -1, t: T.drop - 0.03 + i * 0.045}));
  const barre = [0, 1].map((i) => { const m = mesh(new THREE.PlaneGeometry(1.7, 0.72, 20, 1), mat({side: THREE.DoubleSide, roughness: 0.4, envMapIntensity: 0.4, map: toile(1020, 432, (c) => { c.fillStyle = J; c.fillRect(0, 0, 1020, 432); ecrit(c, 'BAZARDE', i ? 0 : 1020, 312, 300, POLICE, '#111', 'center', 800, 1500); })})); return m; });
  const t1 = telephone();
  const pastille = (garde: boolean) => toile(512, 512, (c) => { c.translate(256, 256); c.beginPath(); c.arc(0, 0, 240, 0, 7); c.fillStyle = garde ? J : '#ff3b30'; c.fill(); c.lineWidth = 24; c.strokeStyle = '#fff'; c.stroke(); c.lineCap = c.lineJoin = 'round'; c.lineWidth = 44; c.strokeStyle = garde ? '#111' : '#fff'; c.beginPath(); if (garde) { c.moveTo(-100, 5); c.lineTo(-30, 80); c.lineTo(105, -85); } else { c.moveTo(-85, -85); c.lineTo(85, 85); c.moveTo(85, -85); c.lineTo(-85, 85); } c.stroke(); });
  const pg = pastille(true), pj = pastille(false);
  const tampon = (txt: string, coul: string, w = 900, h = 300) => toile(w, h, (c) => { c.strokeStyle = coul; c.lineWidth = 22; c.strokeRect(24, 24, w - 48, h - 48); c.lineWidth = 6; c.strokeRect(50, 50, w - 100, h - 100); ecrit(c, txt, w / 2, h * 0.68, h * 0.52, POLICE, coul, 'center', 800, w - 150); c.globalCompositeOperation = 'destination-out'; for (let i = 0; i < 1400; i++) { c.globalAlpha = random(`t${i}`) * 0.8; c.fillStyle = '#000'; c.fillRect(random(`tx${i}`) * w, random(`ty${i}`) * h, 1 + random(`tw${i}`) * 5, 1 + random(`th${i}`) * 4); } });
  const plat = (w: number, h: number, t: THREE.Texture, p: THREE.Object3D) => { const m = mesh(new THREE.PlaneGeometry(w, h), new THREE.MeshBasicMaterial({map: t, transparent: true, depthWrite: false, side: THREE.DoubleSide}), p, false); m.renderOrder = 5; return m; };
  const tj = tampon('JETÉE', '#ff3b30'), tg = tampon('GARDÉE', J);
  const JEU = [{n: 'Ticket', b: 0, t: T.g, s: -1}, {n: 'Mer', b: 1, t: T.d, s: 1}, {n: 'Assiette', b: 1, t: T.j1, s: -1}, {n: 'Floue', b: 2, t: T.j2, s: -1}, {n: 'Montagne', b: 3, t: T.g2, s: 1}, {n: 'Doigt', b: 3, t: 99, s: 1}];
  const cartes = JEU.map((j) => { const g = groupe(), m = mesh(GCARTE, lum(toile(1248, 1802, (c) => couvre(c, img[j.n], 0, 0, 1248, 1802, j.n === 'Wifi' ? 0.12 : 0.5))), g); const p = plat(0.5, 0.5, j.s < 0 ? pj : pg, g); p.position.set(-j.s * 0.33, 0.12, 0.02); const s = plat(1.1, 0.37, j.s < 0 ? tj : tg, g); s.position.set(0, -0.35, 0.025); s.rotation.z = j.s * -0.22; return {g, m, p, tp: s, ...j}; });

  // 6. la vidéo passe sous la presse
  const blo = groupe(); const face = (mo: string, petit: string) => mat({roughness: 0.4, map: toile(1200, 1200, (c) => { couvre(c, img.Montagne, 0, 0, 1200, 1200); c.fillStyle = '#0000003d'; c.fillRect(0, 0, 1200, 1200); c.fillStyle = '#fff'; c.beginPath(); c.moveTo(500, 190); c.lineTo(760, 340); c.lineTo(500, 490); c.fill(); c.save(); c.translate(600, 800); c.rotate(-0.05); c.fillStyle = J; c.fillRect(-500, -190, 1000, petit ? 450 : 380); ecrit(c, mo, 0, 100, 300, POLICE, '#111', 'center', 800, 940); if (petit) ecrit(c, petit, 0, 210, 58, MACHINE, '#111', 'center', 700, 940); c.restore(); })});
  const cote = mat({roughness: 0.5, map: toile(1024, 512, (c) => { c.fillStyle = '#17181b'; c.fillRect(0, 0, 1024, 512); c.fillStyle = '#e9e3d2'; for (let i = 0; i < 11; i++) for (const y of [40, 412]) c.fillRect(20 + i * 94, y, 54, 60); for (let i = 0; i < 4; i++) couvre(c, img.Montagne, 14 + i * 254, 130, 236, 252); })});
  const f1 = face('217 Mo', ''), f2 = face('≈ 66 Mo', 'estimation de l’app, vidéo de 20 s'); const gb = new THREE.BoxGeometry(2.3, 2.3, 1, 1, 1, 1); gb.translate(0, 0, 0.5); const bl = mesh(gb, [cote, cote, cote, cote, f1, cote], blo); blo.position.set(X.video, 0, 0.02);
  const outil = (w: number, h: number) => { const g = groupe(); mesh(new THREE.BoxGeometry(w, h, 0.16).translate(0, 0, 0.08), mat({color: '#8e1712', roughness: 0.7}), g); mesh(new THREE.BoxGeometry(w * 1.03, h * 1.03, 0.34).translate(0, 0, 0.33), mat({color: '#5b3014', roughness: 0.35}), g); mesh(new THREE.CylinderGeometry(0.2, 0.34, 1.5, 32).rotateX(Math.PI / 2).translate(0, 0, 1.2), mat({color: '#7a4420', roughness: 0.25}), g); mesh(new THREE.SphereGeometry(0.42, 32, 24).translate(0, 0, 2.1), mat({color: '#8a4d24', roughness: 0.2}), g); return g; };
  const presse = outil(2.7, 2.7); const miettes = Array.from({length: 60}, (_, i) => { const m = mesh(new THREE.BoxGeometry(0.1, 0.07, 0.012), i % 3 ? mat({color: '#17181b'}) : mats.Montagne); return {m, a: random(`ma${i}`) * 6.283, v: 1.4 + random(`mv${i}`) * 4, z: 1 + random(`mz${i}`) * 4, r: random(`mr${i}`) * 20}; });

  // 7. le dossier jaune : tout rentre, on ferme
  const LD = 3.5, HD = 5.3, carton = (o: THREE.MeshStandardMaterialParameters = {}) => mat({color: '#ffcf0a', roughness: 0.72, envMapIntensity: 0.3, side: THREE.DoubleSide, ...o});
  const fond = groupe(); fond.position.set(X.dossier, 0, 0.05); mesh(new THREE.BoxGeometry(LD, HD, 0.04), carton(), fond); mesh(new THREE.BoxGeometry(1.2, 0.5, 0.04), carton(), fond).position.set(1.0, HD / 2 + 0.18, 0);
  const t2 = telephone(); t2.e.material = pleinEcran; 
  const rentre = Array.from({length: 11}, (_, i) => { const a = (i / 11) * 6.283 + 0.3, x = X.dossier + Math.cos(a) * 2.15, y = Math.sin(a) * 2.75; return {m: mesh(GP, mats[VRAC[(i * 7) % 12]]), x, y, r: (random(`rr${i}`) - 0.5) * 0.8, t: 21.32 + i * 0.085, f: mesh(new THREE.CylinderGeometry(0.013, 0.013, 1, 8).rotateX(Math.PI / 2), mf)}; });
  const croix = [bande('RIEN NE SORT', 7.2, 0.46, 3.6), bande('RIEN NE SORT', 7.2, 0.46, 3.6)];
  const couv = groupe(); couv.position.set(X.dossier - LD / 2, 0, 0.5); mesh(new THREE.BoxGeometry(LD, HD, 0.04).translate(LD / 2, 0, 0), carton(), couv); const imp = groupe(couv); imp.position.set(LD / 2, 0, 0.024);
  const signe = (w: number, h: number) => { const s = new THREE.Shape(), r = h / 2, c = 0.06; s.moveTo(c, 0).lineTo(w - r, 0).absarc(w - r, r, r, -Math.PI / 2, Math.PI / 2, false).lineTo(c, h).absarc(c, h - c, c, Math.PI / 2, Math.PI, false).lineTo(0, c).absarc(c, c, c, Math.PI, Math.PI * 1.5, false); return new THREE.ShapeGeometry(s, 24); };
  const encre = mat({color: '#080808', roughness: 1, envMapIntensity: 0, side: THREE.DoubleSide}), e = 1.75 / 560; const bas = mesh(signe(560 * e, 316 * e), encre, imp, false); bas.position.set(-0.88, 0.3, 0.004); const haut = groupe(imp); haut.position.set(-0.88, 0.3 + 336 * e, 0.006); mesh(signe(500 * e, 306 * e), encre, haut, false);
  plat(3.1, 0.93, toile(1500, 450, (c) => ecrit(c, 'bazarde', 750, 320, 390, POLICE, '#101010', 'center', 800, 1480)), imp).position.set(0, -0.32, 0.005);
  plat(3.1, 0.3, toile(1500, 145, (c) => ecrit(c, 'Trie tes photos d’un geste.', 750, 100, 104, POLICE, '#101010', 'center', 600, 1400)), imp).position.set(0, -0.86, 0.005);
  const classe = plat(2.75, 0.75, tampon('AFFAIRE CLASSÉE', R, 1500, 410), imp); classe.position.set(0.05, -1.62, 0.008); classe.rotation.z = 0.13; const ot = outil(2.8, 0.85);

  // ---- lumières
  const amb = new THREE.AmbientLight(0xffe2c0, 0.1); sc.add(amb);
  const spot = (n: number, angle: number, pen: number, ombre: boolean) => { const s = new THREE.SpotLight(n, 1, 0, angle, pen, 0); s.castShadow = ombre; s.shadow.mapSize.set(2048, 2048); s.shadow.camera.near = 1; s.shadow.camera.far = 40; s.shadow.bias = -0.0006; s.shadow.normalBias = 0.02; sc.add(s, s.target); return s; };
  const lampe = spot(0xffdcae, 0.62, 0.9, true), torche = spot(0xfff3dc, 0.2, 0.55, true), flash = spot(0xeaf2ff, 1, 0.6, true);
  const cam = new THREE.PerspectiveCamera(30, W / H, 0.1, 80);

  // ---- caméra : chaque plan bouge tout seul, et on file de l'un à l'autre
  type P = {a: number; d?: number; e?: (n: number) => number; f: (t: number) => {p: V3; c: V3; r?: number}};
  const PLANS: P[] = [
    {a: 0, f: (t) => { const z = k(t, 0, 0.9, 5.2, 8.6) - (t - 0.5) * 0.35 + k(t, T.craque, 3.4, 0, 4.2); return {p: [k(t, 0, 3, -2.6, 1.2, droit), k(t, 0, 3, -2.2, 0.4, droit), z], c: [0, 0.42, 0.2], r: k(t, 0, 3, -0.12, 0.04, droit)}; }},
    {a: 1.05, d: 0.01, f: (t) => ({p: [-2.6 + (t - 1.05) * 1.2, -2.2, 3.4 - (t - 1.05) * 0.5], c: [0.05, 0.35 - (t - 1.05) * 0.5, 0.2], r: -0.3 + (t - 1.05) * 0.12})},
    {a: 1.64, d: 0.01, f: (t) => ({p: [4.2 - (t - 1.6) * 1.1, 1.6, 5.4], c: [0.05, 0.5, 0.2], r: 0.24 - (t - 1.6) * 0.14})},
    {a: 2.28, d: 0.01, f: (t) => ({p: [0.5, -0.5, k(t, 2.28, T.craque, 8.8, 6.6, Easing.in(Easing.quad)) + k(t, T.craque, 3.4, 0, 6.2)], c: [0, 0.3, 0.2], r: 0.03})},
    {a: 3.45, d: 0.36, f: (t) => { const y = k(t, 3.95, 5.1, 1.85, -1.55, entre); return {p: [X.ticket - 1.3 + (t - 3.6) * 0.5, y - 0.9, 6.6 - (t - 3.6) * 0.3], c: [X.ticket, y, 0.1], r: -0.09 + (t - 3.6) * 0.06}; }},
    {a: 5.38, d: 0.36, f: (t) => ({p: [X.plats + 1.5 - (t - 5.4) * 0.9, k(t, 5.9, 7.45, 1.7, -0.2, entre) - 0.7, k(t, 5.9, 7.45, 7.4, 12.6, entre)], c: [X.plats, k(t, 5.9, 7.45, 2.1, 0.35, entre), 0.1], r: 0.08 - (t - 5.4) * 0.05})},
    {a: 7.86, d: 0.36, f: (t) => ({p: [X.flou - 1.2 + (t - 8) * 0.9, -0.6, 8.9 - (t - 8) * 0.75], c: [X.flou, 0.35, 0.1], r: -0.06 + 0.05 * (t - 8)})},
    {a: 9.96, d: 0.9, e: Easing.bezier(0.5, 0, 0.3, 1), f: (t) => ({p: [X.pouce + k(t, 10, 11.7, -1.2, 0.5, droit), -0.5, k(t, 10.95, 11.7, 7.6, 8.6) - k(t, 11.0, 11.12, 0, 0.9)], c: [X.pouce, 0, 0.1], r: k(t, 10.9, 11.7, 0.05, -0.02, droit)})},
    {a: 11.4, d: 0.01, f: (t) => ({p: [X.pouce - 1.5, -2.9, 6.9 - (t - 11.4) * 1.2], c: [X.pouce, -0.75, 0.1], r: -0.12 + (t - 11.4) * 0.1})},
    {a: T.drop - 0.01, d: 0.01, f: (t) => { const bal = k(t, 13.2, 14, 0, -0.75, entre) + k(t, 14.4, 15.1, 0, 1.5, entre) + k(t, 15.5, 16, 0, -1.4, entre) + k(t, 16.6, 16.95, 0, 1.2, entre); return {p: [X.scene + bal * 1.8, -0.4 + 0.3 * Math.sin(t * 2), k(t, T.drop, 12.8, 5.2, 9.1)], c: [X.scene + bal * 0.3, 0.05, 1.3], r: k(t, T.drop, 12.9, 0.35, 0) - bal * 0.05}; }},
    {a: 17.06, d: 0.5, f: (t) => ({p: [X.video + k(t, 17.2, 20.9, -7.2, -5.6, droit) + k(t, 19.85, 20.25, 0, 4.4, entre), k(t, 17.2, 20.9, 5.2, 4.2, droit) - k(t, 19.85, 20.25, 0, 3.4, entre), 9.2 + k(t, 18.7, 19.05, 0, 1.2, entre) - k(t, 19.85, 20.25, 0, 1.2, entre) - k(t, 20.15, 21, 0, 1.7, droit)], c: [X.video + k(t, 19.85, 20.25, 0.1, 0, entre), k(t, 18.7, 19.05, 0.1, 0.5, entre) - k(t, 19.85, 20.25, 0, 0.4, entre), k(t, 19, 19.4, 1.3, 0.4)], r: 0.1 - (t - 17.3) * 0.05})},
    {a: 20.98, d: 0.44, f: (t) => ({p: [X.dossier + k(t, 21, 23.2, 2.8, 0, entre), k(t, 21, 23.2, -3.4, 0, entre), k(t, 21, 23.2, 11.5, 12.6, entre) - k(t, 23.25, T.tampon, 0, 1.5, droit) + k(t, T.tampon, 25.1, 0, 0.7) - k(t, 25.1, T.fin, 0, 0.5, droit)], c: [X.dossier, k(t, 22.6, 23.3, 0, -0.12), 0.3], r: k(t, 21, 23.2, 0.14, 0, entre) + k(t, 23.3, T.fin, 0, -0.03, droit)})},
  ];
  const CHOCS: [number, number][] = [[0.02, 0.1], [T.craque, 0.22], [T.pouce, 0.1], [T.drop, 0.3], [T.g, 0.05], [T.d, 0.05], [T.j1, 0.09], [T.j2, 0.09], [T.g2, 0.09], [17.5, 0.18], [17.9, 0.08], [18.22, 0.1], [18.52, 0.14], [T.presse, 0.34], [22.32, 0.08], [22.5, 0.08], [T.ferme, 0.2], [T.tampon, 0.24], ...plats.map((p) => [p.t + 0.09, 0.03] as [number, number])];
  const FLASHS = [0.0, 1.04, 1.63, 11.0, 11.4, T.drop];
  const camera = (t: number) => { let o = PLANS[0].f(t); for (const p of PLANS.slice(1)) { if (t < p.a) break; const m = k(t, p.a, p.a + p.d!, 0, 1, p.e ?? entre), q = p.f(t), L = (a: V3, b: V3) => a.map((v, i) => v + (b[i] - v) * m) as V3; o = {p: L(o.p, q.p), c: L(o.c, q.c), r: (o.r ?? 0) * (1 - m) + (q.r ?? 0) * m}; } return o; };

  const pose = (t: number) => {
    const {p, c, r = 0} = camera(t); let hx = 0, hy = 0; for (const [a, f] of CHOCS) { hx += amorti(t, a, 13, 11) * f; hy += amorti(t, a + 0.012, 10, 10) * f; }
    hx += 0.02 * Math.sin(t * 2.1) + 0.012 * Math.sin(t * 5.3); hy += 0.02 * Math.cos(t * 1.7) + 0.012 * Math.cos(t * 4.7);
    // téléphone retrouvé : il gonfle, il craque
    const gonf = t < T.craque ? k(t, 2.2, T.craque, 0, 1, Easing.in(Easing.quad)) : 0; t0.g.position.set(0, 0, 0.16); t0.g.rotation.set(0, 0, 0.05 + 0.05 * gonf * Math.sin(t * 95) + amorti(t, T.craque, 4, 5) * 0.2); t0.g.scale.setScalar(1 + gonf * 0.13 + amorti(t, T.craque, 5, 6) * 0.1); mos.offset.y = -t * k(t, 0, 3, 0.5, 2.6, droit);
    p0.forEach((q, i) => { const u = Math.max(0, t - T.craque); q.position.z = 0.02 + u * 9 * (i ? 1 : 1.4); q.position.x = (i ? 0.62 : -0.5) + u * (i ? 2 : -2.5); q.rotation.set(u * 14, u * 9, 0); q.visible = u < 0.8; });
    for (const x of eclat) { const u = t - T.craque - x.q; x.m.visible = u > 0 && t < 6; if (!x.m.visible) continue; const f = 1 - Math.exp(-u * 5), z = Math.max(0.05 + x.v * 0.25, 0.3 + (3 + x.v * 6.5) * Math.sin(Math.min(1, u / 0.75) * 3.14159)); x.m.position.set(Math.cos(x.a) * x.d * f, Math.sin(x.a) * x.d * 1.3 * f, z); const w = Math.max(0, 1 - u / 0.75); x.m.rotation.set(w * x.r * 5, w * x.r * 7, x.r + w * 3); x.m.scale.setScalar(x.s); }
    derouler(k(t, 3.95, 5.12, 0.75, LK - 0.35, entre) + amorti(t, 5.12, 3, 5) * 0.1);
    for (const x of plats) { const a = k(t, x.t - 0.12, x.t + 0.09, 1, 0, Easing.in(Easing.quad)); x.g.visible = a < 1; x.g.position.set(x.x + a * 1.2, x.y - a * 0.8, 0.05 + a * 5); x.g.rotation.set(-a * 1.1, a * 0.7, x.r + a * 1.5 + amorti(t, x.t + 0.09, 4, 8) * 0.09); x.p.visible = t > x.t + 0.05; }
    fl.rotation.z = 0.06 + k(t, 8.62, 8.84, 0, 1.571, ressort) + k(t, 9.0, 9.22, 0, 1.571, ressort) + k(t, 9.4, 9.62, 0, 1.571, ressort);
    posts.forEach((m, i) => { const a = k(t, 8.75 + i * 0.36, 8.95 + i * 0.36, 1, 0, Easing.in(Easing.quad)); m.visible = a < 1; m.position.z = 0.2 + a * 5; });
    pc.rotation.z = -0.025 + amorti(t, 11, 2, 3) * 0.03; for (const f of fils) { const a = k(t, f.a, f.b, 0, 1, f.a > 9 ? Easing.bezier(0.4, 0, 0.3, 1) : droit); f.m.visible = a > 0; f.m.geometry.setDrawRange(0, Math.floor((f.n * a) / 48) * 48); }
    [[et1, T.n1 + 0.14], [et2, T.n2 + 0.12], [et3, T.n3 + 0.12]].forEach(([g, q]) => { const o = g as THREE.Group, h = q as number, a = k(t, h - 0.16, h, 1, 0, Easing.in(Easing.quad)); o.visible = a < 1; o.position.z = 0.1 + a * 4; o.rotation.x = a * 0.8 + amorti(t, h, 5, 9) * 0.12; });
    // le tri
    for (const x of rub) { const a = k(t, x.t, x.t + 0.4, 1, 0); x.m.visible = t > x.t && t < 17.32; x.m.position.set(X.scene + x.s * (a * 16 + (t - 14.5) * 0.5), x.y, x.z); (x.m.material as THREE.MeshStandardMaterial).color.setScalar(0.62); x.m.rotation.z = x.r; }
    barre.forEach((m, i) => { const s = i ? 1 : -1, a = k(t, T.drop, T.drop + 0.16, 1, 0), u = Math.max(0, t - 12.98); m.visible = t > T.drop && u < 0.6; m.position.set(X.scene + s * (0.85 + a * 4 + u * 7), 0.1 + s * 0.061 + u * s * 1.5 - 6 * u * u, 3.1 + u * 5); m.rotation.set(u * 3, s * u * 6, 0.1 + s * u * 3); m.scale.setScalar(0.72); if (u === 0) m.position.x = X.scene + s * (0.612 + a * 4); });
    const tour = k(t, 14.12, 14.62, 0, 6.283, entre), pl = (s: number, a: number) => s * (k(t, a - 0.5, a - 0.1, 0, 1, entre) - k(t, a + 0.05, a + 0.3, 0, 1, entre));
    t1.g.position.set(X.scene, k(t, T.drop, 12.7, -4, -0.12) + 0.05 * Math.sin(t * 3), k(t, T.drop, 12.8, 5, 1.6)); t1.g.rotation.set(-0.1 + 0.05 * Math.sin(t * 2.3), k(t, T.drop, 13.0, -5.2, 0.18) + tour - 0.36 * k(t, 14.2, 14.7, 0, 1) + 0.24 * k(t, 15.4, 15.8, 0, 1) + pl(0.32, T.g) + pl(-0.32, T.d), k(t, T.drop, 13, 1.2, -0.05) + 0.1 * k(t, 14.2, 14.7, 0, 1)); t1.g.updateMatrixWorld();
    const cur = JEU.findIndex((j) => t < j.t), actif = cur < 0 ? JEU.length : cur, base = t < 14.37 ? (t < T.g ? 0 : 1) : t < T.j1 ? 1 : t < T.j2 ? 2 : 3; t1.e.material = ui[base];
    cartes.forEach((x, i) => {
      const court = i > 1, dt = court ? 0.2 : 0.42, tire = k(t, x.t - dt, x.t, 0, 1, Easing.inOut(Easing.quad)), u = t - x.t; x.g.visible = i <= actif + 1 && u < 0.75 && t > T.drop - 0.02; if (!x.g.visible) return;
      const l = new THREE.Vector3(x.s * 0.5 * tire, CARTE[1] - 0.03 * tire, CARTE[2] + (i === actif ? 0.012 + 0.12 * tire : u >= 0 ? 0.13 : 0.002)), q = new THREE.Quaternion().setFromEuler(new THREE.Euler(0, 0, -x.s * 0.16 * tire)); if (i > actif) { const s = 0.94 + 0.06 * k(t, JEU[i - 1].t - dt, JEU[i - 1].t + 0.1, 0, 1); x.g.scale.setScalar(i === actif + 1 ? s : 0.9); } else x.g.scale.setScalar(1);
      l.applyMatrix4(t1.g.matrixWorld); q.premultiply(t1.g.quaternion); x.g.position.copy(l); x.g.quaternion.copy(q);
      (x.p.material as THREE.MeshBasicMaterial).opacity = i === actif || u >= 0 ? Math.min(1, tire * 1.6) : 0; x.p.scale.setScalar(0.5 + 0.6 * tire);
      const mk = x.tp; mk.visible = u > 0.03; mk.scale.setScalar(k(t, x.t + 0.03, x.t + 0.13, 2.4, 1, Easing.in(Easing.quad))); (mk.material as THREE.MeshBasicMaterial).opacity = k(t, x.t + 0.03, x.t + 0.1, 0, 1);
      if (u > 0) { const v = u + 5.5 * u * u; if (i === 4) { const a = k(t, x.t, 17.5, 0, 1, Easing.inOut(Easing.quad)); x.g.position.lerp(new THREE.Vector3(X.video, 0, 2.7), a); x.g.position.z += Math.sin(a * 3.14) * 1.4; x.g.quaternion.slerp(new THREE.Quaternion(), a); x.g.rotateY(a * 6.283); x.g.scale.set(1 + 0.8 * a, 1 + 0.25 * a, 1); x.g.visible = t < 17.5; } else { x.g.position.x += x.s * v * 1.5; x.g.position.y += u * 1.1 - u * u * 3; x.g.position.z += u * 2.6; x.g.rotateY(x.s * u * 2.2); x.g.rotateZ(-x.s * u * 2.4); } }
    });
    // la presse
    const ec = k(t, T.presse - 0.03, T.presse + 0.05, 0, 1, droit), gonfle = 0.45 + [17.5, 17.88, 18.2, 18.5].reduce((v, a, i) => v + k(t, a, a + 0.16, 0, [0.35, 0.5, 0.6, 0.7][i], ressort), 0), ep = gonfle * (1 - ec) + 0.34 * ec + (ec >= 1 ? Math.abs(amorti(t, T.presse + 0.05, 5, 7)) * 0.25 : 0), pousse = k(t, 17.45, 17.75, 0.02, 1, ressort), peur = t > 18.4 && t < T.presse ? 0.03 * Math.sin(t * 120) : 0;
    blo.visible = t > 17.45; bl.scale.set((1 + ec * 0.08) * (1 + 0.02 * Math.sin(t * 9) * (1 - ec)), 1 + ec * 0.08, ep * pousse); blo.position.x = X.video + peur; (bl.material as THREE.Material[])[4] = t > T.presse + 0.05 ? f2 : f1;
    presse.position.set(X.video, 0, 0.02 + (t < T.presse ? k(t, 18.75, 19.02, 11, 5.4) - k(t, 19.05, T.presse, 0, 5.4 - 2.6, fuite) - 2.26 * ec : ep + k(t, T.leve, T.leve + 0.35, 0, 12, Easing.in(Easing.quad)) + 0.03 * Math.sin(t * 60) * (t < T.leve ? 1 : 0) - (ec < 1 ? 2.26 * ec - (2.6 - ep) : 0))); presse.visible = t > 18.7 && t < 20.3;
    for (const x of miettes) { const u = t - T.presse - 0.03; x.m.visible = u > 0 && u < 1.6; if (!x.m.visible) continue; const f = 1 - Math.exp(-u * 3); x.m.position.set(X.video + Math.cos(x.a) * (1.2 + x.v * f), Math.sin(x.a) * (1.2 + x.v * f), Math.max(0.03, 0.3 + x.z * u * 2 - 9 * u * u)); x.m.rotation.set(x.r * u, x.r * u * 0.7, x.r); }
    // tout rentre, on ferme
    t2.g.position.set(X.dossier, 0, 0.22); let av = 0; for (const x of rentre) { const a = k(t, x.t, x.t + 0.3, 0, 1, Easing.in(Easing.cubic)); av += a > 0.97 ? amorti(t, x.t + 0.3, 6, 12) * 0.03 : 0; x.m.visible = a < 1 && t > 19; x.f.visible = x.m.visible; const px = x.x + (X.dossier - x.x) * a, py = x.y * (1 - a), pz = 0.14 + Math.sin(a * 3.14) * 1.1 + 0.2 * a; x.m.position.set(px, py, pz); x.m.rotation.set(0, a * 2, x.r + a * 2.5); x.m.scale.setScalar(0.9 * (1 - 0.75 * a)); const A = new THREE.Vector3(X.dossier, 0, 0.28), B = new THREE.Vector3(px, py, pz + 0.04); x.f.position.copy(A).lerp(B, 0.5); x.f.scale.z = Math.max(0.01, A.distanceTo(B)); x.f.lookAt(B); }
    t2.g.scale.setScalar(1 + av); croix.forEach((m, i) => { const a = k(t, 22.2 + i * 0.18, 22.36 + i * 0.18, 1, 0, Easing.in(Easing.quad)), r = i ? -0.62 : 0.62; m.visible = a < 1 && t < 23.4; m.rotation.z = r; m.scale.x = 0.47; m.position.set(X.dossier + (i ? 1 : -1) * a * 6 * Math.cos(r), -a * 6 * Math.abs(Math.sin(r)), 0.36 + i * 0.06 + a); });
    couv.rotation.y = -k(t, 22.72, T.ferme, 3.05, 0, Easing.in(Easing.quad)) - Math.abs(amorti(t, T.ferme, 3, 8)) * 0.06; couv.visible = t > 20;
    haut.rotation.z = k(t, T.ferme, 23.6, 0, 0.244, ressort) + Math.abs(amorti(t, 24.15, 2.4, 5)) * 0.25 + (t > T.tampon ? amorti(t, T.tampon, 4, 6) * 0.2 : 0);
    classe.visible = t > T.tampon; ot.position.set(X.dossier + 0.05, -1.62, 0.55 + (t < T.tampon ? k(t, 24.3, 24.6, 11, 3.2) - k(t, 24.7, T.tampon, 0, 3.2, fuite) : k(t, T.tampon + 0.08, 25.25, 0, 12, Easing.in(Easing.quad)))); ot.rotation.z = 0.13; ot.visible = t > 24.25 && t < 25.3;
    // lumières
    const apres = t >= T.drop, dark = t > T.noir && t < T.drop, vac = 0.9 + 0.1 * Math.sin(t * 31) * Math.sin(t * 7), sus = t > 10 && t < 11;
    lampe.position.set(c[0] - 3.2 + Math.sin(t * 1.6) * 0.7, c[1] + 5.5, 9.5); lampe.target.position.set(c[0], c[1], 0); lampe.angle = apres ? 0.5 : 0.52;
    lampe.intensity = dark ? 0 : apres ? 2.5 : (t < 0.5 ? 0.5 : sus ? 0.35 : t < 3 ? 0.55 : 1.0) * vac; lampe.color.set(apres ? 0xfff0d2 : 0xffd29a); amb.intensity = dark ? 0.01 : apres ? 0.2 : 0.07; sc.environmentIntensity = dark ? 0.02 : apres ? 0.3 : 0.14;
    torche.position.set(p[0] + 0.8, p[1] - 0.8, p[2]); torche.target.position.set(c[0] + Math.sin(t * 2.6) * (t < 3 ? 0.7 : 0.35), c[1] + Math.cos(t * 2.1) * (t < 3 ? 0.9 : 0.4), 0); torche.intensity = dark ? 0 : apres ? 0 : sus ? 2.2 : 2.6;
    let fi = 0; for (const f of FLASHS) if (t >= f) fi += 9 * Math.exp(-(t - f) * (f === T.drop ? 9 : 15)); flash.position.set(p[0] + 0.5, p[1] + 0.7, p[2]); flash.target.position.set(...c); flash.intensity = fi;
    return {ouv: t > T.drop && t < 17.3 ? 0.12 : 0.055, p: [p[0] + hx, p[1] + hy, p[2]] as V3, c: [c[0] + hx * 0.6, c[1] + hy * 0.6, c[2]] as V3, r: r + hx * 0.06};
  };

  // ---- accumulation : flou de mouvement, profondeur de champ et lissage d'un coup
  const rt = new THREE.WebGLRenderTarget(W, H, {type: THREE.HalfFloatType}), acc = new THREE.WebGLRenderTarget(W, H, {type: THREE.FloatType, minFilter: THREE.NearestFilter, magFilter: THREE.NearestFilter, depthBuffer: false}); rd.getContext().getExtension('EXT_float_blend');
  const oc = new THREE.OrthographicCamera(-1, 1, 1, -1, 0, 1), vs = 'varying vec2 u;void main(){u=uv;gl_Position=vec4(position.xy,0.,1.);}';
  const add = new THREE.ShaderMaterial({vertexShader: vs, fragmentShader: 'varying vec2 u;uniform sampler2D a;uniform float n;void main(){gl_FragColor=vec4(min(texture2D(a,u).rgb,vec3(6.))/n,1.);}', uniforms: {a: {value: rt.texture}, n: {value: 1}}, blending: THREE.CustomBlending, blendSrc: THREE.OneFactor, blendDst: THREE.OneFactor, depthTest: false, depthWrite: false});
  const fin = new THREE.ShaderMaterial({vertexShader: vs, fragmentShader: `varying vec2 u;uniform sampler2D a;uniform float g;uniform float v;float h(vec2 p){return fract(sin(dot(p,vec2(12.9898,78.233))+g)*43758.5453);}void main(){vec2 d=u-.5;vec3 c=vec3(texture2D(a,u+d*.0016).r,texture2D(a,u).g,texture2D(a,u-d*.0016).b);c*=1.-v*smoothstep(.25,.95,length(d*vec2(.9,1.1))*1.45);float m=max(c.r,max(c.g,c.b));if(m>.7){float q=.7+.3*(1.-exp(-(m-.7)/.3));c*=q/m;c=mix(c,vec3(q),clamp((m-1.6)/5.,0.,1.));}c=mix(c*12.92,1.055*pow(max(c,0.),vec3(1./2.4))-.055,step(.0031308,c));c+=(h(gl_FragCoord.xy)-.5)*.035;gl_FragColor=vec4(c,1.);}`, uniforms: {a: {value: acc.texture}, g: {value: 0}, v: {value: 0.75}}, depthTest: false, depthWrite: false});
  const qs = new THREE.Scene(), qm = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), add); qm.frustumCulled = false; qs.add(qm);
  return (image: number, n: number) => {
    rd.setRenderTarget(acc); rd.setClearColor(0, 1); rd.clear(); add.uniforms.n.value = n;
    for (let i = 0; i < n; i++) {
      const t = (image + (n > 1 ? (i / n) * 0.55 : 0)) / 60, q = pose(t), ra = Math.sqrt((i + 0.5) / n) * q.ouv, an = i * 2.39996;
      cam.position.set(q.p[0] + Math.cos(an) * ra, q.p[1] + Math.sin(an) * ra, q.p[2]); cam.up.set(Math.sin(q.r), Math.cos(q.r), 0); cam.lookAt(...q.c); cam.setViewOffset(W, H, n > 1 ? ((i * 0.754877) % 1) - 0.5 : 0, n > 1 ? ((i * 0.56984) % 1) - 0.5 : 0, W, H);
      rd.setRenderTarget(rt); rd.autoClear = true; rd.render(sc, cam); rd.setRenderTarget(acc); rd.autoClear = false; qm.material = add; rd.render(qs, oc);
    }
    fin.uniforms.g.value = image % 97; fin.uniforms.v.value = image / 60 < T.drop ? 0.8 : 0.4; qm.material = fin; rd.setRenderTarget(null); rd.render(qs, oc); rd.autoClear = true; rd.getContext().finish();
  };
};

export const Enquete: React.FC<{n?: number; son?: boolean}> = ({n = 1, son = true}) => {
  const f = useCurrentFrame(), t = f / 60, ref = useRef<HTMLCanvasElement>(null), [dessine, set] = useState<null | ((f: number, n: number) => void)>(null), [h] = useState(() => delayRender('décor', {timeoutInMilliseconds: 120000}));
  useEffect(() => { charge().then((i) => set(() => monter(ref.current!, i))).catch((e) => { throw e; }); }, []);
  useLayoutEffect(() => { if (dessine) { dessine(f, n); continueRender(h); } }, [dessine, f, n, h]);
  return <AbsoluteFill style={{background: '#000'}}><canvas ref={ref} width={W} height={H} style={{width: W, height: H}} />
    {t < 3.3 && <div style={{position: 'absolute', left: 70, right: 70, top: 110, display: 'flex', justifyContent: 'space-between', fontFamily: 'Menlo, monospace', fontWeight: 700, fontSize: 40, color: '#fff', opacity: 0.85}}><span><span style={{color: '#ff3b30', opacity: Math.floor(t * 2.5) % 2 ? 0 : 1}}>●</span> REC</span><span>23:12:{String(4 + Math.floor(t)).padStart(2, '0')}:{String(f % 60).padStart(2, '0')}</span></div>}
    {son && <Audio src={staticFile('son3.wav')} />}</AbsoluteFill>;
};
