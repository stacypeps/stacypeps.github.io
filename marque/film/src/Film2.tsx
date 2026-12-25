import {Audio} from '@remotion/media';
import {CameraMotionBlur} from '@remotion/motion-blur';
import {fitText} from '@remotion/layout-utils';
import {AbsoluteFill, Easing, Img, interpolate, random, staticFile, useCurrentFrame} from 'remotion';
import {BLANC, JAUNE, NOIR, POLICE, ROUGE, Signe} from './Marque';

// Tout est en secondes, calé sur la voix (voir son2.py)
const C = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const expo = Easing.bezier(0.12, 1, 0.2, 1), entre = Easing.bezier(0.75, 0, 0.2, 1), fuite = Easing.in(Easing.cubic), ressort = Easing.bezier(0.2, 1.9, 0.4, 1);
const k = (t: number, a: number, b: number, x: number, y: number, e: (n: number) => number = expo) => interpolate(t, [a, b], [x, y], {...C, easing: e});
const useT = () => useCurrentFrame() / 60;
const SF = '-apple-system, "SF Pro Display", sans-serif';
const secousse = (t: number, a: number, force = 26) => { const u = t - a; if (u < 0 || u > 0.35) return [0, 0]; const d = Math.exp(-u * 13) * force; return [Math.sin(u * 95) * d, Math.cos(u * 78) * d]; };

const Photo: React.FC<{n: string; w: number; h?: number; r?: number; style?: React.CSSProperties; pos?: string}> = ({n, w, h = w * 1.333, r = w * 0.055, style, pos = 'center'}) => (
  <div style={{position: 'absolute', left: -w / 2, top: -h / 2, width: w, height: h, borderRadius: r, overflow: 'hidden', background: '#fff', ...style}}>
    <Img src={staticFile(n === 'Wifi' ? 'Wifi.png' : `${n}.jpg`)} style={{width: '100%', height: '100%', objectFit: 'cover', objectPosition: n === 'Wifi' ? 'top' : pos}} />
  </div>
);
/** Un mot géant : il tape, puis ne s'arrête jamais de bouger */
const Mot: React.FC<{t0: number; t1?: number; children: string; c?: string; l?: number; max?: number; y?: number; x?: number; de?: 'bas' | 'haut' | 'gauche' | 'droite' | 'zoom'; r?: number; sort?: 'gauche' | 'droite' | 'haut'; b?: string}> = ({t0, t1 = 99, children, c = NOIR, b, l = 940, max = 420, y = 960, x = 540, de = 'zoom', r = 0, sort}) => {
  const t = useT();
  if (t < t0 - 0.02 || t > t1) return null;
  const taille = Math.min(max, fitText({text: children, withinWidth: Math.min(l, 950), fontFamily: POLICE, fontWeight: '800', letterSpacing: '-0.05em'}).fontSize);
  const p = k(t, t0 - 0.02, t0 + 0.2, 1, 0), s = de === 'zoom' ? 1 + p * 1.6 : 1, d = 1 + Math.min(0.6, Math.max(0, t - t0)) * 0.08, o = sort ? k(t, t1 - 0.13, t1, 0, 1, fuite) : 0;
  const dx = (de === 'gauche' ? -1300 : de === 'droite' ? 1300 : 0) * p + (sort === 'gauche' ? -1400 : sort === 'droite' ? 1400 : 0) * o, dy = (de === 'bas' ? 700 : de === 'haut' ? -700 : 0) * p + (sort === 'haut' ? -1300 : 0) * o;
  return <div style={{position: 'absolute', left: x, top: y, whiteSpace: 'nowrap', fontFamily: POLICE, fontWeight: 800, fontSize: taille, lineHeight: 1, letterSpacing: '-0.05em', color: c, WebkitTextStroke: b ? `${taille * 0.13}px ${b}` : undefined, paintOrder: 'stroke fill', strokeLinejoin: 'round', transform: `translate(-50%,-50%) translate(${dx}px,${dy}px) rotate(${r + p * (r ? -r * 2 : 5)}deg) scale(${s * d})`}}>{children}</div>;
};
const Trois: React.FC<{children: React.ReactNode; p?: number}> = ({children, p = 1700}) => <AbsoluteFill style={{perspective: p, perspectiveOrigin: '50% 50%'}}><div style={{position: 'absolute', left: 540, top: 960, transformStyle: 'preserve-3d'}}>{children}</div></AbsoluteFill>;

