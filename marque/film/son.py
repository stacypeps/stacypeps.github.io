# Bande-son de l'enquête : voix + morceau composé ici (128 à la minute) + bruitages. Usage : son.py voix.wav sortie.wav
import sys, os, numpy as np
from scipy.io import wavfile
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'outils_son.py')).read(); DUR=26.6; exec(src)
VIT=1.05; D,M,F=Piste(),Piste(),Piste(); DR=26
K,Cl,H,O=kick(),clap(),hat(),hat(.2,18)
def cloche(m,d=.34):                        # cloche à vache façon phonk
    t=tt(d); f=hz(m); y=np.sign(np.sin(2*np.pi*f*t))+np.sign(np.sin(2*np.pi*f*1.504*t)); return np.tanh(filt(y,[f*.8,5200],'band')*1.3)*env(t,.001,11)*np.minimum(1,(d-t)/.02)
def sub(m,d):                               # basse saturée qui glisse
    t=tt(d); f=hz(m)*(1+.6*np.exp(-t*38)); y=np.sin(2*np.pi*np.cumsum(f)/R); return np.tanh(3.2*y*np.exp(-t*1.6))*np.minimum(t/.003,1)*np.minimum(1,(d-t)/.03)
def pizz(m,d=.4): t=tt(d); f=hz(m); return sum(np.sin(2*np.pi*f*n*t)*np.exp(-t*(9+7*n))/n for n in range(1,7))*np.minimum(t/.002,1)*np.minimum(1,(d-t)/.03)
def tic(f): t=tt(.03); return filt(rng.normal(size=len(t)),[f,f*2.4],'band')*np.exp(-t*260)
def nappe(ch,d): t=tt(d); return np.stack([filt(sum(saw(hz(m)*(1+s*.003),t,rng.random()) for m in ch),650)*np.minimum(1,t/.6)*np.minimum(1,(d-t)/.4)/len(ch) for s in(-1,1)],1)
def obtu(): t=tt(.2); y=np.zeros(len(t)); a=clic(); y[:len(a)]+=a; b=int(.07*R); y[b:b+len(a)]+=.8*a; n=filt(rng.normal(size=len(t)),[1500,7000],'band')*np.exp(-t*30)*.25; return y+n
def papier(d=.22): t=tt(d); return filt(rng.normal(size=len(t)),[1800,9000],'band')*np.sin(np.pi*t/d)**.8*(.5+.5*np.abs(filt(rng.normal(size=len(t)),60)*14).clip(0,1))
def bois(): t=tt(.4); return np.tanh(2.5*np.sin(2*np.pi*np.cumsum(58+240*np.exp(-t*55))/R)*np.exp(-t*13))+filt(rng.normal(size=len(t)),[300,3500],'band')*np.exp(-t*55)*.9
# avant : horloge, nappe sombre, pizzicatos, battements
RIF=[65,None,68,None,72,71,68,None,65,None,68,None,73,72,68,64]
M.put(0,nappe([41,48,53,56],6.2),.5); M.put(6,nappe([37,44,53,56],4.2),.5); M.put(10,nappe([40,46,52,55],1.75),.55)
for i in range(25):
    t=i*B
    if t<11.7: F.put(t,tic(3200 if i%2 else 2300),.5,.4*(-1)**i)
    if t<11.6:
        D.put(t,K,.75 if i%2==0 else .0)
        if i>=8: D.put(t+B/2,H,.2); D.put(t+B*.75,H,.12)
        if i>=8 and i%2: D.put(t,Cl,.34)
        for s in range(2):
            n=RIF[(i*2+s)%16]
            if n: M.put(t+s*B/2,pizz(n),.34,.35*(-1)**s)
        if i%4==0: M.put(t,sub(29 if (i//4)%2==0 else 25,B*1.7),.42)
M.put(9.95,riser(1.0),.2)
# après : on lâche tout
MEL=[77,77,None,80,77,None,75,72, 77,77,None,80,84,83,80,None, 73,73,None,77,73,None,72,68, 76,76,None,79,76,79,82,None]; BAS=[29,29,25,28]
for i in range(DR,53):
    t=i*B; j=i-DR; calme=45<=i<49
    b=BAS[(j//4)%4]
    if not calme:
        D.put(t,K,1.); D.put(t+B/2,O,.26)
        if j%2: D.put(t,Cl,.85)
        if j%4==3: D.put(t+.75*B,K,.7)
        for s,d in((0,.5),(.75,.25),(1.5,.45)) if j%2==0 else (): M.put(t+s*B,sub(b,d*B*1.9),.62)
    elif i%2==1: M.put(t,sub(b,B*1.8),.4); D.put(t,K,.6)
    for s in range(4): D.put(t+s*B/4,H,(.2 if s%2 else .12)*(.6 if calme else 1),.35*(-1)**s)
    for s in range(2):
        n=MEL[(j*2+s)%32]
        if n: M.put(t+s*B/2,cloche(n-12*calme),.1 if calme else .23,.2*(-1)**s)
M.put(21,riser(2.1),.26)
D.put(DR*B,impact(),1.); D.put(23.2,impact(.7),.7); D.put(53*B,impact(1.3),1.); M.put(53*B,nappe([41,53,56,60,65],1.7),.9); M.put(53*B,cloche(77,.9),.3); M.put(53*B,cloche(84,.9),.2)
# bruitages
W=[whoosh(d) for d in(.34,.28,.42)]
def ww(t,j=0,g=.5): F.put(t-(.34,.28,.42)[j]*.55,W[j] if j!=2 else W[j][:,::-1],g)
for t,g in((.02,.95),(1.04,.8),(1.63,.8),(10.96,.6),(11.4,.16)): F.put(t,obtu(),g)
for t in(3.62,5.55,8.03,10.6): ww(t,0,.6)
F.put(2.2,riser(.84),.3); F.put(3.02,impact(.6),.8)
for j in range(12): F.put(3.02+j*.035,papier(.12),.4,random_(j))
for j in range(16): F.put(3.95+j*.072,papier(.09),.42)
for i in range(14): F.put(5.86+i*.12+.085,papier(.07),.5,random_(i)); F.put(5.86+i*.12+.09,clic(),.28,random_(i))
for t in(8.62,9.0,9.4): F.put(t,papier(.2),.7)
for j,t in enumerate((8.95,9.31,9.67)): F.put(t,pop(500+110*j),.22)
for i in range(6): F.put(DR*B+i*.045,papier(.2),.35,random_(i))
for t,s in((13.98,-1),(15.12,1),(15.99,-1),(16.46,-1),(16.93,1)): ww(t+.06,1 if s<0 else 2,.8); F.put(t+.13,filt(bois(),2600),.6,.4*s); 
for t in(15.05,16.88): F.put(t,pop(880),.3); F.put(t+.08,pop(1320),.28)
ww(14.36,2,.4); F.put(17.52,bois(),.8); [F.put(a,filt(bois(),1500),.6+.1*i) for i,a in enumerate((17.92,18.24,18.54))]; F.put(12.98,papier(.3),.9); F.put(12.98,bois(),.5); F.put(17.55,filt(impact(.5),900),.7)
for t in(3.74,5.62,8.12): F.put(t,filt(bois(),2200),.65); F.put(t,clic(),.4)
t=tt(.7); F.put(18.42,filt(rng.normal(size=len(t)),[90,420],'band')*(t/.7)**1.5*np.sign(np.sin(2*np.pi*31*t)),.8)
F.put(19.15,impact(.9),1.); F.put(19.16,bois(),.9)
for j in range(14): F.put(19.2+j*.03,clic(),.3*np.exp(-j*.13),random_(j))
F.put(19.82,papier(.25),.5); F.put(20.156,pop(990),.35); F.put(20.236,pop(1480),.3)
for i in range(11): F.put(21.32+i*.085+.22,pop(1200-55*i,.06),.18,random_(i)); F.put(21.32+i*.085+.1,papier(.14),.25,random_(i))
for t in(22.3,22.48): F.put(t,papier(.3),.8); F.put(t+.05,filt(bois(),1800),.5)
ww(23.12,2,.7); F.put(23.2,bois(),1.); F.put(24.84,bois(),1.2)
t=tt(.9); ir=np.stack([rng.normal(size=len(t))*np.exp(-t*7) for _ in'gd'],1); ir=filt(ir.T,[250,6000],'band').T; ir/=np.sqrt((ir**2).sum(0))
rev=lambda x,g:x+g*np.stack([fftconvolve(x[:,c],ir[:,c])[:N] for c in(0,1)],1)
pump=np.ones(N); x=np.arange(N)/R
for i in range(DR,53):
    if not 45<=i<49: u=x-i*B; m=(u>=0)&(u<B*.6); pump[m]=np.minimum(pump[m],.35+.65*(u[m]/(B*.6))**.7)
M.x*=pump[:,None]
sil=np.ones(N); a,b=int(11.7*R),int(DR*B*R); n=int(.03*R); sil[a:b]=0; sil[a-n:a]=np.linspace(1,0,n); 
mus=np.tanh(1.1*(D.x*.8+rev(M.x,.2)*.7))*sil[:,None]; fx=rev(F.x,.14)
# voix : (début, fin dans la prise ; instant dans le film)
V=[(.2,3.68,.15),(3.82,5.74,3.62),(5.8,8.26,5.5),(8.36,10.3,8.02),(10.44,11.16,10.02),(11.31,12.1,11.0),(12.12,12.87,12.17),(12.87,14.26,13.12),(14.24,15.33,14.52),(15.34,15.93,15.93),(15.95,16.44,16.42),(16.44,16.95,16.88),(16.98,18.5,17.5),(18.62,19.34,19.08),(19.38,20.3,20.13),(20.38,22.1,21.2),(22.24,23.0,23.2),(23.2,23.98,24.15)]
r,v=wavfile.read(sys.argv[1]); v=v.astype(float)/32768; vo=np.zeros(N)
for a,b,p in V:
    s=v[int(a/VIT*r):int(b/VIT*r)].copy(); n=int(.012*r); s[:n]*=np.linspace(0,1,n); s[-n:]*=np.linspace(1,0,n); i=int(p*R); m=min(len(s),N-i); vo[i:i+m]+=s[:m]
vo=filt(vo,70,'high'); vo+=.35*filt(vo,[2500,7000],'band'); e=np.sqrt(filt(vo**2,12,o=1).clip(0)); vo*=np.minimum(1.6,(.16/(e+.02))**.45); vo=np.tanh(1.9*vo/np.abs(vo).max())*.85
duck=1-.55*np.clip(filt(np.abs(vo),7,o=1)*9,0,1)
out=mus*.6*duck[:,None]+fx*.55*(.5+.5*duck[:,None])+np.stack([vo,vo],1)*.98
out=np.tanh(out*1.1); out/=np.abs(out).max()/.84; out[-int(.3*R):]*=np.linspace(1,0,int(.3*R))[:,None]
wavfile.write(sys.argv[2],R,(out*32767).astype(np.int16))

if len(sys.argv)>3: wavfile.write(sys.argv[3],R,(vo*32767).astype(np.int16))
