import os,torch,timm,json,sys,time,numpy as np,torch.nn as nn,torch.nn.functional as F
from torch.utils.data import DataLoader,WeightedRandomSampler
from donnees import *
class Petite(nn.Module):
    def __init__(s,nom,pre=True):
        super().__init__(); s.b=timm.create_model(nom,pretrained=pre,num_classes=0,drop_rate=0); s.b.eval()
        with torch.no_grad(): n=s.b(torch.zeros(1,3,T,T)).shape[1]
        s.d=nn.Dropout(.2); s.c=nn.Linear(n,5); s.q=nn.Linear(n,4)
    def forward(s,x): f=s.d(s.b(x)); return s.c(f),s.q(f)
def evalue(m,L,dev,quoi):
    m.eval(); R=[]
    with torch.no_grad():
        for d in quoi:
            for x,c,q in DataLoader(Base([(p,c,d) for p,c in L],False),64,num_workers=4):
                a,b=m(x.to(dev)); R.append((torch.full((len(x),),d),c.clone(),a.softmax(1).cpu(),b.softmax(1).cpu()))
    return [torch.cat(z) for z in zip(*R)]
if __name__=='__main__':
    nom,ep,sortie=sys.argv[1],int(sys.argv[2]),sys.argv[3]; torch.manual_seed(0); dev='mps'; torch.mps.set_per_process_memory_fraction(.45); J=json.load(open('data/base.json'))
    tr=J['train'] if len(sys.argv)<5 else J['train'][:int(sys.argv[4])]
    n=np.bincount([c for _,c in tr],minlength=5); part=np.array([.42,.12,.17,.17,.12]); w=[part[c]/n[c] for _,c in tr]
    m=Petite(nom); dep=os.environ.get('DEPART'); lr=(6e-4,3e-3)
    if dep: m.load_state_dict(torch.load(dep)['poids']); lr=(2.5e-4,5e-4)
    m=m.to(dev); print(nom,round(sum(p.numel() for p in m.parameters())/1e6,1),'M',flush=True)
    tete=[p for k,p in m.named_parameters() if k[:2] in('c.','q.')]; corps=[p for k,p in m.named_parameters() if k[:2] not in('c.','q.')]
    dl=DataLoader(Base([(p,c,0) for p,c in tr],True),48,sampler=WeightedRandomSampler(w,len(tr)),num_workers=5,prefetch_factor=2,persistent_workers=True,drop_last=True)
    op=torch.optim.AdamW([{'params':corps,'lr':lr[0]},{'params':tete,'lr':lr[1]}],weight_decay=.03); sch=torch.optim.lr_scheduler.OneCycleLR(op,list(lr),total_steps=ep*len(dl),pct_start=.15)
    ema=timm.utils.ModelEmaV3(m,decay=.998,use_warmup=True); mieux=0
    for e in range(ep):
        m.train(); t=time.time(); s=0
        for it,(x,c,d) in enumerate(dl):
            if it%50==49: torch.mps.empty_cache()
            x,c,d=x.to(dev),c.to(dev),d.to(dev); a,b=m(x); l=F.cross_entropy(a,c,ignore_index=-1,label_smoothing=.05)+F.cross_entropy(b,d,label_smoothing=.03)
            op.zero_grad(); l.backward(); nn.utils.clip_grad_norm_(m.parameters(),2.); op.step(); sch.step(); ema.update(m); s+=l.detach()
        tt=time.time()-t; torch.mps.empty_cache(); k,c,a,b=evalue(ema.module,J['val'],dev,[0,1]); net=k==0
        A=[(a[net].argmax(1)[c[net]==i]==i).float().mean().item() for i in range(5)]; Q=[(b.argmax(1)[k==i]==i).float().mean().item() for i in(0,1)]; n0=np.mean(A+Q)
        print(e+1,'perte %.3f'%(s.item()/len(dl)),'contenu',[round(z,3) for z in A],'nette/floue',[round(z,3) for z in Q],'moyenne %.4f'%n0,round(tt),'s',flush=True)
        if n0>=mieux: mieux=n0; torch.save({'nom':nom,'poids':ema.module.state_dict()},sortie)
