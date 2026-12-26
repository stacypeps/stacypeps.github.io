# Écrit vecteurs.bin et attendu.json (4 000 photos publiques) dans ../parite/, à poser dans Documents de l'app : TRI_BENCH=sujets compare l'app à l'entraînement.
import re
src=open('../sujets/apprend.py').read(); exec(re.sub(r"(?m)^R='.*'$","R='../parite/'",src))
V=regle2(Xv,zv,10*(p-m)@a.T+c,W1)[0]; k_=np.random.RandomState(5).permutation(len(p))[:4000]
np.asarray(p)[k_].astype('<f4').tofile('../parite/vecteurs.bin'); json.dump([[NM[i] for i in np.argsort(-v) if v[i]>-50] for v in V[k_]],open('../parite/attendu.json','w'),ensure_ascii=False)
