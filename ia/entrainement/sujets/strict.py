from regle import *
Cu=C[~shot]
for s in(-2,-3,-4,-5): print(s,'public',(pub[ordi].max(1)>s).mean().round(3),'tes photos',(Cu.max(1)>s).mean().round(3),'captures',(C[shot].max(1)>s).mean().round(3))
F=ImageFont.truetype('/System/Library/Fonts/Helvetica.ttc',13); rnd=random.Random(5); Zall=(pub-mu)/sd
i_=[i for i,p in enumerate(PH) if p]; per=[]
for i in i_:
    k=[j for j in np.flatnonzero((pub[:,i]>-4.6)&(pub[:,i]<-3)&(Zall[:,i]>2.5)) if pub[j].argmax()==i or pub[j,i]>pub[j].max()-1.5]; per.append((U[i],int(((pub[:,i]>-4)).sum()),rnd.sample(k,min(6,len(k)))))
for b in range(0,len(per),56):
    W=Image.new('RGB',(1800,1540),'white'); d=ImageDraw.Draw(W)
    for q,(u,c,js) in enumerate(per[b:b+56]):
        x0,y0=(q%4)*450,(q//4)*110; d.text((x0+3,y0+1),f'{u} ({c})',fill='black',font=F)
        for r,j in enumerate(js): W.paste(ImageOps.fit(Image.open(f[j]).convert('RGB'),(73,92)),(x0+r*74,y0+16))
    W.save(f'../sujets/st{b//56}.png')
