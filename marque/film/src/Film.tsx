import {Audio} from '@remotion/media';
import {AbsoluteFill, Easing, Img, interpolate, Sequence, staticFile, useCurrentFrame} from 'remotion';
import {BLANC, JAUNE, NOIR, POLICE, ROUGE, Signe} from './Marque';

const C = {extrapolateLeft: 'clamp', extrapolateRight: 'clamp'} as const;
const sortie = Easing.bezier(0.16, 1, 0.3, 1), depart = Easing.bezier(0.6, 0, 0.9, 0.45), rebond = Easing.bezier(0.3, 1.5, 0.5, 1);
const SF = '-apple-system, "SF Pro Display", sans-serif';

const Titre: React.FC<{children: React.ReactNode; couleur?: string; taille?: number; haut?: number}> = ({children, couleur = NOIR, taille = 132, haut = 190}) => {
  const f = useCurrentFrame();
  return <div style={{position: 'absolute', left: 80, right: 80, top: haut, fontFamily: POLICE, fontWeight: 800, fontSize: taille, lineHeight: 0.95, letterSpacing: '-0.045em', color: couleur, translate: `0px ${interpolate(f, [0, 12], [46, 0], {...C, easing: sortie})}px`, opacity: interpolate(f, [0, 5], [0, 1], C)}}>{children}</div>;
};

// ---------- 1. Les photos qu'on garde pour rien
const LANCERS: [string, number][] = [['Ticket', 90], ['Doigt', 150], ['Wifi', 195], ['Poche', 225], ['Floue', 240], ['Ticket', 249], ['Doigt', 258], ['Wifi', 270]];
const Rafale: React.FC = () => {
  const f = useCurrentFrame();
  return (
    <AbsoluteFill style={{background: JAUNE}}>
      {LANCERS.map(([n, fin], i) => {
        const debut = i ? LANCERS[i - 1][1] : -30;
        if (f < debut - 2 || f > fin + 16) return null;
        const vite = i > 3, t = interpolate(f, [fin - (vite ? 2 : 7), fin + (vite ? 10 : 14)], [0, 1], {...C, easing: depart});
        const elan = vite ? 0 : interpolate(f, [fin - 16, fin - 6], [0, 1], {...C, easing: Easing.inOut(Easing.quad)});
        const pose = i ? interpolate(f, [debut, debut + (vite ? 6 : 13)], [0, 1], {...C, easing: rebond}) : 1;
        return (
          <div key={i} style={{position: 'absolute', zIndex: 20 - i, left: 150, top: 560, width: 780, height: 1040, borderRadius: 44, overflow: 'hidden', background: '#fff', boxShadow: '0 40px 80px rgba(60,45,0,.35)', transformOrigin: '50% 130%', translate: `${elan * 34 - t * 1500}px ${-t * 90}px`, rotate: `${(i % 2 ? 2.2 : -2.2) + elan * 1.6 - t * 26}deg`, scale: `${0.9 + 0.1 * pose}`}}>
            <Img src={staticFile(n === 'Wifi' ? 'Wifi.png' : `${n}.jpg`)} style={{width: '100%', height: '100%', objectFit: 'cover', objectPosition: 'top'}} />
          </div>
        );
      })}
      {f < 90 && <div style={{position: 'absolute', left: 80, right: 80, top: 190, fontFamily: POLICE, fontWeight: 800, fontSize: 142, lineHeight: 0.93, letterSpacing: '-0.045em', color: NOIR}}>Pourquoi t’as encore ça ?</div>}
      <Sequence from={98} durationInFrames={52}><Titre taille={190} haut={240}>Et ça ?</Titre></Sequence>
      <Sequence from={157} durationInFrames={38}><Titre taille={190} haut={240}>Et ça ?</Titre></Sequence>
      <Sequence from={201} durationInFrames={24}><Titre taille={190} haut={240}>Et ça ?</Titre></Sequence>
    </AbsoluteFill>
  );
};

// ---------- 2. Le mot
const Mot: React.FC = () => {
  const f = useCurrentFrame(), s = interpolate(f, [0, 7], [1.7, 1], {...C, easing: sortie});
  return <AbsoluteFill style={{background: NOIR, alignItems: 'center', justifyContent: 'center'}}><div style={{fontFamily: POLICE, fontWeight: 800, fontSize: 236, letterSpacing: '-0.055em', color: JAUNE, scale: `${s * interpolate(f, [7, 75], [1, 1.05], C)}`, rotate: '-7deg'}}>Bazarde.</div></AbsoluteFill>;
};

