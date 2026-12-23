# Epic/legendary skin art (cut + pieces: the supplied emblem pictures, tiles: gun artwork, emb: emblems, snd: kill sounds). Set U to the folder with the original pictures and sounds.
import numpy as np, cv2
from PIL import Image
from scipy import ndimage as nd
from cut import key,U
def rgba(a,m):
    # soft 1px edge, colour bled outward so mipmaps stay clean
    al=cv2.GaussianBlur(m.astype(np.float32),(0,0),.8); al=np.clip(al*2-1+.35*(m),0,1)*nd.binary_dilation(m)
    idx=nd.distance_transform_edt(~m,return_distances=False,return_indices=True); rgb=a[idx[0],idx[1]]
    return np.dstack([rgb,(al*255).astype(np.uint8)])
def place(im,cx,cy,rad,S=320,R=112):      # ring centre -> middle, ring radius -> R px of a 320 canvas
    k=R/rad; M=np.float32([[k,0,S/2-cx*k],[0,k,S/2-cy*k]]); f=im.astype(np.float32); f[...,:3]*=f[...,3:]/255
    ss=4; M2=M*ss; o=cv2.warpAffine(f,M2,(S*ss,S*ss),flags=cv2.INTER_CUBIC); o=cv2.resize(o,(S,S),interpolation=cv2.INTER_AREA)
    al=o[...,3:].clip(0,255); rgb=np.where(al>1,o[...,:3]*255/np.maximum(al,1),0); idx=nd.distance_transform_edt(al[...,0]<=1,return_distances=False,return_indices=True)
    rgb=rgb[idx[0],idx[1]]
    return np.dstack([rgb,al]).clip(0,255).astype(np.uint8)
def comps(bg):
    fg=nd.binary_opening(~bg); return nd.label(fg,structure=np.ones((3,3)))[0]
# --- nightmare
a,bg=key(U+'ee05b9be-image.png'); lab=comps(bg); core=nd.binary_fill_holes(lab==2); ring=lab==1; ring[455:,380:]=False
w=Image.open(U+'526ff067-image.webp'); w.seek(32); f=np.asarray(w.convert('RGBA')).astype(np.float32)
g=cv2.cvtColor(f[...,:3].astype(np.uint8),cv2.COLOR_RGB2GRAY).astype(np.float32)*f[...,3]/255
big=cv2.cvtColor(np.where((core|ring)[...,None],a,0).astype(np.uint8),cv2.COLOR_RGB2GRAY)
best=(-1,)
for s in np.arange(1.4,2.2,.01):
    r=cv2.resize(g,None,fx=s,fy=s,interpolation=cv2.INTER_CUBIC).astype(np.uint8)
    t=big[100:400,85:390]
    if r.shape[0]<t.shape[0]: continue
    q=cv2.matchTemplate(r,t,cv2.TM_CCOEFF_NORMED); _,v,_,l=cv2.minMaxLoc(q)
    if v>best[0]: best=(v,s,l[0]-85,l[1]-100)
print('match',best); v,s,ox,oy=best
P=60; H,W=a.shape[:2]                      # canvas grown by P on every side, filled from the animation's frame
wb=cv2.warpAffine(f,np.float32([[s,0,-ox+P],[0,s,-oy+P]]),(W+2*P,H+2*P),flags=cv2.INTER_CUBIC).clip(0,255)
A=np.zeros((H+2*P,W+2*P,3),np.uint8); A[P:-P,P:-P]=a; R=np.zeros(A.shape[:2],bool); R[P:-P,P:-P]=ring; C=np.zeros_like(R); C[P:-P,P:-P]=core
inside=np.zeros_like(R); inside[P+3:-P-3,P+3:-P-3]=True; inside[P+440:,P+370:]=False
wm=(wb[...,3]>225); wm=nd.binary_opening(wm); wl,_=nd.label(wm); wm&=~nd.binary_dilation(C,iterations=6)
use=~inside&wm; A=np.where(use[...,None],wb[...,:3],A).astype(np.uint8); R=(R&inside)|use
cx,cy,rad=P+236,P+254,205
# the ring comes whole from the kill animation itself (the still picture is cropped at its edges)
al=f[...,3]>235; yy,xx=np.mgrid[:384,:384]; ys,xs=np.nonzero(al&(np.hypot(xx-192,yy-192)>95)); wy,wx=(ys.min()+ys.max())/2,(xs.min()+xs.max())/2
rm=al&(np.hypot(xx-wx,yy-wy)>88); l_,_=nd.label(rm); z=np.bincount(l_.ravel()); z[0]=0; rm=l_==z.argmax(); print('webp ring',wx,wy,xs.min(),xs.max(),rm.sum())
Image.fromarray(place(rgba(f[...,:3].astype(np.uint8),rm),wx,wy,108)).save('out/ring_nightmare.png')
Image.fromarray(place(rgba(A,C),cx,cy,rad)).save('out/core_nightmare.png')
def gun(im,m,name,w):                      # badge for the gun: tight crop
    o=rgba(im,m); ys,xs=np.nonzero(m); o=o[max(ys.min()-4,0):ys.max()+5,max(xs.min()-4,0):xs.max()+5]; h=round(w*o.shape[0]/o.shape[1]/4)*4
    p=Image.fromarray(o).resize((w,h),Image.LANCZOS); print(name,p.size); return p
