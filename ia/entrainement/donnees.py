import numpy as np,cv2,random,torch,json
from torch.utils.data import Dataset
cv2.setNumThreads(1)
C=['normale','ticket','document','capture','ecran']; D=['nette','floue','doigt','noire']; T=256
MOY=np.array([.485,.456,.406],'float32'); ECT=np.array([.229,.224,.225],'float32')
PEAU=[(255,224,196),(241,194,160),(224,172,135),(198,134,96),(141,85,56),(92,56,38),(66,40,30)]
def grain(a,r):
    s=r.uniform(3,34); n=np.random.default_rng(r.getrandbits(32)).normal(0,s,a.shape[:2]+((3,) if r.random()<.6 else (1,)))
    if r.random()<.5: n=cv2.GaussianBlur(n.astype('float32'),(0,0),r.uniform(.4,.9)).reshape(a.shape[0],a.shape[1],-1)*1.6
    return np.clip(a+n,0,255)
def floue(a,r):
    x=r.random()
    if x<.45: return cv2.GaussianBlur(a,(0,0),r.uniform(.95,2.2) if r.random()<.5 else r.uniform(2.2,6.5))
    if x<.65:   # vraie mise au point ratée : disque
        q=r.randint(2,9); k=np.zeros((2*q+1,)*2,'float32'); cv2.circle(k,(q,q),q,1,-1); return cv2.filter2D(a,-1,k/k.sum(),borderType=cv2.BORDER_REFLECT)
    n=r.randint(5,33)|1; k=np.zeros((n,n),'float32'); t=r.uniform(0,np.pi); c=n//2; p=[]   # bougé, trajectoire un peu courbe
    b=r.uniform(-.25,.25)
    for u in np.linspace(-1,1,40): p.append((int(round(c+u*c*np.cos(t)-b*u*u*c*np.sin(t))),int(round(c+u*c*np.sin(t)+b*u*u*c*np.cos(t)))))
    cv2.polylines(k,[np.array(p)],False,1.0,1); return cv2.filter2D(a,-1,k/k.sum(),borderType=cv2.BORDER_REFLECT)
def portrait(a,r):   # sujet net, fond flou : reste nette
    h,w=a.shape[:2]; m=np.zeros((h,w),'float32'); g=r.uniform(.14,.42)
    cv2.ellipse(m,(int(w*r.uniform(.3,.7)),int(h*r.uniform(.3,.7))),(int(w*g*r.uniform(.7,1.3)),int(h*g*r.uniform(.7,1.3))),r.uniform(0,180),0,360,1.0,-1)
    m=cv2.GaussianBlur(m,(0,0),r.uniform(1,8))[...,None]; return a*m+cv2.GaussianBlur(a,(0,0),r.uniform(1,6))*(1-m)
def doigt(a,r):
    h,w=a.shape[:2]; m=np.zeros((h,w),'float32'); bord=r.choice('hbgd'); L=r.uniform(.45,1.3)*min(h,w)
    cx,cy={'h':(r.uniform(0,1)*w,0),'b':(r.uniform(0,1)*w,h),'g':(0,r.uniform(0,1)*h),'d':(w,r.uniform(0,1)*h)}[bord]
    cv2.ellipse(m,(int(cx),int(cy)),(int(L*r.uniform(.45,.95)),int(L*r.uniform(.45,.95))),r.uniform(0,180),0,360,1.0,-1)
    m=cv2.GaussianBlur(m,(0,0),r.uniform(4,24))[...,None]
    c=np.array(r.choice(PEAU),'float32')*r.uniform(.45,1.1)
    if r.random()<.35: c=c*np.array([1.15,.6,.5],'float32')   # lumière à travers la peau
    y,x=np.mgrid[0:h,0:w].astype('float32'); g=1+r.uniform(-.35,.35)*(x/w-.5)+r.uniform(-.35,.35)*(y/h-.5)
    return np.clip(a*(1-m)+m*(c*g[...,None]),0,255)
def noire(a,r):
    a=cv2.GaussianBlur(a,(0,0),r.uniform(2,20)); a=a*r.uniform(0,.09)+np.array([r.uniform(0,16),r.uniform(0,9),r.uniform(0,9)],'float32')
    return grain(a,r) if r.random()<.6 else np.clip(a,0,255)
def recadre(a,r,ent):
    h,w=a.shape[:2]
    if not ent: return cv2.resize(a,(T,T),interpolation=cv2.INTER_AREA)
    # l'app voit la photo entiere, etiree en carre : on coupe donc peu
    s=r.uniform(.72,1); ch,cw=int(h*min(1,s*r.uniform(.92,1.08))),int(w*min(1,s*r.uniform(.92,1.08))); y,x=r.randint(0,h-ch),r.randint(0,w-cw)
    a=cv2.resize(a[y:y+ch,x:x+cw],(T,T),interpolation=cv2.INTER_AREA)
    if r.random()<.5: a=a[:,::-1]
    if r.random()<.12: a=np.rot90(a,r.choice([1,3]))
    if r.random()<.6:
        a=np.clip((a.astype('float32')-128)*r.uniform(.75,1.3)+128+r.uniform(-22,22),0,255)*np.array([r.uniform(.9,1.1) for _ in range(3)],'float32')
    return np.ascontiguousarray(np.clip(a,0,255))
class Base(Dataset):
    def __init__(s,L,ent,graine=0): s.L=L; s.ent=ent; s.g=graine
    def __len__(s): return len(s.L)
    def __getitem__(s,i):
        p,c,d=s.L[i]; r=random.Random(None if s.ent else f'{s.g}-{p}-{d}'); a=cv2.cvtColor(cv2.imread(p),cv2.COLOR_BGR2RGB); a=recadre(a,r,s.ent).astype('float32')
        if s.ent: d=r.choices([0,1,2,3],[.6,.24,.1,.06])[0]
        if d==0 and r.random()<.12: a=grain(a*r.uniform(.22,.6),r)                 # nuit nette
        if d==0 and r.random()<.1: a=cv2.GaussianBlur(a,(0,0),r.uniform(.25,.5))    # à peine mou : reste nette
        elif d==0 and r.random()<.2: a=portrait(a,r)
        if d==1:
            a=floue(a,r)
            if r.random()<.25: a=grain(a*r.uniform(.25,.8),r)
        if d==2: a=doigt(a,r)
        if d==3: a=noire(a,r)
        if s.ent and r.random()<.3: a=cv2.imdecode(cv2.imencode('.jpg',np.clip(a,0,255).astype('uint8'),[1,r.randint(45,92)])[1],1).astype('float32')
        a=(np.clip(a,0,255)/255-MOY)/ECT
        return torch.from_numpy(a.transpose(2,0,1).astype('float32')),c if d in(0,) or (d==1) else -1,d
