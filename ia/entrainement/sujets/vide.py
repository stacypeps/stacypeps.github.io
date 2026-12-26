import numpy as np,json
from collections import Counter
J=json.load(open('/Users/marwaneelkarte/Desktop/TRI/tri-ios/ios/Resources/Sujets.json')); t=np.fromfile('/Users/marwaneelkarte/Desktop/TRI/tri-ios/ios/Resources/Sujets.bin','<f2').reshape(-1,768).astype('float32')
g=[np.load(f'../sujets/g{i}.npz') for i in(0,1)]; n=np.concatenate([x['n'] for x in g]); e=np.concatenate([x['e'] for x in g]).astype('float32'); L={r['n']:r for r in json.load(open('../galerie/liste.json'))}
sh=np.array([L[i]['shot'] for i in n]); fam=np.array([L[i]['family'] or 'rien' for i in n]); X=e@t.T*J['scale']+J['bias']; ph=J['photos']; sg=lambda q:1/(1+np.exp(-q))
Z=np.stack([X[:,x['rows']].max(1) for x in ph],1); z=(Z-[x['mean'] for x in ph])/[x['sd'] for x in ph]; fl=np.array([x['floor'] for x in ph])
ok=(((Z>fl)&(z>2.5))|((Z>fl-2)&(z>5)))&(Z>=Z.max(1,keepdims=True)-4); H=np.stack([sg(X[:,x['rows']]).sum(1) for x in J['groups']],1); scr=(~sh)&(H.max(1)>.12)&(H.max(1)>1.5*sg(Z.max(1)))
V=~sh&~ok.any(1)&~scr; print('sans sujet',V.sum(),'familles',Counter(fam[V]).most_common())
print('note max percentiles',np.percentile(Z[V].max(1),[5,25,50,75,95]).round(1),'z',np.percentile(z[V].max(1),[5,25,50,75,95]).round(1))
R=V&np.isin(fam,['rien','autre']); print('ni sujet ni famille',R.sum())
nm=[x['name'] for x in ph]; print('meilleur sujet au z',Counter(nm[i] for i in z[R].argmax(1)).most_common(30)); print('a la note',Counter(nm[i] for i in Z[R].argmax(1)).most_common(25))
W=J['words']; wz=np.stack([(X[:,w['rows']].max(1)-w['mean'])/w['sd'] for w in W],1); k=[i for i,w in enumerate(W) if not w['screen']]; print('mots',Counter(W[k[i]]['names'][0] for i in wz[R][:,k].argmax(1)).most_common(45))
G=np.stack([H[R].max(1)>q for q in(.005,.02,.05,.12)],1).sum(0); print('un peu ecran',G,'taille',Counter((L[i]['w'],L[i]['h']) for i in n[R]).most_common(12))
E=e[~sh]; D=e[R]@E.T; print('ont >=8 voisines .75/.8',((D>.75).sum(1)>8).mean().round(2),((D>.8).sum(1)>8).mean().round(2))
