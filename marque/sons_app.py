# Les bruits du balayage, calculés comme de vrais objets : un choc doux fait vibrer une matière, puis elle s'éteint.
# python3 marque/sons_app.py <carte|bois|bulle> <dossier>   (numpy)
import wave,sys,os,numpy as np
F=48000
# (fréquence, force, extinction en ms) de chaque vibration ; contact = durée du choc en ms : plus il est long, plus c'est doux
FAMILLES={
 # photo cartonnée posée sur une pile, carton qu'on écarte, deux coups de crayon
 'carte':{'garder':([(620,1,30),(1083,.42,20),(1737,.2,12),(2490,.07,7)],1.1,.10,None),
          'jeter':([(392,.75,30),(733,1,22),(1229,.26,13),(2080,.07,7)],1.5,.08,None),
          'favori':([(784,1,42),(1190,.35,28),(1897,.14,15)],1.0,.05,(1.5,.058,.75))},
 # petite lame de bois frappée par une mailloche en feutre
 'bois': {'garder':([(659,1,55),(1790,.3,16),(2620,.1,8)],1.3,0,None),
          'jeter':([(440,1,50),(1190,.42,16),(1810,.14,9)],1.7,0,None),
          'favori':([(784,1,75),(2110,.22,18),(3000,.05,8)],1.2,0,(1.5,.085,.8))},
 # goutte : la note monte un peu, comme une bulle qui se ferme
 'bulle':{'garder':([(600,1,32),(1205,.12,15)],1.8,0,None,.28),
          'jeter':([(470,1,36),(945,.14,16)],2.2,0,None,-.22),
          'favori':([(700,1,34),(1405,.12,15)],1.8,0,(1.5,.075,.85),.25)}}
NIVEAU={'garder':-13,'jeter':-13.5,'favori':-14.5}
def choc(modes,contact,papier,glisse,r,vf):
    n=int(F*.26); t=np.arange(n)/F; o=np.zeros(n)
    for f,a,d in modes:
        f*=vf*(1+r.uniform(-.004,.004)); ph=2*np.pi*np.cumsum(f*(1+glisse*(1-np.exp(-t/.03))))/F
        o+=a*r.uniform(.92,1.08)*np.sin(ph)*np.exp(-t/(d/1000))
    if papier:   # frottement très discret, jamais au-dessus de 2 kHz : c'est l'aigu qui grésille
        b=np.fft.rfft(r.normal(0,1,n)); q=np.fft.rfftfreq(n,1/F); b*=np.exp(-((q-1100)/420)**2); b=np.fft.irfft(b,n); b/=abs(b).max()
        o+=papier*b*(t/.006)*np.exp(1-t/.006)
    p=np.sin(np.pi*np.arange(int(F*contact/1000))/int(F*contact/1000))**2; return np.convolve(o,p/p.sum())[:n]
def son(fam,nom,k):
    r=np.random.default_rng(100*k+len(nom)); m,contact,papier,double,*g=FAMILLES[fam][nom]; g=g[0] if g else 0
    vf=1+[0,.018,-.015,.009,-.022][k]; o=np.zeros(int(F*.36)); a=choc(m,contact,papier,g,r,vf); o[:len(a)]+=a
    if double: h,dt,v=double; b=choc([(f*h,x,d) for f,x,d in m if f*h<3200],contact,papier,g,r,vf); i=int(F*dt); o[i:i+len(b)]+=v*b
    s=o.copy()                                   # la table autour : trois échos minuscules et feutrés
    for ms,v in((7.3,.13),(12.9,.08),(21.7,.05)): i=int(F*ms/1000); s[i:]+=v*np.convolve(o,np.ones(14)/14)[:len(o)-i]
    S=np.fft.rfft(s,2*len(s)); q=np.fft.rfftfreq(2*len(s),1/F); S*=1/(1+(q/3000)**8)**.5; s=np.fft.irfft(S)[:len(s)]
    fin=np.nonzero(abs(s)>abs(s).max()*.004)[0][-1]; s=s[:fin]; L=int(F*.012); s[-L:]*=np.cos(np.linspace(0,np.pi/2,L))**2; s[:24]*=np.linspace(0,1,24)
    return s/abs(s).max()*10**((NIVEAU[nom]+[0,-.5,.3,-.3,.2][k])/20)
def ecrit(f,s): w=wave.open(f,'wb'); w.setparams((1,2,F,0,'NONE','')); w.writeframes(np.round(s*32767).astype('<i2').tobytes()); w.close()
if __name__=='__main__':
    for nom in NIVEAU:
        for k in range(5): ecrit(os.path.join(sys.argv[2],f'{nom}{k+1}.wav'),son(sys.argv[1],nom,k))
