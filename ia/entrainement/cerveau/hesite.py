# Planches des photos où l'IA hésite, pour les corriger à la main
import numpy as np
from PIL import Image,ImageOps,ImageDraw,ImageFont
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32'); h=np.load('../cerveau/tete0.05.npz')
L=e@h['w'].T+h['b']; P=np.exp(L-L.max(1,keepdims=True)); P/=P.sum(1,keepdims=True); G=list(h['g'])
seen=set()
def pl(nom,s,n=150):
    # une photo par ressemblance, pour ne pas corriger dix fois la même
    o=[]
    for j in np.argsort(-s):
        if len(o)==n or s[j]<0: break
        if j in seen or (o and (e[o]@e[j]).max()>.93): continue
        o.append(j); seen.add(j)
    W=Image.new('RGB',(15*130,-(-len(o)//15)*130)); d=ImageDraw.Draw(W); F=ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Bold.ttf',20)
    for i,j in enumerate(o):
        x,y=i%15*130,i//15*130; W.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(128,128)),(x,y)); d.text((x+3,y+2),str(i),font=F,fill='yellow',stroke_width=3,stroke_fill='black')
    W.save(f'../cerveau/h_{nom}.png'); np.save(f'../cerveau/h_{nom}.npy',np.array(o)); print(nom,len(o),round(float(s[o[-1]]),2))
c=P[:,1]+P[:,2]; pl('prix',np.where(c<.97,c,-1))
pl('image',np.where((P[:,0]<.85)&(P[:,0]>.12),P[:,0],-1))
