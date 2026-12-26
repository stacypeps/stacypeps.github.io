# Dernière étape : ajoute à Sujets.* les modèles appris (après exporte.py). Juge d'abord la règle complète sur des photos jamais vues.
import sys,unicodedata; src=open('../sujets/tetes.py').read().split("if __name__")[0].replace("open('../sujets/titres.py').read()","open('../sujets/titres.py').read().replace(\"/Users/marwaneelkarte/Desktop/TRI/tri-ios/ios/Resources/\",\"../sujets/base/\")"); exec(src)
from collections import Counter
R='/Users/marwaneelkarte/Desktop/TRI/tri-ios/ios/Resources/'
tick=np.array(['/ticket/' in x for x in f]); assez=sure.sum(0)>=12
for k in('Menu','Colis','Produits et emballages'): sure[tick,NM.index(k)]=False; z[tick,NM.index(k)]=-9; X[tick,NM.index(k)]=-99   # un ticket de caisse n'est ni un menu ni un colis
assez=sure.sum(0)>=12; print('sujets appris',assez.sum(),'gardés avec les mots',[NM[i] for i in np.flatnonzero(~assez)])
def regle(X,z,E):   # la même qu'en Swift
    best=X.max(1,keepdims=True); o=((X>fl)&(z>2.5)|(X>fl-2)&(z>5))&(X>=best-4); l=(E>1)&(z>2)&assez; v=np.where(l,E,-99.); v=np.maximum(v,np.where(o,1+X-fl,-99.)); hi=v.max(1,keepdims=True)
    return np.where((v>-50)&(v>=hi-4),v,-99.)
Xv=p@t.T*J['scale']+J['bias']; Xv=np.stack([Xv[:,x['rows']].max(1) for x in ph],1); zv=(Xv-mu)/sd
# Un réglage par sujet, décidé en regardant des photos limites jamais vues : + là où l'IA se taisait en ayant raison, - là où elle parlait trop
PAR={**dict.fromkeys("Voiture,Fleurs,Oiseau,Insecte,Chien,Fruits,Dessert,Statue,Groupe d'amis,Bébé,Lac et rivière,Rue,Neige,Moto et scooter,Vélo,Plat,Conférence,Enfant,Livre,Bijoux et montre,Boisson,Chaussures,Avion,Burger,Poisson et aquarium,Portrait,Bouteilles et canettes,Cosmétiques et soins,Produits et emballages,Classe et école,Salon,Pont,Ciel et nuages".split(','),.8),
**dict.fromkeys("Église, mosquée, temple;Bâtiments;Montagne;Café;Téléphone;Selfie;Restaurant;Basket et volley;Cours et exercices".split(';'),-.7),**dict.fromkeys("Danse,Place de parking,Carte et plan,Colis,Médicament,Électroménager,Ongles et mains,Graffiti".split(','),-1.5)}
assert set(PAR)<=set(NM),set(PAR)-set(NM); dec=np.array([PAR.get(x,0.) for x in NM])
# Ce qui a été vérifié à l'œil, photo par photo (verites.json) : compte plus que les réponses automatiques. L'examen n'entraîne jamais.
VR=json.load(open('../sujets/verites.json')); bon=np.zeros(X.shape,bool); mal=np.zeros(X.shape,bool); exam=np.zeros(len(b),bool)
for i,x in enumerate(f):
    v=VR.get(str(x))
    if v:
        exam[i]=v['jeu']=='examen'
        for k in v['bon']: bon[i,NM.index(k)]=True
        for k in v['mal']: mal[i,NM.index(k)]=True
vu=(bon|mal).any(1)
def fit2(ix,y,nr,lam=30.,PO=6.,it=70):
    B,Q=(bon&~exam[:,None])[ix],(mal&~exam[:,None])[ix]; X_=P[ix]; y=torch.tensor(y[ix]&~Q|B).float(); k=(~torch.tensor(nr[ix]&~B&~Q)).float(); pos=(y*k).sum(0); neg=((1-y)*k).sum(0); w=k*torch.where(y>0,(neg/pos.clamp(min=1)/8).clamp(min=1),torch.ones(()))
    w=w*torch.where(torch.tensor(B|Q),PO,1.); a=T0.clone().requires_grad_(); c=torch.full((n,),-5.).requires_grad_(); o=torch.optim.LBFGS([a,c],max_iter=it,history_size=12,line_search_fn='strong_wolfe')
    def cl():
        o.zero_grad(); s=10*X_@a.T+c; l=(w*torch.nn.functional.binary_cross_entropy_with_logits(s,y,reduction='none')).sum()+.5*lam*((a-T0)**2).sum(); l.backward(); return l
    o.step(cl); return a.detach(),c.detach()
