# Les corrections du maître : planches de maitre.py. n = premier mot faux ; n:Sujet = faux, le bon est ... ; n? = on ne sait pas
import json
C="""7 13? 17:Parc et jardin 19:Parc et jardin 22 28 34:Plante 36:Fleurs 40 10 1? 44 53 59:Foule 60:Train et métro 61:Moto et scooter 63:Bijoux et montre 64 68 69:Rue 70 71:Montagne 78? 89 96:Ciel et nuages 97 98 99:Plante 100 102:Dessin et peinture 103 104:Bâtiments 105:Forêt 108:Rue 111:Groupe d'amis 113 115:Mer 117? 121:Parc et jardin 126? 128:Forêt 130 134:Portrait 140 145 146:Concert 148:Ordinateur 149:Graffiti 153? 159 161:Plante 164 167 174 175 176 178:Meubles 180 181 187:Groupe d'amis 199:Parc et jardin 203:Plat 204:Conférence 205 210 211 212:Magasin 213:Militaires 215:Lac et rivière 218:Vêtements 219 227? 228 229 232 234? 239:Monument
241:Portrait 246? 256 263:Dessin et peinture 268? 271 274:Portrait 275? 277:Animal sauvage 284? 291:Portrait 306:Animal sauvage 308:Statue 309:Groupe d'amis 311? 312 313:Dessert 317:Animal sauvage 321? 324:Plante 326:Groupe d'amis 337:Ongles et mains 340:Monument 348 350 366? 372? 374:Cuisine 390:Montagne 391 392? 397 398:Portrait"""
import re
faux={}; doute=set()
for m_ in re.finditer(r"(\d+)(\?|:([^\d\n]+?))?(?=\s+\d|\s*$)",C.replace('\n',' ')):
    k0=int(m_[1])-1
    if m_[2]=='?': doute.add(k0)
    else: faux[k0]=(m_[3] or '').strip() or None
liste=json.load(open('../sujets/maitre.json'))
# Deuxième leçon : lecon2.py
C2="""1:Salon 3? 4:Bâtiments 5? 8:Groupe d'amis 14:Statue 15:Groupe d'amis 16? 18? 19 20 25? 26:Concert 30? 34:Statue 36? 37 39 40:Monument 41:Groupe d'amis 42:Affiche 43 45:Dessin et peinture 50 51 53? 55:Plante 58 60 63:Portrait 64 66:Portrait 71:Montagne 73:Danse 75:Train et métro 79:Camion et engins 81? 86? 87:Chat 88 89 91? 92:Produits et emballages 93:Plante 95? 96? 97 99? 102 104? 107:Groupe d'amis 108 110:Foule 111:Graffiti 116 120:Groupe d'amis 127? 128:Portrait 129:Bâtiments 130? 132 134:Portrait 140 141? 142:Dessert 143:Outils et réparation 145? 147:Lac et rivière 153? 155 157:Vue d'avion 160:Selfie miroir 163? 165? 167:Dessin et peinture 170:Enfant 174:Bâtiments 176:Livre 179:Bâtiments 181 185:Plat 186:Dessin et peinture 194? 195? 199:Bâtiments 200?"""
faux2={}; doute2=set()
for m_ in re.finditer(r"(\d+)(\?|:([^\d\n]+?))?(?=\s+\d|\s*$)",C2):
    k0=int(m_[1])-1
    if m_[2]=='?': doute2.add(k0)
    else: faux2[k0]=(m_[3] or '').strip() or None
