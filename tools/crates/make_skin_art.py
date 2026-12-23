# Draws the crate skins' artwork and badges into ./out (copy to assets/textures/skins). pip install cairocffi pillow numpy
import os; os.makedirs('out',exist_ok=True)
import cairocffi as c, math, random, numpy as np
from PIL import Image
PI=math.pi
LET={'I':([[(0,0),(26,0),(26,130),(0,130)]],26),
'R':([[(0,0),(26,0),(26,45),(36,45),(60,0),(90,0),(64,48),(74,48),(88,62),(88,116),(74,130),(0,130)],[(26,70),(26,106),(62,106),(62,70)]],90),
'O':([[(14,0),(76,0),(90,14),(90,116),(76,130),(14,130),(0,116),(0,14)],[(26,25),(26,105),(64,105),(64,25)]],90),
'N':([[(0,0),(26,0),(26,80),(64,0),(90,0),(90,130),(64,130),(64,50),(26,130),(0,130)]],90),
'X':([[(0,0),(30,0),(47,40),(64,0),(94,0),(63,65),(94,130),(64,130),(47,90),(30,130),(0,130),(31,65)]],94)}
def word(x,cx,cy,w):
    tot=sum(LET[l][1] for l in 'IRONX')+4*22; s=w/tot; px=cx-w/2
    x.set_fill_rule(c.FILL_RULE_EVEN_ODD)
    for l in 'IRONX':
        for poly in LET[l][0]:
            for i,(a,b) in enumerate(poly):
                (x.line_to if i else x.move_to)(px+a*s, cy+65*s-b*s)
            x.close_path()
        px+=(LET[l][1]+22)*s
    return 130*s
def surf(w,h):
    s=c.ImageSurface(c.FORMAT_ARGB32,w,h); return s,c.Context(s)
def save(s,fn,keep=True):
    a=np.frombuffer(bytes(s.get_data()),np.uint8).reshape(s.get_height(),s.get_width(),4).astype(np.float32)
    al=a[...,3:]; rgb=np.where(al>0,a[...,:3]*255/np.maximum(al,1),0)[...,::-1]
    return np.concatenate([rgb,al],-1).clip(0,255).astype(np.uint8)
def bleed(im,col):   # colour under transparent pixels, so mipmaps don't go dark at the edge
    im=im.copy(); m=im[...,3]==0; im[m,:3]=col; return im
# ---- emblem: white circle, IRONX
s,x=surf(512,512); x.set_source_rgb(1,1,1)
x.set_line_width(26); x.arc(256,256,232,0,2*PI); x.stroke()
x.set_line_width(6); x.arc(256,256,204,0,2*PI); x.stroke()
word(x,256,256,345); x.fill()
for sg in(-1,1):
    x.rectangle(166,256+sg*82-5,180,10); x.fill()
    x.move_to(256-24,256+sg*108); x.line_to(256+24,256+sg*108); x.line_to(256,256+sg*140); x.close_path(); x.fill()
Image.fromarray(bleed(save(s,''),(255,255,255))).save('out/emblem_ironx.png')
# ---- wave crest shape, own drawing: a swell with a curled lip
def wave(x,ox,oy,S):
    x.move_to(ox-1.15*S,oy+.62*S)
    x.curve_to(ox-.75*S,oy+.55*S,ox-.55*S,oy-.55*S,ox+.18*S,oy-.62*S)
    x.curve_to(ox+.62*S,oy-.64*S,ox+.80*S,oy-.30*S,ox+.66*S,oy-.02*S)
    x.curve_to(ox+.62*S,oy-.24*S,ox+.42*S,oy-.36*S,ox+.22*S,oy-.26*S)
    x.curve_to(ox-.10*S,oy-.08*S,ox-.02*S,oy+.42*S,ox+1.15*S,oy+.62*S)
def curl(x,ox,oy,S):
    x.move_to(ox-.52*S,oy+.50*S); x.curve_to(ox-.36*S,oy+.1*S,ox-.22*S,oy-.36*S,ox+.18*S,oy-.44*S)
    x.move_to(ox-.24*S,oy+.52*S); x.curve_to(ox-.22*S,oy+.2*S,ox-.16*S,oy-.12*S,ox+.10*S,oy-.27*S)
