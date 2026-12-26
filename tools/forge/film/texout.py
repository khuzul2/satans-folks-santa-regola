import numpy as np,json
from PIL import Image
O=__file__.rsplit('/',4)[0]+'/assets/forged/characters/en_villager_film/en_villager_film_'
d=np.load('/tmp/film/tex2.npz'); f=lambda a:a[::-1]
def pad(a,n=0): return a
al=d['AL'].astype(np.float32); 
Image.fromarray(f(np.dstack([d['A'],d['AL']]))).save(O+'albedo.webp',quality=95,method=2,exact=True,alpha_quality=100)
Image.fromarray(f(d['N'])).save(O+'normal.webp',quality=95,method=2)
h=lambda a:a.reshape(2048,2,2048,2,*a.shape[2:]).mean((1,3)).astype(np.uint8)
Image.fromarray(f(h(d['R']))).save(O+'rough.png'); Image.fromarray(f(h(d['O']))).save(O+'ao.png'); Image.fromarray(f(h(d['M']))).save(O+'mask.png')
