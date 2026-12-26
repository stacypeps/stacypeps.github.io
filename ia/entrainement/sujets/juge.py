# Planches numérotées de photos publiques jamais vues à l'entraînement, avec le mot donné par l'IA : un autre juge dit ce qui est faux
import numpy as np,json
src=open('../sujets/apprend.py').read().split("nm=[NM.index(k)")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',19); r=np.random.RandomState(77); hi=V.max(1); w=V.argmax(1); norm=np.array(['/normale/' in x for x in f])
a=np.flatnonzero((hi>-50)&norm); c=r.permutation(a)[:120]; d0=r.permutation(np.flatnonzero((hi<-50)&norm))[:60]; json.dump({'nommees':[[str(f[i]),NM[w[i]]] for i in c],'sans':[str(f[i]) for i in d0]},open('../sujets/juge.json','w'),ensure_ascii=False)
def pl(idx,n,dep,mots):
    W_=Image.new('RGB',(8*200,5*232),'white'); d=ImageDraw.Draw(W_)
    for q,i in enumerate(idx):
        x,y=q%8*200,q//8*232; W_.paste(ImageOps.contain(Image.open(f[i]).convert('RGB'),(196,200)),(x,y)); d.text((x+2,y+204),f'{dep+q}. '+(NM[w[i]][:16] if mots else ''),fill='black',font=F)
    W_.save(n,quality=90)
for k in range(3): pl(c[k*40:k*40+40],f'../sujets/juge{k+1}.jpg',k*40+1,True)
pl(d0[:40],'../sujets/juge4.jpg',121,False); print(len(a),'nommees sur',norm.sum())
