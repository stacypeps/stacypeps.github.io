# Réentraîne avec les corrections du maître, puis apprend à l'IA quand elle a raison (certitude), jugé sur des moitiés jamais vues
src=open('../sujets/apprend.py').read().split("half=np.random")[0]; exec(src); exec(open('../sujets/corrige.py').read())
half=np.random.RandomState(0).rand(len(b))<.5
def ordre(E): 
    S=np.where(z>1,E,-99.); S=np.maximum(S,np.where((X>fl-3)&(z>1.5),1+X-fl,-99.)); o=np.argsort(-S,1); return S,o
def croise(P1):
    E=np.zeros(X.shape)
    for h in(half,~half): E[~h]=score(P1(np.flatnonzero(h)),np.flatnonzero(~h))
    return E+dec
E0=croise(lambda i:deux(i,30.)[1]); S0,o0=ordre(E0); at={str(x):i for i,x in enumerate(f)}; idx=np.array([at[x] for x in liste]); mot=o0[idx,0].copy()
assert all(k<400 for k in faux); print('faux',len(faux),'doutes',len(doute))
M=np.zeros(len(b),bool); bon=np.zeros(X.shape,bool); mal=np.zeros(X.shape,bool)
for k,i in enumerate(idx):
    if k in doute: continue
    M[i]=True
    if k in faux:
        mal[i,mot[k]]=True
        if faux[k]: bon[i,NM.index(faux[k])]=True
    else: bon[i,mot[k]]=True
def fit2(ix,y,near_,lam,PO,it=70):
    X_=P[ix]; y=y[ix]&~mal[ix]|bon[ix]; nr=near_[ix]&~bon[ix]&~mal[ix]; y=torch.tensor(y).float(); k=(~torch.tensor(nr)).float(); pos=(y*k).sum(0); neg=((1-y)*k).sum(0); w=k*torch.where(y>0,(neg/pos.clamp(min=1)/8).clamp(min=1),torch.ones(()))
    w=w*torch.where(torch.tensor(bon[ix]|mal[ix]),PO,1.); a=T0.clone().requires_grad_(); c=torch.full((n,),-5.).requires_grad_(); o=torch.optim.LBFGS([a,c],max_iter=it,history_size=12,line_search_fn='strong_wolfe')
    def cl():
        o.zero_grad(); s=10*X_@a.T+c; l=(w*torch.nn.functional.binary_cross_entropy_with_logits(s,y,reduction='none')).sum()+.5*lam*((a-T0)**2).sum(); l.backward(); return l
    o.step(cl); return a.detach(),c.detach()
def deux2(ix,PO=6.,lam=30.):
    v=fit2(ix,sure,near(sure),lam,PO); s=np.full(X.shape,-99.); s[ix]=score(v,ix); y2=sure|((s>.5)&(z>2.5)); n2=~y2&((s>-2.5)|(z>3)); return fit2(ix,y2,n2,lam,PO)
E1=croise(deux2); S1,o1=ordre(E1)
if __name__=='__main__':
    ok0=np.array([k not in faux for k in range(400)]); k_=np.array([k not in doute for k in range(400)])
    j1=np.array([bon[i,o1[i,0]] for i in idx]); part=np.array([bon[i].any() for i in idx]); print('premier mot juste avant',ok0[k_].mean(),'apres (croisé)',j1[k_].mean(), 'avec un bon mot connu',part[k_].mean())
    np.savez('../sujets/sur.npz',E0=E0,E1=E1,M=M,bon=bon,mal=mal,idx=idx,k_=k_)
    # exam : premier mot avant / après
    print('mots changés sur les photos normales',(o0[:,0]!=o1[:,0])[np.array(['/normale/' in x for x in f])].mean())
