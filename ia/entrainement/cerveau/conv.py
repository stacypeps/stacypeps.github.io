import torch,open_clip,numpy as np,coremltools as ct,time,os,glob,random
from PIL import Image
torch.set_grad_enabled(False)
n='hf-hub:timm/ViT-B-16-SigLIP2-256'; m,pp=open_clip.create_model_from_pretrained(n); m=m.eval(); print(pp)
class V(torch.nn.Module):
    def __init__(s): super().__init__(); s.v=m.visual
    def forward(s,x): return torch.nn.functional.normalize(s.v(x/127.5-1),dim=-1)
v=V().eval(); x=torch.rand(1,3,256,256)*255
import timm
for a in v.modules():
    if hasattr(a,'fused_attn'): a.fused_attn=False
p=torch.export.export(v,(x,)).run_decompositions({})
g=p.graph_module.graph; print(sorted({str(a.target) for a in g.nodes if a.op=='call_function'}))
for a in list(g.nodes):
    if a.op=='call_function' and str(a.target).split('.')[-2 if '.default' in str(a.target) else -1] in('alias','detach','detach_','lift_fresh_copy'): a.replace_all_uses_with(a.args[0]); g.erase_node(a)
p.graph_module.recompile()
c=ct.convert(p,inputs=[ct.ImageType(name='image',shape=(1,3,256,256),color_layout=ct.colorlayout.RGB)],outputs=[ct.TensorType(name='sens',dtype=np.float32)],minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16)
import coremltools.optimize.coreml as o
O={'b8':o.linear_quantize_weights(c,o.OptimizationConfig(o.OpLinearQuantizerConfig(mode='linear_symmetric'))),
   'b6':o.palettize_weights(c,o.OptimizationConfig(o.OpPalettizerConfig(mode='kmeans',nbits=6)))}
F=random.Random(1).sample(sorted(glob.glob('data/img/test/*/*.jpg')),60); I=[Image.open(f).convert('RGB').resize((256,256),Image.BICUBIC) for f in F]
R=np.stack([v(torch.tensor(np.asarray(i,'float32').transpose(2,0,1)[None]))[0].numpy() for i in I])
for k,q in O.items():
    q.save(f'../cerveau/{k}.mlpackage')
    for u in('CPU_AND_NE','CPU_AND_GPU'):
        z=ct.models.MLModel(f'../cerveau/{k}.mlpackage',compute_units=getattr(ct.ComputeUnit,u)); z.predict({'image':I[0]}); t=time.time(); E=np.stack([z.predict({'image':i})['sens'][0] for i in I]); t=(time.time()-t)/60*1000
        print(k,u,'%.1f ms'%t,'fidélité min %.4f médiane %.4f'%((E*R).sum(1).min(),np.median((E*R).sum(1))),flush=True)
