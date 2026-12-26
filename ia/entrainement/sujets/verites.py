# Rassemble tout ce qui a été vérifié à l'œil : verites.json {photo: {bon:[...], mal:[...], jeu}}
src=open('../sujets/certitude.py').read().split("for nm,S,o,E,J in")[0]; exec(src); exec(open('../sujets/corrige.py').read())
at={str(x):i for i,x in enumerate(f)}; V_={}
def note(i,bons,maux,jeu): r=V_.setdefault(str(f[i]),{'bon':[],'mal':[],'jeu':jeu}); r['bon']+=[x for x in bons if x not in r['bon']]; r['mal']+=[x for x in maux if x not in r['mal']]
for i in np.flatnonzero(M): note(i,[NM[k] for k in np.flatnonzero(bon[i])],[NM[k] for k in np.flatnonzero(mal[i])],'lecon')
l2=json.load(open('../sujets/lecon2.json')); m2=np.load('../sujets/lecon2_mot.npy')
for k,x in enumerate(l2):
    if k in doute2: continue
    w=NM[m2[k]]; note(at[x],[faux2[k]] if faux2.get(k) else [] if k in faux2 else [w],[w] if k in faux2 else [],'lecon')
for k,(i,g_) in enumerate(cle,1):
    if k==182: continue
    for J,o in((J0,o0),(J1,o1)): note(i,[NM[o[i,0]]] if J[k] else [],[] if J[k] else [NM[o[i,0]]],'examen' if k<=160 else 'lecon')
assert not any(set(v['bon'])&set(v['mal']) for v in V_.values()); assert all(x in NM for v in V_.values() for x in v['bon']+v['mal'])
json.dump(V_,open('../sujets/verites.json','w'),ensure_ascii=False,indent=0); from collections import Counter; print(Counter(v['jeu'] for v in V_.values()),'avec un mot faux',sum(bool(v['mal']) for v in V_.values()))
