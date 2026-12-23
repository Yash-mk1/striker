# Epic/legendary skin art (cut + pieces: the supplied emblem pictures, tiles: gun artwork, emb: emblems, snd: kill sounds). Set U to the folder with the original pictures and sounds.
import numpy as np, cv2
from PIL import Image
from scipy import ndimage as nd
U='/mnt/user-data/uploads/'
def key(path,crop=None):
    a=np.asarray(Image.open(path).convert('RGB')).astype(np.int16)
    mx=a.max(2); mn=a.min(2)
    grey=(mx-mn<=9)&(mx>=20)&(mx<=48)        # the dark checker / flat backdrop
    # background = grey regions of some size (tiny grey spots inside the art stay)
    lab,n=nd.label(nd.binary_opening(grey,iterations=1)); sz=nd.sum(np.ones_like(lab),lab,range(1,n+1))
    bg=np.isin(lab,1+np.flatnonzero(sz>350)); bg=nd.binary_dilation(bg,iterations=2)&grey|bg
    return a.astype(np.uint8),bg
for n,f in dict(nightmare='ee05b9be',magma='1b88adc4',devil='2415ff2c').items():
    a,bg=key(U+f+'-image.png'); fg=nd.binary_fill_holes(~bg) if n=='x' else ~bg
    fg=nd.binary_opening(fg,iterations=1)
    lab,k=nd.label(fg,structure=np.ones((3,3))); sz=nd.sum(fg,lab,range(1,k+1)); o=np.argsort(-sz)[:16]
    print(n,a.shape,[(int(i+1),int(sz[i]),[int(v) for v in nd.center_of_mass(fg,lab,i+1)]) for i in o if sz[i]>60])
    vis=np.where(fg[...,None],a,np.array([0,150,60],np.uint8)); Image.fromarray(vis.astype(np.uint8)).save(n+'_k.png')
E=[Image.open(x+'_k.png') for x in('nightmare','magma','devil')]
S=Image.new('RGB',(1480,490)); x=0
for e in E: S.paste(e,(x,0)); x+=e.width+5
S.save('k.png')
