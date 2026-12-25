# Instruments et bruitages communs
import sys, numpy as np
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
from scipy.io import wavfile
R=48000; B=60/128; N=int(R*DUR); rng=np.random.default_rng(7)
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

random_=lambda i:(((i*37)%11)/10-.5)*1.4