def deux(ix,lam=30.):
    v=fit2(ix,sure,near(sure),lam); s=np.full(X.shape,-99.); s[ix]=score(v,ix); y2=sure|((s>.5)&(z>2.5)); return v,fit2(ix,y2,~y2&((s>-2.5)|(z>3)),lam)
hum=np.array([x['people'] for x in ph]); SEUIL=.65
def rang(X,z,E): S=np.maximum(np.where((z>1)&assez,E,-99.),np.where((X>fl-3)&(z>1.5),1+X-fl,-99.)); return S,np.argsort(-S,1)[:,:2]
def traits(X,z,E,S,o): r=np.arange(len(X)); a,b_=o[:,0],o[:,1]; q=S[r,a]; return np.stack([q,np.minimum(q-np.maximum(S[r,b_],-9),6),np.clip(X[r,a]-fl[a],-8,6),np.minimum(z[r,a],8),hum[a]*q,np.clip(np.where(assez[a],E[r,a],-6),-6,8)],1)
def certain(A,y,l=1.):
    m_,s_=A.mean(0),A.std(0)+1e-6; B=np.c_[(A-m_)/s_,np.ones(len(A))]; w=np.zeros(B.shape[1])
    for _ in range(60): p_=1/(1+np.exp(-B@w)); w-=np.linalg.solve(B.T@(B*(p_*(1-p_))[:,None])+l*np.eye(len(w)),B.T@(p_-y)+l*w)
    return w[:-1]/s_,w[-1]-(w[:-1]/s_*m_).sum()
def regle2(X,z,E,W):   # la même qu'en Swift : le premier mot si l'IA est assez sûre, puis les autres sujets clairs
    S,o=rang(X,z,E); q=S.max(1); p_=1/(1+np.exp(-(traits(X,z,E,S,o)@W[0]+W[1]))); dit=(q>-50)&(p_>SEUIL); v=regle(X,z,E); v=np.where(v>-50,S,-99.); v[np.arange(len(X)),o[:,0]]=q; return np.where(dit[:,None]&(v>=q[:,None]-4),v,-99.),p_
