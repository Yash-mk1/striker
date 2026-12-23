# Set U and SRC to the original emblem pictures.
# Splits the supplied kill emblems (ring + centre on a clear or white background) into the two banner pieces.
import numpy as np, cv2, sys
from PIL import Image
from scipy import ndimage as nd
U='/mnt/user-data/uploads/'; SRC=dict(neon='461307a0',galaxy='2652d674',tiger='9373aa1e',dragon='28ec24aa')
S=320; RR=112
def alpha(im):
    a=np.asarray(im.convert('RGBA')).astype(np.float32)
    if (a[...,3]<20).mean()>.15: return a[...,:3],a[...,3]/255
    mn=a[...,:3].min(2); w=mn>236; l,n=nd.label(w); z=np.bincount(l.ravel()); z[0]=0
    b=np.isin(l,[i for i in np.argsort(-z)[:6] if z[i]>4000]); al=np.where(b,0,1).astype(np.float32); edge=nd.binary_dilation(b,iterations=2)&~b; al[edge]=np.clip((255-mn[edge])/200,0,1); return a[...,:3],al
for n,f in SRC.items():
    im=Image.open(U+f+'-image.png'); rgb,al=alpha(im); H,W=al.shape
    l,k=nd.label(al>.35,structure=np.ones((3,3))); z=np.bincount(l.ravel()); z[0]=0; o=np.argsort(-z)[:6]
    box={i:nd.find_objects((l==i).astype(np.uint8))[0] for i in o if z[i]>300}; ring=max(box,key=lambda i:(box[i][0].stop-box[i][0].start)*(box[i][1].stop-box[i][1].start)); core=max((i for i in box if i!=ring),key=lambda i:z[i])
    print(n,im.size,im.mode,'clear',round(float((al<.05).mean()),2),'parts',[int(z[i]) for i in box],'ring',int(z[ring]),'core',int(z[core]))
    rm=l==ring; yy,xx=np.mgrid[:H,:W]; h=nd.binary_fill_holes(rm)&~rm; hl,_=nd.label(h); hz=np.bincount(hl.ravel()); hz[0]=0; hole=hl==hz.argmax()
    cy,cx=nd.center_of_mass(hole); rin=np.sqrt(hole.sum()/np.pi); rout=np.sqrt(nd.binary_fill_holes(rm).sum()/np.pi); rad=(rin+rout)/2; print('   centre %.0f %.0f  inner %.0f outer %.0f'%(cx,cy,rin,rout))
    q=RR/rad; own=nd.distance_transform_edt(~(rm|(l==core)),return_distances=False,return_indices=True); lab=l[own[0],own[1]]
    for name,i in(('ring',ring),('core',core)):
        a=np.where(lab==i,al,0); i_=nd.distance_transform_edt(a<.6,return_distances=False,return_indices=True); c=rgb[i_[0],i_[1]]       # edge colour from solid paint: no white fringe
        p=np.dstack([c*a[...,None],a*255]); M=np.float32([[q*4,0,(S/2-cx*q)*4],[0,q*4,(S/2-cy*q)*4]]); p=cv2.warpAffine(p,M,(S*4,S*4),flags=cv2.INTER_AREA); p=cv2.resize(p,(S,S),interpolation=cv2.INTER_AREA)
        A=p[...,3:]; c=np.where(A>1,p[...,:3]*255/np.maximum(A,1),0); j=nd.distance_transform_edt(A[...,0]<=2,return_distances=False,return_indices=True); out=np.dstack([c[j[0],j[1]],A]).clip(0,255).astype(np.uint8); Image.fromarray(out).save(f'out/{name}_{n}.png')
        e=out[...,3]; print('   ',name,'touches edge:',int(max(e[0].max(),e[-1].max(),e[:,0].max(),e[:,-1].max())))
I=Image.new('RGB',(1680,860),(24,26,34)); I.paste((225,228,235),(0,430,1680,860))
for r in range(2):
    for i,n in enumerate(SRC):
        for q in('ring','core'): p=Image.open(f'out/{q}_{n}.png').resize((410,410),Image.LANCZOS); I.paste(p,(i*420,10+r*430),p)
I.save('c.png')
