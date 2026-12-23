# Epic/legendary skin art (cut + pieces: the supplied emblem pictures, tiles: gun artwork, emb: emblems, snd: kill sounds). Set U to the folder with the original pictures and sounds.
import cairocffi as c, math, numpy as np
from PIL import Image
PI=math.pi; S=512
def new(): s=c.ImageSurface(c.FORMAT_ARGB32,S,S); return s,c.Context(s)
def poly(x,p,col,mirror=False):
    for m in ((1,-1) if mirror else (1,)):
        for i,(a,b) in enumerate(p): (x.line_to if i else x.move_to)(256+a*m,b)
        x.close_path(); x.set_source_rgb(*col); x.fill()
def save(s,name,col):
    a=np.frombuffer(bytes(s.get_data()),np.uint8).reshape(S,S,4).astype(np.float32); al=a[...,3:]; rgb=np.where(al>0,a[...,:3]*255/np.maximum(al,1),0)[...,::-1]; rgb=np.where(al>0,rgb,np.array(col)); Image.fromarray(np.dstack([rgb,al]).clip(0,255).astype(np.uint8)).save(f'out/{name}.png')
# dragon's eye in a ring of spikes
s,x=new(); K=(.05,.008,.01)
for i in range(14):
    x.save(); x.translate(256,256); x.rotate(i*2*PI/14); x.move_to(-34,-176); x.line_to(6,-250); x.line_to(34,-176); x.close_path(); x.set_source_rgb(*K); x.fill(); x.move_to(-22,-176); x.line_to(5,-234); x.line_to(5,-176); x.close_path(); x.set_source_rgb(.80,.10,.06); x.fill(); x.move_to(22,-176); x.line_to(5,-234); x.line_to(5,-176); x.close_path(); x.set_source_rgb(.40,.03,.03); x.fill(); x.restore()
x.arc(256,256,190,0,2*PI); x.set_source_rgb(*K); x.fill(); x.arc(256,256,178,0,2*PI); x.set_source_rgb(.42,.035,.03); x.fill(); x.arc(256,256,160,0,2*PI); x.set_source_rgb(.10,.012,.014); x.fill()
def lid(k): x.move_to(256-158*k,262); x.curve_to(256-80*k,262-150*k,256+80*k,262-150*k,256+158*k,250); x.curve_to(256+80*k,250+120*k,256-80*k,262+124*k,256-158*k,262)
lid(1); x.set_source_rgb(.72,.08,.05); x.fill(); lid(.9); g=c.RadialGradient(256,254,12,256,254,140); g.add_color_stop_rgb(0,1,.95,.45); g.add_color_stop_rgb(.45,1,.55,.06); g.add_color_stop_rgb(1,.62,.07,.02); x.set_source(g); x.fill()
x.save(); lid(.9); x.clip(); x.set_line_width(3)
for i in range(40):
    a=i*2*PI/40; x.move_to(256+28*math.cos(a),254+40*math.sin(a)); x.line_to(256+130*math.cos(a+.08),254+110*math.sin(a+.08)); x.set_source_rgba(.75,.16,.02,.5); x.stroke()
x.move_to(256,150); x.curve_to(292,215,292,295,256,362); x.curve_to(220,295,220,215,256,150); x.set_source_rgb(.03,.004,.006); x.fill(); x.restore()
x.arc(228,214,13,0,2*PI); x.set_source_rgb(1,1,.92); x.fill(); save(s,'emblem_dragon',(110,12,10))
# crowned tiger
s,x=new(); x.arc(256,256,252,0,2*PI); x.set_source_rgb(.98,.72,.24); x.fill(); x.arc(256,256,238,0,2*PI); x.set_source_rgb(.05,.035,.03); x.fill(); x.translate(256,262); x.scale(.86,.86); x.translate(-256,-256); G=(.98,.72,.24); D=(.62,.36,.08); L=(1,.90,.55); B=(.03,.024,.02)
poly(x,[(0,142),(96,128),(150,96),(190,130),(182,214),(196,268),(176,300),(186,338),(140,372),(120,416),(64,462),(0,490)],B,True)
poly(x,[(0,156),(92,142),(146,114),(174,140),(168,214),(180,266),(160,298),(168,330),(128,362),(108,406),(58,448),(0,474)],G,True)
poly(x,[(104,146),(146,122),(164,144),(158,190),(130,168)],D,True); poly(x,[(120,150),(143,136),(152,150),(148,172)],B,True)
for p in ([(0,170),(14,176),(8,226),(0,240)],[(26,168),(52,164),(34,214),(20,226)],[(180,262),(112,268),(162,292)],[(170,216),(120,238),(174,246)],[(168,330),(104,312),(150,346)],[(126,366),(88,342),(116,390)],[(70,160),(92,158),(66,196)]): poly(x,p,B,True)
poly(x,[(28,262),(96,232),(112,246),(92,276),(44,282)],B,True); poly(x,[(42,264),(92,242),(98,250),(84,268),(52,274)],L,True); poly(x,[(66,250),(76,247),(74,271),(64,272)],B,True)
poly(x,[(0,330),(40,330),(74,352),(80,384),(52,420),(0,436)],L,True); poly(x,[(0,322),(34,322),(28,346),(0,362)],B,True); poly(x,[(0,362),(5,362),(5,386),(48,398),(56,386),(62,394),(46,414),(0,402)],B,True); poly(x,[(20,404),(38,408),(28,438)],(1,1,.96),True)
for p in((30,374),(46,368),(44,384)): 
    for m in(1,-1): x.arc(256+p[0]*m,p[1],3.4,0,2*PI); x.set_source_rgb(*B); x.fill()
poly(x,[(0,18),(30,72),(78,40),(84,82),(126,52),(106,138),(0,152)],B,True); poly(x,[(0,36),(28,88),(68,58),(76,98),(112,74),(96,128),(0,140)],G,True); poly(x,[(0,122),(97,112),(95,128),(0,140)],D,True)
for px,py,r in((0,40,11),(69,58,9),(112,72,9)):
    for m in((1,-1) if px else (1,)): x.arc(256+px*m,py,r+4,0,2*PI); x.set_source_rgb(*B); x.fill(); x.arc(256+px*m,py,r,0,2*PI); x.set_source_rgb(*L); x.fill()
poly(x,[(0,98),(12,112),(0,126)],(.85,.08,.08),True); save(s,'emblem_tiger',(150,95,25))
