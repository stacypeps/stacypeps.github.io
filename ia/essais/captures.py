import glob,random
from PIL import Image,ImageDraw,ImageFont,ImageFilter,ImageOps
r=random.Random(3); F='/System/Library/Fonts/SFNS.ttf'; W,H=1206,2622
P=sorted(glob.glob('../ia/data/img/test/normale/*.jpg')); A=['Réglages','Photos','App Store','Safari','Messages','Téléphone','Mail','Musique','Calendrier','Horloge','Météo','Notes','Plans','WhatsApp','Instagram','TikTok','Snapchat','YouTube','Spotify','BNP','Yuka','SNCF','Doctolib','Pronote']
def fond(): return ImageOps.fit(Image.open(r.choice(P)).convert('RGB'),(W,H)).filter(ImageFilter.GaussianBlur(3))
def barre(d,c,h): d.text((150,70),h,font=ImageFont.truetype(F,50),fill=c)
def ph(d,x,y,t,s,c): d.text((x,y),t,font=ImageFont.truetype(F,s),fill=c,anchor='mm',stroke_width=1 if s>100 else 0,stroke_fill=(60,60,60))
for i in range(24):
    h=f'{r.randint(0,23):02d}:{r.randint(0,59):02d}'
    a=fond(); d=ImageDraw.Draw(a); ph(d,W/2,300,r.choice(['samedi 26 décembre','Lun. 4 mai','Tuesday 9 June','jeudi 12 mars']),60,'white'); ph(d,W/2,470,h,r.choice([270,300]),'white')
    if i%3==0: d.rounded_rectangle((50,1700,W-50,1900),50,fill=(230,230,235)); d.text((220,1740),'Messages',font=ImageFont.truetype(F,44),fill='black'); d.text((220,1800),'Nouveau message',font=ImageFont.truetype(F,42),fill='black')
    a.save(f'oui/lock__s{i}.png')
    a=fond(); d=ImageDraw.Draw(a); barre(d,'white',h); l=A[:]; r.shuffle(l)
    for k,n in enumerate(l[:r.choice([12,16,20,24])]):
        x=170+(k%4)*290; y=330+(k//4)*330; d.rounded_rectangle((x-90,y-90,x+90,y+90),44,fill=tuple(r.randint(30,250) for _ in range(3))); ph(d,x,y+125,n,36,'white')
    a.save(f'oui/home__s{i}.png')
    c=r.choice([(0,0,0),(255,255,255),(28,28,30),(242,242,247)]); a=Image.new('RGB',(W,H),c); d=ImageDraw.Draw(a); fg='white' if c[0]<100 else 'black'; barre(d,fg,h); d.ellipse((960,75,1000,115),fill=fg); d.rounded_rectangle((400,H-26,W-400,H-14),6,fill=fg)
    if i%4==0: d.ellipse((W/2-40,H/2-40,W/2+40,H/2+40),outline=(140,140,140),width=9)
    a.save(f'oui/{"black" if c[0]<25 else "empty"}__s{i}.png')
# Pièges : écran presque vide mais avec un vrai contenu
for i,t in enumerate(['Code : 482 913','Je t’aime','Aucun résultat pour cette recherche','06 12 34 56 78','RDV 14:30 lundi']):
    a=Image.new('RGB',(W,H),(0,0,0) if i%2 else (255,255,255)); d=ImageDraw.Draw(a); c='white' if i%2 else 'black'; barre(d,c,'12:01'); ph(d,W/2,900,t,64,c); a.save(f'non/piege{i}.png')
