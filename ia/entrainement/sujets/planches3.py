import sys; exec(open('../sujets/tetes.py').read().split("if __name__")[0]); from PIL import Image,ImageOps,ImageDraw,ImageFont
E=np.load('../sujets/E30.npz')['E2']; F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',12); R=np.random.RandomState(1); prem=E.argmax(1)
for q in range(3):
    Im=Image.new('RGB',(1680,17*96),'white'); d=ImageDraw.Draw(Im)
    for i in range(q*34,min(n,q*34+34)):
        g=i-q*34; x0,y0=(g%2)*840,(g//2)*96; c=np.flatnonzero((E[:,i]>1)&(prem==i)); k=c[E[c,i]<2]; a=list(R.permutation(k)[:5])+list(R.permutation(c[E[c,i]>=2])[:4])
        d.text((x0,y0+2),f'{NM[i][:16]}\nsur {sure[:,i].sum()}\n{len(c)}\n1-2: {len(k)}',fill='black',font=F)
        for j,h in enumerate(a): Im.paste(ImageOps.fit(Image.open(f[h]).convert('RGB'),(79,92)),(x0+112+j*80+(6 if j>4 else 0),y0))
    Im.save(f'../sujets/t{q}.png')