// ---------- 3. L'app, avec ses vrais écrans
const L = 780, Z = L / 1320, H = 2868 * Z;
const GESTES = [45, 90, 120, 150, 210, 264]; // image où la photo part ; la 5e (index 4) va à droite
const Pastille: React.FC<{garde?: boolean; force: number}> = ({garde, force}) => (
  <div style={{position: 'absolute', [garde ? 'left' : 'right']: 80, top: 800, width: 228, opacity: force, scale: `${0.6 + 0.4 * force}`, textAlign: 'center', fontFamily: SF, fontWeight: 700, fontSize: 62, color: BLANC}}>
    <svg width={228} height={228} viewBox="0 0 76 76"><circle cx={38} cy={38} r={36} fill={garde ? JAUNE : ROUGE} stroke={BLANC} strokeWidth={4} />{garde ? <path d="M25 39l9 10 18-23" fill="none" stroke={NOIR} strokeWidth={6} strokeLinecap="round" strokeLinejoin="round" /> : <path d="M23 26h30M33 25v-4h10v4M27 30l2 26h18l2-26M34 34v17M42 34v17" fill="none" stroke={BLANC} strokeWidth={4} strokeLinecap="round" strokeLinejoin="round" />}</svg>
    <div>{garde ? 'Garder' : 'Jeter'}</div>
  </div>
);
const Telephone: React.FC<{children: React.ReactNode}> = ({children}) => (
  <div style={{width: L, height: H, borderRadius: 112, background: '#000', boxShadow: '0 0 0 14px #111, 0 0 0 17px #3a3a3c, 0 60px 110px rgba(70,50,0,.45)', position: 'relative', overflow: 'hidden'}}>
    <div style={{width: 1320, height: 2868, position: 'absolute', left: 0, top: 0, transformOrigin: '0 0', transform: `scale(${Z})`}}>{children}</div>
    <div style={{position: 'absolute', left: L / 2 - 111, top: 21, width: 222, height: 64, borderRadius: 40, background: '#000'}} />
  </div>
);
const Ecran: React.FC<{src: string}> = ({src}) => <Img src={staticFile(src)} style={{position: 'absolute', width: 1320, height: 2868}} />;
const App: React.FC = () => {
  const f = useCurrentFrame();
  const n = GESTES.filter((g) => f >= g + 6).length; // photo du dessus, une fois la précédente partie
  const entree = interpolate(f, [0, 24], [1, 0], {...C, easing: sortie}), feuille = interpolate(f, [268, 290], [1, 0], {...C, easing: sortie});
  return (
    <AbsoluteFill style={{background: JAUNE}}>
      <div style={{position: 'absolute', left: (1080 - L) / 2, top: 500, translate: `0px ${entree * 1500}px`, rotate: `${entree * 12}deg`}}>
        <Telephone>
          <Ecran src={`ui${Math.min(n, 5)}.png`} />
          {<div style={{position: 'absolute', left: 30, top: 400, width: 1260, height: 1820, background: '#000'}} />}
          {GESTES.map((g, i) => {
            if (f < (i ? GESTES[i - 1] + 6 : 0) - 14 || f > g + 20 || i > n + 1) return null;
            const droite = i === 4, sens = droite ? 1 : -1;
            const tire = interpolate(f, [g - 12, g], [0, 1], {...C, easing: Easing.inOut(Easing.quad)}), part = interpolate(f, [g, g + 12], [0, 1], {...C, easing: Easing.in(Easing.quad)});
            const x = sens * (tire * 430 + part * 1500), dessous = i ? interpolate(f, [GESTES[i - 1], GESTES[i - 1] + 10], [0.94, 1], {...C, easing: sortie}) : 1;
            return (
              <div key={i} style={{position: 'absolute', zIndex: 10 - i, left: 36, top: 408, width: 1248, height: 1802, borderRadius: 48, overflow: 'hidden', translate: `${x}px ${-Math.abs(x) * 0.05}px`, rotate: `${x / 95}deg`, scale: `${dessous}`}}>
                <Img src={staticFile(`ui${i}.png`)} style={{position: 'absolute', left: -36, top: -408, width: 1320, height: 2868}} />
                <div style={{position: 'absolute', inset: 0, background: '#000', opacity: 0.3 * tire}} />
                <Pastille garde={droite} force={tire} />
              </div>
            );
          })}
          {f >= 268 && <div style={{position: 'absolute', zIndex: 30, inset: 0, translate: `0px ${feuille * 2868}px`}}><div style={{position: 'absolute', inset: 0, clipPath: 'inset(186px 0 0 0 round 110px)'}}><Ecran src="corbeille.png" /></div></div>}
        </Telephone>
      </div>
      <Sequence from={12} durationInFrames={168}><Titre>À gauche,<br />tu jettes.</Titre></Sequence>
      <Sequence from={180} durationInFrames={90}><Titre>À droite,<br />tu gardes.</Titre></Sequence>
      <Sequence from={270}><Titre>Rien ne part<br />sans ton OK.</Titre></Sequence>
    </AbsoluteFill>
  );
};

