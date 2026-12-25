# Le professeur range chaque photo : meilleure phrase de chaque classe, puis seuils de sureté
import numpy as np,sys,collections
def charge(n='data/prof.npz'):
    z=np.load(n); e=z['e'].astype('float32'); L=e@z['t'].T*z['s']+z['b']; k=z['k']; C=['normale','ticket','document','capture','ecran']
    M=np.stack([L[:,k==c].max(1) for c in C],1); return z['f'],M,C
if __name__=='__main__':
    f,M,C=charge(sys.argv[1] if len(sys.argv)>1 else 'data/prof.npz'); p=np.exp(M-M.max(1,keepdims=True)); p/=p.sum(1,keepdims=True)
    a=p.argmax(1); d=collections.Counter((x.split('/')[-3],x.split('/')[-2],C[i]) for x,i in zip(f,a)); 
    for q in sorted(d): print(q,d[q])
    print('sures a 90%',(p.max(1)>.9).mean())
    from PIL import Image,ImageOps; import random; random.seed(2); W=Image.new('RGB',(1800,1500))
    for r,c in enumerate(C):
        s=[f[i] for i in range(len(f)) if a[i]==r and p[i,r]>.85 and 'train' in f[i]]; s=random.sample(s,min(24,len(s)))
        for i,q in enumerate(s): W.paste(ImageOps.fit(Image.open(q),(148,148)),((i%12)*150,(r*2+i//12)*150))
    W.save('pl.jpg')
