import sys,numpy as np
from PIL import Image,ImageOps,ImageDraw,ImageFont
sys.path.insert(0,'../cerveau'); import main as M
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32'); P=np.load('../cerveau/neuf.npy').astype('float32')
G=['image','prix','etiquette','tableau','identite','ticket','document','capture','ecran','plat','gens','animal','lieu','autre','vehicule','plante','dessin']; b=np.array([x.split('/')[-2] for x in f])
seen=set(M.lire()); T=sys.argv[1]; F=ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Bold.ttf',19); SF=ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Bold.ttf',13)
def pl(nom,s,n=135):
    o=[]
    for j in np.argsort(-s):
        if len(o)==n or s[j]<0: break
        if j in seen or (o and (e[o]@e[j]).max()>.93): continue
        o.append(j); seen.add(j)
    W=Image.new('RGB',(15*130,-(-len(o)//15)*130)); d=ImageDraw.Draw(W)
    for i,j in enumerate(o):
        x,y=i%15*130,i//15*130; W.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(128,128)),(x,y)); d.text((x+3,y+2),str(i),font=F,fill='yellow',stroke_width=3,stroke_fill='black'); d.text((x+3,y+110),G[P[j].argmax()],font=SF,fill='cyan',stroke_width=2,stroke_fill='black')
    W.save(f'../cerveau/h_{T}{nom}.png'); np.save(f'../cerveau/h_{T}{nom}.npy',np.array(o)); print(nom,len(o),round(float(s[o[-1]]),2))
c=P[:,1]+P[:,2]; pl('note',np.where(c>.15,c,-1))
u=P[:,3:9].sum(1)+c; pl('papier',np.where((b=='normale')&(u>.45),u,-1))
pl('image',np.where((P[:,0]<.93)&(P[:,0]>.45),P[:,0],-1))
