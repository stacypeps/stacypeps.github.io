import json,torch,csv,collections
from bilan import ouvre; from entraine import *
import coremltools as ct; from PIL import Image
m=ouvre('petite.pt').to('mps'); B=json.load(open('data/base.json'))
if __name__=='__main__':
    for nom in('val','test'):
        k,c,a,b=evalue(m,[(p,q) for p,q in B[nom]],'mps',[0,1,2,3]); n=k==0; N=n&(c==0)
        for th in(.8,.9):
            for r,pa,ra in(('max',a[:,1:].max(1).values,b[:,1:].max(1).values),('somme',a[:,1:].sum(1),b[:,1:].sum(1))):
                print(nom,th,r,'papiers trouvés %.1f %%'%(100*(pa[n&(c>0)]>th).float().mean()),'normales dérangées %.2f %%'%(100*(pa[N]>th).float().mean()),'| ratés trouvés',['%.1f'%(100*(ra[k==j]>th).float().mean()) for j in(1,2,3)],'nettes accusées %.2f %%'%(100*(ra[n]>th).float().mean()),'n',int(N.sum()))
    q=ct.models.MLModel('Bazarde.mlpackage'); d=collections.defaultdict(lambda:[0,0,0])
    for u,s_,l in csv.reader(open('../flou/ex.tsv'),delimiter='\t'):
        v=u.split('/')[-1].split('__')[0]; s=q.predict({'image':Image.fromarray(recadre(cv2.cvtColor(cv2.imread('../flou/ex/'+u.split('/')[-1]),cv2.COLOR_BGR2RGB),None,False))})['scores'][0]
        d[v][0]+=1; d[v][1]+=s[6:].max()>.8; d[v][2]+=s[6:].sum()>.8
    print({v:list(map(int,x)) for v,x in d.items()})
