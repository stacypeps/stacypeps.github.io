import sys; src=open('../cerveau/tete2.py').read(); exec(src[:src.index('mu=X.mean(0)')]); exec(src[src.index('def sm'):src.index("h=np.load")]); exec(src[src.index("P14="):src.index("print('corrigées'")])
B=set(P14)|{'image'}; E=sorted(garde); V=np.array([O[j] for j in E]); ng=np.vectorize(lambda v:'note' if v in('prix','etiquette') else v or 'autre'); R=test&(brut=='normale'); mu=X.mean(0); base_w=torch.tensor(np.concatenate([w[~hors],np.ones(len(Xm),'float32')])); fam=(1/n.clamp(min=50)**.35)[cl]
for nom,poids,cach in(('final',15,192),):
    W=fam*torch.where(base_w>1,float(poids),1.); W/=W.mean(); torch.manual_seed(0)
    t=nn.Sequential(nn.Linear(768,cach),nn.GELU(),nn.Dropout(.3),nn.Linear(cach,17)) if cach else nn.Linear(768,17)
    o=torch.optim.AdamW(t.parameters(),lr=.002 if cach else .02,weight_decay=.05); N=250 if cach else 400; s=torch.optim.lr_scheduler.CosineAnnealingLR(o,N)
    for _ in range(N): l=(-(Y*F.log_softmax(t((X-mu)*30),1)).sum(1)*W).mean(); o.zero_grad(); l.backward(); o.step(); s.step()
    t.eval()
    with torch.no_grad(): P=t((torch.tensor(e)-mu)*30).softmax(1).numpy(); x=t((torch.tensor(Xt)-mu)*30).softmax(1).numpy()
    r=regle(P,G); a=ng(r[E].astype(str)); v=ng(V); U={'note','tableau','ticket','document','capture','ecran','image'}; ia,iv=np.isin(a,list(U)),np.isin(v,list(U))
    print(nom,'| justes',(a==v).sum(),'/',len(v),'| à tort',(ia&~iv).sum(),'| utiles trouvées',(ia&iv).sum(),'/',iv.sum(),'| hasard',np.isin(r[R],list(B)).sum(),{c:int(np.isin(r[test&(brut==c)],list(B)).sum()) for c in('ticket','document','capture','ecran')},'mèmes',int(((x.argmax(1)==0)&(x.max(1)>.7)).sum()),flush=True)
    S=t.state_dict(); w1=S['0.weight'].numpy()*30; np.savez('../cerveau/tete3.npz',w1=w1,b1=(S['0.bias']-(S['0.weight']*30)@mu).numpy(),w2=S['3.weight'].numpy(),b2=S['3.bias'].numpy(),g=np.array(G)); np.save('../cerveau/neuf.npy',P.astype('float16'))
    h=np.load('../cerveau/tete0.05.npz'); vx=sm(e@h['w'].T+h['b']); g0=list(h['g']); r0=regle(vx,g0); a=ng(r0[E].astype(str)); ia=np.isin(a,list(U)); print('AVANT justes',(a==v).sum(),'à tort',(ia&~iv).sum(),'utiles',(ia&iv).sum(),'/',iv.sum())
    i0=vx[:,4]; i1=P[:,4]; print('identité : avant >0.5',(i0>.5).sum(),'dont protégées après',((i0>.5)&(i1>.15)).sum(),'| protégées avant',(i0>.15).sum(),'après',(i1>.15).sum())
    from PIL import Image,ImageOps
    c=np.flatnonzero((i0>.5)&(i1<=.15)); c=c if len(c) else [0]; Z=Image.new('RGB',(1500,150*(1+len(c)//10)))
    for k_,j in enumerate(c): Z.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(146,146)),(k_%10*150,k_//10*150))
    Z.save('../cerveau/id2.png')

    # rues, vitrines, enseignes gardées pour l'examen : jamais apprises, ni par l'ancienne ni par la nouvelle
    ho=np.load('../cerveau/tete3.npz'); zz=F.gelu(torch.tensor(e@ho['w1'].T+ho['b1'])).numpy()@ho['w2'].T+ho['b2']; PO=torch.tensor(zz).softmax(1).numpy()
    ru={int(np.load('../cerveau/h_rue.npy')[int(i)]):g for g,s_ in M.H['rue'].items() for i in s_.split()}; ex=[j for j in ru if j in garde]; faux=[j for j in ex if ru[j] in('lieu','gens','autre','plat')]; vrais=[j for j in ex if ru[j] in('document','ticket','ecran','tableau')]
    for q,PP in (('ancienne',PO),('nouvelle',P)):
        r=regle(PP,G); a=ng(r[E].astype(str)); ia=np.isin(a,list(U)); print(q,'| rues prises pour un papier',int(np.isin(r[faux],P14).sum()),'/',len(faux),'dont ticket/document',int(np.isin(r[faux],['ticket','document']).sum()),'| vrais papiers trouvés',int(np.isin(r[vrais],P14).sum()),'/',len(vrais),'| examen entier justes',int((a==v).sum()),'/',len(v),'à tort',int((ia&~iv).sum()),'utiles',int((ia&iv).sum()),'/',int(iv.sum()),'| hasard',int(np.isin(r[R],list(B)).sum()),{c:int(np.isin(r[test&(brut==c)],list(B)).sum()) for c in('ticket','document','capture','ecran')},'identités',int((r=='identite').sum()))
