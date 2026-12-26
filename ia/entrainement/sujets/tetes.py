# Entraîne d'un coup un petit modèle par sujet (photos publiques seulement), en partant des mots, en deux passes.
import sys; sys.argv=['x']; exec(open('../sujets/titres.py').read().split("from scipy")[0]); import torch,time
W.pop('Moto',0);W.pop('Gâteau',0); W={k:v for k,v in W.items() if k in NM}; I=[NM.index(k) for k in W]; L=np.stack([lab[k] for k in W],1)
m=p.mean(0); P=torch.tensor(p-m); n=len(NM)
T0=torch.tensor(np.stack([t[x['rows'][np.argmax([0]*len(x['rows']))]]*0+t[x['rows']].mean(0) for x in ph])); T0=T0/T0.norm(dim=1,keepdim=True)
def fit(idx,y,near,lam=30.,it=70):
    X_=P[idx]; y=torch.tensor(y[idx]).float(); k=(~torch.tensor(near[idx])).float(); pos=(y*k).sum(0); neg=((1-y)*k).sum(0); w=k*torch.where(y>0,(neg/pos.clamp(min=1)/8).clamp(min=1),torch.ones(()))
    a=T0.clone().requires_grad_(); c=torch.full((n,),-5.).requires_grad_(); o=torch.optim.LBFGS([a,c],max_iter=it,history_size=12,line_search_fn='strong_wolfe')
    def cl():
        o.zero_grad(); s=10*X_@a.T+c; l=(w*torch.nn.functional.binary_cross_entropy_with_logits(s,y,reduction='none')).sum()+.5*lam*((a-T0)**2).sum(); l.backward(); return l
    o.step(cl); return a.detach(),c.detach()
def score(v,idx=slice(None)): return (10*P[idx]@v[0].T+v[1]).numpy()
def near(y): return ~y&(z>1.5)&(X>fl-3.5)
def deux(idx,lam):
    v=fit(idx,sure,near(sure),lam); s=np.full(X.shape,-99.); s[idx]=score(v,idx); y2=sure|((s>.5)&(z>2.5)); n2=~y2&((s>-2.5)|(z>3)); return v,fit(idx,y2,n2,lam)
if __name__=='__main__':
    rng=np.random.RandomState(0); half=rng.rand(len(b))<.5
    for lam in(30.,100.):
        a=time.time(); E1=np.zeros(X.shape); E2=np.zeros(X.shape)
        for h in(half,~half):
            i,o=np.flatnonzero(h),np.flatnonzero(~h); v1,v2=deux(i,lam); E1[o]=score(v1,o); E2[o]=score(v2,o)
        print('lam',lam,round(time.time()-a),'s')
        def r(nm,M): N_=M[:,I]; print(f'  {nm:26s} rappel {(L&N_).sum()/L.sum():.0%} noms(26) {N_.sum()} photos avec sujet {M.any(1).mean():.0%}')
        r('mots',sure)
        for nm,E in(('passe1',E1),('passe2',E2)):
            for s in(1,0,-1): r(f'{nm}>{s}',E>s); r(f'{nm}>{s} et z>2',(E>s)&(z>2)); 
            r(f'{nm}>-1 z>3 ou >0 z>2',((E>-1)&(z>3))|((E>0)&(z>2)))
        np.savez(f'../sujets/E{int(lam)}.npz',E1=E1,E2=E2)
