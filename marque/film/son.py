# Bande-son de l'enquête : voix + morceau composé ici (128 à la minute) + bruitages. Usage : son.py voix.wav sortie.wav [voix_seule.wav]
import sys, os, numpy as np
from scipy.io import wavfile
src=open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'outils_son.py')).read(); DUR=33.0; exec(src)
VIT=1; D,M,F=Piste(),Piste(),Piste(); DR=22; CH=55; FIN=64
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
HL=np.array([[0, 0], [1.62, 3.02], [3.95, 3.45], [4.1, 3.6], [4.98, 5.12], [5.15, 5.38], [5.25, 5.5], [6.7, 7.5], [6.85, 7.86], [7, 8], [7.5, 8.62], [8.2, 9.62], [8.4, 9.96], [8.6, 10.15], [9.4, 11], [9.75, 11.4], [10, 11.72], [10.3125, 12.1875], [11.2, 12.98], [13.55, 13.98], [14.8, 15.12], [15.47, 15.99], [15.94, 16.46], [16.4, 16.93], [20.95, 17.06], [21.2, 17.45], [22.35, 18.6], [22.65, 18.75], [23.25, 19.16], [23.65, 19.78], [24.1, 20.25], [27.9, 20.98], [28.2, 21.32], [29.1, 22.2], [29.6, 22.72], [30, 23.2], [30.75, 24.15], [31.4, 24.84], [33, 26.6]]); nv=lambda t: float(np.interp(t,HL[:,1],HL[:,0]))   # temps des scènes -> temps du film
RIF=[65,None,68,None,72,71,68,None,65,None,68,None,73,72,68,64]
M.put(0,nappe([41,48,53,56],5.4),.5); M.put(5.2,nappe([37,44,53,56],3.6),.5); M.put(8.5,nappe([40,46,52,55],1.55),.55)
for i in range(22):
    t=i*B
    if t<9.95:
        F.put(t,tic(3200 if i%2 else 2300),.45,.4*(-1)**i); D.put(t,K,.75 if i%2==0 else 0)
        if i>=8: D.put(t+B/2,H,.2); D.put(t+B*.75,H,.12)
        if i>=8 and i%2: D.put(t,Cl,.34)
        for z in range(2):
            n=RIF[(i*2+z)%16]
            if n: M.put(t+z*B/2,pizz(n),.34,.35*(-1)**z)
        if i%4==0: M.put(t,sub(29 if (i//4)%2==0 else 25,B*1.7),.42)
M.put(8.9,riser(1.0),.2)
# après : on lâche tout ; deuxième choc, plus haut, sur les gigas
MEL=[77,77,None,80,77,None,75,72, 77,77,None,80,84,83,80,None, 73,73,None,77,73,None,72,68, 76,76,None,79,76,79,82,None]; BAS=[29,29,25,28]
for i in range(DR,71):
    t=i*B; j=i-DR if i<CH else i-CH; monte=51<=i<CH; fin=i>=FIN; fort=CH<=i<FIN
    if t>25.4 and i<CH: continue
    b=BAS[(j//4)%4]
    if monte:
        for z in range(4 if i>=53 else 2): D.put(t+z*B/(4 if i>=53 else 2),Cl,.25+.12*(i-51))
        M.put(t,sub(b,B*1.8),.35); continue
    if not fin or i<70: D.put(t,K,1.)
    D.put(t+B/2,O,.26)
    if j%2: D.put(t,Cl,.85)
    if j%4==3: D.put(t+.75*B,K,.7)
    for z,d in((0,.5),(.75,.25),(1.5,.45)) if j%2==0 else (): M.put(t+z*B,sub(b,d*B*1.9),.62)
    for z in range(4): D.put(t+z*B/4,H,.2 if z%2 else .12,.35*(-1)**z)
    for z in range(2):
        n=MEL[(j*2+z)%32]
        if n:
            M.put(t+z*B/2,cloche(n-(12 if 35<=i<44 else 0)),.2,.2*(-1)**z)
            if fort: M.put(t+z*B/2,cloche(n+12),.1,-.3*(-1)**z)
M.put(23.95,riser(1.6),.42); D.put(DR*B,impact(),1.); D.put(CH*B,impact(1.6),1.5); D.put(CH*B+.14,impact(.7),.7); D.put(30.0,impact(.7),.7); D.put(31.4,impact(1.3),1.)
# bruitages
W=[whoosh(d) for d in(.34,.28,.42)]
brut=F.put; F.put=lambda t,*z: brut(nv(t),*z)
def ww(t,j=0,g=.5): F.put(t-(.34,.28,.42)[j]*.55,W[j] if j!=2 else W[j][:,::-1],g)
for t,g in((.02,.6),(10.96,.6),(11.4,.16)): F.put(t,obtu(),g)
for t in(3.62,5.55,8.03,10.6): ww(t,0,.6)

for j in range(16): F.put(3.95+j*.072,papier(.09),.42)
for i in range(14): F.put(5.86+i*.12+.085,papier(.07),.5,random_(i)); F.put(5.86+i*.12+.09,clic(),.28,random_(i))
for t in(8.62,9.0,9.4): F.put(t,papier(.2),.7)
for j,t in enumerate((8.95,9.31,9.67)): F.put(t,pop(500+110*j),.22)
for i in range(6): F.put(12.1875+i*.045,papier(.2),.35,random_(i))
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
F.put=brut
# ce qui est neuf
F.put(.04,pop(620,.14),.5); F.put(.16,pop(470,.16),.5); F.put(.75,riser(.86),.35); F.put(1.62,impact(.9),1.)
for j in range(70): F.put(1.62+2.2*(j/70)**1.3,papier(.09+.08*(j%3)),.4*(1-j/95),random_(j))
ww(16.6,2,.7)
for q in(16.95,17.62,18.3):
    for i in range(5): F.put(q+i*.07+.2,papier(.09),.42,random_(i))
    F.put(q+.45,filt(bois(),2200),.6); F.put(q+.45,clic(),.35)
ww(17.42,1,.35)
for q in(20.36,20.52,20.68): F.put(q,bois(),.9); F.put(q,clic(),.4)
ww(24.2,2,.7)
for j in range(80): F.put(24.05+1.55*(j/80)**.7,papier(.07),.2+.25*j/80,np.sin(j*.7)*.8)
for j in range(26): F.put(24.4+1.15*(j/26)**.75,pop(500+34*j,.05),.16+.004*j)
F.put(CH*B,bois(),1.3); F.put(CH*B+.14,bois(),1.1)
for j in range(40): F.put(CH*B+.04+j*.03,papier(.1),.34*np.exp(-j*.05),random_(j))
F.put(CH*B+.5,filt(bois(),1800),.7); ww(26.5,1,.4); F.put(27.13,pop(990),.35); F.put(27.21,pop(1480),.3)
t=tt(.9); ir=np.stack([rng.normal(size=len(t))*np.exp(-t*7) for _ in'gd'],1); ir=filt(ir.T,[250,6000],'band').T; ir/=np.sqrt((ir**2).sum(0))
rev=lambda x,g:x+g*np.stack([fftconvolve(x[:,c],ir[:,c])[:N] for c in(0,1)],1)
pump=np.ones(N); x=np.arange(N)/R
for i in range(DR,71):
    if not 51<=i<CH: u=x-i*B; m=(u>=0)&(u<B*.6); pump[m]=np.minimum(pump[m],.35+.65*(u[m]/(B*.6))**.7)
M.x*=pump[:,None]
sil=np.ones(N); n=int(.03*R)
for a,b in((10.0,DR*B),(25.6,CH*B)): a,b=int(a*R),int(b*R); sil[a:b]=0; sil[a-n:a]=np.linspace(1,0,n)
 
mus=np.tanh(1.1*(D.x*.8+rev(M.x,.2)*.7))*sil[:,None]; fx=rev(F.x,.14)
# voix : (début, fin dans la prise ; instant dans le film)
V=[(0.03, 1.19, 0.25), (1.52, 2.62, 1.57), (2.93, 4.02, 2.8), (4.36, 5.36, 4.05), (5.55, 7.0, 5.2), (7.18, 7.66, 6.85), (7.88, 8.62, 7.5), (8.88, 9.62, 8.5), (9.88, 10.57, 9.35), (10.79, 11.6, 10.29), (11.68, 12.88, 11.3), (13.0, 14.08, 12.75), (14.17, 15.32, 13.95), (15.51, 16.16, 16.8), (16.28, 16.85, 17.5), (16.97, 17.88, 18.1), (18.03, 18.8, 19.1), (18.97, 20.06, 19.95), (20.25, 21.48, 21.25), (21.6, 22.85, 22.55), (22.98, 23.66, 24.25), (23.73, 25.23, 25.75), (25.37, 27.01, 28.1), (27.19, 27.87, 29.98), (28.02, 28.79, 30.9)]
r,v=wavfile.read(sys.argv[1]); v=v.astype(float)/32768; vo=np.zeros(N)
for a,b,p in V:
    s=v[int(a/VIT*r):int(b/VIT*r)].copy(); n=int(.012*r); s[:n]*=np.linspace(0,1,n); s[-n:]*=np.linspace(1,0,n); i=int(p*R); m=min(len(s),N-i); vo[i:i+m]+=s[:m]
vo=filt(vo,70,'high'); e=np.sqrt(filt(vo**2,12,o=1).clip(0)); vo*=np.minimum(1.6,(.16/(e+.02))**.45); vo=np.tanh(1.25*vo/np.abs(vo).max())*1.02
duck=1-.55*np.clip(filt(np.abs(vo),7,o=1)*9,0,1)
out=mus*.6*duck[:,None]+fx*.55*(.5+.5*duck[:,None])+np.stack([vo,vo],1)*.98
out=np.tanh(out*1.1); out/=np.abs(out).max()/.84; out[-int(.3*R):]*=np.linspace(1,0,int(.3*R))[:,None]
wavfile.write(sys.argv[2],R,(out*32767).astype(np.int16))

if len(sys.argv)>3: wavfile.write(sys.argv[3],R,(vo*32767).astype(np.int16))
