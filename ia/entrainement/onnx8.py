import json,random,numpy as np,onnxruntime as ort,os
from onnxruntime.quantization import quantize_static,CalibrationDataReader,QuantType,QuantFormat
from onnxruntime.quantization.shape_inference import quant_pre_process
from donnees import *
B=json.load(open('data/base.json')); r=random.Random(9)
def im(p): return recadre(cv2.cvtColor(cv2.imread(p),cv2.COLOR_BGR2RGB),None,False).astype('float32').transpose(2,0,1)[None]
class R(CalibrationDataReader):
    def __init__(s): s.b=Base([(p,c,r.choice([0,0,1,2,3])) for p,c in r.sample(B['train'],300)],True); s.i=iter(range(300))
    def get_next(s):
        k=next(s.i,None); return None if k is None else {'image':((s.b[k][0].numpy().transpose(1,2,0)*ECT+MOY)*255).astype('float32').transpose(2,0,1)[None]}
quant_pre_process('bazarde.onnx','pre.onnx'); quantize_static('pre.onnx','bazarde-int8.onnx',R(),quant_format=QuantFormat.QDQ,per_channel=True,activation_type=QuantType.QUInt8,weight_type=QuantType.QInt8)
from onnxconverter_common import float16; import onnx
onnx.save(float16.convert_float_to_float16(onnx.load('bazarde.onnx'),keep_io_types=True),'bazarde-f16.onnx')
a=ort.InferenceSession('bazarde.onnx'); T_=random.Random(3).sample(B['test'],300); X=[im(p) for p,_ in T_]; ra=[a.run(None,{'image':x})[0][0] for x in X]
for f in('bazarde-int8.onnx','bazarde-f16.onnx'):
    b=ort.InferenceSession(f); rb=[b.run(None,{'image':x})[0][0] for x in X]
    print(f,os.path.getsize(f)//1000,'ko, même contenu',sum(p[:5].argmax()==q[:5].argmax() for p,q in zip(ra,rb)),'même défaut',sum(p[5:].argmax()==q[5:].argmax() for p,q in zip(ra,rb)),'/300')
