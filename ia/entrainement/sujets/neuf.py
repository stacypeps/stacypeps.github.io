src=open('../sujets/apprend.py').read().split("nm=[NM.index(k)")[0]; exec(src)
from PIL import Image,ImageOps,ImageDraw,ImageFont
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',16); rr=np.random.RandomState(404); T1=np.array(['/test/normale/' in x for x in f])&~vu
re_=[i for i in ex if not su[i]]; c=rr.permutation(np.flatnonzero(T1))[:149]; al=re_+list(c); print('tirage neuf : parle',(pc[c]>SEUIL).mean())
json.dump([[str(f[i]),NM[o[i,0]],bool(pc[i]>SEUIL)] for i in al],open('../sujets/neuf.json','w'),ensure_ascii=False)
for k in range(4):
    W_=Image.new('RGB',(8*200,5*240),'white'); d=ImageDraw.Draw(W_)
    for q_,i in enumerate(al[k*40:k*40+40]):
        x_,y_=q_%8*200,q_//8*240; W_.paste(ImageOps.contain(Image.open(f[i]).convert('RGB'),(196,200)),(x_,y_)); d.text((x_+2,y_+202),f'{k*40+q_+1} {NM[o[i,0]][:21]}',fill='black' if pc[i]>SEUIL else '#999',font=F)
        if pc[i]<=SEUIL: d.text((x_+2,y_+219),'   (se tait)',fill='#999',font=F)
    W_.save(f'../sujets/n{k}.jpg',quality=88)
