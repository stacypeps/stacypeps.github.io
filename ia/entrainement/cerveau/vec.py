import sys,glob,json,numpy as np,coremltools as ct,time
from PIL import Image
from concurrent.futures import ThreadPoolExecutor
z=ct.models.MLModel('../cerveau/b6.mlpackage',compute_units=ct.ComputeUnit.CPU_AND_NE)
F=sorted(glob.glob('data/img/*/*/*.jpg')); k,n=int(sys.argv[1]),int(sys.argv[2]); F=F[k::n]
lit=lambda f:Image.open(f).convert('RGB').resize((256,256),Image.BILINEAR)
t=time.time(); E=[]
with ThreadPoolExecutor(4) as ex:
    for i in range(0,len(F),256):
        for im in ex.map(lit,F[i:i+256]): E.append(z.predict({'image':im})['sens'][0].astype('float16'))
np.savez(f'../cerveau/v{k}.npz',f=np.array(F),e=np.stack(E)); print(len(F),round(time.time()-t),'s')
