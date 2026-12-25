# Voix calée sur le tempo + morceau composé ici (house, 128 à la minute, fa mineur) + bruitages. Usage : son.py voix.wav sortie.wav
import sys, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
from scipy.io import wavfile
R=48000; B=60/128; DUR=21.8; N=int(R*DUR); rng=np.random.default_rng(7)
def tt(d): return np.arange(int(R*d))/R
def filt(x,f,kind='low',o=2): return sosfilt(butter(o,f,kind,fs=R,output='sos'),x)
def saw(f,t,ph=0): return 2*((f*t+ph)%1)-1
def env(t,a,d): return np.minimum(t/a,1)*np.exp(-t*d)
class Piste:
    def __init__(s): s.x=np.zeros((N,2))
    def put(s,t,y,g=1,pan=0):
        i=int(round(t*R)); y=y if y.ndim==2 else np.stack([y*np.sqrt((1-pan)/2),y*np.sqrt((1+pan)/2)],1)*1.414
        a=max(0,-i); n=min(len(y)-a,N-i-a)
        if n>0: s.x[i+a:i+a+n]+=g*y[a:a+n]
hz=lambda m:440*2**((m-69)/12)
def kick():
    t=tt(.34); p=2*np.pi*np.cumsum(47+190*np.exp(-t*45)+500*np.exp(-t*400))/R
    return np.tanh(2.2*np.sin(p)*np.exp(-t*8.5))*np.minimum(1,(t[-1]-t)*50)+filt(rng.normal(size=len(t)),3000,'high')*np.exp(-t*350)*.25
def clap():
    t=tt(.24); e=sum(np.where(t>=d,np.exp(-(t-d)*(260 if d<.02 else 24)),0) for d in(0,.009,.018,.026)); return filt(rng.normal(size=len(t)),[900,7500],'band')*e*.55
def hat(d=.06,dec=75): t=tt(d); return filt(rng.normal(size=len(t)),7500,'high',4)*np.exp(-t*dec)*np.minimum(1,(d-t)*300)
def bass(m,d,c=700):
    t=tt(d); f=hz(m); y=saw(f,t)+.6*saw(f*1.004,t,.3)+1.2*np.sin(2*np.pi*f/1*t); lo=filt(y,c,o=4); hi=filt(y,c*3.2,o=2); m_=np.exp(-t*16)
    return np.tanh(1.5*(lo*(1-m_)+hi*m_)*.6)*np.minimum(t/.003,1)*np.minimum(1,(d-t)/.02)
def stab(ch,d=.26,c=3200,dec=11):
    t=tt(d); o=[]
    for s in(-1,1): o.append(filt(sum(saw(hz(m)*(1+s*k),t,rng.random()) for m in ch for k in(.0018,-.0041,.0066)),c)*env(t,.003,dec)*np.minimum(1,(d-t)/.02)/len(ch)/2.2)
    return np.stack(o,1)
def pluck(m,d=.3): t=tt(d); f=hz(m); return (np.sin(2*np.pi*f*t+2.2*np.exp(-t*30)*np.sin(4*np.pi*f*t))*env(t,.002,13)+.3*np.sin(6*np.pi*f*t)*np.exp(-t*40))*np.minimum(1,(d-t)/.02)
def whoosh(d=.34,hi=5200,top=.55):
    n=int(R*d); x=rng.normal(size=n); y=np.zeros(n); u=np.linspace(0,1,n); 
    for a,b in((300,900),(900,2200),(2200,5200),(5200,11000)):
        c=np.log(a*b)/2; s=np.log(250)+(np.log(hi)-np.log(250))*np.exp(-((u-top)/.22)**2); y+=filt(x,[a,b],'band')*np.exp(-((c-s)/.7)**2)
    e=np.where(u<top,(u/top)**2.4,((1-u)/(1-top))**1.6); p=np.linspace(.35,-.75,n); y*=e*1.5
    return np.stack([y*np.sqrt((1-p)/2),y*np.sqrt((1+p)/2)],1)*1.4
