# Epic/legendary skin art (cut + pieces: the supplied emblem pictures, tiles: gun artwork, emb: emblems, snd: kill sounds). Set U to the folder with the original pictures and sounds.
# Gun artwork: 1024x512 tiles (repeat along the gun). Alpha = how much that spot glows.
import numpy as np, cv2, math
from PIL import Image
from scipy import ndimage as nd
W,H=1024,512; rng=np.random.default_rng(5); yy,xx=np.mgrid[:H,:W].astype(np.float32)
def noise(f,oct=4,seed=1,ry=None):       # tiles both ways, 0..1
    g=np.random.default_rng(seed); o=np.zeros((H,W),np.float32); a=1; t=0
    for k in range(oct):
        n=f*2**k; m=max(2,(ry or n//2)*(2**k if ry else 1)); z=g.random((m,n)).astype(np.float32)
        z=np.pad(z,3,mode='wrap'); big=cv2.resize(z,((n+6)*W//n,(m+6)*H//m),interpolation=cv2.INTER_CUBIC)
        ox,oy=3*W//n,3*H//m; o+=a*big[oy:oy+H,ox:ox+W]; t+=a; a*=.5
    o/=t; return ((o-o.min())/(o.max()-o.min())).astype(np.float32)
def ss(a,b,x): t=np.clip((x-a)/(b-a),0,1); return t*t*(3-2*t)
def ramp(t,stops):
    t=np.clip(t,0,1); xs=[s[0] for s in stops]; return np.dstack([np.interp(t,xs,[s[1][c] for s in stops]) for c in range(3)]).astype(np.float32)
def save(rgb,gl,name): Image.fromarray(np.dstack([rgb.clip(0,1)*255,np.clip(gl,0,1)*255]).astype(np.uint8)).save(f'out/skin_{name}.png')
def voronoi(n,seed,jit=None,warp=0,ws=7):
    g=np.random.default_rng(seed); p=np.c_[g.random(n)*W,g.random(n)*H]
    P=np.concatenate([p+[dx,dy] for dx in(-W,0,W) for dy in(-H,0,H)]); ids=np.tile(np.arange(n),9)
    X,Y=xx,yy
    if warp: X=xx+warp*(noise(10,3,ws)-.5); Y=yy+warp*(noise(10,3,ws+1)-.5)
    from scipy.spatial import cKDTree
    d,i=cKDTree(P).query(np.c_[X.ravel(),Y.ravel()],k=3); 
    a=P[i[:,0]];b=P[i[:,1]]; q=np.c_[X.ravel(),Y.ravel()]; m=(a+b)/2; v=b-a; e=((m-q)*v).sum(1)/np.linalg.norm(v,axis=1)
    b2=P[i[:,2]]; m2=(a+b2)/2; v2=b2-a; e2=((m2-q)*v2).sum(1)/np.linalg.norm(v2,axis=1)
    return ids[i[:,0]].reshape(H,W),np.minimum(e,e2).reshape(H,W).astype(np.float32),(q-a).reshape(H,W,2).astype(np.float32)
# ---- MAGMA: faceted dark-red rock, bright cracks, one river of flame
id_,e,_=voronoi(26,3,warp=46); fid,fe,_=voronoi(170,8,warp=10,ws=21)
tone=np.random.default_rng(2).random(400)[fid]; rock=ramp(.12+.62*tone+.2*(noise(24,3,9)-.5),[(0,(.10,.012,.018)),(.5,(.27,.035,.045)),(1,(.50,.085,.075))])
rock*=(1-.45*np.exp(-fe/2.2))[...,None]; rock+=(.10*np.exp(-((fe-4)/2)**2)*(tone>.45))[...,None]*np.array([1,.45,.4])
w=2.5+7.5*noise(8,3,31); act=ss(.30,.52,noise(5,2,44)); core=np.exp(-(e/(w*.62+.3))**2)*(.25+.75*act); halo=np.exp(-e/(w*2.6))*act
river=256+70*np.sin(2*np.pi*xx/W)+22*np.sin(4*np.pi*xx/W+1)+46*(noise(12,3,51)-.5); rd=np.abs(yy-river); rw=26*(.35+.65*ss(.2,.8,.5+.5*np.sin(2*np.pi*(xx/W-.2)))); tong=noise(9,3,61,ry=20)
fl=np.clip(1.15-(rd/rw)-.9*(tong-.35),0,1); fl=ss(.05,.8,fl)
heat=np.maximum(core,fl); lava=ramp(heat,[(0,(.75,.05,.01)),(.35,(1,.27,.02)),(.7,(1,.62,.08)),(1,(1,.93,.45))])
k=np.clip(heat*1.5,0,1)[...,None]; c=rock+halo[...,None]*np.array([.55,.10,.01]); c=c*(1-k)+lava*k; save(c,np.clip(heat*1.1+halo*.22,0,1),'magma')
# ---- vines helper
def vine(img,gl,ph,amp,yc,wid,col,hi,thorn,seed,grey=False,cyc=1):
    S=2; I=np.zeros((H*S,W*S,4),np.float32); g=np.random.default_rng(seed); T=np.arange(-80,W+80,3.0)
    Y=yc+amp*np.sin(2*np.pi*cyc*T/W+ph)+amp*.35*np.sin(2*np.pi*(cyc+2)*T/W+ph*2.3); wd=wid*(.75+.35*np.sin(2*np.pi*3*T/W+ph))
    def poly(pts,color): 
        cv2.fillPoly(I,[np.round(np.array(pts)*S*16).astype(np.int32)],color,cv2.LINE_AA,4)
    dx=np.gradient(T);dy=np.gradient(Y);L=np.hypot(dx,dy);nx,ny=-dy/L,dx/L
    for off in range(3):
        g=np.random.default_rng(seed)
        for t0 in np.arange(20,W-1,62):
            t0=t0+g.uniform(-14,14); sd=g.choice([-1,1]); ln=g.uniform(.75,1.25)*thorn; tw=(off-1)*W
            i=np.argmin(abs(T-t0)); 
            bx,by=T[i]+tw,Y[i]; tx,ty=dx[i]/L[i],dy[i]/L[i]; n=np.array([nx[i],ny[i]])*sd; b=np.array([bx,by]); tt=np.array([tx,ty])
            tip=b+n*(wd[i]+ln)+tt*ln*.75; a1=b-tt*ln*.34+n*wd[i]*.3; a2=b+tt*ln*.42+n*wd[i]*.3; mid=b+n*(wd[i]+ln*.45)+tt*ln*.12
            base=(.50,.44,.52) if g.random()<.45 else col
            poly([a1-tt*2-n,mid-tt*3,tip+n*2,a2+tt*3],(.02,.0,.03,1)); poly([a1,mid,tip,a2],(*base,1)); poly([a1,mid,tip,b+n*wd[i]*.6],(*[min(1,v*1.7+.08) for v in base],1))
    def strip(s0,s1,color):
        up=[(T[i]+nx[i]*wd[i]*s0,Y[i]+ny[i]*wd[i]*s0) for i in range(len(T))]; dn=[(T[i]+nx[i]*wd[i]*s1,Y[i]+ny[i]*wd[i]*s1) for i in range(len(T))]; poly(up+dn[::-1],color)
    strip(-1.35,1.35,(.02,0,.03,1)); strip(-1,1,(*[v*.55 for v in col],1)); strip(-.75,.45,(*col,1)); strip(-.5,-.12,(*hi,1))
    I=cv2.resize(I,(W,H),interpolation=cv2.INTER_AREA); a=I[...,3:].clip(0,1); rgb=I[...,:3]/np.maximum(a,1e-3)
    img[:]=img*(1-a)+rgb*a; lum=rgb.max(2); gl[:]=gl*(1-a[...,0])+a[...,0]*ss(.72,1.0,lum)*.75
def star(img,gl,cx,cy,r,col):
    for tw in(-W,0,W):
        d=(np.abs(xx-cx-tw)/r)**.5+(np.abs(yy-cy)/(r*1.5))**.5; o=np.exp(-((d-1)/.05)**2); i=ss(.42,.25,d); h=np.exp(-np.hypot(xx-cx-tw,(yy-cy)*.75)/(r*.9))*.35
        k=np.clip(o+i,0,1)[...,None]; img[:]=img+h[...,None]*np.array(col)*.5; img[:]=img*(1-k)+np.array([.96,.80,1.0])*k; gl[:]=np.maximum(gl,np.maximum(k[...,0],h*.8))
# ---- NIGHTMARE: folded purple cloth, thorn vines, star sigils
n=noise(7,4,12); m=noise(14,3,13); fold=.5+.5*np.sin(2*np.pi*(xx/W*5+yy/H*2)+9*n+3*m)
c=ramp(fold**1.3*.8+.2*m,[(0,(.022,.008,.04)),(.45,(.13,.02,.24)),(.8,(.30,.05,.50)),(1,(.46,.12,.70))]); gl=np.zeros((H,W),np.float32)
for sx,sy,r in[(150,120,46),(660,390,46),(905,140,34),(420,300,30)]: star(c,gl,sx,sy,r,(.75,.25,1))
P=(.52,.10,.86); Q=(.93,.52,1.0); vine(c,gl,.4,70,190,9,(.34,.07,.58),(.60,.24,.86),26,3); vine(c,gl,2.6,95,300,13,P,Q,38,4); vine(c,gl,4.4,60,400,9,(.40,.08,.68),Q,28,7,cyc=2)
save(c,gl,'nightmare')
# ---- DEVIL: satin black, long red claw strokes
g=noise(40,2,71); c=np.ones((H,W,3),np.float32)*.040+(.022*g*(.5+.5*np.sin(yy*.9)))[...,None]; gl=np.zeros((H,W),np.float32); r=np.random.default_rng(11)
def stroke(x0,y0,ln,rise,cur,wid,br=1.):
    t=np.linspace(0,1,90); X=x0+ln*t; Y=y0+rise*(t**1.5)+cur*np.sin(np.pi*t); w_=wid*np.sin(np.pi*np.clip(t*.93+.05,0,1))**.8
    I=np.zeros((H*2,W*2),np.float32); J=I.copy(); K=I.copy()
    for o in(-W,0,W):
        for A,s,of in((I,1.9,0),(J,1,0),(K,.32,-.25)):
            up=np.c_[X+o,Y+w_*(of-s)];dn=np.c_[X+o,Y+w_*(of+s)]; cv2.fillPoly(A,[np.round(np.r_[up,dn[::-1]]*32).astype(np.int32)],1.0,cv2.LINE_AA,4)
    d=lambda A:cv2.resize(A,(W,H),interpolation=cv2.INTER_AREA)[...,None]
    I,J,K=d(I),d(J),d(K); c[:]=c*(1-I)+np.array([.10,.004,.006])*I; c[:]=c*(1-J)+np.array([.86,.03,.035])*br*J; c[:]=c*(1-K)+np.array([1,.36,.32])*K; gl[:]=np.maximum(gl,J[...,0]*.55*br)
for a in[(40,120,520,60,-70,6.5),(90,165,430,40,-60,4),(560,130,440,-20,60,7),(620,190,330,-10,40,4),(20,330,360,-50,50,6),(330,300,500,70,-60,7),(420,365,360,50,-40,4),(760,340,420,30,60,6.5),(820,410,300,-30,30,4),(170,430,330,40,-35,5.5),(560,455,300,-25,25,5)]: stroke(*a)
save(c,gl,'devil')
# ---- NEON CIRCUIT
c=np.ones((H,W,3),np.float32)*np.array([.050,.018,.10])+(noise(10,3,81)*.045)[...,None]*np.array([1,.4,1.8]); A=np.zeros((H*2,W*2),np.float32);B=A.copy();D=A.copy(); r=np.random.default_rng(23); G=32
occ=set()
for q in range(150):
    x,y=int(r.integers(0,W//G)),int(r.integers(0,H//G)); d=int(r.integers(0,4)); pts=[(x,y)]; 
    for s_ in range(int(r.integers(2,5))):
        l=int(r.integers(1,5)); dd=[(1,0),(1,1),(1,-1),(0,1)][d]; ok=True; 
        for z in range(l):
            nx_,ny_=pts[-1][0]+dd[0],pts[-1][1]+dd[1]
            if ((nx_)%(W//G),ny_) in occ or not 0<=ny_<=H//G: ok=False;break
            pts.append((nx_,ny_))
        d=int(r.choice([0,0,1,2,3]))
        if not ok: break
    if len(pts)<4: continue
    for p in pts: occ.add((p[0]%(W//G),p[1]))
    for o in(-W,0,W):
        z=np.array([[(p[0]*G+8+o)*2,(p[1]*G+8)*2] for p in pts],np.int32); cv2.polylines(A if r.random()<2 else B,[z],False,1.0,9,cv2.LINE_AA)
        for p in(z[0],z[-1]): cv2.circle(A,tuple(int(v) for v in p),15,1.0,-1,cv2.LINE_AA); cv2.circle(B,tuple(int(v) for v in p),7,1.0,-1,cv2.LINE_AA)
for q in range(9):
    x,y=int(r.integers(1,30))*G+8,int(r.integers(1,14))*G+8; cv2.rectangle(D,(x*2,y*2),(x*2+150,y*2+100),1.0,5,cv2.LINE_AA)
sz=lambda A:cv2.resize(A,(W,H),interpolation=cv2.INTER_AREA); A,B,D=sz(A),sz(B),sz(D); A=np.clip(A-B,0,1); h=cv2.GaussianBlur(np.tile(A,(1,3)),(0,0),9)[:,W:2*W]
c+=h[...,None]*np.array([.02,.45,.60]); c=c*(1-D[...,None])+np.array([.62,.16,.95])*D[...,None]; c=c*(1-A[...,None])+np.array([.20,.95,1.0])*A[...,None]; save(c,np.maximum(A,np.maximum(h*.5,D*.6)),'neon')
# ---- DRAGON SCALE: overlapping scales, embers in the gaps
sw,sh=64,40; best=np.full((H,W),-1e9,np.float32); c=np.zeros((H,W,3),np.float32); gl=np.zeros((H,W),np.float32); em=ss(.45,.8,noise(6,3,91))
for row in range(H//sh+1,-3,-1):          # each row lies on top of the one below it
    for col in range(-1,W//sw+1):
        X0=col*sw+(row%2)*sw/2+sw/2; Y0=row*sh; 
        for o in(-W,0,W):
            u=(xx-X0-o)/(sw*.56); v=(yy-Y0)/(sh*1.75); 
            x0=int(max(0,X0+o-sw)); x1=int(min(W,X0+o+sw)); y0=int(max(0,Y0-4)); y1=int(min(H,Y0+sh*1.8))
            if x1<=x0 or y1<=y0: continue
            s_=np.s_[y0:y1,x0:x1]; U,V=u[s_],v[s_]; lim=np.sqrt(np.clip(1-np.clip(V-.22,0,1)**1.7/.68,0,1)); ed=lim-np.abs(U); ins=(ed>0)&(V>=0)&(V<1)
            tn=.55+.45*np.random.default_rng((row%50)*97+(col%(W//sw))).random(); sh_=(.35+.75*V)*(1-.25*np.abs(U)); q=ramp(tn*sh_,[(0,(.05,.006,.008)),(.5,(.30,.022,.024)),(1,(.62,.07,.045))])
            rim=np.exp(-(ed/.11)**2); q=q*(1-.55*np.exp(-(ed/.05)**2))[...,None]+(np.exp(-((ed-.16)/.05)**2)*.16)[...,None]*np.array([1,.45,.25]); q+=(np.exp(-(U/.07)**2)*.10*V)[...,None]*np.array([1,.4,.3])
            C=c[s_];Gs=gl[s_]; C[ins]=q[ins]; Gs[ins]=0
            gap=(~ins)&(ed>-.30)&(V>0.3)&(V<1.3); hot=np.exp(-((ed)/.11)**2)*em[s_]; 
            hh=np.where(gap,hot,0); C[:]=C*(1-hh[...,None])+np.array([1,.42,.06])*hh[...,None]; Gs[:]=np.maximum(Gs*(~ins),hh)
save(c,gl,'dragon')
# ---- GALAXY
n=noise(4,5,101);m=noise(5,5,102);d=noise(8,4,103); b=np.clip(1-np.abs(yy-(256+70*np.sin(2*np.pi*xx/W)))/190,0,1)
c=np.ones((H,W,3),np.float32)*np.array([.012,.012,.045]); c+=(ss(.40,.85,n)*(.35+.65*b))[...,None]*np.array([.42,.06,.62]); c+=(ss(.45,.9,m)*(.3+.7*b))[...,None]*np.array([.03,.34,.72]); c+=(ss(.62,.95,n*m*1.9)*b)[...,None]*np.array([.75,.35,.55]); c*=(1-.55*ss(.55,.8,d)*b)[...,None]
gl=np.clip(c.max(2)*.42,0,.45); r=np.random.default_rng(8); s_=np.zeros((H,W),np.float32)
for q in range(620):
    x,y=int(r.integers(0,W)),int(r.integers(2,H-2)); z=r.random()**6; 
    if z>.35:
        R=int(5+9*z)
        for o in(-W,0,W):
            if -20<x+o<W+20:
                cv2.line(s_,(x+o-R,y),(x+o+R,y),.55,1,cv2.LINE_AA);cv2.line(s_,(x+o,y-R),(x+o,y+R),.55,1,cv2.LINE_AA);cv2.circle(s_,(x+o,y),2,1.0,-1,cv2.LINE_AA)
    else: s_[y,x]=max(s_[y,x],.5+z); s_[y,(x+1)%W]=max(s_[y,(x+1)%W],.35)
s_=np.clip(s_,0,1); c=c*(1-s_[...,None])+np.array([.95,.96,1])*s_[...,None]; save(c,np.maximum(gl,s_),'galaxy')
# ---- ROYAL TIGER: gold with black stripes
w1=noise(5,3,111);w2=noise(12,3,112); g=noise(60,2,113,ry=6); ph=xx/W*11+1.5*(w1-.5)*2+.55*np.sin(yy/H*2*np.pi*1.0)+.5*(w2-.5); v=np.abs((ph%1)-.5)*2; th=.36+.36*np.abs(yy/H-.5)*2+.25*(w2-.5); st=ss(th-.05,th+.05,v)
br=noise(16,3,114); br=br*0+1
gold=ramp(.35+.4*w1+.25*g,[(0,(.50,.27,.05)),(.5,(.86,.56,.14)),(1,(1,.84,.42))]); c=gold*st[...,None]+np.array([.022,.018,.016])*(1-st[...,None]); ed=np.exp(-((v-th)/.035)**2); c+=ed[...,None]*np.array([.30,.18,.04]); save(c,st*.55+ed*.4,'tiger')
S=Image.new('RGB',(1560,1600))
for i,n in enumerate(['devil','magma','nightmare','neon','dragon','galaxy','tiger']): S.paste(Image.open(f'out/skin_{n}.png').convert('RGB').resize((770,385)),((i%2)*780,(i//2)*400))
S.save('t.png')
