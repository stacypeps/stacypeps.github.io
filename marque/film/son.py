# Musique et bruitages, calculés ici : aucun son d'autrui. 120 à la minute, une noire = 30 images.
import math,random,wave,array
R=44100; T=18.0; N=int(R*T); L=[0.0]*N; D=[0.0]*N; random.seed(3)
def put(t,s,g=1,pan=0):
    i=int(t*R); a=g*(1-max(0,pan)); b=g*(1+min(0,pan))
    for k,v in enumerate(s):
        if 0<=i+k<N: L[i+k]+=v*a; D[i+k]+=v*b
def kick(d=.32):
    o=[];p=0
    for k in range(int(R*d)):
        t=k/R; p+=2*math.pi*(46+130*math.exp(-t*38))/R; o.append(math.tanh(1.7*math.sin(p))*math.exp(-t*9)*min(1,(d-t)*60))
    return o
def noise(d,decay,lo,hi):
    o=[];a=b=0
    for k in range(int(R*d)):
        x=random.uniform(-1,1); a+=hi*(x-a); b+=lo*(a-b); o.append((a-b)*math.exp(-k/R*decay))
    return o
def swish(d=.26):
    o=[];a=b=0
    for k in range(int(R*d)):
        u=k/(R*d); c=.06+.5*math.sin(math.pi*u)**2; x=random.uniform(-1,1); a+=c*(x-a); b+=.35*c*(a-b); o.append((a-b)*math.sin(math.pi*u)**1.5)
    return o
def tone(f,d,dec,h=(1,.35,.12)):
    n=int(R*d); return [sum(g*math.sin(2*math.pi*f*(i+1)*k/R) for i,g in enumerate(h))*math.exp(-k/R*dec)*min(1,k/90)*min(1,(n-k)/300) for k in range(n)]
K=kick(); H=noise(.05,90,.55,.95); C=noise(.2,24,.12,.6); W=[swish() for _ in range(4)]; pop=tone(520,.07,60)
thud=[a+b for a,b in zip(kick(.6)[:int(R*.5)],[.5*x for x in noise(.5,14,.02,.25)])]
b=.5
bass=[55,55,65.41,55,49,49,65.41,73.42]; notes={f:tone(f,.2,7,(1,.5,.25,.1)) for f in set(bass)}
for i in range(36):
    t=i*b
    if 9<=i<11 or i==30: continue          # le vide autour de « Bazarde » et avant le logo
    if i>=33: break
    put(t,K,.62)
    if i>=3:
        put(t+b/2,H,.35,.25)
        if i%2: put(t,C,.5)
    if i>=11:
        put(t+b/4,H,.16,-.3); put(t+3*b/4,H,.16,.3)
        f=bass[(i//2)%8]; put(t+b/2,notes[f],.42); put(t+3*b/4,notes[f],.3)
for j,f in enumerate([90,150,195,225,240,249,258,392,437,467,497]): put(f/60-.03,W[j%4],1.0,-.35)
put(557/60-.03,W[1],.9,.45); put(609/60-.03,W[2],1,-.35)
for f in (0,100,160,205): put(f/60,pop,.16)
put(270/60,thud,1.05); put(345/60-.1,W[3],.7)
put(616/60,pop,.25); put(750/60,thud,.5)
for k in range(12): put(778/60+k*.055,tone(900-45*k,.03,90),.1)
put(812/60,pop,.35)
put(930/60,thud,.7); put(960/60,thud,1.0)
for j,f in enumerate((220,329.63,440)): put(960/60+j*.004,tone(f,1.7,2.6,(1,.3,.1)),.17,(-.2,0,.2)[j])
m=max(max(map(abs,L)),max(map(abs,D)))
o=array.array('h')
for k in range(N):
    e=min(1,(N-k)/(R*.3))
    for x in (L[k],D[k]): o.append(int(32000*e*math.tanh(1.5*x/m*1.15)/math.tanh(1.725)))
w=wave.open('public/son.wav','wb'); w.setparams((2,2,R,0,'NONE','')); w.writeframes(o.tobytes()); w.close()