def impact(d=1.1): t=tt(d); p=2*np.pi*np.cumsum(34+85*np.exp(-t*16))/R; return np.tanh(2.6*np.sin(p)*np.exp(-t*4))+filt(rng.normal(size=len(t)),[200,5000],'band')*np.exp(-t*13)*.7
def pop(f=700,d=.08): t=tt(d); return np.sin(2*np.pi*np.cumsum(f*(1+1.3*t/d))/R)*env(t,.002,38)
def clic(): t=tt(.05); return filt(rng.normal(size=len(t)),[2500,9000],'band')*(np.exp(-t*300)+.8*np.where(t>.022,np.exp(-(t-.022)*300),0))
def riser(d): 
    t=tt(d);u=t/d; n=rng.normal(size=len(t)); return (filt(n,2500,'high')*u**2.5*.5+.35*filt(saw(1,np.cumsum(110*2**(u*2.6))/R),3500)*u**1.6)*(.55+.45*np.sign(np.sin(2*np.pi*np.cumsum(np.where(u<.5,1/B*2,np.where(u<.8,1/B*4,1/B*8)))/R)))
D,M,F=Piste(),Piste(),Piste()            # batterie, musique, bruitages
CH=[(53,[65,68,72,75]),(49,[65,68,73,77]),(56,[63,68,72,75]),(51,[63,67,70,77])]; hook=[84,None,80,82,None,80,77,None,75,77,None,80,None,82,80,None]
K,C,H,O=kick(),clap(),hat(),hat(.2,18)
for i in range(44):
    t=i*B; r,ch=CH[(i//4)%4]
    if i<14:                              # avant : tendu, claquements de doigts, basse sautillante
        if i%2: D.put(t,C,.5)
        if i>=4: D.put(t,K,.6)
        for s in range(4): D.put(t+s*B/4+(.012 if s%2 else 0),H,.2 if s==2 else .1,.3*(-1)**s)
        for s,g in((0,.5),(1.5,.42),(2.5,.36)) if i%2==0 else ((.5,.5),(1.25,.32)): 
            if t+s*B<14*B: M.put(t+s*B,bass(r-12+(12 if s==1.5 else 0),.14,500+60*i),g)
        for s in range(4):
            n=hook[(i*4+s)%16]
            if n: M.put(t+s*B/4,pluck(n-12),.16,.4*(-1)**s)
    elif i>=16:
        calme=26<=i<30
        if not calme:
            D.put(t,K,1); 
            if i%2: D.put(t,C,.8)
            D.put(t+B/2,O,.3); 
        for s in range(4): D.put(t+s*B/4+(.014 if s%2 else 0),H,.2 if s%2 else .12,.35*(-1)**s)
        c=420 if calme else 900
        for s,o,d in((.5,0,.2),(.75,12,.1),(1.5,0,.2),(1.75,7,.1)) if i%2==0 and i+1<44 else (): M.put(t+s*B,bass(r-12+o,d,c),.35 if calme else .72)
        for s in((0,),(.5,),(.25,.75),(.5,))[i%4]: M.put(t+s*B,stab(ch,.28,900 if calme else 3600),.3 if calme else .62)
        for s in range(4):
            n=hook[(i*4+s)%16]
            if n and not calme: M.put(t+s*B/4,pluck(n),.2,.5*(-1)**s)
M.put(7*B,riser(7*B),.34); M.put(27.5*B,riser(2.5*B),.3)
D.put(16*B,impact(),.95); D.put(30*B,impact(.7),.6)
M.put(44*B,stab([53,60,65,68,72,77],1.1,4200,3.2),.95); D.put(44*B,impact(1.2),.9)
for i,g in((26,.0),): pass
# pompage de la basse et des accords sous la grosse caisse
pump=np.ones(N); x=np.arange(N)/R
for i in range(16,44):
    if not 26<=i<30: u=x-i*B; m=(u>=0)&(u<B*.75); pump[m]=np.minimum(pump[m],.22+.78*(u[m]/(B*.75))**.7)
M.x*=pump[:,None]
# bruitages : (instant, son, force, côté)
W=[whoosh(d) for d in(.34,.28,.42)]
def ww(t,j=0,g=.55): F.put(t-(.34,.28,.42)[j]*.55,W[j],g)
for t,j in((1.17,2),(2.11,0),(3.28,1),(3.75,1),(5.16,2),(8.44,2),(9.60,2),(12.30,2),(14.65,0),(16.64,2),(18.40,1)): ww(t,j)
for t in(8.98,10.30,10.95,11.42,11.95): ww(t+.05,1,.75)
for t in(.05,.33,.6,.87): F.put(t,filt(impact(.25),1800),.32)
F.put(.87,impact(.5),.45)
for j in range(9): F.put(2.16+j*.085,clic(),.16,.2)
for j,t in enumerate((3.80,3.98,4.16,4.40,4.62,4.80)): F.put(t,pop(620+90*j),.24,-.3+.12*j)
F.put(3.30,filt(impact(.3),900),.4); F.put(5.74,clic(),.5)
F.put(6.62,riser(.86)*.6,.4)
for j in range(7): F.put(7.5+j*.045,clic(),.3,-.6+.2*j)
F.put(10.12,pop(880),.4); F.put(14.02,pop(880),.4); F.put(14.10,pop(1320),.35)
t=tt(.5); F.put(12.62,np.sin(2*np.pi*np.cumsum(900*np.exp(-t*3.2)+90)/R)*env(t,.01,4),.16)     # freinage
t=tt(.45); F.put(15.95,np.sin(2*np.pi*np.cumsum(260+900*(t/.45)**2)/R)*np.sin(np.pi*t/.45)**.7,.16)  # ça maigrit
for j in range(10): F.put(16.85+j*.09,pop(1100-60*j,.05),.13,.5*(-1)**j)
F.put(17.85,clic(),.6); F.put(17.87,filt(impact(.3),1200),.5)
F.put(18.62,filt(impact(.4),2500),.5)
# réverbération courte
t=tt(1.1); ir=np.stack([rng.normal(size=len(t))*np.exp(-t*6.5) for _ in'gd'],1); ir=filt(ir.T,[300,6000],'band').T; ir/=np.sqrt((ir**2).sum(0))
rev=lambda x,g:x+g*np.stack([fftconvolve(x[:,c],ir[:,c])[:N] for c in(0,1)],1)
mus=np.tanh(1.05*(D.x*.8+rev(M.x,.16)*.62)); fx=rev(F.x,.12)
# voix : (début dans la prise, fin, instant dans le film)
V=[(0,1.26,.02),(1.48,2.44,1.17),(2.74,3.92,2.11),(4.12,4.64,3.28),(4.85,6.32,3.75),(6.40,7.05,5.16),(7.21,7.87,5.74),(8.07,8.50,6.80),(8.56,9.36,7.48),(9.43,10.62,8.42),(10.71,11.90,9.58),(12.03,12.54,10.76),(12.64,13.16,11.23),(13.20,13.90,11.70),(13.97,16.52,12.28),(16.77,17.95,14.63),(18.10,18.92,15.80),(19.04,20.90,16.62),(21.08,21.88,18.38),(21.97,23.58,19.20)]
r,v=wavfile.read(sys.argv[1]); v=v.astype(float)/32768; v=v if v.ndim==1 else v.mean(1); vit=float(sys.argv[3]); vo=np.zeros(N)
for a,b,p in V:
    s=v[int(a/vit*r):int(b/vit*r)].copy(); n=int(.012*r); s[:n]*=np.linspace(0,1,n); s[-n:]*=np.linspace(1,0,n); i=int(p*R); m=min(len(s),N-i); vo[i:i+m]+=s[:m]
vo=filt(vo,95,'high'); e=np.sqrt(filt(vo**2,12,o=1).clip(0)); vo*=np.minimum(1.6,(.16/(e+.02))**.45); vo=np.tanh(1.3*vo/np.abs(vo).max()*1.5)*.82
duck=1-.5*np.clip(filt(np.abs(vo),7,o=1)*9,0,1)
out=mus*.62*duck[:,None]+fx*.62*(.5+.5*duck[:,None])+np.stack([vo,vo],1)*.95
out=np.tanh(out*1.15); out/=np.abs(out).max()/.84; out[-int(.25*R):]*=np.linspace(1,0,int(.25*R))[:,None]
wavfile.write(sys.argv[2],R,(out*32767).astype(np.int16))
if len(sys.argv)>4: wavfile.write(sys.argv[4],R,(vo*32767).astype(np.int16)); wavfile.write(sys.argv[4].replace('voix','mus'),R,(mus/np.abs(mus).max()*30000).astype(np.int16))
