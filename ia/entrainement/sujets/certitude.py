src=open("../sujets/apprend.py").read().split("half=np.random")[0]; exec(src)
Z=np.load('../sujets/sur.npz'); E0,E1,M,bon,mal,idx=[Z[k] for k in('E0','E1','M','bon','mal','idx')]
def ordre(E):
    S=np.where(z>1,E,-99.); S=np.maximum(S,np.where((X>fl-3)&(z>1.5),1+X-fl,-99.)); return S,np.argsort(-S,1)
S0,o0=ordre(E0); S1,o1=ordre(E1); cle=json.load(open('../sujets/cle.json'))
# Mon jugement à l'aveugle : photos à un seul mot, fausses ; photos à deux mots, (premier juste, second juste)
F1=set(map(int,"4 8 11 14 26 32 39 51 58 65 75 99 101 109 114 118 119 136 138 143 148 158".split()))
D={}
for l in """19 01,22 11,24 10,48 11,52 01,72 10,74 10,82 11,91 11,94 00,100 00,105 11,113 10,125 00,127 01,129 01,133 00,140 10,145 10,147 11,153 10,
161 10,162 11,163 11,164 11,165 01,166 10,167 10,168 11,169 11,170 00,171 01,172 10,173 10,174 10,175 11,176 10,177 10,178 10,179 01,180 01,181 11,183 01,184 11,185 01,186 00,187 10,188 11,189 11,190 10,191 01,192 00,193 01,194 10,195 11,196 01,197 01,198 10,199 11,200 01,
201 01,202 10,203 10,204 01,205 11,206 11,207 00,208 11,209 00,210 10,211 11,212 00,213 01,214 01,215 01,216 11,217 01,218 10,219 10,220 01,221 01,222 00,223 01,224 10,225 01,226 01,227 10,228 11,229 11,230 11,231 10,232 10,233 11,234 11,235 11,236 01,237 00,238 11,239 00,240 01""".replace('\n','').split(','):
    k,v=l.split(); D[int(k)]=(v[0]=='1',v[1]=='1')
J0={};J1={}
for k,(i,g) in enumerate(cle,1):
    if k==182: continue
    a_,b_=D.get(k,(k not in F1,)*2); J0[k],J1[k]=(a_,b_) if g else (b_,a_)
e=[k for k in J0 if k<=160]; q=[k for k in J0 if k>160]
print('EXAMEN 160 premier mot juste : avant',np.mean([J0[k] for k in e]).round(3),'apres',np.mean([J1[k] for k in e]).round(3)); print('80 photos ou elles different : avant',np.mean([J0[k] for k in q]).round(3),'apres',np.mean([J1[k] for k in q]).round(3))
hum=np.array([x['people'] for x in ph])
def traits(S,o,E,i): 
    a,b_=o[i,0],o[i,1]; return [S[i,a],min(S[i,a]-max(S[i,b_],-9),6),min(max(X[i,a]-fl[a],-8),6),min(z[i,a],8),float(hum[a])*S[i,a]/3,min(max(E[i,a],-6),8)]
def jeu(S,o,E,J,old):
    A=[];y=[]
    for i in idx:
        if not M[i]: continue
        w=o[i,0]
        if bon[i,w]: y.append(1)
        elif mal[i,w]: y.append(0)
        else: continue
        A.append(traits(S,o,E,i))
    return np.array(A),np.array(y)
def log(A,y,l=1.):
    m_,s_=A.mean(0),A.std(0)+1e-6; B=np.c_[(A-m_)/s_,np.ones(len(A))]; w=np.zeros(B.shape[1])
    for _ in range(50):
        p_=1/(1+np.exp(-B@w)); w-=np.linalg.solve(B.T@(B*(p_*(1-p_))[:,None])+l*np.eye(len(w)),B.T@(p_-y)+l*w)
    return lambda A:1/(1+np.exp(-np.c_[(A-m_)/s_,np.ones(len(A))]@w)),(w[:-1]/s_,w[-1]-(w[:-1]/s_*m_).sum())
norm=np.array(['/normale/' in x for x in f]); neuf=np.flatnonzero(norm&~M)
def V(E): return regle(Xv,zv,E)
for nm,S,o,E,J in(('avant',S0,o0,E0,J0),('apres',S1,o1,E1,J1)):
    v=V(E); ie=np.array([cle[k-1][0] for k in e]); je=np.array([J[k] for k in e]); dit=(v[ie].max(1)>-50); print(nm,'regle actuelle : parle',dit.mean().round(3),'juste',je[dit].mean().round(3),'juste quand elle se tait',je[~dit].mean().round(3))
    A,y=jeu(S,o,E,J,0); g,_=log(A,y); pe=g(np.array([traits(S,o,E,i) for i in ie])); tous=g(np.array([traits(S,o,E,i) for i in neuf]))
    for t_ in(.6,.7,.75,.8,.85,.9): d=pe>t_; print('   seuil',t_,'parle',d.mean().round(3),'juste',je[d].mean().round(3),'| parle sur toutes les photos',(tous>t_).mean().round(3),'justesse attendue',tous[tous>t_].mean().round(3))
