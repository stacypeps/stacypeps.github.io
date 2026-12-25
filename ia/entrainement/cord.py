import io,os,urllib.request,pyarrow.parquet as pq
from PIL import Image
B='https://huggingface.co/datasets/naver-clova-ix/cord-v2/resolve/main/data/'
for f in ['train-00000-of-00004-b4aaeceff1d90ecb','train-00001-of-00004-7dbbe248962764c5','train-00002-of-00004-688fe1305a55e5cc','train-00003-of-00004-2d0cd200555ed7fd','test-00000-of-00001-9c204eb3f4e11791']:
    t='data/cord.parquet'; urllib.request.urlretrieve(B+f+'.parquet',t); p='test' if f[:4]=='test' else 'train2'; os.makedirs(f'data/img/{p}/ticket',exist_ok=True); n=0
    for b in pq.ParquetFile(t).iter_batches(batch_size=8,columns=['image']):
        for x in b.column(0).to_pylist():
            m=Image.open(io.BytesIO(x['bytes'])).convert('RGB'); s=352/min(m.size); m.resize((round(m.width*s),round(m.height*s)),Image.LANCZOS).save(f'data/img/{p}/ticket/cord{f[6:11]}{n}.jpg',quality=88); n+=1
    os.remove(t); print(f[:11],n,flush=True)