def pot(p,W,H,name):
    c=Image.new('RGBA',(W,H)); q=p.copy(); q.thumbnail((W-8,H-8),Image.LANCZOS); arr=np.zeros((H,W,4),np.uint8); y=(H-q.height)//2; x=(W-q.width)//2; arr[y:y+q.height,x:x+q.width]=np.asarray(q)
    m=arr[...,3]>0; idx=nd.distance_transform_edt(~m,return_distances=False,return_indices=True); arr[...,:3]=arr[idx[0],idx[1],:3]; Image.fromarray(arr).save(name)
pot(gun(A,C,'night',400),512,512,'out/emblem_nightmare.png')
# --- magma: the bottom rock is cut off, so the top one (turned) stands in
a,bg=key(U+'1b88adc4-image.png'); lab=comps(bg); core=nd.binary_fill_holes(lab==4); ring=(lab>0)&(lab!=4)&(lab!=11)
P=60;H,W=a.shape[:2]; A=np.zeros((H+2*P,W+2*P,3),np.uint8);A[P:-P,P:-P]=a; R=np.zeros(A.shape[:2],bool);R[P:-P,P:-P]=ring;C=np.zeros_like(R);C[P:-P,P:-P]=core
top=lab==1; ys,xs=np.nonzero(top); pa=a[ys.min():ys.max()+1,xs.min():xs.max()+1][::-1,::-1]; pm=top[ys.min():ys.max()+1,xs.min():xs.max()+1][::-1,::-1]
y0=P+440-pm.shape[0]//2;x0=P+238-pm.shape[1]//2; A[y0:y0+pm.shape[0],x0:x0+pm.shape[1]][pm]=pa[pm]; R[y0:y0+pm.shape[0],x0:x0+pm.shape[1]]|=pm
cx,cy,rad=P+241,P+243,197
Image.fromarray(place(rgba(A,R),cx,cy,rad)).save('out/ring_magma.png'); Image.fromarray(place(rgba(A,C),cx,cy,rad)).save('out/core_magma.png')
pot(gun(A,C,'magma',400),512,512,'out/emblem_magma.png')
# --- devil
a,bg=key(U+'2415ff2c-image.png'); lab=comps(bg); core=nd.binary_fill_holes(lab==3); ring=(lab>0)&(lab!=3)
# the two short arcs that touch the horns go back to the ring
yy,xx=np.mgrid[:a.shape[0],:a.shape[1]]; rr=np.hypot(xx-246,yy-206); arcs=core&(abs(rr-185)<14)&(yy<228)&(yy>78)&((xx<132)|(xx>360)); 
hl,_=nd.label(nd.binary_opening(core,iterations=7)); keep=nd.binary_dilation(nd.binary_opening(core,iterations=7),iterations=6); arcs&=~keep; print('arcs',arcs.sum())
core&=~arcs; ring|=arcs
Image.fromarray(place(rgba(a,ring),246,206,192)).save('out/ring_devil.png'); Image.fromarray(place(rgba(a,core),246,206,192)).save('out/core_devil.png')
pot(gun(a,core,'devil',500),512,352,'out/emblem_devil.png')
S=Image.new('RGB',(990,960),(96,104,116))
for i,n in enumerate(['nightmare','magma','devil']):
    r=Image.open(f'out/ring_{n}.png');c=Image.open(f'out/core_{n}.png')
    S.paste(r,(i*330,0),r);S.paste(r,(i*330,320),r);S.paste(c,(i*330,320),c); e=Image.open(f'out/emblem_{n}.png'); e.thumbnail((310,310)); S.paste(e,(i*330,645),e)
S.save('p.png')
