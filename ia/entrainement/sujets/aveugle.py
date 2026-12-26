# Examen à l'aveugle : premier mot de l'ancienne et de la nouvelle, mélangés, sur des photos jamais corrigées
src=open('../sujets/sur.py').read().split("if __name__")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',16); r=np.random.RandomState(9); ex=[at[x] for x in json.load(open('../sujets/examen3.json'))]
dif=np.flatnonzero((o0[:,0]!=o1[:,0])&np.array(['/normale/' in x for x in f])&~M&(np.maximum(S0.max(1),S1.max(1))>-3)); dif=np.array([i for i in r.permutation(dif) if i not in set(ex)][:80])
def pl(ix,nom,dep):
    out=[]; W_=Image.new('RGB',(8*200,5*240),'white'); d=ImageDraw.Draw(W_)
    for q,i in enumerate(ix):
        x,y=q%8*200,q//8*240; W_.paste(ImageOps.contain(Image.open(f[i]).convert('RGB'),(196,200)),(x,y)); g=r.rand()<.5; u,v=(o0[i,0],o1[i,0]) if g else (o1[i,0],o0[i,0])
        d.text((x+2,y+201),f'{dep+q} {NM[u][:21]}',fill='black',font=F); 
        if u!=v: d.text((x+2,y+219),f'   B {NM[v][:18]}',fill='#b00',font=F)
        out.append([int(i),bool(g)])
    W_.save(nom,quality=88); return out
cle=[]
for k in range(4): cle+=pl(ex[k*40:k*40+40],f'../sujets/x{k}.jpg',k*40+1)
for k in range(2): cle+=pl(dif[k*40:k*40+40],f'../sujets/x{4+k}.jpg',161+k*40)
json.dump(cle,open('../sujets/cle.json','w')); np.savez('../sujets/sur.npz',E0=E0,E1=E1,M=M,bon=bon,mal=mal,idx=idx)
