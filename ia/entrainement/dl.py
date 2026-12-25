import csv,random,io,collections,sys,json
from concurrent.futures import ThreadPoolExecutor
import urllib.request
from PIL import Image
random.seed(7)
L={'ticket':['/m/04gcl9','/m/03g5n9'],'document':['/m/015bv3','/m/0gkxy13','/m/02d9qx','/m/024gjb','/m/01_v7j','/m/01sdgj','/m/02py351'],'capture':['/m/01zbnw','/m/086nh','/m/085n4'],'ecran':['/m/02522','/m/07c52']}
MAX={'ticket':1500,'document':2200,'capture':1800,'ecran':1500}
todo=[]
for part,f,sp in(('train','train','train'),('test','val','validation'),('test','test','test')):
    d=collections.defaultdict(set); tous=set()
    for r in csv.reader(open(f'data/{f}.csv')):
        tous.add(r[0])
        for k,v in L.items():
            if r[2] in v: d[k].add(r[0])
    # une photo dans deux classes : la plus précise gagne
    pris=set()
    for k in('ticket','capture','ecran','document'):
        ids=sorted(d[k]-pris); random.shuffle(ids); n=MAX[k] if part=='train' else 250
        todo+=[(part,k,sp,i) for i in ids[:n]]; pris|=set(ids)
    ids=[r['ImageID'] for r in csv.DictReader((l.replace('\0','') for l in open(f'data/im_{sp}.csv',errors='ignore'))) if r['ImageID'] and r['ImageID'] not in tous]
    todo+=[(part,'normale',sp,i) for i in random.sample(ids,7000 if part=='train' else 900)]
print(collections.Counter((a,b) for a,b,_,_ in todo))
import os
def go(t):
    p,k,sp,i=t; o=f'data/img/{p}/{k}/{i}.jpg'
    if os.path.exists(o): return 1
    for _ in range(2):
        try:
            b=urllib.request.urlopen(f'https://open-images-dataset.s3.amazonaws.com/{sp}/{i}.jpg',timeout=20).read()
            m=Image.open(io.BytesIO(b)).convert('RGB'); s=352/min(m.size)
            if s<1: m=m.resize((round(m.width*s),round(m.height*s)),Image.LANCZOS)
            os.makedirs(os.path.dirname(o),exist_ok=True); m.save(o,quality=88); return 1
        except Exception as e: pass
    return 0
with ThreadPoolExecutor(48) as ex: r=list(ex.map(go,todo))
json.dump(todo,open('data/liste.json','w')); print('ok',sum(r),'sur',len(r))