// ---------- Téléphone en volume
const LT = 640, ZT = LT / 1320, HT = 2868 * ZT;
const Tel: React.FC<{tr: string; children: React.ReactNode}> = ({tr, children}) => (
  <div style={{position: 'absolute', left: 0, top: 0, transformStyle: 'preserve-3d', transform: tr}}>
    {Array.from({length: 12}, (_, i) => <div key={i} style={{position: 'absolute', left: -LT / 2 - 14, top: -HT / 2 - 14, width: LT + 28, height: HT + 28, borderRadius: 108, background: i === 11 ? '#18181a' : i % 11 === 0 ? '#4b4b50' : '#77777d', transform: `translateZ(${-60 + i * 5}px)`}} />)}
    <div style={{position: 'absolute', left: -LT / 2, top: -HT / 2, width: LT, height: HT, borderRadius: 94, background: '#000', overflow: 'hidden', transform: 'translateZ(1px)'}}>
      <div style={{position: 'absolute', width: 1320, height: 2868, transformOrigin: '0 0', transform: `scale(${ZT})`}}>{children}</div>
      <div style={{position: 'absolute', left: LT / 2 - 92, top: 17, width: 184, height: 53, borderRadius: 30, background: '#000'}} />
    </div>
  </div>
);
const Ecran: React.FC<{n: string}> = ({n}) => <Img src={staticFile(n)} style={{position: 'absolute', width: 1320, height: 2868}} />;
const Pastille: React.FC<{garde?: boolean; t?: number}> = ({garde, t = 228}) => <svg width={t} height={t} viewBox="0 0 76 76"><circle cx={38} cy={38} r={36} fill={garde ? JAUNE : ROUGE} stroke={BLANC} strokeWidth={4} />{garde ? <path d="M25 39l9 10 18-23" fill="none" stroke={NOIR} strokeWidth={6} strokeLinecap="round" strokeLinejoin="round" /> : <path d="M23 26h30M33 25v-4h10v4M27 30l2 26h18l2-26M34 34v17M42 34v17" fill="none" stroke={BLANC} strokeWidth={4} strokeLinecap="round" strokeLinejoin="round" />}</svg>;
/** L'app : l'écran `i`, la photo tirée de x points (vrais écrans, geste redessiné) */
const App: React.FC<{i: number; x: number}> = ({i, x}) => {
  const garde = x > 0, f = Math.min(1, Math.abs(x) / 430);
  const carte = (j: number, tr: string, plus?: React.ReactNode) => <div style={{position: 'absolute', left: 36, top: 408, width: 1248, height: 1802, borderRadius: 48, overflow: 'hidden', transform: tr}}><Img src={staticFile(`ui${j}.png`)} style={{position: 'absolute', left: -36, top: -408, width: 1320, height: 2868}} />{plus}</div>;
  return <><Ecran n={`ui${Math.abs(x) > 1000 ? i + 1 : i}.png`} /><div style={{position: 'absolute', left: 30, top: 395, width: 1260, height: 1825, background: '#000'}} />{carte(i + 1, `scale(${0.93 + 0.07 * Math.min(1, Math.abs(x) / 900)})`)}{Math.abs(x) < 1900 && carte(i, `translate(${x}px,${-Math.abs(x) * 0.06}px) rotate(${x / 80}deg)`, <><div style={{position: 'absolute', inset: 0, background: '#000', opacity: 0.25 * f}} /><div style={{position: 'absolute', top: 780, [garde ? 'left' : 'right']: 90, opacity: f, transform: `scale(${0.5 + 0.7 * f})`}}><Pastille garde={garde} t={270} /></div></>)}</>;
};

