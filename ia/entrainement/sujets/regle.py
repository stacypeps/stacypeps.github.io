import numpy as np,json,random
from collections import Counter
from PIL import Image,ImageOps,ImageDraw,ImageFont
m=np.load('../sujets/mots.npz'); a=m['a']; U=list(dict.fromkeys(a)); g=dict(zip(a,m['g'])); PH=np.array([g[u]=='photo' for u in U])
def logits(e): L=e@m['t'].T*m['s']+m['b']; return np.stack([L[:,a==u].max(1) for u in U],1)
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([x['f'] for x in A]); pub=logits(np.concatenate([x['e'] for x in A]).astype('float32'))
G=[np.load(f'../sujets/g{k}.npz') for k in(0,1)]; n=np.concatenate([x['n'] for x in G]); C=logits(np.concatenate([x['e'] for x in G]).astype('float32')); R={r['n']:r for r in json.load(open('../galerie/liste.json'))}; shot=np.array([R[i]['shot'] for i in n])
def note(C,M,mu,sd):   # chaque sujet comparé à lui-même sur un fond de photos ordinaires
    return (C[:,M]-mu[M])/sd[M]
ordi=np.array([x.split('/')[-2]=='normale' for x in f]); mu,sd=pub[ordi].mean(0),pub[ordi].std(0)
Z=note(pub,PH,mu,sd); Zu=note(C[~shot],PH,mu,sd); N=[u for u,p in zip(U,PH) if p]
for s in(2.5,3,3.5,4): print(s,'public avec un sujet',(Z.max(1)>s).mean().round(3),'toi',(Zu.max(1)>s).mean().round(3))
if __name__=='__main__':
    s=3.; best=Z.argmax(1); mx=Z.max(1); rnd=random.Random(3); lig=[]
    Zt=Image.new('RGB',(1890,63*0+1)); per=[]
    for i,u in enumerate(N):
        k=[j for j in np.flatnonzero((best==i)&(mx>s)&(mx<4.2)&ordi)]; per.append((u,len(np.flatnonzero((best==i)&(mx>s))),rnd.sample(k,min(6,len(k))) ))
    F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',13)
    for b in range(0,len(per),40):
        W=Image.new('RGB',(1800,1500),'white'); d=ImageDraw.Draw(W)
        for q,(u,c,js) in enumerate(per[b:b+40]):
            x0,y0=(q%4)*450,(q//4)*150; d.text((x0+3,y0+1),f'{u} ({c})',fill='black',font=F)
            for r,j in enumerate(js): W.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(73,130)),(x0+r*74,y0+17))
        W.save(f'../sujets/pl{b//40}.png')
    print(Counter(N[i] for i,v in zip(Zu.argmax(1),Zu.max(1)) if v>s).most_common(70))
