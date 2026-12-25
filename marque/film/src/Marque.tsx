import {loadFont} from '@remotion/google-fonts/BricolageGrotesque';
export const {fontFamily: POLICE} = loadFont('normal', {weights: ['800', '600'], subsets: ['latin', 'latin-ext'], ignoreTooManyRequestsWarning: true});
export const JAUNE = '#FFD60A', NOIR = '#111111', ROUGE = '#FF3B30', BLANC = '#FFFFFF';
// Une photo : à gauche deux petits coins, à droite un grand arrondi. Deux photos posées l'une sur l'autre font un B.
const photo = (w: number, h: number, s = 30) => `M${s},0H${w - h / 2}A${h / 2},${h / 2} 0 0 1 ${w - h / 2},${h}H${s}A${s},${s} 0 0 1 0,${h - s}V${s}A${s},${s} 0 0 1 ${s},0Z`;
/** Le signe. `angle` : ouverture du couvercle, 0 = fermé, 14 = au repos. Repère 1024 x 1024. */
export const Signe: React.FC<{angle?: number; couleur?: string; partie?: 'haut' | 'bas'}> = ({angle = 14, couleur = NOIR, partie}) => (
  <g>
    {partie !== 'haut' && <path transform="translate(236,531)" d={photo(560, 316)} fill={couleur} />}
    {partie !== 'bas' && <path transform={`translate(236,511) rotate(${-angle}) translate(0,-306)`} d={photo(500, 306)} fill={couleur} />}
  </g>
);
export const Icone: React.FC<{taille: number; angle?: number; fond?: string; couleur?: string; rond?: boolean}> = ({taille, angle, fond = JAUNE, couleur, rond = true}) => (
  <svg width={taille} height={taille} viewBox="0 0 1024 1024" style={{background: fond, borderRadius: rond ? taille * 0.225 : 0, display: 'block'}}>
    <g transform="translate(18,6)"><Signe angle={angle} couleur={couleur} /></g>
  </svg>
);
