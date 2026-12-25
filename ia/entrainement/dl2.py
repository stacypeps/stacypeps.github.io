import csv,io,os,collections,urllib.request,threading
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
R=list(csv.reader((l.replace('\0','') for l in open('data/urls.csv',errors='ignore'))))
print(collections.Counter(r[5] for r in R).most_common(3),flush=True)
E=collections.Counter()
def go(r):
    k,i=r[0],r[1]; o=f'data/img/train2/{k}/{i}.jpg'
    if os.path.exists(o): return 1
    u=r[11] or r[3]
    if not u: E['vide']+=1; return 0
    try:
        b=urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':'Mozilla/5.0'}),timeout=15).read()
        m=Image.open(io.BytesIO(b)); m.draft('RGB',(800,800)); m=m.convert('RGB'); s=352/min(m.size)
        if s<1: m=m.resize((round(m.width*s),round(m.height*s)),Image.LANCZOS)
        if min(m.size)<200: E['petite']+=1; return 0
        os.makedirs(os.path.dirname(o),exist_ok=True); m.save(o,quality=88); return 1
    except Exception as e: E[str(e)[:30]]+=1; return 0
n=0
with ThreadPoolExecutor(24) as ex:
    for j,x in enumerate(ex.map(go,R)):
        n+=x
        if j%2000==1999: print(j+1,n,E.most_common(3),flush=True)
print('fini',n,E.most_common(5))
