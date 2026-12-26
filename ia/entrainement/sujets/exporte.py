import sys; sys.path[:0]=['../sujets']
import torch,open_clip,numpy as np,json,liste as L,plus
from regle import f,ordi,A
torch.set_grad_enabled(False); n='hf-hub:timm/ViT-B-16-SigLIP2-256'; m,_=open_clip.create_model_from_pretrained(n); tk=open_clip.get_tokenizer(n); m.eval()
T=[]; row=lambda p:(T.append(p),len(T)-1)[1]
G={'Snapchat et stories':'Snapchat,Story','Réseaux sociaux':'Instagram,TikTok,Tweet,Commentaires','Messages et discussions':'Discussion,Discussion avec une IA','Achats et annonces':'Commande,Achat en ligne,Vêtement en ligne,Annonce,Voiture à vendre,Immobilier','Banque et argent':'Banque,Bourse et crypto','Billets et trajets':'Billet,Itinéraire,QR code',
'Films et vidéos':'Film et série,YouTube,Anime et manga,Appel vidéo','Musique':'Musique','Jeux':'Jeu','Foot et paris sportifs':'Résultat de foot,Paris sportifs,Sport en vidéo','Cours et notes':'Cours en ligne,Notes,Calendrier,Tableau de chiffres,Code informatique','Web et e-mails':'Page web,Recherche Google,E-mail,Recette,Météo',"Écrans de l'iPhone":"Réglages,Écran d'accueil,Écran verrouillé,Erreur",'Images et mèmes':"Mème,Citation,Dessin,Logo,Image générée,Fond d'écran,Publicité,Visage de célébrité,Écran noir,Écran vide"}
OUT=set("Ticket de caisse,Facture et papier,Étiquette,Papier d'identité,Carte bancaire,Argent,Prix en magasin,Tableau,Diapo,Télé,Jeu vidéo sur écran,Écran d'ordinateur,Photo noire,Photo floue,Photo de poche,Coiffure,Désert,Clés,Danse,Meuble,Blessure,Barbe".split(','))
FIN=set("Ordinateur,Téléphone,Livre,Notes manuscrites,Cours et exercices,Affiche,Menu,Colis,Médicament,Restaurant,Fête et soirée,Classe et école,Bureau,Ongles et mains,Graffiti,Maquillage,Tatouage,Parfum,Anniversaire,Chambre,Salle de bain,Magasin,Courses,Outils et réparation,Câbles et électronique,Hôpital,Bijoux et montre,Selfie miroir,Statue,Sac,Tenue,Chaussures".split(','))
GENS=set("Selfie,Selfie miroir,Portrait,Groupe d'amis,Bébé,Enfant,Mariage,Anniversaire,Fête et soirée,Maquillage,Tatouage,Ongles et mains,Tenue".split(','))
N={"Vêtements":"a t-shirt laid flat;a photo of a folded sweater;a jacket on a hanger;a hoodie laid on the floor;a pair of jeans laid flat;a tracksuit laid flat;clothes for sale;a close-up of clothing fabric;a shirt on a bed;a puffer jacket;a football jersey laid flat",
"Marques et étiquettes de vêtements":"a close-up of a clothing brand tag;a clothing size label;an embroidered logo on clothing",
"Chaussures":"a pair of sneakers;a photo of shoes;a sneaker held in a hand;sneakers in a shoe box;the sole of a shoe",
"Colis":"a cardboard box;a parcel ready to ship;a shipping label on a package;a plastic mailing bag",
"Personnes en entier":"a man standing;a woman standing;a full body photo of a person;a person posing outdoors",
"Torse et muscles":"a shirtless man;a man flexing his muscles;a photo of abs",
"Jambes et pieds":"a photo of feet;a photo of legs",
"Mur et sol":"a photo of a wall;a photo of a floor;a photo of a ceiling;floor tiles",
"Ville et immeubles":"an apartment building;a city skyline;tall buildings;a house",
"Électroménager":"a washing machine;a refrigerator;a microwave oven;a kitchen appliance",
"Cosmétiques et soins":"a cosmetic product;a skincare bottle;a tube of cream;a shampoo bottle",
"Emballages et produits":"a product in its packaging;a food package;a box of a product",
"Boissons en bouteille":"a plastic bottle;a can of soda;a bottle of water",
"Écran de voiture et compteur":"a car speedometer;a car infotainment screen",
"Foule":"a crowd of people;people in the street","Drapeau":"a flag","Affiches et enseignes":"a store sign;a billboard;a neon sign"}
M={"Vêtements":("Vêtements",-4.5),"Ville et immeubles":("Bâtiments",-5.5),"Électroménager":("Électroménager",-5.),"Cosmétiques et soins":("Cosmétiques et soins",-5.5),"Emballages et produits":("Produits et emballages",-5.),"Boissons en bouteille":("Bouteilles et canettes",-5.),"Foule":("Foule",-5.),"Affiches et enseignes":("Enseignes",-5.)}
P0=dict(L.lire(L.PHOTO)); P0["Chaussures"]+=N["Chaussures"].split(';'); PLUSF={"Chaussures":-4.5}
for a,(b,lim) in M.items(): P0[b]=N[a].split(';'); PLUSF[b]=lim
# Après le test fait par un autre juge : « Personnes debout » n'est pas un mot de galerie, et des sujets manquaient
P0["Portrait"]+=N["Personnes en entier"].split(';'); PLUSF["Portrait"]=-4.5
P0["Basket et volley"]=P0.pop("Basket")+["a photo of a volleyball game"]; P0["Football et rugby"]=P0.pop("Football")+["an american football game","a rugby match"]
NEUF={"Conférence":"a person giving a presentation on stage;a speaker at a conference;a panel of speakers at a table","Musique et instruments":"a person playing guitar;a musical instrument;musicians playing instruments;a piano","Animaux de la ferme":"cows in a field;sheep in a field;goats;chickens;a pig","Reptile et grenouille":"a photo of a lizard;a photo of a snake;a photo of a frog;a turtle","Course à pied":"people running a race;a runner in a marathon","Camion et engins":"a truck;an excavator;a tractor;construction vehicles","Place de parking":"a parking garage;cars parked in an underground parking lot","Meubles":"a sofa;a wooden table;a chair;a wardrobe;furniture for sale","Noël":"a decorated christmas tree;christmas presents","Valise et bagages":"a suitcase;luggage","Danse":"people dancing;a dancer performing","Militaires":"soldiers in uniform","Carte et plan":"a map;a subway map","Dessin et peinture":"a drawing on paper;a pencil sketch;a painting"}
for a,b in NEUF.items(): P0[a]=b.split(';'); PLUSF[a]=-4.
PLUSF|={"Animal sauvage":-6.,"Combat":-6.,"Piscine":-6.,"Mariage":-5.5,"Jouet":-5.5,"Plante":-5.5,"Meubles":-5.,"Parc et jardin":-5.}   # vu sur des photos limites : elle avait raison et se taisait
OUT-={"Danse"}
GENS|={"Foule","Conférence","Course à pied","Danse","Militaires"}; assert OUT|FIN|GENS<=set(P0)
ph=[{'name':a,'rows':[row(p) for p in ps],'floor':PLUSF.get(a,-3. if a in FIN else -4.),'people':a in GENS} for a,ps in P0.items() if a not in OUT]
assert len({x['name'] for x in ph})==len(ph)
sh=dict(L.lire(L.SHOT)); sr={a:[row(p) for p in ps] for a,ps in sh.items()}; assert set(sh)=={x for v in G.values() for x in v.split(',')},set(sh)^{x for v in G.values() for x in v.split(',')}
gr=[{'name':a,'rows':[r for x in v.split(',') for r in sr[x]]} for a,v in G.items()]
words=[{'names':[a.lower()],'rows':next((x['rows'] for x in ph if x['name']==a),None) or [row(p) for p in ps]} for a,ps in P0.items()]+[{'names':[a.lower()],'rows':r} for a,r in sr.items()]
for a,b in plus.lire(): words.append({'names':a,'rows':[row(b if b.startswith('screenshot') else 'a photo of '+b)]})
t=torch.cat([m.encode_text(tk(T[i:i+128]),normalize=True) for i in range(0,len(T),128)]).numpy(); s,b=m.logit_scale.exp().item(),m.logit_bias.item()
E=np.concatenate([x['e'] for x in A]).astype('float32')[ordi]; Q=E@t.T*s+b
for x in ph: z=Q[:,x['rows']].max(1); x['mean']=round(float(z.mean()),3); x['sd']=round(float(z.std()),3)
for x in words: x['screen']=T[x['rows'][0]].startswith(('a screenshot','screenshot')); z=Q[:,x['rows']].max(1); x['mean']=round(float(z.mean()),3); x['sd']=round(float(z.std()),3)
R='/Users/marwaneelkarte/Desktop/TRI/tri-ios/ios/Resources/'
t.astype('<f2').tofile(R+'Sujets.bin'); json.dump({'scale':s,'bias':b,'photos':ph,'groups':gr,'words':words},open(R+'Sujets.json','w'),ensure_ascii=False,separators=(',',':')); print(t.shape,len(ph),len(gr),len(words))

