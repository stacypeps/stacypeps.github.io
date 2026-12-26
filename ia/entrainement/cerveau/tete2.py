# Dernière couche, deuxième version : professeur + mèmes fabriqués + corrections à la main ; 17 familles
import sys,json,random,numpy as np,torch,torch.nn as nn,torch.nn.functional as F,os
sys.path.insert(0,'../cerveau'); import main as M
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32')
z=np.load('../cerveau/mots.npz'); G=['image','prix','etiquette','tableau','identite','ticket','document','capture','ecran','plat','gens','animal','lieu','autre','vehicule','plante','dessin']
N={'meme':'image','visuel':'image','pensebete':'etiquette','diapo':'tableau'}
S={'a photo of a car':'vehicule','a photo of a truck':'vehicule','a photo of a bus':'vehicule','a photo of a train':'vehicule','a photo of an airplane':'vehicule','a photo of a flower':'plante','a photo of a plant':'plante','a painting or drawing':'dessin','a 3D render or illustration':'dessin','a comic book page':'dessin'}
k=np.array([S.get(p,N.get(c,c)) for c,p in zip(z['k'],z['p'])]); L=e@z['t'].T*z['s']; Q=np.stack([L[:,k==g].max(1) for g in G],1); p=np.exp(Q-Q.max(1,keepdims=True)); p/=p.sum(1,keepdims=True)
J=json.load(open('data/base.json')); base={x:c for q in('train','val') for x,c in J[q]}; test=np.array(['/test/' in x for x in f]); brut=np.array([x.split('/')[-2] for x in f]); I={g:i for i,g in enumerate(G)}
y=p.copy()
for i,x in enumerate(f):
    c=base.get(x,0)
    if c and not(c==2 and G[p[i].argmax()] in('tableau','identite','etiquette')): y[i]=.3*p[i]; y[i][{1:5,2:6,3:7,4:8}[c]]+=.7
O=M.lire(); garde={j for j in O if test[j] or j%4==0}; w=np.ones(len(f),'float32')
for j,g in O.items(): y[j]=.1*p[j]; y[j][I[g]]+=.9; w[j]=5
# les presque-copies d'une photo gardée pour l'examen ne servent pas non plus à l'entraînement
hors=test.copy()
for j in garde: hors|=(e@e[j])>.93
if not os.path.exists('../cerveau/memes.npz'):
    import types; src=open('../cerveau/tete.py').read(); a=src.index("H='/System"); b=src.index('ym=np.zeros'); ns={**globals()}; exec("from PIL import Image,ImageOps,ImageDraw,ImageFont\nimport coremltools as ct\nfrom concurrent.futures import ThreadPoolExecutor\n"+src[a:b],ns); np.savez('../cerveau/memes.npz',a=ns['Xm'],b=ns['Xt'])
m=np.load('../cerveau/memes.npz'); Xm,Xt=m['a'],m['b']; ym=np.zeros((len(Xm),len(G)),'float32'); ym[:,0]=1
X=torch.tensor(np.concatenate([e[~hors],Xm])); Y=torch.tensor(np.concatenate([y[~hors],ym])).float(); cl=Y.argmax(1); n=torch.bincount(cl,minlength=len(G)).float(); W=(1/n.clamp(min=50)**.35)[cl]*torch.tensor(np.concatenate([w[~hors],np.ones(len(Xm),'float32')])); W/=W.mean()
mu=X.mean(0); torch.manual_seed(0); t=nn.Linear(768,len(G)); o=torch.optim.AdamW(t.parameters(),lr=.02,weight_decay=.05); s=torch.optim.lr_scheduler.CosineAnnealingLR(o,400)
for _ in range(400): l=(-(Y*F.log_softmax(t((X-mu)*30),1)).sum(1)*W).mean(); o.zero_grad(); l.backward(); o.step(); s.step()
wt=t.weight.detach().numpy()*30; bt=(t.bias-(t.weight*30)@mu).detach().numpy(); np.savez('../cerveau/tete2.npz',w=wt,b=bt,g=np.array(G))
def sm(a): a=np.exp(a-a.max(1,keepdims=True)); return a/a.sum(1,keepdims=True)
h=np.load('../cerveau/tete0.05.npz'); vieux=sm(e@h['w'].T+h['b']); neuf=sm(e@wt.T+bt); np.save('../cerveau/neuf.npy',neuf.astype('float16'))
P14=['prix','etiquette','tableau','ticket','document','capture','ecran']
def regle(P,g,label=.6):   # même règle que l'app
    ix={a:i for i,a in enumerate(g)}; info=P[:,[ix[a] for a in P14]]; r=np.array(['']*len(P),dtype=object)
    for a in ('image','plat','gens','animal','lieu','vehicule','plante','dessin'):
        if a in ix: r[P[:,ix[a]]>.7]=a
    u=(info.sum(1)>.8)|(info[:,:2].sum(1)>label); r[u]=np.array(P14,dtype=object)[info.argmax(1)][u]; r[P[:,ix['identite']]>.15]='identite'; return r
print('corrigées',len(O),'gardées pour l examen',len(garde)); E=sorted(garde); V=np.array([O[j] for j in E])
UT=set(P14)|{'image'}
for nom,P,g in(('avant',vieux,list(h['g'])),('après',neuf,G)):
    r=regle(P,g); a=r[E]; ng=lambda v:'note' if v in('prix','etiquette') else v; a2=np.array([ng(v) for v in a]); V2=np.array([ng(v) for v in V]); R=test&(brut=='normale')
    print(nom,'tout juste',int((a2==V2).sum()),'/',len(V2),'| sujets montrés à tort en papier/mème',int((np.isin(a2,['note','tableau','ticket','document','capture','ecran','image'])&~np.isin(V2,['note','tableau','ticket','document','capture','ecran','image'])).sum()),{c:f'juste {((a2==c)&(V2==c)).sum()}/{(a2==c).sum()}, trouvé {((a2==c)&(V2==c)).sum()}/{(V2==c).sum()}' for c in('note','image','tableau','document')},'au hasard',int(np.isin(r[R],list(UT)).sum()),'/',int(R.sum()),{c:'%d/%d'%(np.isin(r[test&(brut==c)],list(UT)).sum(),(test&(brut==c)).sum()) for c in('ticket','document','capture','ecran')})
x=sm(Xt@wt.T+bt); print('mèmes jamais vus',int(((x.argmax(1)==0)&(x.max(1)>.7)).sum()),'/200; répartition',{g:int((regle(neuf,G)==g).sum()) for g in G})
