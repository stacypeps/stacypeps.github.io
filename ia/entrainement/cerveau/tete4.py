import sys; src=open('../cerveau/tete2.py').read(); exec(src[:src.index('mu=X.mean(0)')]); exec(src[src.index('def sm'):src.index("h=np.load")]); exec(src[src.index("P14="):src.index("print('corrigées'")])
B=set(P14)|{'image'}; E=sorted(garde); V=np.array([O[j] for j in E]); ng=np.vectorize(lambda v:'note' if v in('prix','etiquette') else v or 'autre'); R=test&(brut=='normale'); mu=X.mean(0); base_w=torch.tensor(np.concatenate([w[~hors],np.ones(len(Xm),'float32')])); fam=(1/n.clamp(min=50)**.35)[cl]

def tete(seed,poids=15,cach=192):
    W=fam*torch.where(base_w>1,float(poids),1.); W=W/W.mean(); torch.manual_seed(seed)
    t=nn.Sequential(nn.Linear(768,cach),nn.GELU(),nn.Dropout(.3),nn.Linear(cach,17)); o=torch.optim.AdamW(t.parameters(),lr=.002,weight_decay=.05); s=torch.optim.lr_scheduler.CosineAnnealingLR(o,250)
    for _ in range(250): l=(-(Y*F.log_softmax(t((X-mu)*30),1)).sum(1)*W).mean(); o.zero_grad(); l.backward(); o.step(); s.step()
    return t.eval()
TT=[tete(k) for k in range(5)]
with torch.no_grad(): PS=[t((torch.tensor(e)-mu)*30).softmax(1).numpy() for t in TT]; XS=[t((torch.tensor(Xt)-mu)*30).softmax(1).numpy() for t in TT]
P=np.mean(PS,0); x=np.mean(XS,0); print('mèmes',int(((x.argmax(1)==0)&(x.max(1)>.7)).sum()))
q={}
for k,t in enumerate(TT): d=t.state_dict(); q.update({f'w1_{k}':d['0.weight'].numpy()*30,f'b1_{k}':(d['0.bias']-(d['0.weight']*30)@mu).numpy(),f'w2_{k}':d['3.weight'].numpy(),f'b2_{k}':d['3.bias'].numpy()})
np.savez('../cerveau/tete4.npz',g=np.array(G),**q); np.save('../cerveau/neuf.npy',P.astype('float16'))
r=regle(P,G); a=ng(r[E].astype(str)); v=ng(V); U={'note','tableau','ticket','document','capture','ecran','image'}; ia,iv=np.isin(a,list(U)),np.isin(v,list(U))
tests=None
# rues, vitrines, enseignes gardées pour l'examen : jamais apprises, ni par l'ancienne ni par la nouvelle
ho=np.load('../cerveau/tete3.npz'); zz=F.gelu(torch.tensor(e@ho['w1'].T+ho['b1'])).numpy()@ho['w2'].T+ho['b2']; PO=torch.tensor(zz).softmax(1).numpy()
ru={int(np.load('../cerveau/h_rue.npy')[int(i)]):g for g,s_ in M.H['rue'].items() for i in s_.split()}; ex=[j for j in ru if j in garde]; faux=[j for j in ex if ru[j] in('lieu','gens','autre','plat')]; vrais=[j for j in ex if ru[j] in('document','ticket','ecran','tableau')]
tests=[('ancienne',PO)]+[('seule %d'%k,p) for k,p in enumerate(PS)]+[('vote de 5',P)]
for q,PP in tests:
    r=regle(PP,G); a=ng(r[E].astype(str)); ia=np.isin(a,list(U)); print(q,'| rues prises pour un papier',int(np.isin(r[faux],P14).sum()),'/',len(faux),'dont ticket/document',int(np.isin(r[faux],['ticket','document']).sum()),'| vrais papiers trouvés',int(np.isin(r[vrais],P14).sum()),'/',len(vrais),'| examen entier justes',int((a==v).sum()),'/',len(v),'à tort',int((ia&~iv).sum()),'utiles',int((ia&iv).sum()),'/',int(iv.sum()),'| hasard',int(np.isin(r[R],list(B)).sum()),{c:int(np.isin(r[test&(brut==c)],list(B)).sum()) for c in('ticket','document','capture','ecran')},'identités',int((r=='identite').sum()))

r=regle(P,G); import json as js
js.dump({'ticket':[f[j] for j in np.flatnonzero(test&(brut=='ticket')) if r[j] in('ticket','document')][:150],'document':[f[j] for j in np.flatnonzero(test&(brut=='document')) if r[j] in('ticket','document')][:150],'faux':[f[j] for j in E if r[j] in('ticket','document') and O[j] in('lieu','gens','autre','plat','vehicule','animal','plante')],'vraisrue':[f[j] for j in E if r[j] in('ticket','document') and O[j] in('document','ticket')]},open('../cerveau/texte.json','w'))
