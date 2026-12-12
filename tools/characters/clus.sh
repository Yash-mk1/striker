#!/bin/bash
# usage: clus.sh sculpt mvdir template name  (env passes through) -> /tmp/clusters.png
DUMP=/tmp/dump.npz HAND_DROP=1 MV_DIR=$2 TEX=512 REGION=1 BOOST=3 SIGMA=0.2 TAUBIN=8 THIGH_NOCUT=1 DROP_ISLANDS=1 HAND_FIX=1 python3 make_game_agent2.py $1 $3 /tmp/t.glb $4 10000 >/dev/null 2>&1
python3 - <<'P'
import numpy as np
from PIL import Image, ImageDraw
d=np.load('/tmp/dump.npz'); V,F,W,hard=d['V'],d['F'],d['W'],d['hard']; posA=dict(zip(d['pk'],d['posA']))
img=Image.new('RGB',(900,1000),(235,235,235)); dr=ImageDraw.Draw(img)
sc=500
def P(v): return (450+v[0]*sc, 950-v[1]*sc)
cols={-1:(120,120,120),0:(80,80,200),1:(220,60,60),2:(60,180,60),3:(220,180,40),4:(40,200,200)}
order=np.argsort(V[F].mean(1)[:,2])
for f in F[order]:
    c=[hard[i] for i in f]; k=max(set(c),key=c.count)
    dr.polygon([P(V[i]) for i in f],fill=cols[k])
for n in ['upperarm_l','lowerarm_l','hand_l','upperarm_r','lowerarm_r','hand_r']:
    x,y=P(posA[n]); dr.ellipse([x-6,y-6,x+6,y+6],outline=(0,0,0),width=3)
img.save('/tmp/clusters.png')
P
