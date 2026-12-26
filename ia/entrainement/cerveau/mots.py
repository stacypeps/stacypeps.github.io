import torch,open_clip,numpy as np
n='hf-hub:timm/ViT-B-16-SigLIP2-256'; m,_=open_clip.create_model_from_pretrained(n); tk=open_clip.get_tokenizer(n); m.eval()
T={
'meme':['a meme with text on top and bottom','a funny internet meme','an image macro with a caption','a joke image with text shared on social media'],
'visuel':['an inspirational quote on a plain background','a greeting card image with text saying happy birthday or good morning','an advertising flyer with text','an infographic','a social media post graphic with text','a logo on a plain background'],
'prix':['a photo of a price tag in a store','a photo of a product on a supermarket shelf with its price','a photo of a clothing label or tag','a photo of clothes on a rack in a store','a photo of a barcode on a package'],
'pensebete':['a photo of a parking spot number in a parking garage','a photo of a serial number label on a device','a photo of a wifi router label with password','a photo of a shipping label on a parcel','a photo of a medicine box','a photo of an electricity meter','a photo of opening hours on a shop door','a photo of a wifi password on paper'],
'diapo':['a photo of a presentation slide projected on a screen','a photo of a whiteboard with writing','a photo of a lecture slide in a classroom'],
'identite':['a photo of an identity card','a photo of a passport page','a photo of a driving license','a photo of a bank card','a photo of a health insurance card'],
'ticket':['a photo of a shopping receipt','a photo of a paper cash register receipt','a photo of an invoice or bill','a restaurant bill on a table'],
'document':['a photo of a document page','a photo of handwritten notes on paper','a photo of a restaurant menu','a photo of a book page','a scan of a letter','a boarding pass or paper admission ticket'],
'capture':['a screenshot of a phone app','a screenshot of a website','a screenshot of a computer screen','a screenshot of a chat conversation','a screenshot of a video game'],
'ecran':['a close-up photo of a computer monitor showing text','a photo of a TV screen','a photo of a laptop screen','a photo of a phone screen'],
'plat':['a photo of a plate of food','a photo of a meal in a restaurant','a photo of a drink or a coffee'],
'gens':['a photo of people','a selfie','a photo of a baby','a group photo of friends','a photo of a party','a wedding photo','a photo of a child playing','a portrait'],
'animal':['a photo of a dog','a photo of a cat','a photo of an animal'],
'lieu':['a photo of a landscape','a photo of a building','a photo of a street','a photo of a beach','a photo of a sunset','a photo of a monument','a photo of a room'],
'autre':['a photo of a car','a photo of a flower','a photo of an object','a photo of sports','a painting or drawing','a photo of a statue','a photo of a sign or a shop front','a photo of a train','a photo of coins and money','a photo of a book cover','graffiti on a wall','a photo of a bottle','a photo of an airplane','a photo of a machine','people watching a presentation','a 3D render or illustration','a photo of a concert','a photo of a plant','a photo of a clock','a photo of a toy','a macro photo of an insect','a photo of a truck','a photo of a bus','a photo of a cardboard box','a photo of shoes','a photo of a camera','a photo of the floor','a photo of fruit and vegetables','a photo of clothes','a photo of a vintage photograph','a comic book page','a photo of a poster on a wall','a photo of a gadget','a photo of a map','a t-shirt with a print','a photo of tools','a photo of packaging','a photo of an ipod or a music player','a photo of a calculator or a scale']}
P=[(k,p) for k,v in T.items() for p in v]
with torch.no_grad(): t=m.encode_text(tk([p for _,p in P]),normalize=True).numpy()
np.savez('../cerveau/mots.npz',t=t,k=np.array([k for k,_ in P]),p=np.array([p for _,p in P]),s=m.logit_scale.exp().item()); print(len(P),'phrases')
