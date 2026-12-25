# Professeur : SigLIP 2 base (Apache 2.0) note chaque photo
import torch,timm,open_clip,glob,sys,numpy as np,time
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
m,pp=open_clip.create_model_from_pretrained('hf-hub:timm/ViT-B-16-SigLIP2-256'); tk=open_clip.get_tokenizer('hf-hub:timm/ViT-B-16-SigLIP2-256'); m=m.to('mps').eval()
T={'ticket':['a photo of a shopping receipt','a photo of a paper cash register receipt','a photo of an invoice or bill','a restaurant bill on a table'],
'document':['a photo of a document page','a photo of handwritten notes on paper','a photo of a whiteboard with writing','a photo of a restaurant menu','a photo of a book page','a photo of an identity card','a scan of a letter','a boarding pass or paper admission ticket'],
'capture':['a screenshot of a phone app','a screenshot of a website','a screenshot of a computer screen','a screenshot of a chat conversation','a screenshot of a video game'],
'ecran':['a close-up photo of a computer monitor showing text','a photo of a TV screen','a photo of a laptop screen','a photo of a phone screen'],
'normale':['a photo of people','a photo of a landscape','a photo of food','a photo of an animal','a photo of a building','a photo of a car','a photo of a flower','a photo of a street','a selfie','a photo of a room','a photo of a party','a photo of sports','a drawing or painting','a photo of an object','a photo of a baby','a photo of a sunset','a photo of a person working at a desk','a photo of a statue','a photo of a sign or a shop front','a photo of a bottle or a product','a photo of a train','a photo of an old computer','a photo of food packaging','a photo of coins and money','a photo of a book cover or bookshelf','a 3D render or illustration','graffiti on a wall','a poster or advertisement','a photo of a living room with a television','people watching a presentation']}
P=[(k,p) for k,v in T.items() for p in v]
with torch.no_grad(): t=m.encode_text(tk([p for _,p in P]).to('mps'),normalize=True)
motif,sortie=sys.argv[1],sys.argv[2]
if motif=='-':   # nouvelles phrases, memes photos
    z=dict(np.load(sortie)); z.update(t=t.cpu().numpy(),k=np.array([k for k,_ in P])); np.savez(sortie,**z); sys.exit()
f=sorted(glob.glob(motif)); 
def lit(p):
    try: return pp(Image.open(p).convert('RGB'))
    except Exception: return None
E=[];F=[];t0=time.time()
with ThreadPoolExecutor(8) as ex, torch.no_grad():
    for i in range(0,len(f),64):
        x=[(p,a) for p,a in zip(f[i:i+64],ex.map(lit,f[i:i+64])) if a is not None]
        if not x: continue
        E.append(m.encode_image(torch.stack([a for _,a in x]).to('mps'),normalize=True).cpu()); F+=[p for p,_ in x]
E=torch.cat(E); np.savez(sortie,f=np.array(F),e=E.numpy().astype('float16'),t=t.cpu().numpy(),k=np.array([k for k,_ in P]),s=m.logit_scale.exp().item(),b=m.logit_bias.item())
print(len(F),'photos',round(time.time()-t0),'s')
