# Bandes limites : faut-il un seuil par sujet ? À gauche note 0 à 1 (refusée aujourd'hui), à droite 1 à 2 (acceptée)
src=open('../sujets/apprend.py').read().split("nm=[NM.index(k)")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',12); R=np.random.RandomState(5); prem=E.argmax(1); norm=np.array(['/normale/' in x for x in f]); ks=[i for i in range(len(NM)) if assez[i]]
for q in range(3):
    Im=Image.new('RGB',(1680,15*110),'white'); d=ImageDraw.Draw(Im)
    for g,i in enumerate(ks[q*30:q*30+30]):
        x0,y0=(g%2)*840,(g//2)*110; A=np.flatnonzero((prem==i)&(E[:,i]>0)&(E[:,i]<=1)&(z[:,i]>2)&norm); B=np.flatnonzero((prem==i)&(E[:,i]>1)&(E[:,i]<=2)&(z[:,i]>2)&norm)
        d.text((x0,y0+2),f'{NM[i][:15]}\n0-1: {len(A)}\n1-2: {len(B)}',fill='black',font=F)
        for j,h in enumerate(list(R.permutation(A)[:4])+[None]*(4-min(4,len(A)))+list(R.permutation(B)[:4])):
            if h is not None: Im.paste(ImageOps.fit(Image.open(f[h]).convert('RGB'),(88,106)),(x0+110+j*89+(8 if j>3 else 0),y0))
    Im.save(f'../sujets/u{q}.png')
