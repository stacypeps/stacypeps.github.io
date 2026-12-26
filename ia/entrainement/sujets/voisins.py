import numpy as np
from PIL import Image,ImageOps
src=open('../sujets/vide.py').read().split("print('sans sujet'")[0]; exec(src)
q=np.load('../sujets/nouv.npz'); K=["Vêtements","Marques","Chaussures+","Colis+","Personnes debout","Torse","Jambes","Mur","Immeubles","Électroménager","Cosmétiques","Emballages","Bouteilles","Compteur","Foule","Drapeau","Enseignes"]
F={0:-4.5,2:-4.5,4:-5.5,8:-5.5,9:-5,10:-5.5,11:-5,12:-5,14:-5,16:-5}
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([x['f'] for x in A]); p=np.concatenate([x['e'] for x in A]).astype('float32')
nm=[x['name'] for x in ph]+[K[i] for i in F]; merge={'Chaussures+':'Chaussures'}; U=sorted({merge.get(a,a) for a in nm}); col=np.array([U.index(merge.get(a,a)) for a in nm])
def lab(M,Q):   # meilleur sujet sûr, -1 sinon
    Y=M@t.T*J['scale']+J['bias']; Z=np.stack([Y[:,x['rows']].max(1) for x in ph],1); z=(Z-[x['mean'] for x in ph])/[x['sd'] for x in ph]; fl=np.array([x['floor'] for x in ph])
    ok=((Z>fl)&(z>2.5))|((Z>fl-2)&(z>5)); Z2=np.concatenate([Z,Q[:,list(F)]],1); o2=np.concatenate([ok,Q[:,list(F)]>np.array(list(F.values()))],1)
    b=np.where(o2,Z2,-99); return np.where(o2.any(1),col[b.argmax(1)],-1)
def knn(E,Y,sim=.8,mini=4,part=.6,k=15):
    out=np.full(len(E),-1)
    for s in range(0,len(E),1000):
        D=E[s:s+1000]@E.T; D[np.arange(len(D)),np.arange(s,s+len(D))]=-1; top=np.argpartition(-D,k,1)[:,:k]
        for r in range(len(D)):
            v=[Y[j] for j in top[r] if D[r,j]>sim]; y=[x for x in v if x>=0]
            if len(y)>=mini:
                c=np.bincount(y).argmax(); 
                if y.count(c)>=part*len(v): out[s+r]=c
    return out
_,un=np.unique(p.round(4),axis=0,return_index=True); un=np.sort(un); un=un[np.random.RandomState(0).permutation(len(un))[:14000]]; P=p[un]; Yp=lab(P,q['Qp'][un]); cal=Yp>=0
print('public etiquete',cal.mean().round(2))
Ph=~sh; EG=e[Ph]; Yg=lab(EG,q['Qg'][Ph]); Yg[scr[Ph]]=-2; print('toi, mots seuls',(Yg>=0).sum(),'ecrans',(Yg==-2).sum())
for sim,mini,part in((.8,4,.6),(.8,3,.5),(.77,4,.6),(.75,4,.5),(.72,4,.6)):
    a=knn(P,Yp,sim,mini,part); c=(a>=0)&cal; b=knn(EG,np.where(Yg<0,-1,Yg),sim,mini,part); print((sim,mini,part),'accord public %.2f'%(a[c]==Yp[c]).mean(),'sur',c.sum(),'| nommees en plus chez toi',((b>=0)&(Yg==-1)).sum(),'public',((a>=0)&~cal).sum())
a=knn(P,Yp,.77,4,.6); new=np.flatnonzero((a>=0)&~cal); print('tableau'); W=Image.new('RGB',(1680,1240),'white'); from PIL import ImageDraw,ImageFont; d=ImageDraw.Draw(W); ft=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',11)
for i,j in enumerate(np.random.RandomState(2).permutation(new)[:112]):
    x,y=i%14*120,i//14*155; W.paste(ImageOps.fit(Image.open(f[un[j]]).convert('RGB'),(116,136)),(x,y)); d.text((x+1,y+138),U[a[j]][:20],fill='black',font=ft)
W.save('../sujets/vois.png')
b=knn(EG,np.where(Yg<0,-1,Yg),.77,4,.6); Y=np.where((Yg==-1)&(b>=0),b,Yg); rest=np.flatnonzero(Y==-1); print('reste',len(rest))
def tas(E,sim):  # le plus entoure d'abord
    D=(E@E.T)>sim; free=np.ones(len(E),bool); out=[]
    while 1:
        c=(D&free).sum(1)*free; i=c.argmax()
        if c[i]<6: break
        g=np.flatnonzero(D[i]&free); out.append(g); free[g]=False
    return out
for s in(.72,.75,.78,.8): g=tas(EG[rest],s); print('ressemblance',s,'piles',len(g),'photos',sum(map(len,g)),'plus grandes',sorted(map(len,g),reverse=True)[:12])
