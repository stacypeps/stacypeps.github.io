import json,io,os,collections,urllib.request
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
R=json.load(open('data/veut2.json')); E=collections.Counter()
def go(r):
    k,i=r; o=f'data/img/train2/{k}/{i}.jpg'
    if os.path.exists(o): return 1
    for _ in range(2):
        try:
            m=Image.open(io.BytesIO(urllib.request.urlopen(f'https://open-images-dataset.s3.amazonaws.com/train/{i}.jpg',timeout=20).read())).convert('RGB'); s=352/min(m.size)
            if s<1: m=m.resize((round(m.width*s),round(m.height*s)),Image.LANCZOS)
            os.makedirs(os.path.dirname(o),exist_ok=True); m.save(o,quality=88); return 1
        except Exception as e: E[str(e)[:30]]+=1
    return 0
with ThreadPoolExecutor(48) as ex: print('openimages',sum(ex.map(go,R)),'sur',len(R),E.most_common(3))