s,x=surf(512,512)
x.arc(256,256,236,0,2*PI); x.set_source_rgb(.03,.16,.42); x.fill()
x.save(); x.arc(256,256,236,0,2*PI); x.clip()
x.set_source_rgb(.62,.86,1); x.arc(345,150,44,0,2*PI); x.fill()
wave(x,262,268,185); x.set_source_rgb(.08,.42,.86); x.fill_preserve(); x.set_source_rgb(1,1,1); x.set_line_width(15); x.set_line_join(c.LINE_JOIN_ROUND); x.stroke()
x.set_line_width(10); x.set_line_cap(c.LINE_CAP_ROUND); curl(x,262,268,185); x.stroke()
for k,(yy,col) in enumerate([(378,(.05,.30,.70)),(424,(.03,.20,.54))]):
    x.move_to(0,yy)
    for i in range(-1,6):
        a=i*112+k*56; x.curve_to(a+35,yy+4,a+55,yy-34,a+84,yy-26); x.curve_to(a+72,yy-6,a+96,yy+4,a+112,yy)
    x.line_to(700,520); x.line_to(0,520); x.close_path(); x.set_source_rgb(*col); x.fill_preserve(); x.set_source_rgb(1,1,1); x.set_line_width(9); x.stroke()
x.restore(); x.set_source_rgb(1,1,1); x.set_line_width(22); x.arc(256,256,236,0,2*PI); x.stroke()
Image.fromarray(bleed(save(s,''),(255,255,255))).save('out/emblem_wave.png')
# ---- tsunami tile 1024x512 (tiles sideways), alpha = metal
W,H=1024,512; s,x=surf(W,H)
g=c.LinearGradient(0,0,0,H); g.add_color_stop_rgb(0,.05,.28,.72); g.add_color_stop_rgb(.45,.04,.36,.84); g.add_color_stop_rgb(1,.02,.12,.40); x.set_source(g); x.paint()
x.set_line_join(c.LINE_JOIN_ROUND); x.set_line_cap(c.LINE_CAP_ROUND)
rows=[(175,(.10,.50,.94),118,0,4),(285,(.05,.36,.80),118,128,4),(395,(.03,.24,.62),118,0,4),(500,(.02,.15,.45),118,128,4)]
for y,col,S,off,n in rows:
    for i in range(-1,n+2):
        ox=i*256+off
        wave(x,ox,y,S); x.set_source_rgb(*col); x.fill_preserve(); x.set_source_rgb(.93,.98,1); x.set_line_width(6); x.stroke()
        x.set_line_width(4); curl(x,ox,y,S); x.stroke()
    x.rectangle(0,y+.60*S,W,H); x.set_source_rgb(*col); x.fill()
r=random.Random(4)
for _ in range(46):
    a,b,q=r.random()*W,r.random()*120,r.choice([2.5,3.5,5])
    for d in(-W,0,W): x.arc(a+d,b,q,0,2*PI); x.set_source_rgb(.9,.97,1); x.fill()
im=save(s,''); Image.fromarray(im[...,:3]).save('out/skin_tsunami.png')
# ---- artist craft: brown with gold scrollwork; alpha = gold (metal)
s,x=surf(W,H); m,y_=surf(W,H)
x.set_source_rgb(.20,.095,.04); x.paint()
r=random.Random(9)
for i in range(260):   # brushed wood-grain strokes
    yy=r.random()*H; v=r.uniform(-.045,.05); x.set_source_rgba(.24+v,.115+v*.6,.05+v*.3,.55); x.set_line_width(r.uniform(1,4))
    ph=r.random()*6; x.move_to(0,yy)
    for k in range(0,W+1,32): x.line_to(k,yy+5*math.sin(2*PI*k/W*2+ph))
    x.stroke()
gold=(.98,.72,.26)
def scroll(ctx,ox,oy,S,fl,turns=1.6):
    pts=[]; N=60
    for i in range(N+1):
        t=i/N; a=t*turns*2*PI; rr=S*(1-t)**.85
        pts.append((ox+fl*rr*math.cos(a),oy-rr*math.sin(a)))
    for i in range(N):
        ctx.set_line_width(2.5+9*math.sin(PI*min(1,(i+4)/N*1.1))**1); ctx.move_to(*pts[i]); ctx.line_to(*pts[i+1]); ctx.stroke()
    ctx.arc(*pts[-1],7,0,2*PI); ctx.fill()
def leaf(ctx,ox,oy,L,a):
    ctx.save(); ctx.translate(ox,oy); ctx.rotate(a); ctx.move_to(0,0); ctx.curve_to(L*.3,-L*.34,L*.8,-L*.2,L,0); ctx.curve_to(L*.7,L*.12,L*.3,L*.12,0,0); ctx.fill(); ctx.restore()
