# Les titres écrits par les photographes comme juge indépendant : quand le titre dit « dog », l'IA voit-elle un chien ?
# Puis on entraîne, pour chaque sujet, un petit modèle sur les photos déjà sûres, et on le juge sur des photos jamais vues.
import numpy as np,json,csv,re,os
R='/Users/marwaneelkarte/Desktop/TRI/tri-ios/ios/Resources/'; J=json.load(open(R+'Sujets.json')); t=np.fromfile(R+'Sujets.bin','<f2').reshape(-1,768).astype('float32'); ph=J['photos']; NM=[x['name'] for x in ph]
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([x['f'] for x in A]); p=np.concatenate([x['e'] for x in A]).astype('float32')
b=np.array([os.path.basename(x)[:-4] for x in f]); _,u=np.unique(b,return_index=True); f,p,b=f[u],p[u],b[u]; want=set(b); T={}
for s in('train','test','validation'):
    for r in csv.DictReader(l.replace('\0','') for l in open(f'data/im_{s}.csv',errors='ignore')):
        if r['ImageID'] in want: T[r['ImageID']]=(r['Title'] or '').lower()
Y=p@t.T*J['scale']+J['bias']; X=np.stack([Y[:,x['rows']].max(1) for x in ph],1); mu=np.array([x['mean'] for x in ph]); sd=np.array([x['sd'] for x in ph]); fl=np.array([x['floor'] for x in ph]); z=(X-mu)/sd
ok=((X>fl)&(z>2.5))|((X>fl-2)&(z>5)); best=np.where(ok,X,-99).max(1); sure=ok&(X>=best[:,None]-4)
W={'Chien':'dog|dogs|puppy|puppies','Chat':'cat|cats|kitten|kitty|kittens','Voiture':'car|cars|porsche|ferrari|bmw|mustang','Plage':'beach','Coucher de soleil':'sunset|sunrise','Neige':'snow|ski|skiing|snowy','Fleurs':'flower|flowers|rose|roses|tulip|tulips|orchid|daisy|bloom|blossom','Oiseau':'bird|birds|duck|ducks|gull|owl|heron|eagle','Train et métro':'train|trains|locomotive|subway|metro|tram','Avion':'airplane|plane|aircraft|boeing|airbus|airshow','Bateau':'boat|boats|ship|sailing|ferry|yacht','Église, mosquée, temple':'church|cathedral|mosque|temple|chapel|abbey','Bébé':'baby','Montagne':'mountain|mountains|mount|alps','Concert':'concert|gig','Insecte':'butterfly|bee|spider|insect|moth|dragonfly|beetle','Football et rugby':'soccer|football','Moto et scooter':'motorcycle|motorbike|harley|ducati','Vélo':'bike|bicycle|cycling','Pizza':'pizza','Dessert':'cake|cupcake|cupcakes','Lac et rivière':'lake|river|creek|waterfall|falls','Mariage':'wedding|bride','Statue':'statue|sculpture','Poisson et aquarium':'fish|aquarium|jellyfish','Cheval':'horse|horses','Basket et volley':'basketball','Graffiti':'graffiti'}
W={k:v for k,v in W.items() if k in NM or print('absent',k,[n for n in NM if n[:3]==k[:3]])}
lab={k:np.array([bool(re.search(r'\b('+v+r')\b',T.get(i,''))) for i in b]) for k,v in W.items()}
from scipy.optimize import minimize
def train(P,y,w):   # régression logistique pondérée, coefficients par descente (GPU inutile)
    l=30.; q=P*1.
    def g(v):
        s=q@v[:-1]*10+v[-1]; pr=1/(1+np.exp(-np.clip(s,-30,30))); e=w*(pr-y); return -(w*(y*np.log(pr+1e-9)+(1-y)*np.log(1-pr+1e-9))).sum()+l*.5*(v[:-1]@v[:-1]), np.append(10*(q.T@e)+l*v[:-1],e.sum())
    return minimize(g,np.zeros(P.shape[1]+1),jac=True,method='L-BFGS-B',options={'maxiter':60}).x
if __name__=='__main__':
    print(len(b),'photos, titres',sum(bool(x) for x in T.values())); rng=np.random.RandomState(0); half=rng.rand(len(b))<.5; tot=np.zeros(4); m=p.mean(0); Pc=p-m
    out={}
    for k in W:
        i=NM.index(k); y=sure[:,i]; near=~y&(z[:,i]>1.5)&(X[:,i]>fl[i]-3.5)   # « peut-être » : ni pour ni contre
        S2=np.zeros(len(b))
        for h in(half,~half):
            tr=h&~near; v=train(Pc[tr],y[tr].astype(float),np.where(y[tr],max(1,(~y[tr]).sum()/max(1,y[tr].sum())/8),1.)); S2[~h]=Pc[~h]@v[:-1]*10+v[-1]
        out[k]=S2; L=lab[k]; new=S2>0; n=L.sum(); r=[(L&y).sum(),(L&(y|new)).sum(),(new&~y).sum()]; tot+=[n,r[0],r[1],r[2]]
        print(f'{k:24s} titres {n:4d} | mots {r[0]/max(n,1):.0%} | mots+appris {r[1]/max(n,1):.0%} | en plus {r[2]} (total avant {y.sum()})',flush=True)
    print('TOTAL',tot,tot[1]/tot[0],tot[2]/tot[0]); np.savez('../sujets/titres.npz',**{k.replace('/','_'):v for k,v in out.items()})
