# Simule des gens qui trient : chacun jette certains genres de photos (avec 10 % de choix au hasard). En combien de swipes l'IA devine-t-elle ?
import numpy as np,os
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([x['f'] for x in A]); p=np.concatenate([x['e'] for x in A]).astype('float32')
b=np.array([os.path.basename(x)[:-4] for x in f]); _,u=np.unique(b,return_index=True); p=p[u]
from sklearn.cluster import KMeans
R=np.random.RandomState(0); p=p[R.permutation(len(p))[:9000]]; g=KMeans(60,n_init=1,random_state=0).fit_predict(p)   # 60 genres trouvés sans nos mots : juge indépendant
def lr(x,y,l,it=60):
    n1=y.sum(); n0=len(y)-n1; w=np.where(y>0,.5/n1,.5/n0); mu=x.mean(0); q=(x-mu)*10; K=q@q.T; a=np.zeros(len(y)); c=0.
    # descente sur les coefficients d'exemples (noyau) : 768 dimensions inutiles pour quelques centaines de choix
    L=np.linalg.eigvalsh(K).max()*w.max()/4+l; 
    v=np.zeros(x.shape[1]); vb=v.copy(); 
    for i in range(it):
        s=q@v+c; pr=1/(1+np.exp(-s)); e=w*(pr-y); v-=(q.T@e+l*v)/L; c-=e.sum()*1.
    return lambda z:1/(1+np.exp(-((z-mu)*10@v+c)))
def knn(x,y,k):
    def h(z):
        D=z@x.T; o=np.argsort(-D,1)[:,:k]; w=np.maximum(np.take_along_axis(D,o,1)-.5,1e-3)**2; return (w*y[o]).sum(1)/w.sum(1)
    return h
M={'logistique .003':lambda x,y:lr(x,y,.003),'logistique .01':lambda x,y:lr(x,y,.01),'logistique .03':lambda x,y:lr(x,y,.03),'voisines 7':lambda x,y:knn(x,y,7),'voisines 15':lambda x,y:knn(x,y,15)}
from sklearn.metrics import roc_auc_score
for n in(60,):
    for nm,F in M.items():
        r=[]
        for s in range(12):
            q=np.random.RandomState(s); bad=q.permutation(60)[:18]; y=np.isin(g,bad); i=q.permutation(len(p)); tr,te=i[:n],i[n:n+3000]; yt=np.where(q.rand(n)<.1,q.rand(n)<.5,y[tr]).astype(float)
            if yt.sum()<5: continue
            P=F(p[tr],yt)(p[te]); o=np.argsort(-P)[:200]; r.append((roc_auc_score(y[te],P),y[te][o].mean(),))
        print(n,'swipes',nm,'| ordre juste %.2f | 200 premières vraiment à jeter %.0f %%'%(np.mean([a for a,_ in r]),100*np.mean([a for _,a in r])))
print('au hasard: 0.50 | 30 %')
print('--- quand proposer')
def sc(z,x,y,self=False,k=15,m=.6):
    D=z@x.T
    if self: np.fill_diagonal(D,-1)
    o=np.argsort(-D,1)[:,:k]; d=np.take_along_axis(D,o,1); w=np.maximum(d-.5,0)**2; near=(d>m).sum(1); return (w*y[o]).sum(1)/np.maximum(w.sum(1),1e-6),near,((d>m)&(y[o]>0)).sum(1)
for part in(18,6,0):
  for n in(60,120,300,800):
    for th,mn,m in((.8,3,.65),(.9,3,.65),(.9,4,.7),(.9,3,.7)):
        r=[];on=0
        for s in range(16):
            q=np.random.RandomState(s); bad=q.permutation(60)[:part]; y=np.isin(g,bad) if part else q.rand(len(p))<.3   # part=0 : quelqu'un qui jette au hasard
            i=q.permutation(len(p)); tr,te=i[:n],i[n:n+3000]; yt=np.where(q.rand(n)<.1,q.rand(n)<.5,y[tr]).astype(float)
            a,nb,kb=sc(p[tr],p[tr],yt,True,m=m); h=(a>th)&(kb>=mn); fi=yt[h].mean() if h.sum()>=5 else 0
            if fi<.75: continue
            on+=1; a,nb,kb=sc(p[te],p[tr],yt,m=m); h=(a>th)&(kb>=mn); r.append((h.sum()/3000,y[te][h].mean() if h.sum() else np.nan))
        if r: print(f'jette {part}/60 genres, {n} swipes, seuil {th} voisines {mn} à {m}: activée {on}/16, propose {np.mean([a for a,_ in r]):.1%}, juste {np.nanmean([c for _,c in r]):.0%}')
        else: print(f'jette {part}/60, {n} swipes, {th},{mn},{m}: jamais activée')
