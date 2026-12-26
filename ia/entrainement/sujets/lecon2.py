src=open('../sujets/certitude.py').read().split("for nm,S,o,E,J in")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',15); r=np.random.RandomState(21); vus=set(i for i,_ in cle)
A,y=jeu(S1,o1,E1,J1,0); g,_=log(A,y); app=np.array([i for i in np.flatnonzero(norm&np.array(['/train/' in x for x in f])&~M) if i not in vus]); pr=g(np.array([traits(S1,o1,E1,i) for i in app]))
c=r.permutation(app[(pr>.35)&(pr<.72)])[:200]; print('hesitantes',((pr>.35)&(pr<.72)).sum(),'sur',len(app)); json.dump([str(f[i]) for i in c],open('../sujets/lecon2.json','w')); np.save('../sujets/lecon2_mot.npy',o1[c,0])
for k in range(5):
    W_=Image.new('RGB',(8*200,5*240),'white'); d=ImageDraw.Draw(W_)
    for q,i in enumerate(c[k*40:k*40+40]):
        x_,y_=q%8*200,q//8*240; W_.paste(ImageOps.contain(Image.open(f[i]).convert('RGB'),(196,200)),(x_,y_)); d.text((x_+2,y_+202),f'{k*40+q+1} {NM[o1[i,0]][:22]}',fill='black',font=F); d.text((x_+2,y_+219),f'  {NM[o1[i,1]][:13]}/{NM[o1[i,2]][:12]}',fill='#777',font=F)
    W_.save(f'../sujets/l{k}.jpg',quality=88)
