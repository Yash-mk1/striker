import sys
from PIL import Image
import render_pbr as R
p, out = sys.argv[1], sys.argv[2]
sets = [(0,None,0),(40,None,0),(90,None,0),(0,'idle',.4),(40,'run',.3),(0,'run',.6)]
ims=[]
for v,a,t in sets:
    try:
        ims.append(R.render(p, v, 400, 700, crop=(0.95,1.05), anim=a, t=t))
    except Exception as e:
        print('fail',v,a,e); ims.append(Image.new('RGB',(400,700)))
W=Image.new('RGB',(400*len(ims),700))
for i,im in enumerate(ims):
    if not isinstance(im,Image.Image): im=Image.fromarray(im)
    W.paste(im,(400*i,0))
W.save(out)
