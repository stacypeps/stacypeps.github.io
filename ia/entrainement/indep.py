import csv,collections,coremltools as ct,numpy as np
from donnees import *; from PIL import Image
m=ct.models.MLModel('Bazarde.mlpackage'); d=collections.defaultdict(list); fa=[]
for u,soft,lum in csv.reader(open('../flou/ex.tsv'),delimiter='\t'):
    v,n=u.split('/')[-1][:-4].split('__'); s=m.predict({'image':Image.fromarray(recadre(cv2.cvtColor(cv2.imread('../flou/ex/'+u.split('/')[-1]),cv2.COLOR_BGR2RGB),None,False))})['scores'][0]
    d[v].append((float(soft),s)); 
    if v in('net','portrait','nuitnet') and s[6:].max()>.5: fa.append((v,n,D[1+s[6:].argmax()],round(float(s[6:].max()),2)))
print('cas | ancienne règle de cette nuit (mesure) | IA seule >0.5 | >0.8 | les deux')
for v in('net','portrait','nuitnet','flou1','flou2','flou4','flou8','bouge6','bouge14','nuitflou4'):
    x=d[v]; print(v.ljust(10),len(x),sum(a>=.82 for a,_ in x),sum(s[6:].max()>.5 for _,s in x),sum(s[6:].max()>.8 for _,s in x),sum(a>=.82 or s[6:].max()>.8 for a,s in x))
print(fa)
