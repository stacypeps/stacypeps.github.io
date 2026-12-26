import numpy as np,json,random,torch,torch.nn as nn,torch.nn.functional as F,coremltools as ct,os
from PIL import Image,ImageOps,ImageDraw,ImageFont
from concurrent.futures import ThreadPoolExecutor
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32')
z=np.load('../cerveau/mots.npz'); G=['image','prix','etiquette','tableau','identite','ticket','document','capture','ecran','plat','gens','animal','lieu','autre']
N={'meme':'image','visuel':'image','pensebete':'etiquette','diapo':'tableau'}; k=np.array([N.get(c,c) for c in z['k']])
L=e@z['t'].T*z['s']; M=np.stack([L[:,k==g].max(1) for g in G],1); p=np.exp(M-M.max(1,keepdims=True)); p/=p.sum(1,keepdims=True)
J=json.load(open('data/base.json')); base={x:c for q in('train','val') for x,c in J[q]}; test=np.array(['/test/' in x for x in f]); brut=np.array([x.split('/')[-2] for x in f])
y=p.copy()
for i,x in enumerate(f):   # humain et professeur d'accord : on renforce, tableau et identité restent permis pour un document
    c=base.get(x,0)
    if c and not(c==2 and p[i].argmax() in(3,4,2)): y[i]=.3*p[i]; y[i][{1:5,2:6,3:7,4:8}[c]]+=.7
H='/System/Library/Fonts/Supplemental/'
def meme(x,g):
    r=random.Random(f'{g}{x}'); TX=(['QUAND TU OUVRES TON FRIGO','MOI LE LUNDI MATIN','BONJOUR BONNE JOURNEE','WHEN YOU SEE IT','JOYEUX ANNIVERSAIRE','ONE DOES NOT SIMPLY','Personne : ... Moi :'] if g else ['Quand il te dit qu il arrive','Mood du jour','BONNE FETE MAMAN','MY FACE WHEN','Le prof : ne parlez pas','CECI EST MON WEEKEND','Me after one coffee','Partage si tu es d accord','HAPPY NEW YEAR','POV tu as faim','Courage plus que 4 jours','THAT MOMENT WHEN','Bon dimanche a tous'])
    po=(['Impact.ttf','Arial Bold.ttf'] if g else ['Impact.ttf','Arial Bold.ttf','Verdana Bold.ttf','Georgia Bold.ttf','Trebuchet MS Bold.ttf','Comic Sans MS Bold.ttf']); po=[a for a in po if os.path.exists(H+a)]
    i=Image.open(x).convert('RGB'); w,h=i.size; T=lambda s:ImageFont.truetype(H+r.choice(po),max(10,int(s)))
    if r.random()<.5: b=int(h*r.uniform(.14,.3)); n=r.random()<.25; i=ImageOps.expand(i,(0,b,0,0),'black' if n else 'white'); ImageDraw.Draw(i).text((w/2,b/2),r.choice(TX),font=T(w/r.uniform(14,20)),fill='white' if n else 'black',anchor='mm')
    else:
        d=ImageDraw.Draw(i)
        for v in((.1,.9) if r.random()<.6 else (r.choice([.12,.5,.85]),)): d.text((w/2,h*v),r.choice(TX),font=T(w/r.uniform(11,18)),fill='white',stroke_width=3,stroke_fill='black',anchor='mm')
    return i.resize((256,256),Image.BILINEAR)
m=ct.models.MLModel('../cerveau/b6.mlpackage',compute_units=ct.ComputeUnit.CPU_AND_NE)
def vec(l,g):
    with ThreadPoolExecutor(4) as ex: return np.stack([m.predict({'image':i})['sens'][0] for i in ex.map(lambda x:meme(x,g),l)])
r=random.Random(5); Xm=vec(r.sample([x for x,t,b in zip(f,test,brut) if not t and b=='normale'],1500),0); Xt=vec(r.sample([x for x,t,b in zip(f,test,brut) if t and b=='normale'],200),1)
ym=np.zeros((len(Xm),len(G)),'float32'); ym[:,0]=1
X=torch.tensor(np.concatenate([e[~test],Xm])); Y=torch.tensor(np.concatenate([y[~test],ym])).float(); cl=Y.argmax(1); n=torch.bincount(cl,minlength=len(G)).float(); W=(1/n.clamp(min=50)**.35)[cl]; W/=W.mean()
mu=X.mean(0); torch.manual_seed(0)
def ap(wd):
    t=nn.Linear(768,len(G)); o=torch.optim.AdamW(t.parameters(),lr=.02,weight_decay=wd); s=torch.optim.lr_scheduler.CosineAnnealingLR(o,400)
    for _ in range(400): l=(-(Y*F.log_softmax(t((X-mu)*30),1)).sum(1)*W).mean(); o.zero_grad(); l.backward(); o.step(); s.step()
    return t,l.item()
def dit(P,nom):
    a=P.argmax(1); q=P.max(1); U=range(9)
    for th in(.6,.7,.8,.9): 
        d=test&(brut=='normale'); print(nom,th,'au hasard',int((d&(a<9)&(q>th)).sum()),'sur',int(d.sum()),{G[u]:int((d&(a==u)&(q>th)).sum()) for u in U if (d&(a==u)&(q>th)).sum()},{c:'%d/%d'%((test&(brut==c)&(a<9)&(q>th)).sum(),(test&(brut==c)).sum()) for c in('ticket','document','capture','ecran')})
dit(p,'mots seuls')
for wd in(.05,.5):
    t,l=ap(wd)
    with torch.no_grad(): g=lambda v:t((torch.tensor(v)-mu)*30).softmax(1).numpy(); P=g(e); B=g(Xt)
    dit(P,f'entraînée {wd}'); print('  mèmes jamais vus',{th:int(((B.argmax(1)==0)&(B.max(1)>th)).sum()) for th in(.6,.7,.8,.9)},'sur 200')
    np.savez(f'../cerveau/tete{wd}.npz',w=t.weight.detach().numpy()*30,b=(t.bias-(t.weight*30)@mu).detach().numpy(),g=np.array(G))