# compte sur la galerie : des nombres seulement
g=[np.load(f'../sujets/g{i}.npz') for i in(0,1)]; n=np.concatenate([x['n'] for x in g]); e=np.concatenate([x['e'] for x in g]).astype('float32'); liste={r['n']:r for r in json.load(open('../galerie/liste.json'))}
shot=np.array([liste[i]['shot'] for i in n]); X=e@t.T*s+b; Z=np.stack([X[:,x['rows']].max(1) for x in ph],1); zs=(Z-[x['mean'] for x in ph])/[x['sd'] for x in ph]; fl=np.array([x['floor'] for x in ph])
ok=((Z>fl)&(zs>2.5))|((Z>fl-2)&(zs>5)); ok&=Z>=Z.max(1,keepdims=True)-4
sg=lambda q:1/(1+np.exp(-q)); H=np.stack([sg(X[:,x['rows']]).sum(1) for x in gr],1); best=H.argmax(1); hi=H.max(1)
scr=(~shot)&(hi>.12)&(H.max(1)>1.5*sg(Z.max(1)))
print('photos',(~shot).sum(),'avec sujet',(ok.any(1)&~scr&~shot).sum(),'images d ecran recues',scr.sum(),'aucun',(~ok.any(1)&~scr&~shot).sum())
print(sorted([(int((ok[~shot&~scr][:,i]).sum()),x['name']) for i,x in enumerate(ph)],reverse=True)[:45]); print('recues',[(x['name'],int((scr&(best==i)).sum())) for i,x in enumerate(gr)])
for u in(.002,.005,.01,.03): print(u,'captures sans rangement',(shot&(hi<u)).sum())
print('captures',[(x['name'],int((shot&(best==i)&(hi>=.005)).sum())) for i,x in enumerate(gr)])
hp=np.stack([sg(Q[:,x['rows']]).sum(1) for x in gr],1).max(1); Zp=np.stack([Q[:,x['rows']].max(1) for x in ph],1); print('photos publiques prises pour un ecran',((hp>.12)&(hp>1.5*sg(Zp.max(1)))).mean())
