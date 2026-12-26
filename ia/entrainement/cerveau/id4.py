import numpy as np,torch,torch.nn.functional as F,json
A=[np.load(f'../cerveau/v{i}.npz') for i in(0,1)]; f=np.concatenate([a['f'] for a in A]); e=np.concatenate([a['e'] for a in A]).astype('float32')
h=np.load('../cerveau/tete3.npz'); G=list(h['g']); z=F.gelu(torch.tensor(e@h['w1'].T+h['b1'])).numpy()@h['w2'].T+h['b2']; o=torch.tensor(z).softmax(1).numpy()[:,4]; n=np.load('../cerveau/neuf.npy')[:,4]
for s in(.15,.12,.1,.08,.05): print(s,'protégées',(n>s).sum(),'| sûres avant (>0.5) encore protégées',((o>.5)&(n>s)).sum(),'/',(o>.5).sum(),'| toutes celles d avant',((o>.15)&(n>s)).sum(),'/',(o>.15).sum())
P=np.load('../cerveau/neuf.npy'); J=json.load(open('../cerveau/texte.json')); ix={x:i for i,x in enumerate(f)}; I=[G.index(k) for k in('ticket','document','tableau','capture','ecran','prix','etiquette')]
for k,l in J.items(): q=P[[ix[x] for x in l]][:,I].sum(1); print(k,len(l),{s:int((q>s).sum()) for s in(.8,.9,.95,.98)})
