# Clips d'essai : 40 photos libres jamais vues par l'IA, filmées « à la main » ou posées, puis abîmées
import sys,os,glob,random,subprocess,cv2,numpy as np
from concurrent.futures import ThreadPoolExecutor
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))+'/../ia'); from donnees import doigt,grain
D=os.path.dirname(os.path.abspath(__file__)); fs=sorted(glob.glob(D+'/../ia/data/img/test/normale/*.jpg')); random.Random(int(sys.argv[2]) if len(sys.argv)>2 else 5).shuffle(fs)
def soft(a): g=cv2.cvtColor(a,cv2.COLOR_BGR2GRAY); return cv2.Laplacian(g,cv2.CV_64F).var()
B=[f for f in fs[:400] if min(cv2.imread(f).shape[:2])>=340 and soft(cv2.imread(f))>300][:int(sys.argv[1])]
FPS,W,H=12,400,300
def clip(f,genre):
    n=os.path.basename(f)[:-4]; r=random.Random(n+genre); a=cv2.imread(f).astype('float32'); h,w=a.shape[:2]; k=max((W+45)/w,(H+40)/h); a=cv2.resize(a,(int(w*k),int(h*k)),interpolation=cv2.INTER_AREA if k<1 else cv2.INTER_CUBIC); h,w=a.shape[:2]
    T=8; N=T*FPS; out=f'{D}/clips/{genre}__{n}.mp4'
    p=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','rawvideo','-pix_fmt','bgr24','-s',f'{W}x{H}','-r',str(FPS),'-i','-','-vf','scale=1200:900:flags=lanczos','-c:v','h264_videotoolbox','-b:v','8000k','-pix_fmt','yuv420p',out],stdin=subprocess.PIPE)
    pose=genre in('immobile','pied','piednuit'); ph=[r.uniform(0,6) for _ in range(4)]; amp=r.uniform(.35,1); sg=None; mask=None
    for i in range(N):
        t=i/FPS; mx,my=(w-W)/2,(h-H)/2
        x,y=(mx,my) if pose else (mx+mx*amp*(.6*np.sin(.7*t+ph[0])+.25*np.sin(2.3*t+ph[1])), my+my*amp*(.6*np.sin(.9*t+ph[2])+.25*np.sin(2.9*t+ph[3])))
        b=cv2.getRectSubPix(a,(W,H),(x+W/2,y+H/2))
        if genre in('pied','piednuit') :   # posé, mais quelqu'un passe au fond, petit
            u=(t-2)/4
            if 0<u<1: cv2.rectangle(b,(int(u*W),int(H*.45)),(int(u*W)+26,int(H*.45)+62),(60,50,120),-1)
        if genre in('nuit','piednuit'): b=b*.22
        if genre=='floue' or genre=='debutflou' and t<3.4: b=cv2.GaussianBlur(b,(0,0),r2:=4.5)
        if genre=='flouleger': b=cv2.GaussianBlur(b,(0,0),2.2)
        if genre=='bouge' and 2<t<5: b=cv2.blur(b,(23,1))
        if genre=='noire' or genre=='finnoire' and t>4.6: b=b*.015+3
        if genre=='poche': b=cv2.GaussianBlur(b,(0,0),30)*.05+np.array([2,3,7])
        if genre in('doigt',) or genre=='findoigt' and t>4.6: b=doigt(b[...,::-1],random.Random(n))[...,::-1]
        if genre=='feu':
            b=np.full_like(b,3.); q=random.Random(i//8)
            for _ in range(2):
                cx,cy=q.randint(60,W-60),q.randint(50,H-90); R=6+(i%8)*6
                for z in range(16): cv2.line(b,(int(cx+R*.6*np.cos(z*.39)),int(cy+R*.6*np.sin(z*.39))),(int(cx+R*np.cos(z*.39)),int(cy+R*np.sin(z*.39))),(90,170,250),1)
        if genre=='portrait':
            m=np.zeros((H,W),'float32'); cv2.ellipse(m,(int(W*.5),int(H*.55)),(70,95),0,0,360,1.0,-1); m=cv2.GaussianBlur(m,(0,0),3)[...,None]; b=b*m+cv2.GaussianBlur(b,(0,0),4)*(1-m)
        s={'nuit':5,'piednuit':5,'noire':4,'poche':4}.get(genre,1.5); b=b+np.random.default_rng(i).normal(0,s,b.shape[:2]+(1,))
        p.stdin.write(np.ascontiguousarray(np.clip(b,0,255).astype('uint8')).tobytes())
    p.stdin.close(); p.wait()
G=['net','nuit','pied','piednuit','bouge','floue','flouleger','noire','poche','doigt','immobile','finnoire','debutflou','findoigt','feu','portrait']
with ThreadPoolExecutor(4) as e: list(e.map(lambda x:clip(*x),[(f,g) for f in B for g in G]))
print(len(B),'photos',len(glob.glob(D+'/clips/*.mp4')),'clips')
