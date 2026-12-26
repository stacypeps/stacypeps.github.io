import torch,open_clip,numpy as np
from PIL import Image,ImageOps
torch.set_grad_enabled(False); n='hf-hub:timm/ViT-B-16-SigLIP2-256'; m,_=open_clip.create_model_from_pretrained(n); tk=open_clip.get_tokenizer(n); m=m.eval()
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32')
T=['a street in Osaka with neon signs','Dotonbori at night','a city street with shop signs and billboards','a storefront with a big sign','Japanese shop signs','a building with advertising','a road sign','a train station with signs','graffiti on a wall','a poster on a wall','a neon sign']
q=torch.nn.functional.normalize(m.encode_text(tk(T)),dim=-1).numpy(); s=(e@q.T).max(1)
h=np.load('../cerveau/tete3.npz'); G=list(h['g']); z=torch.nn.functional.gelu(torch.tensor(e@h['w1'].T+h['b1'])).numpy()@h['w2'].T+h['b2']; P=torch.tensor(z).softmax(1).numpy()
import sys; sys.path.insert(0,'../cerveau'); import main as M
o=np.argsort(-s)[:4500]; paps=[G.index(k) for k in('ticket','document','ecran','capture')]; tab=G.index('tableau'); note=[G.index(k) for k in('prix','etiquette')]
k=P[:,paps+note].sum(1); vus=set(M.lire()); c=[j for j in o if k[j]>.4 and P[j,tab]<.5 and j not in vus]; np.save('../cerveau/h_rue.npy',np.array(c)); print(len(c))
from PIL import ImageDraw
for b in range(0,min(len(c),240),80):
    Z=Image.new('RGB',(1600,1280))
    for i,j in enumerate(c[b:b+80]):
        im=ImageOps.fit(Image.open(f[j]).convert('RGB'),(158,158)); ImageDraw.Draw(im).text((4,4),f'{b+i} {G[P[j].argmax()]} {P[j].max():.1f}',fill='red',stroke_width=2,stroke_fill='white'); Z.paste(im,(i%10*160,i//10*160))
    Z.save(f'../cerveau/rue{b//80}.png')