def goldwork(ctx):
    ctx.set_line_cap(c.LINE_CAP_ROUND)
    for d in(-W,0,W):
        for i in range(4):
            ox=128+i*256+d; up=1 if i%2 else -1
            cy=256
            scroll(ctx,ox,cy+up*62,88,up); scroll(ctx,ox+128,cy-up*88,60,-up,1.4)
            # stem joining them
            ctx.set_line_width(9); ctx.move_to(ox-128,cy); ctx.curve_to(ox-70,cy+up*120,ox-10,cy-up*60,ox+128,cy); ctx.stroke()
            for q,(dx,dy,L,a) in enumerate([(-60,up*48,58,up*1.9),(40,-up*16,64,-up*1.1),(92,-up*8,52,up*1.0),(-100,up*18,46,-up*1.4)]): leaf(ctx,ox+dx,cy+dy,L,a)
        for yy in(26,H-26):
            ctx.set_line_width(8); ctx.move_to(d,yy); ctx.line_to(d+W,yy); ctx.stroke()
            for k in range(32): ctx.arc(d+16+k*32,yy+(19 if yy<99 else -19),5,0,2*PI); ctx.fill()
x.set_source_rgba(.05,.02,.01,.75); x.save(); x.translate(3,4); goldwork(x); x.restore()
x.set_source_rgb(*gold); goldwork(x)
y_.set_source_rgb(1,1,1); goldwork(y_)
rgb=save(s,'')[...,:3]; a=save(m,'')[...,3:]
Image.fromarray(np.concatenate([rgb,a],-1)).save('out/skin_craft.png')
# gold IRONX nameplate
s,x=surf(1024,320); x.set_line_join(c.LINE_JOIN_ROUND)
def plate(x,i): 
    p=[(60+i,20+i),(964-i,20+i),(1004-i,60+i),(1004-i,260-i),(964-i,300-i),(60+i,300-i),(20+i,260-i),(20+i,60+i)]
    for k,q in enumerate(p): (x.line_to if k else x.move_to)(*q)
    x.close_path()
plate(x,0); x.set_source_rgb(.10,.045,.02); x.fill_preserve(); x.set_source_rgb(*gold); x.set_line_width(20); x.stroke()
plate(x,26); x.set_line_width(5); x.stroke()
g=c.LinearGradient(0,90,0,230); g.add_color_stop_rgb(0,1,.88,.52); g.add_color_stop_rgb(1,.95,.62,.16); x.set_source(g); word(x,512,160,700); x.fill()
Image.fromarray(bleed(save(s,''),(250,184,66))).save('out/emblem_gold.png')
# ---- marine: pixel camo, tiles both ways
n=np.random.default_rng(21)
def noise(w,h,oct):
    out=np.zeros((h,w)); amp=1
    for f in oct:
        g=n.random((max(2,h*f//w),f)); gi=np.tile(g,(3,3))
        gx=np.linspace(0,3*f,3*w,endpoint=False); gy=np.linspace(0,3*g.shape[0],3*h,endpoint=False)
        x0=np.floor(gx).astype(int)%(3*f); y0=np.floor(gy).astype(int)%(3*g.shape[0]); tx=gx%1; ty=(gy%1)[:,None]; tx=tx*tx*(3-2*tx); ty=ty*ty*(3-2*ty)
        x1=(x0+1)%(3*f); y1=(y0+1)%(3*g.shape[0])
        z=(gi[np.ix_(y0,x0)]*(1-tx)+gi[np.ix_(y0,x1)]*tx)*(1-ty)+(gi[np.ix_(y1,x0)]*(1-tx)+gi[np.ix_(y1,x1)]*tx)*ty
        out+=amp*z[h:2*h,w:2*w]; amp*=.62
    return out
w,h=128,64; img=np.zeros((h,w,3)); img[:]=(158,143,104)
for thr,col,oc in[(.50,(98,108,66),(6,14,32)),(.60,(62,76,48),(8,16,40)),(.74,(92,66,42),(6,16,40)),(.84,(28,32,26),(10,20,48))]:
    z=noise(w,h,oc); img[z>np.quantile(z,thr)]=col
Image.fromarray(img.astype(np.uint8)).resize((1024,512),Image.NEAREST).save('out/skin_marine.png')
