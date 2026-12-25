# Une seule IA, deux formats : Core ML (iPhone) et ONNX (Android). Entrée : photo entière étirée en 256 x 256, couleurs 0 à 255.
import torch,json,numpy as np,coremltools as ct,onnxruntime as ort,os,random
from bilan import ouvre; from donnees import *
class Tout(torch.nn.Module):
    def __init__(s,m): super().__init__(); s.m=m; s.register_buffer('u',torch.tensor(MOY*255).view(1,3,1,1)); s.register_buffer('e',torch.tensor(ECT*255).view(1,3,1,1))
    def forward(s,x): a,b=s.m((x-s.u)/s.e); return torch.cat([a.softmax(1),b.softmax(1)],1)
m=Tout(ouvre('petite.pt')).eval(); x=torch.rand(1,3,T,T)*255
torch.onnx.export(m,x,'bazarde.onnx',input_names=['image'],output_names=['scores'],opset_version=17,dynamo=False)
t=torch.export.export(m,(x,)).run_decompositions({}); im=ct.ImageType(name='image',shape=(1,3,T,T),scale=1,color_layout=ct.colorlayout.RGB)
c=ct.convert(t,inputs=[im],outputs=[ct.TensorType(name='scores',dtype=np.float32)],minimum_deployment_target=ct.target.iOS17,compute_precision=ct.precision.FLOAT16)
c=ct.optimize.coreml.linear_quantize_weights(c,ct.optimize.coreml.OptimizationConfig(ct.optimize.coreml.OpLinearQuantizerConfig(mode='linear_symmetric')))
c.author='Bazarde'; c.short_description='Photo entière 256 x 256 : '+', '.join(C+D); c.save('Bazarde.mlpackage')
from onnxruntime.quantization import quantize_dynamic,QuantType
from PIL import Image
L=json.load(open('data/base.json'))['test']; random.Random(4).shuffle(L); o=ort.InferenceSession('bazarde.onnx'); dc=[];do=[];ok=0
for p,k in L[:200]:
    i=Image.fromarray(recadre(cv2.cvtColor(cv2.imread(p),cv2.COLOR_BGR2RGB),None,False)); a=np.asarray(i,'float32').transpose(2,0,1)[None]
    with torch.no_grad(): r=m(torch.tensor(a))[0].numpy()
    q=c.predict({'image':i})['scores'][0]; w=o.run(None,{'image':a})[0][0]; dc.append(abs(q-r).max()); do.append(abs(w-r).max()); ok+=q[:5].argmax()==r[:5].argmax()
print('écart max iPhone %.3f (médian %.4f), même réponse %d/200 ; écart max Android %.6f'%(max(dc),np.median(dc),ok,max(do)))
os.system('du -sh Bazarde.mlpackage bazarde.onnx')
