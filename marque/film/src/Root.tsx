import {AbsoluteFill, Composition} from 'remotion';
import {PHOTOS} from './Photos';
import {PHOTOS2} from './Photos2';
import {Enquete} from './Enquete';
import {Icone, JAUNE, NOIR, POLICE} from './Marque';
const Planche = () => <AbsoluteFill style={{background: '#ccc', flexDirection: 'row', flexWrap: 'wrap', gap: 20, padding: 20}}>{Object.entries(PHOTOS).map(([n, P]) => <div key={n} style={{width: 420, height: 560, position: 'relative', overflow: 'hidden'}}><div style={{width: 1536, height: 2048, position: 'absolute', transformOrigin: '0 0', transform: 'scale(.2734)'}}><P /></div></div>)}<Icone taille={420} /><Icone taille={120} /><Icone taille={60} /><div style={{background: JAUNE, color: NOIR, fontFamily: POLICE, fontWeight: 800, fontSize: 150, letterSpacing: '-0.045em', padding: '10px 30px', height: 180, lineHeight: 1}}>bazarde</div></AbsoluteFill>;
const IconeSeule: React.FC<{sombre: boolean}> = ({sombre}) => <Icone taille={1024} rond={false} fond={sombre ? NOIR : JAUNE} couleur={sombre ? JAUNE : NOIR} />;
export const RemotionRoot = () => <>
  <Composition id="Enquete" component={Enquete} defaultProps={{n: 1, son: true}} width={1080} height={1920} fps={60} durationInFrames={1596} />
  <Composition id="Planche" component={Planche} width={1800} height={1780} fps={30} durationInFrames={1} />
  <Composition id="Icone" component={IconeSeule} defaultProps={{sombre: false}} width={1024} height={1024} fps={30} durationInFrames={1} />
  {Object.entries({...PHOTOS, ...PHOTOS2}).map(([n, P]) => <Composition key={n} id={`Photo-${n}`} component={P} width={n === 'Wifi' ? 1206 : 1536} height={n === 'Wifi' ? 2622 : 2048} fps={30} durationInFrames={1} />)}
</>;
