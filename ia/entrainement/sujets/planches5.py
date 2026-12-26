# Sujets sans exemples publics : que rate-t-on juste sous le seuil des mots ?
src=open('../sujets/apprend.py').read().split("nm=[NM.index(k)")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',12); R=np.random.RandomState(5); norm=np.array(['/normale/' in x for x in f]); vide=V.max(1)<-50; prem=(Xv-fl).argmax(1); ks=[i for i in range(len(NM)) if not assez[i]]
Im=Image.new('RGB',(1680,13*110),'white'); d=ImageDraw.Draw(Im)
for g,i in enumerate(ks):
    x0,y0=(g%2)*840,(g//2)*110; m_=(prem==i)&(zv[:,i]>2.5)&norm&vide; q=Xv[:,i]-fl[i]; A=np.flatnonzero(m_&(q>-2)&(q<=-1)); B=np.flatnonzero(m_&(q>-1)&(q<=0))
    d.text((x0,y0+2),f'{NM[i][:15]}\n-2-1: {len(A)}\n-1 0: {len(B)}',fill='black',font=F)
    for j,h in enumerate(list(R.permutation(A)[:4])+[None]*(4-min(4,len(A)))+list(R.permutation(B)[:4])):
        if h is not None: Im.paste(ImageOps.fit(Image.open(f[h]).convert('RGB'),(88,106)),(x0+110+j*89+(8 if j>3 else 0),y0))
Im.save('../sujets/w.png')
