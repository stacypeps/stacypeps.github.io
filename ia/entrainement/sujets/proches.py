import numpy as np,json
from PIL import Image,ImageOps
g=[np.load(f'../sujets/g{i}.npz') for i in(0,1)]; n=np.concatenate([x['n'] for x in g]); e=np.concatenate([x['e'] for x in g]).astype('float32'); L={r['n']:r for r in json.load(open('../galerie/liste.json'))}
sh=np.array([L[i]['shot'] for i in n]); A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([x['f'] for x in A]); p=np.concatenate([x['e'] for x in A]).astype('float32')
r=np.random.RandomState(0); k=r.choice(np.flatnonzero(~sh),600,False); D=e[k]@e[~sh].T; ks=r.choice(np.flatnonzero(sh),600,False); Ds=e[ks]@e[sh].T; q=r.choice(len(p),600,False); Dp=p[q]@p.T
for t in(.7,.75,.8,.85,.9): print(t,'voisines medianes, part avec au moins 5 | photos',np.median((D>t).sum(1)-1),((D>t).sum(1)>5).mean().round(2),'captures',np.median((Ds>t).sum(1)-1),((Ds>t).sum(1)>5).mean().round(2),'public',np.median((Dp>t).sum(1)-1),((Dp>t).sum(1)>5).mean().round(2))
W=Image.new('RGB',(1680,1440),'white'); y=0
for i in range(600):
    o=np.argsort(-Dp[i]); s=Dp[i][o]; w=[o[0]]+[o[j] for j in range(len(o)) if s[j]<.9 and s[j]>.8][:5]+[o[j] for j in range(len(o)) if s[j]<.8 and s[j]>.75][:8]
    if len(w)<14: continue
    for x,j in enumerate(w): W.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(116,116)),(x*120+(6 if x>5 else 0),y*120))
    y+=1
    if y==12: break
W.save('../sujets/pro.png')
