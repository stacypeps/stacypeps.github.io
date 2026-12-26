import torch,open_clip,numpy as np,coremltools as ct,time,os,glob,random
from PIL import Image
torch.set_grad_enabled(False)
n='hf-hub:timm/ViT-B-16-SigLIP2-256'; m,pp=open_clip.create_model_from_pretrained(n); m=m.eval(); print(pp)
class V(torch.nn.Module):
    def __init__(s): super().__init__(); s.v=m.visual
    def forward(s,x): return torch.nn.functional.normalize(s.v(x/127.5-1),dim=-1)
h=np.load('../cerveau/tete4.npz')
class W(torch.nn.Module):   # cinq petites couches votent
    def __init__(s):
        super().__init__(); s.v=V(); s.a=torch.nn.ModuleList(torch.nn.Linear(768,192) for _ in range(5)); s.t=torch.nn.ModuleList(torch.nn.Linear(192,17) for _ in range(5))
        for i in range(5):
            for q,k in ((s.a[i].weight,'w1'),(s.a[i].bias,'b1'),(s.t[i].weight,'w2'),(s.t[i].bias,'b2')): q.data=torch.tensor(h[f'{k}_{i}']).float()
    def forward(s,x):
        z=s.v(x); r=0
        for a,t in zip(s.a,s.t): r=r+t(torch.nn.functional.gelu(a(z))).softmax(1)
        return r/5, z
v=W().eval(); x=torch.rand(1,3,256,256)*255
import timm
for a in v.modules():
    if hasattr(a,'fused_attn'): a.fused_attn=False
p=torch.export.export(v,(x,)).run_decompositions({})
g=p.graph_module.graph; print(sorted({str(a.target) for a in g.nodes if a.op=='call_function'}))
for a in list(g.nodes):
    if a.op=='call_function' and str(a.target).split('.')[-2 if '.default' in str(a.target) else -1] in('alias','detach','detach_','lift_fresh_copy'): a.replace_all_uses_with(a.args[0]); g.erase_node(a)
p.graph_module.recompile()
c=ct.convert(p,inputs=[ct.ImageType(name='image',shape=(1,3,256,256),color_layout=ct.colorlayout.RGB)],outputs=[ct.TensorType(name='familles',dtype=np.float32),ct.TensorType(name='sens',dtype=np.float32)],minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16)
import coremltools.optimize.coreml as o, json
c=o.palettize_weights(c,o.OptimizationConfig(o.OpPalettizerConfig(mode='kmeans',nbits=6)))
c.author='Bazarde'; c.short_description='Bazarde 5. Sorties : familles et sens (768 nombres, a comparer a des mots). Photo entiere 256 x 256 : '+', '.join(h['g']); c.save('../cerveau/Cerveau.mlpackage')
z=ct.models.MLModel('../cerveau/Cerveau.mlpackage',compute_units=ct.ComputeUnit.CPU_AND_NE); G=list(h['g'])
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32')
idx=[i for i,x in enumerate(f) if '/test/' in x]; P=np.load('../cerveau/neuf.npy')[idx].astype('float32'); F=f[idx]
R=random.Random(1).sample(range(len(F)),400); t=time.time(); Q=np.stack([z.predict({'image':Image.open(F[i]).convert('RGB').resize((256,256),Image.BILINEAR)})['familles'][0] for i in R]); print('%.1f ms avec lecture'%((time.time()-t)*2.5),'meme reponse',(Q.argmax(1)==P[R].argmax(1)).sum(),'sur 400')