const VRAC = ['Ticket', 'Doigt', 'Assiette', 'Wifi', 'Floue', 'Parking', 'Poche', 'Trottoir', 'Meteo', 'Plafond', 'Mer', 'Montagne'];
// ---------- 0 à 2,11 s : le téléphone déborde
const Deborde: React.FC = () => {
  const t = useT(), gonfle = 0.87, plonge = k(t, 1.86, 2.14, 0, 1, fuite), [sx, sy] = secousse(t, gonfle, 40);
  const fond = t < 0.33 ? JAUNE : t < 0.87 ? NOIR : t < 1.17 ? ROUGE : JAUNE;
  const roule = t * 5200 % 3000;
  return (
    <AbsoluteFill style={{background: fond}}>
      <Trois>
        <div style={{transformStyle: 'preserve-3d', transform: `translate3d(${sx}px,${sy}px,${k(t, 0, 0.9, 620, 0) + plonge * 1500}px)`}}>
          <Tel tr={`translateY(${k(t, 1.1, 1.5, 0, 220, entre)}px) rotateY(${-34 + t * 26}deg) rotateX(${12 - t * 6}deg) rotateZ(${-9 + t * 5}deg) scale(${1 + 0.05 * Math.sin(t * 60) * (t < gonfle ? t : 0) + k(t, gonfle, gonfle + 0.12, 0, 0.14)})`}>
            <div style={{position: 'absolute', inset: 0, background: '#000', transform: `translateY(${-roule}px)`}}>{Array.from({length: 48}, (_, i) => <Img key={i} src={staticFile(VRAC[(i * 5 + (i / 3 | 0)) % 12] === 'Wifi' ? 'Wifi.png' : `${VRAC[(i * 5 + (i / 3 | 0)) % 12]}.jpg`)} style={{position: 'absolute', left: (i % 3) * 442, top: (i / 3 | 0) * 442, width: 436, height: 436, objectFit: 'cover'}} />)}</div>
          </Tel>
          {t > gonfle && Array.from({length: 34}, (_, i) => {
            const a = random(`a${i}`) * Math.PI * 2, v = 520 + random(`v${i}`) * 900, u = t - gonfle - random(`d${i}`) * 0.22; if (u < 0) return null;
            const e = 1 - Math.exp(-u * 4.2), z = -500 + (random(`z${i}`) * 1500 + 300) * e + u * 260;
            return <div key={i} style={{position: 'absolute', transform: `translate3d(${Math.cos(a) * v * e}px,${Math.sin(a) * v * 1.35 * e + 160 * u * u}px,${z}px) rotate(${(random(`r${i}`) - 0.5) * 80 + u * (random(`w${i}`) - 0.5) * 220}deg) rotateY(${(random(`y${i}`) - 0.5) * 120 * u}deg)`}}><Photo n={VRAC[i % 12]} w={250} style={{boxShadow: '0 20px 40px #0005'}} /></div>;
          })}
          {t > 1.62 && <div style={{position: 'absolute', transform: `translate3d(0,${k(t, 1.62, 2, 900, 0)}px,${k(t, 1.62, 2, 300, 500)}px) rotate(${k(t, 1.62, 2.1, 50, -4)}deg)`}}><Photo n="Ticket" w={440} style={{boxShadow: '0 40px 80px #0007'}} /></div>}
        </div>
      </Trois>
      <Mot t0={-0.1} t1={0.33} y={420} max={440} b={JAUNE}>Ton</Mot><Mot t0={0.33} t1={0.87} c={JAUNE} b={NOIR} y={420} l={980}>téléphone</Mot><Mot t0={0.62} t1={0.87} c={BLANC} b={NOIR} y={650} max={260}>est</Mot>
      <Mot t0={0.87} t1={1.17} c={BLANC} b={ROUGE} y={430} l={1040} max={520} r={-6}>PLEIN</Mot>
      <Mot t0={1.2} t1={2.0} y={330} max={300} b={JAUNE} de="haut">plein de</Mot><Mot t0={1.62} t1={2.05} y={620} max={470} b={JAUNE} r={-5}>quoi ?</Mot>
    </AbsoluteFill>
  );
};
// ---------- 2,11 à 6,56 s : l'inventaire
const Inventaire: React.FC = () => {
  const t = useT();
  if (t < 3.28) { // le ticket sort en rouleau, puis part
    const s = k(t, 3.12, 3.3, 0, 1, fuite), [x, y] = secousse(t, 2.48);
    return <AbsoluteFill style={{background: t < 2.48 ? BLANC : JAUNE}}><Mot t0={2.11} t1={2.48} y={330} max={280} de="haut">un vieux</Mot><Mot t0={2.48} t1={3.28} y={330} l={1000} max={460} sort="gauche">ticket</Mot>
      <div style={{position: 'absolute', left: 540 + x, top: 1010 + y, transform: `translateX(${-1500 * s}px) rotate(${k(t, 2.11, 3.1, 7, -5, Easing.linear) - 30 * s}deg) scale(${k(t, 2.11, 2.4, 1.9, 1)})`}}>
        <div style={{width: 560, marginLeft: -280, marginTop: -560, height: 1700, overflow: 'hidden'}}><div style={{transform: `translateY(${k(t, 2.11, 2.85, -1100, 0, Easing.bezier(0.3, 0, 0.3, 1))}px)`, background: 'linear-gradient(95deg,#fff,#e9e6de)', color: '#222', fontFamily: 'Menlo, monospace', fontSize: 46, lineHeight: 1.62, padding: '50px 44px 70px', boxSizing: 'border-box', height: 1330, clipPath: 'polygon(0 0,100% 0,100% 98%,95% 100%,90% 98%,85% 100%,80% 98%,75% 100%,70% 98%,65% 100%,60% 98%,55% 100%,50% 98%,45% 100%,40% 98%,35% 100%,30% 98%,25% 100%,20% 98%,15% 100%,10% 98%,5% 100%,0 98%)'}}><div style={{textAlign: 'center', fontSize: 84, fontWeight: 700}}>MERCI</div>{['PAIN 1,20', 'LAIT 1,05', 'PILES 6,90', 'BANANES 2,14', 'CHIPS 2,35', 'CAFE 4,80', 'EPONGES 1,99', 'SAC 0,15', '- -', 'TOTAL 20,58', 'CARTE 20,58', '- -', '14/02/2023 18:42'].map((q, i) => <div key={i} style={{display: 'flex', justifyContent: 'space-between', fontWeight: i === 9 ? 700 : 400}}><span>{q.split(' ')[0]}</span><span>{q.split(' ')[1]}</span></div>)}</div></div>
      </div><Mot t0={2.88} t1={3.28} c={ROUGE} b={JAUNE} y={1450} l={820} r={-9} sort="gauche">de caisse</Mot></AbsoluteFill>;
  }
  if (t < 3.75) { // le doigt vient couvrir l'objectif
    const g = k(t, 3.28, 3.5, 0, 1), w = Math.sin(t * 40) * 14;
    return <AbsoluteFill style={{background: 'linear-gradient(180deg,#a9d0f0,#e4eef2 48%,#7fa565 49%,#527443)'}}><Mot t0={3.3} t1={3.8} y={400} l={960} c={NOIR} de="haut">ton</Mot>
      <div style={{position: 'absolute', left: 60 + w, top: 1980 - 1500 * g + w, width: 1150, height: 2100, borderRadius: '46% 46% 20% 20%', background: 'radial-gradient(60% 40% at 45% 24%,#ffd0b5,#f39a78 45%,#cf5a3b 80%,#8c2a1a)', filter: 'blur(9px)', transform: `rotate(${-16 + 6 * g}deg) scale(${1 + (t - 3.28) * 0.5})`}}><svg viewBox="0 0 115 210" style={{position: 'absolute', inset: 0, opacity: 0.35}}>{Array.from({length: 11}, (_, i) => <ellipse key={i} cx={56 + i * 0.4} cy={58 + i * 2.4} rx={3.5 + i * 4.2} ry={5 + i * 5.2} fill="none" stroke="#8c2a1a" strokeWidth={1.3} />)}</svg></div>
      <Mot t0={3.48} t1={3.75} y={1120} l={1000} max={470} c={BLANC} r={-7}>doigt</Mot></AbsoluteFill>;
  }
  if (t < 5.16) { // les bulles
    const B: [string, number, number][] = [['Bonjour ! Le Wi-Fi :', 3.8, 0], ['Box-7F2A', 4.0, 0], ['x9Kq-44tR-pl0u-Zz81', 4.2, 0], ['T’es sûr ?', 4.45, 1], ['Non, le 0 c’est un O', 4.65, 0], ['…', 4.85, 1]], s = k(t, 4.96, 5.18, 0, 1, fuite);
    return <AbsoluteFill style={{background: t < 4.14 ? BLANC : t < 4.62 ? '#0A84FF' : JAUNE}}><Mot t0={3.78} t1={4.14} y={330} l={900} max={360} de="gauche">le code</Mot><Mot t0={4.14} t1={5.16} y={330} l={1000} max={460} c={t < 4.62 ? BLANC : NOIR} sort="gauche">Wi-Fi</Mot>
      <div style={{position: 'absolute', left: 90, right: 90, top: 640, transform: `translate(${-1500 * s}px,${k(t, 4.4, 5.1, 0, -120, entre)}px) rotate(${-3 + (t - 3.8) * 3 - 25 * s}deg) scale(${1 + (t - 3.75) * 0.07})`}}>{B.map(([m, a, moi]) => <div key={m} style={{display: 'flex', justifyContent: moi ? 'flex-end' : 'flex-start', height: 170}}>{t > a && <div style={{alignSelf: 'flex-start', padding: '34px 50px', borderRadius: 66, fontFamily: SF, fontSize: 68, fontWeight: 500, background: moi ? '#30D158' : t >= 4.14 && t < 4.62 ? '#fff' : '#ececef', color: moi ? '#fff' : '#111', whiteSpace: 'nowrap', transformOrigin: moi ? '100% 100%' : '0 100%', transform: `scale(${k(t, a, a + 0.2, 0.1, 1, ressort)}) rotate(${k(t, a, a + 0.2, moi ? 14 : -14, 0)}deg)`}}>{m}</div>}</div>)}</div></AbsoluteFill>;
  }
  // la poche
  const e = k(t, 5.72, 5.8, 0, 1), flash = t < 5.74 ? 0 : k(t, 5.74, 5.95, 1, 0);
  return <AbsoluteFill style={{background: '#070404'}}><Img src={staticFile('Poche.jpg')} style={{position: 'absolute', width: '100%', height: '100%', objectFit: 'cover', opacity: 0.35 + e * 0.65, transform: `scale(${1.6 - (t - 5.16) * 0.35}) rotate(${(t - 5.16) * 9}deg)`}} />
    {Array.from({length: 3}, (_, i) => <Mot key={i} t0={5.2 + i * 0.15} t1={5.74} c={BLANC} x={390 + i * 150} y={960} max={360}>.</Mot>)}
    <Mot t0={5.74} t1={6.62} c={JAUNE} y={800} max={300} de="gauche">ta</Mot><Mot t0={5.9} t1={6.62} c={JAUNE} y={1070} l={1000} r={-5}>poche ?!</Mot>
    <AbsoluteFill style={{background: '#fff', opacity: flash}} /></AbsoluteFill>;
};
const NomEclate: React.FC<{t: number; out: number; c: string; fond: string; L: string[]}> = ({t, out, c, fond, L}) => <div style={{position: 'absolute', left: 540, top: 960, zIndex: 5, whiteSpace: 'nowrap', fontFamily: POLICE, fontWeight: 800, fontSize: 232, lineHeight: 1, letterSpacing: '-0.05em', color: c, transform: `translate(-50%,-50%) translateX(${-out * 1500}px) rotate(-8deg) scale(${1 + (t - 7.5) * 0.12})`}}>{L.map((x, i) => <span key={i} style={{display: 'inline-block', WebkitTextStroke: `34px ${fond}`, paintOrder: 'stroke fill', transform: `scale(${k(t, 7.47 + i * 0.022, 7.62 + i * 0.022, 3, 1)}) rotate(${k(t, 7.47 + i * 0.022, 7.66 + i * 0.022, i % 2 ? 40 : -40, 0)}deg)`}}>{x}</span>)}</div>;
// ---------- 6,56 à 8,44 s : on arme, on lâche tout
const Lacher: React.FC = () => {
  const t = useT();
  if (t < 7.5) {
    const a = k(t, 6.6, 7.42, 0, 1, Easing.out(Easing.quad)), v = Math.sin(t * 130) * 9 * a * a;
    return <AbsoluteFill style={{background: NOIR}}><Trois><div style={{transformStyle: 'preserve-3d', transform: `translate(${v}px,${-v}px)`}}>{VRAC.map((n, i) => <div key={n} style={{position: 'absolute', transform: `translate3d(${k(t, 6.56 + i * 0.015, 6.8 + i * 0.015, 900, 0) + a * (330 + i * 7)}px,${190 - i * 4}px,${i * 7}px) rotate(${a * 17 + (random(n) - 0.5) * 12}deg)`}}><Photo n={n} w={600} /></div>)}</div></Trois>
      <Mot t0={6.8} c={JAUNE} y={430} l={760}>Allez…</Mot></AbsoluteFill>;
  }
  const u = t - 7.5, L = 'BAZARDE'.split(''), [x, y] = secousse(t, 7.5, 60), out = k(t, 8.28, 8.46, 0, 1, fuite), coul = Math.floor(u / 0.1171);
  const fond = [JAUNE, NOIR, JAUNE, ROUGE][Math.min(3, coul)] && (coul > 3 ? JAUNE : [JAUNE, NOIR, ROUGE, NOIR][coul]);
  return <AbsoluteFill style={{background: fond}}>
    <div style={{position: 'absolute', inset: 0, transform: `translate(${x - out * 1500}px,${y}px) rotate(-8deg) scale(${1 + u * 0.1})`}}>{[-2, -1, 0, 1, 2].map((r) => <div key={r} style={{position: 'absolute', left: -700, top: 960 + r * 330 - 165, whiteSpace: 'nowrap', fontFamily: POLICE, fontWeight: 800, fontSize: 330, lineHeight: 1, letterSpacing: '-0.05em', color: 'transparent', visibility: r ? 'visible' : 'hidden', WebkitTextStroke: r ? `4px ${fond === JAUNE ? NOIR : JAUNE}` : undefined, opacity: r ? k(t, 7.62, 7.75, 0, 1) : 1, transform: r ? `translateX(${(r % 2 ? -1 : 1) * (u * 900 - 300)}px)` : 'translateX(585px)'}}>BAZARDE BAZARDE BAZARDE</div>)}</div>
    <NomEclate t={t} out={out} c={fond === JAUNE ? NOIR : JAUNE} fond={fond} L={L} />
    <Trois>{Array.from({length: 30}, (_, i) => { const d = random(`q${i}`) * 0.55, p = (u - d) / (0.34 + random(`s${i}`) * 0.2); if (p < 0 || p > 1) return null; return <div key={i} style={{position: 'absolute', transform: `translate3d(${1300 - 2900 * p}px,${(random(`h${i}`) - 0.5) * 1900}px,${random(`p${i}`) * 750 - 250}px) rotate(${20 - p * (160 + random(`o${i}`) * 260)}deg)`}}><Photo n={VRAC[i % 12]} w={330} style={{boxShadow: '0 30px 50px #0005'}} /></div>; })}</Trois>
  </AbsoluteFill>;
};
// ---------- 8,44 à 12,28 s : le geste
const Bande: React.FC<{m: string; v: number; y: number; c: string}> = ({m, v, y, c}) => { const t = useT(); return <div style={{position: 'absolute', left: -1400, top: y, whiteSpace: 'nowrap', fontFamily: POLICE, fontWeight: 800, fontSize: 420, lineHeight: 1, letterSpacing: '-0.05em', color: c, transform: `translateX(${(t * v) % 1200}px)`}}>{`${m} `.repeat(8)}</div>; };
const Geste: React.FC = () => {
  const t = useT();
  if (t < 9.6) {
    const x = -(k(t, 8.72, 9.1, 0, 430, Easing.inOut(Easing.quad)) + k(t, 9.1, 9.3, 0, 1700, fuite)), z = k(t, 9.42, 9.62, 0, 1, fuite);
    return <AbsoluteFill style={{background: JAUNE}}><Bande m="gauche" v={-1500} y={250} c={NOIR} /><Bande m="gauche" v={-900} y={1330} c="#0000001f" />
      <Trois><Tel tr={`translate3d(${k(t, 8.42, 8.8, 1300, 40) + z * 200}px,${60 - (t - 8.4) * 40}px,${120 + z * 500}px) rotateY(${k(t, 8.42, 9.0, 70, 24) - (t - 8.44) * 30 - z * 60}deg) rotateX(8deg) rotateZ(${k(t, 8.42, 9, 25, 5)}deg)`}><App i={0} x={x} /></Tel>{x < -430 && <div style={{position: 'absolute', transform: `translate3d(${x * 0.62}px,${-60 + x * 0.1}px,380px) rotateY(20deg) rotate(${x / 26}deg)`}}><Photo n="Poche" w={600} /></div>}</Trois>
      <Mot t0={9.1} t1={9.6} y={1560} l={900} c={ROUGE} b={JAUNE} r={-4} sort="gauche">tu jettes</Mot></AbsoluteFill>;
  }
  if (t < 10.76) {
    const x = k(t, 9.9, 10.26, 0, 430, Easing.inOut(Easing.quad)) + k(t, 10.26, 10.46, 0, 1700, fuite), z = k(t, 10.58, 10.78, 0, 1, fuite);
    return <AbsoluteFill style={{background: NOIR}}><Bande m="droite" v={1500} y={250} c={JAUNE} /><Bande m="droite" v={900} y={1330} c="#ffd60a26" />
      <Trois><Tel tr={`translate3d(${k(t, 9.58, 9.95, -900, -40)}px,${60 - (t - 9.6) * 40}px,${120 + z * 1100}px) rotateY(${k(t, 9.58, 10.1, -75, -24) + (t - 9.6) * 30}deg) rotateX(6deg) rotateZ(${k(t, 9.58, 10.1, -25, -5)}deg)`}><App i={4} x={x} /></Tel>{x > 430 && <div style={{position: 'absolute', transform: `translate3d(${x * 0.62}px,${-60 - x * 0.1}px,380px) rotateY(-20deg) rotate(${x / 26}deg)`}}><Photo n="Mer" w={600} /></div>}</Trois>
      <Mot t0={10.28} t1={10.76} y={1560} l={940} c={BLANC} b={NOIR} r={4} sort="droite">tu gardes</Mot></AbsoluteFill>;
  }
  // gauche, gauche, gauche : une photo par temps
  const T = [10.76, 11.23, 11.7, 12.3], i = t < T[1] ? 0 : t < T[2] ? 1 : 2, a = T[i], N = ['Doigt', 'Assiette', 'Parking', 'Mer'];
  const p = k(t, a + 0.1, a + 0.34, 0, 1, Easing.in(Easing.quad)), [sx, sy] = secousse(t, a, 30);
  return <AbsoluteFill style={{background: [ROUGE, JAUNE, BLANC][i]}}><div style={{position: 'absolute', left: 540 + sx, top: 960 + sy, transform: `scale(${1.02 + (t - a) * 0.12})`}}>
    <div style={{position: 'absolute', transform: `translateX(${k(t, a + 0.1, a + 0.36, 160, 0)}px) scale(${k(t, a + 0.1, a + 0.4, 0.75, 1, ressort)})`}}><Photo n={N[i + 1]} w={880} h={1240} /></div>
    <div style={{position: 'absolute', transform: `translate(${-1500 * p}px,${-140 * p}px) rotate(${-42 * p}deg)`}}><Photo n={N[i]} w={880} h={1240} /><div style={{position: 'absolute', left: 120, top: -150, transform: `scale(${k(t, a, a + 0.16, 0, 1.25, ressort)})`}}><Pastille t={250} /></div></div></div>
    <Mot t0={a} t1={T[i + 1]} y={[330, 1600, 330][i]} l={1000} max={400} c={[BLANC, NOIR, ROUGE][i]} b={[ROUGE, JAUNE, BLANC][i]} de="droite" r={[-5, 4, -3][i]}>gauche</Mot></AbsoluteFill>;
};
// ---------- 12,28 à 14,63 s : la bonne photo
const Garde: React.FC = () => {
  const t = useT(), recul = t < 12.62 ? k(t, 12.3, 12.62, 0, -620, Easing.in(Easing.quad)) : k(t, 12.62, 13.0, -620, 0, ressort), part = k(t, 14.36, 14.66, 0, 1, fuite), z = k(t, 13.3, 13.5, 0, 1), [sx, sy] = secousse(t, 12.62, 45);
  return <AbsoluteFill style={{background: t < 12.64 ? NOIR : t < 13.38 ? ROUGE : JAUNE}}>
    <Mot t0={12.64} t1={13.38} y={330} max={440} l={1000} c={BLANC} b={ROUGE} r={-6}>Oh non</Mot><Mot t0={13.38} t1={13.94} y={300} l={960} b={JAUNE} de="haut">celle-là</Mot>
    <Trois><div style={{position: 'absolute', transform: `translate3d(${recul + sx + part * 1700}px,${70 + sy - part * 160}px,${z * 130 + (t - 12.3) * 60}px) rotate(${recul / 26 + part * 36 + Math.sin(t * 3) * 2}deg) rotateY(${Math.sin(t * 4) * 12}deg)`}}><Photo n="Mer" w={800} h={1060} style={{boxShadow: '0 60px 90px #0006'}} />
      {t > 13.95 && <div style={{position: 'absolute', left: -150, top: -150, transform: `scale(${k(t, 13.95, 14.2, 0, 1.2, ressort)}) rotate(${k(t, 13.95, 14.2, -50, 0)}deg)`}}><Pastille garde t={300} /></div>}</div></Trois>
    <Mot t0={13.94} t1={14.64} y={320} l={980} b={JAUNE} sort="droite">on la garde</Mot></AbsoluteFill>;
};
// ---------- 14,63 à 16,62 s : la vidéo maigrit (poids affichés par l'app pour cette vidéo)
const Maigrit: React.FC = () => {
  const t = useT(), m = k(t, 15.86, 16.3, 0, 1, Easing.bezier(0.6, -0.3, 0.2, 1)), gros = k(t, 14.65, 15.3, 0.72, 1.12, ressort), gel = Math.sin(t * 34) * 0.035 * (1 - m), chute = k(t, 14.63, 14.86, -1500, 0, Easing.in(Easing.quad)), [sx, sy] = secousse(t, 14.86, 55), po = Math.max(66.3, 217.2 - 150.9 * Math.max(0, m)), z = k(t, 16.45, 16.64, 0, 1, fuite);
  return <AbsoluteFill style={{background: t < 15.84 ? BLANC : NOIR}}>
    <div style={{position: 'absolute', left: 540 + sx, top: 900 + sy + chute, transform: `scale(${(gros * (1 - m) + 0.46 * m + gel) * (1 + z * 9)},${(gros * (1 - m) * 0.86 + 0.62 * m - gel) * (1 + z * 9)}) rotate(${Math.sin(t * 6) * 2.5}deg)`}}><Photo n="Mer" w={900} h={900} r={210 - m * 150} pos="50% 62%" /><svg width={220} height={220} viewBox="0 0 10 10" style={{position: 'absolute', left: -90, top: -110}}><path d="M2 1.2L9 5 2 8.8Z" fill="#fff" stroke="#fff" strokeLinejoin="round" /></svg></div>
    <Mot t0={14.68} t1={15.3} y={270} l={860} de="haut">tes vidéos</Mot><Mot t0={15.3} t1={15.84} y={270} l={1010} c={ROUGE}>trop lourdes</Mot>
    <div style={{position: 'absolute', left: 0, right: 0, top: 230, textAlign: 'center', fontFamily: POLICE, fontWeight: 800, fontSize: 210, lineHeight: 1, letterSpacing: '-0.05em', color: BLANC, opacity: t > 15.84 && z < 0.4 ? 1 : 0, transform: `scaleX(${1.12 - 0.5 * m})`}}>maigrissent</div>
    <div style={{position: 'absolute', left: 0, right: 0, top: 1420, textAlign: 'center', fontFamily: POLICE, fontWeight: 800, fontSize: 250 - 40 * m, lineHeight: 1, letterSpacing: '-0.05em', color: t < 15.84 ? NOIR : JAUNE, opacity: t > 14.86 && z < 0.4 ? 1 : 0, transform: `scale(${k(t, 14.86, 15.05, 1.8, 1) + gel})`}}>{m >= 1 ? '≈ 66' : Math.round(po)} Mo</div>
    <div style={{position: 'absolute', left: 0, right: 0, top: 1650, textAlign: 'center', fontFamily: POLICE, fontWeight: 600, fontSize: 40, color: '#8a8a90', opacity: t > 15.84 && z < 0.4 ? 1 : 0}}>vidéo de 20 s, estimation de l’app</div>
  </AbsoluteFill>;
};
// ---------- 16,62 à 18,38 s : tout rentre dans le téléphone
const Prive: React.FC = () => {
  const t = useT(), ferme = 17.86, z = k(t, 18.2, 18.4, 0, 1, fuite), b = k(t, ferme, ferme + 0.25, 0, 1, ressort), [sx, sy] = secousse(t, ferme, 34);
  return <AbsoluteFill style={{background: t < ferme ? JAUNE : NOIR}}>
    <Mot t0={16.8} t1={17.22} y={270} l={980} b={JAUNE} de="haut">tes photos</Mot><Mot t0={17.22} t1={17.64} y={270} l={940} b={JAUNE}>restent</Mot>
    <Mot t0={17.64} t1={18.36} y={270} l={1000} c={t < ferme ? NOIR : JAUNE}>sur ton iPhone</Mot>
    <Trois><div style={{transformStyle: 'preserve-3d', transform: `translate(${sx}px,${sy + 120}px) rotateY(${k(t, 16.6, 18.4, -40, 16, Easing.linear)}deg) scale(${k(t, 16.6, 17, 0.5, 0.94) * (1 - z)})`}}>
      <Tel tr="rotateX(6deg)"><Ecran n="ui4.png" /><div style={{position: 'absolute', inset: 0, background: '#000', opacity: 0.6 * Math.min(1, b)}} /></Tel>
      {Array.from({length: 26}, (_, i) => { const a = random(`m${i}`) * 6.28, d = 16.62 + random(`n${i}`) * 0.75, p = k(t, d, d + 0.45, 0, 1, Easing.in(Easing.cubic)); if (p >= 1) return null; const R = (900 + random(`k${i}`) * 500) * (1 - p), g = a + p * 3 + (t - 16.6) * 1.6; return <div key={i} style={{position: 'absolute', transform: `translate3d(${Math.cos(g) * R}px,${Math.sin(g) * R * 1.3}px,${60 + 420 * (1 - p)}px) rotate(${p * 260 + i * 40}deg) scale(${1 - 0.8 * p})`}}><Photo n={VRAC[i % 12]} w={300} /></div>; })}
      {t > ferme - 0.02 && <svg width={420} height={480} viewBox="0 0 42 48" style={{position: 'absolute', left: -210, top: -260, overflow: 'visible', transform: `translateZ(90px) scale(${b})`}}><path d={`M10 ${22 - 7 * (1 - Math.min(1, b))}V14a11 11 0 0 1 22 0v8`} fill="none" stroke={JAUNE} strokeWidth={5} strokeLinecap="round" /><rect x={2} y={21} width={38} height={26} rx={7} fill={JAUNE} /><circle cx={21} cy={32} r={3.6} fill={NOIR} /><rect x={19.4} y={33} width={3.2} height={7.5} rx={1.6} fill={NOIR} /></svg>}
    </div></Trois></AbsoluteFill>;
};
// ---------- 18,38 s à la fin : le B, qui dit la phrase avec la voix
const SYL = [18.44, 18.66, 19.24, 19.42, 19.55, 19.68, 19.92, 20.1, 20.24, 20.4];
const Fin: React.FC = () => {
  const t = useT(), bas = k(t, 18.3, 18.44, -1500, 0, Easing.in(Easing.quad)), haut = k(t, 18.42, 18.58, -1700, 0, Easing.in(Easing.quad)), [sx, sy] = secousse(t, 18.62, 40), [ux, uy] = secousse(t, 20.625, 55);
  const parle = Math.max(0, ...SYL.slice(2).map((s) => (t < s ? 0 : Math.exp(-(t - s) * 9) * Math.min(1, (t - s) * 40)))), a = t > 20.62 ? k(t, 20.62, 20.85, 0, 14, ressort) - 14 * Math.exp(-(((t - 21.25) / 0.05) ** 2)) : 2 + parle * 24 + (t < 19.2 ? k(t, 18.62, 18.9, 26, 3, ressort) : 0);
  const mots: [string, number, number][] = [['ton téléphone', 19.24, 19.9], ['va te dire', 19.9, 20.24], ['merci', 20.24, 20.62]], fin = t > 20.62;
  return <AbsoluteFill style={{background: JAUNE}}><div style={{position: 'absolute', inset: 0, transform: `translate(${sx + ux}px,${sy + uy}px) scale(${1 + (t - 18.4) * 0.018})`}}>
    <svg width={820} height={820} viewBox="0 0 1024 1024" style={{position: 'absolute', left: 130, top: 360, overflow: 'visible'}}><g transform={`translate(18,${6 + bas})`}><Signe partie="bas" /></g><g transform={`translate(18,${6 + haut}) rotate(${haut / 60} 500 300)`}><Signe partie="haut" angle={a} /></g></svg>
    {(t < 19.24 || fin) && <Mot t0={fin ? 20.62 : 18.62} y={1290} l={880} max={270}>bazarde</Mot>}
    {mots.map(([m, x, y]) => <Mot key={m} t0={x} t1={y} y={1290} l={m === 'merci' ? 700 : 940} max={300}>{m}</Mot>)}
    {fin && <div style={{position: 'absolute', left: 0, right: 0, top: 1450, textAlign: 'center', fontFamily: POLICE, fontWeight: 600, fontSize: 60, letterSpacing: '-0.02em', color: NOIR, transform: `translateY(${k(t, 20.72, 21, 90, 0)}px)`, opacity: k(t, 20.72, 20.85, 0, 1)}}>Trie tes photos d’un geste.</div>}
  </div></AbsoluteFill>;
};
const Scenes: React.FC = () => { const t = useT(); const S = t < 2.11 ? Deborde : t < 6.56 ? Inventaire : t < 8.44 ? Lacher : t < 12.28 ? Geste : t < 14.64 ? Garde : t < 16.62 ? Maigrit : t < 18.38 ? Prive : Fin; return <S />; };
export const Film2: React.FC<{flou?: number}> = ({flou = 1}) => <AbsoluteFill style={{background: NOIR}}>{flou > 1 ? <CameraMotionBlur samples={flou} shutterAngle={190}><AbsoluteFill><Scenes /></AbsoluteFill></CameraMotionBlur> : <Scenes />}<Audio src={staticFile('son2.wav')} /></AbsoluteFill>;
