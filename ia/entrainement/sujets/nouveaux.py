import torch,open_clip,numpy as np,json
from collections import Counter
from PIL import Image,ImageOps,ImageDraw,ImageFont
exec(open('../sujets/vide.py').read().split("print('sans sujet'")[0])
N={"Vêtements":"a t-shirt laid flat;a photo of a folded sweater;a jacket on a hanger;a hoodie laid on the floor;a pair of jeans laid flat;a tracksuit laid flat;clothes for sale;a close-up of clothing fabric;a shirt on a bed;a puffer jacket;a football jersey laid flat",
"Marques et étiquettes de vêtements":"a close-up of a clothing brand tag;a clothing size label;an embroidered logo on clothing",
"Chaussures":"a pair of sneakers;a photo of shoes;a sneaker held in a hand;sneakers in a shoe box;the sole of a shoe",
"Colis":"a cardboard box;a parcel ready to ship;a shipping label on a package;a plastic mailing bag",
"Personnes en entier":"a man standing;a woman standing;a full body photo of a person;a person posing outdoors",
"Torse et muscles":"a shirtless man;a man flexing his muscles;a photo of abs",
"Jambes et pieds":"a photo of feet;a photo of legs",
"Mur et sol":"a photo of a wall;a photo of a floor;a photo of a ceiling;floor tiles",
"Ville et immeubles":"an apartment building;a city skyline;tall buildings;a house",
"Électroménager":"a washing machine;a refrigerator;a microwave oven;a kitchen appliance",
"Cosmétiques et soins":"a cosmetic product;a skincare bottle;a tube of cream;a shampoo bottle",
"Emballages et produits":"a product in its packaging;a food package;a box of a product",
"Boissons en bouteille":"a plastic bottle;a can of soda;a bottle of water",
"Écran de voiture et compteur":"a car speedometer;a car infotainment screen",
"Foule":"a crowd of people;people in the street","Drapeau":"a flag","Affiches et enseignes":"a store sign;a billboard;a neon sign"}
torch.set_grad_enabled(False); m,_=open_clip.create_model_from_pretrained('hf-hub:timm/ViT-B-16-SigLIP2-256'); tk=open_clip.get_tokenizer('hf-hub:timm/ViT-B-16-SigLIP2-256'); m.eval()
P=[(a,q) for a,b in N.items() for q in b.split(';')]; T=m.encode_text(tk([q for _,q in P]),normalize=True).numpy(); K=list(N); who=np.array([K.index(a) for a,_ in P])
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([x['f'] for x in A]); p=np.concatenate([x['e'] for x in A]).astype('float32')
def q(M): Y=M@T.T*J['scale']+J['bias']; return np.stack([Y[:,who==i].max(1) for i in range(len(K))],1)
Qp,Qg=q(p),q(e); np.savez('../sujets/nouv.npz',Qp=Qp,Qg=Qg)
R=V&np.isin(fam,['rien','autre']); print('ni sujet ni famille',R.sum())
for i,a in enumerate(K): print(a,'moy %.1f'%Qp[:,i].mean(),'sd %.1f'%Qp[:,i].std(),'| public >-6,-5,-4',[(Qp[:,i]>s).sum() for s in(-6,-5,-4)],'| toi sans sujet',[(Qg[V][:,i]>s).sum() for s in(-6,-5,-4)])
for s in(-6.5,-6,-5.5,-5): print(s,'photos ajoutees',(Qg[V].max(1)>s).sum(),'sur',V.sum(),'ni famille',(Qg[R].max(1)>s).sum())
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',14); W=Image.new('RGB',(1720,17*92),'white'); d=ImageDraw.Draw(W); r=np.random.RandomState(1)
for i,a in enumerate(K):
    d.text((2,i*92+2),a[:22],fill='black',font=F)
    for c,(lo,hi) in enumerate(((-5,99),(-6,-5),(-7,-6))):
        k=np.flatnonzero((Qp[:,i]>lo)&(Qp[:,i]<=hi)); k=r.choice(k,min(6,len(k)),False); d.text((2,i*92+22+c*18),f'{lo}: {len(np.flatnonzero((Qp[:,i]>lo)&(Qp[:,i]<=hi)))}',fill='black',font=F)
        for x,j in enumerate(k): W.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(82,88)),(160+c*520+x*84,i*92+2))
W.save('../sujets/nouv.png')