half=np.random.RandomState(0).rand(len(b))<.5; E=np.zeros(X.shape)
for h in(half,~half): E[~h]=score(deux(np.flatnonzero(h),30.)[1],np.flatnonzero(~h))
def bilan(n,V): print(n,f'rappel {(L&(V[:,I]>-50)).sum()/L.sum():.0%}, premier sujet {(L&(V.argmax(1)[:,None]==np.array(I))&(V.max(1)>-50)[:,None]).sum()/L.sum():.0%}, photos avec sujet {(V.max(1)>-50).mean():.0%}, sujets par photo {(V>-50).sum()/(V.max(1)>-50).sum():.2f}')
E=E+dec; bilan('AVANT',regle(Xv,zv,E*0-99)); V=regle(Xv,zv,E); bilan('AVANT CERTITUDE',V)
S,o=rang(Xv,zv,E); r_=np.arange(len(b)); juste=bon[r_,o[:,0]]; su=(juste|mal[r_,o[:,0]]); AA=traits(Xv,zv,E,S,o); W1=certain(AA[su&~exam],juste[su&~exam]); V,pc=regle2(Xv,zv,E,W1); bilan('APRES',V)
ex=np.flatnonzero(exam); print('examen, premier mot juge',su[ex].mean(),'juste',juste[ex][su[ex]].mean())
for t_ in(.5,.6,.65,.7,.8): d=(pc>t_)&exam; print('EXAMEN seuil',t_,'parle',round(d.sum()/exam.sum(),3),'juste',round(juste[d&su].mean(),3),'non juges',int((d&~su).sum()),'| toutes',round((pc>t_)[np.array(['/normale/' in x for x in f])].mean(),3))
json.dump([[str(f[i]),NM[o[i,0]]] for i in ex if not su[i]],open('../sujets/reste.json','w'),ensure_ascii=False)
W1=certain(AA[su],juste[su])   # réglage final de la certitude : examen compris
nm=[NM.index(k) for k in('Menu','Colis')]; print('tickets pris pour menu/colis',[(V[tick][:,i]>-50).mean().round(3) for i in nm],'avant',[(regle(Xv,zv,E*0-99)[tick][:,i]>-50).mean().round(3) for i in nm])
a,c=deux(np.arange(len(b)),30.)[1]; a,c=a.numpy(),c.numpy(); c=c+dec; c0=c-10*(a@m); rows=np.flatnonzero(assez)
A2=(a[rows]*10/J['scale']).astype('<f2'); assert np.isfinite(A2).all(); base=len(t); np.concatenate([t.astype('<f2'),A2]).tofile(R+'Sujets.bin')
J2=json.load(open('../sujets/base/Sujets.json')); 
for r,i in enumerate(rows): J2['photos'][i]['learned']={'row':base+r,'shift':float(c0[i]-J['bias'])}
pl=lambda s:unicodedata.normalize('NFD',s.lower()).encode('ascii','ignore').decode(); st=lambda s:s[:-1] if len(s)>3 and s[-1] in'sx' else s
P_={}
for i in rows:
    for w in [NM[i]]+pl(NM[i]).replace(' et ',',').split(','): P_[st(pl(w).strip())]=int(i)
k=0
for w in J2['words']:
    s=None if w['names'][0] in('eau','gratte-ciel','montre') else next((P_[st(pl(n_))] for n_ in w['names'] if st(pl(n_)) in P_),None)
    if s is not None and not w['screen']: w['subject']=s; k+=1; print(w['names'][0],'->',NM[s],end=' | ')
print('\n',k,'mots relies'); J2['certain']={'weights':[float(x) for x in W1[0]],'shift':float(W1[1]),'floor':float(np.log(SEUIL/(1-SEUIL)))}; json.dump(J2,open(R+'Sujets.json','w'),ensure_ascii=False)
# Galerie copiée : des nombres seulement
G=[np.load(f'../sujets/g{k}.npz') for k in(0,1)]; nn=np.concatenate([x['n'] for x in G]); e=np.concatenate([x['e'] for x in G]).astype('float32'); LI={r['n']:r for r in json.load(open('../galerie/liste.json'))}; e=e[[not LI[i]['shot'] for i in nn]]
Xg=e@t.T*J['scale']+J['bias']; Xg=np.stack([Xg[:,x['rows']].max(1) for x in ph],1); V=regle2(Xg,(Xg-mu)/sd,10*(e-m)@a.T+c,W1)[0]; print('galerie',len(e),'avec sujet',(V.max(1)>-50).sum(),Counter(NM[i] for i,v in zip(V.argmax(1),V.max(1)) if v>-50).most_common(40))
# Vieilles photos d'objets : combien, et quel poids
liste_=[LI[i] for i in nn if not LI[i]['shot']]; OBJ="Vêtements,Chaussures,Colis,Produits et emballages,Cosmétiques et soins,Électroménager,Bouteilles et canettes,Meubles,Outils et réparation,Câbles et électronique,Téléphone,Ordinateur,Place de parking,Parfum,Sac".split(',')
ob=[NM.index(x) for x in OBJ]; hum=np.array([x['people'] for x in ph]); sel=(V[:,ob]>-50).any(1)&(V.argmax(1)[:,None]==np.array(ob)).any(1); av=(V[:,hum]>-50).any(1); vieux=np.array([r['year']<2026 for r in liste_]); taille=np.array([r['size'] or 0 for r in liste_],dtype='float64')
for q,m_ in(('objets',sel),('sans personne',sel&~av),('et avant 2026',sel&~av&vieux)): print('GAL',q,m_.sum(),round(taille[m_].sum()/1e9,2),'Go')
print('GAL toutes photos',len(sel),round(taille.sum()/1e9,2),'Go')
