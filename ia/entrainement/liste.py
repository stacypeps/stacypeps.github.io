# Ne garde que les photos où l'étiquette humaine et le professeur sont d'accord
import numpy as np,collections,random,json,os
from tri import charge
random.seed(5); H={'manuscrit':'document'}; tr=[];te=[];C0=None
for n in('data/prof.npz','data/prof2.npz','data/prof3.npz'):
    f,M,C=charge(n); p=np.exp(M-M.max(1,keepdims=True)); p/=p.sum(1,keepdims=True); a=p.argmax(1); C0=C
    for x,i,q in zip(f,a,p.max(1)):
        part,h=x.split('/')[-3],x.split('/')[-2]; h=H.get(h,h); c=C[i]
        if 'cord' in x: c=h='ticket'; q=1
        garde=(c==h and q>.75) or (c=='normale' and q>.93)   # désaccord : « normale » seulement si le professeur est très sûr
        if garde: (tr if part!='test' else te).append((str(x),C.index(c)))
vu=set(); tr=[t for t in tr if not (os.path.basename(t[0]) in vu or vu.add(os.path.basename(t[0])))]
te=[t for t in te if os.path.basename(t[0]) not in vu]
random.shuffle(tr); v=[t for i,t in enumerate(tr) if i%12==0]; tr=[t for i,t in enumerate(tr) if i%12]
for n,l in(('train',tr),('val',v),('test',te)): print(n,len(l),{C0[k]:m for k,m in sorted(collections.Counter(c for _,c in l).items())})
json.dump({'train':tr,'val':v,'test':te},open('data/base.json','w'))
