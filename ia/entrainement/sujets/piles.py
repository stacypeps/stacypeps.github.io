src=open('../sujets/voisins.py').read().split("for sim,mini,part")[0]; exec(src)
from collections import Counter
from PIL import ImageDraw,ImageFont
import re
s0=open('../sujets/voisins.py').read(); i=s0.index('def tas'); j=s0.index('for s in(.72'); exec(s0[i:j])
n0=open('../sujets/nouveaux.py').read(); 
import torch,open_clip
exec(n0[n0.index('N={'):n0.index('torch.set_grad')]); torch.set_grad_enabled(False)
m,_=open_clip.create_model_from_pretrained('hf-hub:timm/ViT-B-16-SigLIP2-256'); tk=open_clip.get_tokenizer('hf-hub:timm/ViT-B-16-SigLIP2-256'); m.eval()
Pq=[(a,x) for a,b in N.items() for x in b.split(';')]; T=m.encode_text(tk([x for _,x in Pq]),normalize=True).numpy(); KK=list(N); who=np.array([KK.index(a) for a,_ in Pq])
mu=np.array([x['mean'] for x in ph]+[q['Qp'][:,i].mean() for i in F]); sd=np.array([x['sd'] for x in ph]+[q['Qp'][:,i].std() for i in F])
def nom(E,g):   # note moyenne de la pile avec chaque sujet
    M=E[g]; Y=M@t.T*J['scale']+J['bias']; Z=np.stack([Y[:,x['rows']].max(1) for x in ph],1); X2=M@T.T*J['scale']+J['bias']; Z2=np.stack([X2[:,who==i].max(1) for i in F],1); a=np.concatenate([Z,Z2],1).mean(0); z=(a-mu)/sd; b=a.argmax(); return U[col[b]],a[b],z[b]
def tout(E,Y):
    b=knn(E,np.where(Y<0,-1,Y),.77,4,.6); Y=np.where((Y==-1)&(b>=0),b,Y); r=np.flatnonzero(Y==-1); return Y,[r[g] for g in tas(E[r],.78)]
Yg2,G=tout(EG,Yg); o=[(len(g),)+nom(EG,g) for g in G]; print([(a,b,round(float(c),1),round(float(d),1)) for a,b,c,d in o][:50])
for lim in(-6,-6.5,-7,-7.5): print(lim,'photos nommees par pile',sum(a for a,_,c,z in o if c>lim and z>2.5),'sur',sum(a for a,*_ in o))
P=P[:9000]; Yp=Yp[:9000]; Yp2,H=tout(P,Yp); W=Image.new('RGB',(1500,1500),'white'); d=ImageDraw.Draw(W); ft=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',13); H=sorted(H,key=lambda g:-nom(P,g)[1])
for i,g in enumerate(H[:48]):
    a,c,z=nom(P,g); x,y=i%3*500,i//3*93; d.text((x,y+3),f'{a[:15]}\n{len(g)}\n{c:.1f} z{z:.1f}',fill='black',font=ft)
    for k,j in enumerate(g[:5]): W.paste(ImageOps.fit(Image.open(f[un[j]]).convert('RGB'),(76,88)),(x+108+k*78,y))
W.save('../sujets/piles.png')
