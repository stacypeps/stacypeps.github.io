import sys; src=open('../cerveau/tete2.py').read(); exec(src[:src.index('mu=X.mean(0)')]); exec(src[src.index('def sm'):src.index("h=np.load")]); exec(src[src.index("P14="):src.index("print('corrigées'")])
B=set(P14)|{'image'}; E=sorted(garde); V=np.array([O[j] for j in E]); ng=np.vectorize(lambda v:'note' if v in('prix','etiquette') else v or 'autre'); R=test&(brut=='normale'); mu=X.mean(0); base_w=torch.tensor(np.concatenate([w[~hors],np.ones(len(Xm),'float32')])); fam=(1/n.clamp(min=50)**.35)[cl]
for nom,poids,cach in(('couche simple x5',5,0),('x15',15,0),('x40',40,0),('avec couche en plus x5',5,192),('en plus x15',15,192)):
    W=fam*torch.where(base_w>1,float(poids),1.); W/=W.mean(); torch.manual_seed(0)
    t=nn.Sequential(nn.Linear(768,cach),nn.GELU(),nn.Dropout(.3),nn.Linear(cach,17)) if cach else nn.Linear(768,17)
    o=torch.optim.AdamW(t.parameters(),lr=.002 if cach else .02,weight_decay=.05); N=250 if cach else 400; s=torch.optim.lr_scheduler.CosineAnnealingLR(o,N)
    for _ in range(N): l=(-(Y*F.log_softmax(t((X-mu)*30),1)).sum(1)*W).mean(); o.zero_grad(); l.backward(); o.step(); s.step()
    t.eval()
    with torch.no_grad(): P=t((torch.tensor(e)-mu)*30).softmax(1).numpy(); x=t((torch.tensor(Xt)-mu)*30).softmax(1).numpy()
    r=regle(P,G); a=ng(r[E].astype(str)); v=ng(V); U={'note','tableau','ticket','document','capture','ecran','image'}; ia,iv=np.isin(a,list(U)),np.isin(v,list(U))
    print(nom,'| justes',(a==v).sum(),'/',len(v),'| à tort',(ia&~iv).sum(),'| utiles trouvées',(ia&iv).sum(),'/',iv.sum(),'| hasard',np.isin(r[R],list(B)).sum(),{c:int(np.isin(r[test&(brut==c)],list(B)).sum()) for c in('ticket','document','capture','ecran')},'mèmes',int(((x.argmax(1)==0)&(x.max(1)>.7)).sum()),flush=True)
