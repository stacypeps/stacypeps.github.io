# Test final sur des photos jamais vues : base test, ratés refabriqués, essai indépendant
import sys,json,torch,numpy as np
from entraine import *
def precis(m,dev='mps'):
    L=[(p,c) for p,c in json.load(open('data/base.json'))['test']]; k,c,a,b=evalue(m,L,dev,[0,1,2,3]); n=k==0; s=a[n].argmax(1); v=c[n]
    print('CONTENU (lignes = vrai, colonnes = réponse)',C)
    for i in range(5): print(' ',C[i].ljust(9),[int(((v==i)&(s==j)).sum()) for j in range(5)],'%.0f %%'%(100*((v==i)&(s==i)).sum()/(v==i).sum()))
    t=b.argmax(1); print('DÉFAUT',D)
    for i in range(4): print(' ',D[i].ljust(9),[int(((k==i)&(t==j)).sum()) for j in range(4)],'%.1f %%'%(100*((k==i)&(t==i)).sum()/(k==i).sum()))
    # seuil : au plus 0,5 % de photos normales dérangées pour chaque proposition
    nn=n&(c==0); print('SEUILS à 0,5 % de fausses alertes sur',int(nn.sum()),'photos normales'); S={}
    for j,q in list(enumerate(C))[1:]:
        x=a[nn][:,j].sort().values; th=max(.5,x[int(len(x)*.995)].item()); S[q]=th; print('  %-9s seuil %.2f trouve %.0f %%'%(q,th,100*(a[n&(c==j)][:,j]>th).float().mean()))
    for j,q in list(enumerate(D))[1:]:
        x=b[n][:,j].sort().values; th=max(.5,x[int(len(x)*.995)].item()); S[q]=th; print('  %-9s seuil %.2f trouve %.0f %%'%(q,th,100*(b[k==j][:,j]>th).float().mean()))
    return S
def ouvre(f):
    z=torch.load(f); m=Petite(z['nom'],False); m.load_state_dict(z['poids']); return m
if __name__=='__main__': json.dump(precis(ouvre(sys.argv[1]).to('mps')),open('seuils.json','w'))
