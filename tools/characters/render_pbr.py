import sys, numpy as np, io
from PIL import Image
from render_pose import load, posed, m
from pygltflib import GLTF2
def tex(g, blob, i):
    im = g.images[g.textures[i].source]
    bv = g.bufferViews[im.bufferView]
    return np.array(Image.open(io.BytesIO(bytes(blob[bv.byteOffset:bv.byteOffset+bv.byteLength]))).convert("RGB")).astype(np.float32)/255
def bil(img, uv):
    h, w = img.shape[:2]
    x = np.clip(uv[:,0]*w-.5, 0, w-1.001); y = np.clip(uv[:,1]*h-.5, 0, h-1.001)
    x0, y0 = x.astype(int), y.astype(int); fx, fy = (x-x0)[:,None], (y-y0)[:,None]
    return (img[y0,x0]*(1-fx)*(1-fy)+img[y0,x0+1]*fx*(1-fy)+img[y0+1,x0]*(1-fx)*fy+img[y0+1,x0+1]*fx*fy)
def render(path, view, W=900, Hh=1500, crop=None, use_n=True, anim=None, t=0.0):
    g, blob = load(path)
    p = g.meshes[0].primitives[0]; a = p.attributes
    (V, F, uv), = [x for x in posed(g, blob, anim, t)][:1]
    N = m.read_acc(g, blob, a.NORMAL)
    col = tex(g, blob, g.materials[0].pbrMetallicRoughness.baseColorTexture.index)
    nm = tex(g, blob, g.materials[0].normalTexture.index) if (use_n and g.materials[0].normalTexture) else None
    T = m.read_acc(g, blob, a.TANGENT) if (nm is not None and a.TANGENT is not None) else None
    ang = np.radians(view); c, s = np.cos(ang), np.sin(ang)
    R = np.array([[c,0,s],[0,1,0],[-s,0,c]])
    Q = V@R.T; Nr = N@R.T
    Tr = (T[:,:3]@R.T) if T is not None else None
    if crop is None: cy, hh = 0.9, 1.0
    else: cy, hh = crop
    sc = Hh/(2*hh); px = Q[:,0]*sc+W/2; py = Hh/2-(Q[:,1]-cy)*sc
    img = np.zeros((Hh,W,3),np.float32)+np.array([.93,.9,.85]); zb = np.full((Hh,W),-1e9)
    L = np.array([.45,.55,.7]); L/=np.linalg.norm(L)
    for f in F:
        xs, ys = px[f], py[f]
        x0, x1 = int(max(xs.min(),0)), int(min(xs.max()+1,W-1)); y0, y1 = int(max(ys.min(),0)), int(min(ys.max()+1,Hh-1))
        if x1<x0 or y1<y0: continue
        gx, gy = np.meshgrid(np.arange(x0,x1+1)+.5, np.arange(y0,y1+1)+.5)
        d = (ys[1]-ys[2])*(xs[0]-xs[2])+(xs[2]-xs[1])*(ys[0]-ys[2])
        if abs(d)<1e-9: continue
        l1=((ys[1]-ys[2])*(gx-xs[2])+(xs[2]-xs[1])*(gy-ys[2]))/d; l2=((ys[2]-ys[0])*(gx-xs[2])+(xs[0]-xs[2])*(gy-ys[2]))/d; l3=1-l1-l2
        ins=(l1>=0)&(l2>=0)&(l3>=0)
        if not ins.any(): continue
        z=l1*Q[f[0],2]+l2*Q[f[1],2]+l3*Q[f[2],2]
        ok=ins&(z>zb[y0:y1+1,x0:x1+1])
        if not ok.any(): continue
        yy,xx=np.nonzero(ok); b=np.stack([l1[ok],l2[ok],l3[ok]],1)
        uvp=b@uv[f]; cc=bil(col,uvp)
        nn=b@Nr[f]; nn/=np.linalg.norm(nn,axis=1,keepdims=True)
        if T is not None:
            tt=b@Tr[f]; tt=tt-nn*(tt*nn).sum(1,keepdims=True); tt/=np.maximum(np.linalg.norm(tt,axis=1,keepdims=True),1e-9)
            w=T[f[0],3]; bb=np.cross(nn,tt)*w
            tn=bil(nm,uvp)*2-1
            nn=tn[:,0:1]*tt+tn[:,1:2]*bb+tn[:,2:3]*nn; nn/=np.linalg.norm(nn,axis=1,keepdims=True)
        lam=np.clip(nn@L,0,1); amb=.45+.25*nn[:,1]
        sh=amb+.75*lam
        zb[y0+yy,x0+xx]=z[ok]; img[y0+yy,x0+xx]=np.clip(cc[:,:3]*sh[:,None],0,1)
    return Image.fromarray((img*255).astype(np.uint8))
if __name__=="__main__":
    path,out=sys.argv[1],sys.argv[2]
    ims=[render(path,0),render(path,35),render(path,180)]
    W=Image.new("RGB",(900*3,1500))
    for i,im in enumerate(ims): W.paste(im,(900*i,0))
    W.save(out)
