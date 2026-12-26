# Le maître corrige : planches de photos publiques où l'IA hésite, avec ses deux meilleures idées. Examen gardé à part (jamais corrigé pour l'entraînement).
src=open('../sujets/apprend.py').read().split("nm=[NM.index(k)")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',15); r=np.random.RandomState(5)
norm=np.array(['/normale/' in x for x in f]); exam=norm&np.array(['/test/' in x for x in f]); app=norm&~exam
S=np.where(z>1,E,-99.); S=np.maximum(S,np.where((X>fl-3)&(z>1.5),1+X-fl,-99.)); o=np.argsort(-S,1)[:,:3]; hi=V.max(1); said=V.argmax(1); s1=S[np.arange(len(S)),o[:,0]]
def pl(idx,n,dep):
    W_=Image.new('RGB',(8*200,5*240),'white'); d=ImageDraw.Draw(W_)
    for q,i in enumerate(idx):
        x,y=q%8*200,q//8*240; W_.paste(ImageOps.contain(Image.open(f[i]).convert('RGB'),(196,200)),(x,y))
        d.text((x+2,y+202),f'{dep+q}{"*" if hi[i]>-50 else ""} {NM[o[i,0]][:22]}',fill='black',font=F); d.text((x+2,y+219),f'  {NM[o[i,1]][:13]}/{NM[o[i,2]][:12]}',fill='#777',font=F)
    W_.save(n,quality=88)
if __name__=='__main__':
    muet=np.flatnonzero(app&(hi<-50)); muet=muet[np.argsort(-s1[muet])]; print('muettes',len(muet)); a=r.permutation(muet[:900])[:240]
    dit=np.flatnonzero(app&(hi>-50)); dit=dit[np.argsort(hi[dit])][:700]; b_=r.permutation(dit)[:160]
    c=np.concatenate([a,b_]); json.dump([str(f[i]) for i in c],open('../sujets/maitre.json','w'))
    for k in range(10): pl(c[k*40:k*40+40],f'../sujets/m{k}.jpg',k*40+1)
    e=r.permutation(np.flatnonzero(exam))[:160]; json.dump([str(f[i]) for i in e],open('../sujets/examen3.json','w'))
    print(NM)
