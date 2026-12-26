import sys; sys.argv=['x']; exec(open('../sujets/titres.py').read().split("if __name__")[0])
W.pop('Moto',0);W.pop('Gâteau',0); W={k:v for k,v in W.items() if k in NM}; I=[NM.index(k) for k in W]; L=np.stack([lab[k] for k in W],1); q=np.load('../sujets/titres.npz'); E=np.stack([q[k.replace('/','_')] for k in W],1)
def r(n,M): print(f'{n:34s} rappel {(L&M).sum()/L.sum():.0%}  photos nommees {M.sum()}')
zi,Xi=z[:,I],X[:,I]; top=z.argmax(1); ab=X.argmax(1); isz=np.stack([top==i for i in I],1); isx=np.stack([ab==i for i in I],1)
r('actuel',sure[:,I])
for t0 in(2.5,3,3.5,4,4.5): r(f'z>{t0} premier en z',(zi>t0)&isz)
for t0 in(3,3.5,4): r(f'z>{t0} premier partout',(zi>t0)&isz&isx)
for t0 in(-9,-8,-7,-6): r(f'brut>{t0} premier partout',(Xi>t0)&isz&isx)
for t0 in(3,3.5,4):
  for a in(-9,-8,-7): r(f'z>{t0} brut>{a}',(zi>t0)&(Xi>a))
for a in(-2,-1,0,1): r(f'appris>{a}',E>a); r(f'appris>{a} et premier z',(E>a)&isz)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',12)
def planche(M,n):   # au hasard parmi ce que la règle ajoute
    R=np.random.RandomState(4); Im=Image.new('RGB',(1680,13*118),'white'); d=ImageDraw.Draw(Im); ks=list(W)
    for i,k in enumerate(ks[:26]):
        c=np.flatnonzero(M[:,i]&~sure[:,I[i]]); x0,y0=(i%2)*840,(i//2)*118; d.text((x0,y0+2),f'{k[:14]}\n+{len(c)}',fill='black',font=F)
        for j,g in enumerate(R.permutation(c)[:7]): Im.paste(ImageOps.fit(Image.open(f[g]).convert('RGB'),(103,114)),(x0+100+j*105,y0))
    Im.save(n)
planche((zi>3.5)&(Xi>-8),'../sujets/pz.png'); planche(E>0,'../sujets/pe.png')
