import sys,torch,open_clip,numpy as np; sys.path.insert(0,'../sujets'); import liste as L
torch.set_grad_enabled(False); n='hf-hub:timm/ViT-B-16-SigLIP2-256'; m,_=open_clip.create_model_from_pretrained(n); tk=open_clip.get_tokenizer(n); m.eval()
T=[(g,a,p) for g,t in(('photo',L.PHOTO),('shot',L.SHOT)) for a,ps in L.lire(t) for p in ps]
np.savez('../sujets/mots.npz',t=m.encode_text(tk([x[2] for x in T]),normalize=True).numpy(),a=np.array([x[1] for x in T]),g=np.array([x[0] for x in T]),s=m.logit_scale.exp().item(),b=m.logit_bias.item()); print(len(T),len({x[1] for x in T}),m.logit_scale.exp().item(),m.logit_bias.item())