// ---------- 4. Les vidéos : les deux poids sont ceux affichés par l'app pour cette vidéo
const Videos: React.FC = () => {
  const f = useCurrentFrame(), t = interpolate(f, [28, 62], [0, 1], {...C, easing: Easing.bezier(0.7, 0, 0.2, 1)});
  const poids = 217.2 + (66.3 - 217.2) * t, k = Math.sqrt(poids / 217.2);
  return (
    <AbsoluteFill style={{background: NOIR}}>
      <Titre couleur={BLANC}>Tes vidéos<br />maigrissent.</Titre>
      <div style={{position: 'absolute', left: 165, top: 560, width: 750, height: 800, borderRadius: 44, overflow: 'hidden', scale: `${k}`}}><Img src={staticFile('Mer.jpg')} style={{width: '100%', height: '100%', objectFit: 'cover', scale: `${1.15 + f * 0.0006}`}} /></div>
      <div style={{position: 'absolute', left: 0, right: 0, top: 1400, textAlign: 'center', fontFamily: POLICE, fontWeight: 800, fontSize: 170, letterSpacing: '-0.045em', color: t === 1 ? JAUNE : BLANC, fontVariantNumeric: 'tabular-nums'}}>{t === 1 ? '≈ ' : ''}{poids.toFixed(1).replace('.', ',')} Mo</div>
      <div style={{position: 'absolute', left: 0, right: 0, top: 1600, textAlign: 'center', fontFamily: POLICE, fontWeight: 600, fontSize: 44, color: '#9a9a9f'}}>Vidéo de 20 secondes, estimation de l’app</div>
    </AbsoluteFill>
  );
};
const Prive: React.FC = () => <AbsoluteFill style={{background: NOIR}}><Titre couleur={BLANC} taille={164} haut={640}>Tes photos<br />restent sur<br />ton iPhone.</Titre></AbsoluteFill>;

// ---------- 5. Deux photos tombent l'une sur l'autre : c'est le B
const Logo: React.FC = () => {
  const f = useCurrentFrame();
  const chute = (d: number) => interpolate(f, [d - 9, d], [-1300, 0], {...C, easing: Easing.in(Easing.quad)});
  const choc = interpolate(f, [30, 33, 42], [0, 1, 0], C), angle = interpolate(f, [30, 40, 52, 62], [0, 19, 12, 14], {...C, easing: Easing.inOut(Easing.quad)});
  return (
    <AbsoluteFill style={{background: JAUNE}}>
      <svg width={760} height={760} viewBox="0 0 1024 1024" style={{position: 'absolute', left: 160, top: 420, overflow: 'visible', translate: `0px ${choc * 14}px`}}>
        <g transform={`translate(18,${6 + chute(9)})`}><Signe partie="bas" /></g>
        <g transform={`translate(18,${6 + chute(30)})`}><Signe partie="haut" angle={angle} /></g>
      </svg>
      <div style={{position: 'absolute', left: 0, right: 0, top: 1120, textAlign: 'center', fontFamily: POLICE, color: NOIR}}>
        <div style={{fontWeight: 800, fontSize: 236, lineHeight: 1, letterSpacing: '-0.055em', opacity: interpolate(f, [34, 38], [0, 1], C), translate: `0px ${interpolate(f, [34, 50], [70, 0], {...C, easing: sortie})}px`}}>bazarde</div>
        <div style={{fontWeight: 600, fontSize: 58, letterSpacing: '-0.02em', marginTop: 26, opacity: interpolate(f, [58, 68], [0, 1], C)}}>Trie tes photos d’un geste.</div>
      </div>
    </AbsoluteFill>
  );
};

export const Film: React.FC = () => (
  <AbsoluteFill style={{background: NOIR}}>
    <Sequence durationInFrames={270}><Rafale /></Sequence>
    <Sequence from={270} durationInFrames={75}><Mot /></Sequence>
    <Sequence from={345} durationInFrames={405}><App /></Sequence>
    <Sequence from={750} durationInFrames={105}><Videos /></Sequence>
    <Sequence from={855} durationInFrames={75}><Prive /></Sequence>
    <Sequence from={930} durationInFrames={150}><Logo /></Sequence>
    <Audio src={staticFile('son.wav')} />
  </AbsoluteFill>
);
