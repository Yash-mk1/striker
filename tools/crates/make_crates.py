# Four rarity crates (SHOP), body and lid separately so the lid can open. Run here, then join_crates.mjs, then copy
# crate_*_*.glb to models/crates. Needs node; the modeller is Sculta (npm sculta-3d).
import subprocess
T={
'common':dict(shell=(.17,.18,.20),lid=(.25,.26,.29),trim=(.52,.54,.58),glow=(.70,.76,.86),ge=.5,sm=.2,sr=.62,tm=.35,tr=.45),
'rare':dict(shell=(.08,.15,.29),lid=(.12,.23,.42),trim=(.66,.72,.80),glow=(.05,.48,1.0),ge=1.5,sm=.3,sr=.4,tm=.45,tr=.3),
'epic':dict(shell=(.13,.07,.23),lid=(.21,.11,.36),trim=(.66,.48,.96),glow=(.62,.10,1.0),ge=1.6,sm=.3,sr=.34,tm=.4,tr=.26),
'legendary':dict(shell=(.055,.048,.042),lid=(.10,.08,.06),trim=(1.0,.74,.30),glow=(1.0,.36,.03),ge=1.7,sm=.35,sr=.3,tm=.45,tr=.22)}
C=lambda c:'(%g,%g,%g)'%c
def mats(n,t):
    g=t['glow']
    return f'''
def sh(p) = p | mat("{n}_shell", color={C(t['shell'])}, metallic={t['sm']}, roughness={t['sr']})
def li(p) = p | mat("{n}_lid", color={C(t['lid'])}, metallic={t['sm']}, roughness={t['sr']})
def tr(p) = p | mat("{n}_trim", color={C(t['trim'])}, metallic={t['tm']}, roughness={t['tr']})
def gl(p) = p | mat("{n}_glow", color={C(g)}, emissive={C(g)}, emissive_strength={t['ge']})
def bk(p) = p | mat("crate_rubber", color=(0.05,0.055,0.06), metallic=0.0, roughness=0.9)
'''
q4=lambda x,y,z:'[(-%g,-%g,%g),(-%g,%g,%g),(%g,-%g,%g),(%g,%g,%g)]'%((x,y,z)*4)
two=lambda y,z:'[(0,-%g,%g),(0,%g,%g)]'%(y,z,y,z)
L='''
_I = extrude2d([(0,0),(0.026,0),(0.026,0.13),(0,0.13)], 0, 0.02)
_R = extrude2d([(0,0),(0.026,0),(0.026,0.045),(0.036,0.045),(0.060,0),(0.090,0),(0.064,0.048),(0.074,0.048),(0.088,0.062),(0.088,0.116),(0.074,0.13),(0,0.13)], 0, 0.02, holes=[[(0.026,0.070),(0.026,0.106),(0.062,0.106),(0.062,0.070)]])
_O = extrude2d([(0.014,0),(0.076,0),(0.090,0.014),(0.090,0.116),(0.076,0.13),(0.014,0.13),(0,0.116),(0,0.014)], 0, 0.02, holes=[[(0.026,0.025),(0.026,0.105),(0.064,0.105),(0.064,0.025)]])
_N = extrude2d([(0,0),(0.026,0),(0.026,0.080),(0.064,0),(0.090,0),(0.090,0.13),(0.064,0.13),(0.064,0.050),(0.026,0.13),(0,0.13)], 0, 0.02)
_X = extrude2d([(0,0),(0.030,0),(0.047,0.040),(0.064,0),(0.094,0),(0.063,0.065),(0.094,0.13),(0.064,0.13),(0.047,0.090),(0.030,0.13),(0,0.13),(0.031,0.065)], 0, 0.02)
_w = union([_I, _R | move(0.048,0,0), _O | move(0.158,0,0), _N | move(0.270,0,0), _X | move(0.380,0,0)]) | rot(90,0,0) | align(x, center, 0) | align(z, center, 0.29)
'''
def body(n,t):
    s=mats(n,t)+L
    ch={'common':.02,'rare':.03,'epic':.075,'legendary':.075}[n]
    # hollow: the inside glows when the lid opens
    s+=f'body = sh(box(1.2,0.8,0.48,z0=0.07) | bevel(vertical,{ch}) | cut(box(0.76,0.06,0.28),at={two(.4,.29)}) | cut(box(1.0,0.6,0.36,at=(0,0,0.46))))\n'
    s+='inner = gl(box(0.99,0.59,0.02,z0=0.30))\n'
    s+=f'feet = bk(box(0.2,0.2,0.08,at={q4(.44,.25,.04)}))\n'
    s+='label = %s(_w | align(y, max, -0.36))\n'%('tr' if n!='epic' else 'gl')
    if n=='common':
        s+=f'corner = tr(box(0.12,0.12,0.09,at={q4(.545,.345,.115)}))\n'
        s+=f'_r = tr(box(0.03,0.03,0.28)|bevel(vertical,0.007))\nribs = inst(_r,at={q4(.33,.38,.29)})\n'
    if n=='rare':
        s+=f'_c = tr(box(0.14,0.14,0.46)|bevel(all,0.014))\ncorners = inst(_c,at={q4(.545,.345,.30)})\n'
        s+=f'strips = gl(box(0.5,0.02,0.018,at={two(.402,.105)}))\n'
        s+=f'_r = tr(box(0.03,0.03,0.28)|bevel(vertical,0.007))\nribs = inst(_r,at={q4(.31,.38,.29)})\n'
    if n in('epic','legendary'):
        # angled corner armour over the chamfers
        w=.17
        s+=f'_p = tr(box({w},0.05,0.44)|bevel(all,0.014))\n'
        for i,(x,y,a) in enumerate([(-.555,-.355,-45),(.555,-.355,45),(-.555,.355,45),(.555,.355,-45)]):
            s+=f'armour{i} = _p | rot(0,0,{a}) | move({x},{y},0.30)\n'
        s+=f'strips = gl(box(0.62,0.02,0.02,at={two(.402,.105)}))\n'
        s+='sidev = gl(box(0.02,0.30,0.022,at=[(-0.602,0,z) for z in [0.22,0.29,0.36]] + [(0.602,0,z) for z in [0.22,0.29,0.36]]))\n'
        s+=f'_v = gl(box(0.018,0.02,0.24))\nbars = inst(_v,at={q4(.31,.365,.29)})\n'
    if n=='legendary':
        s+='plinth = tr(box(1.30,0.90,0.035,z0=0.03)|bevel(vertical,0.1)|cut(box(1.12,0.72,0.2)))\n'
        s+=f'frame = tr(box(0.80,0.03,0.32,at={two(.40,.29)}) | cut(box(0.74,0.2,0.26),at={two(.40,.29)}))\n'
    s+='pivot("origin")\n'
    return s
def lid(n,t):
    s=mats(n,t)
    ch={'common':.02,'rare':.03,'epic':.075,'legendary':.075}[n]
    top={'common':.02,'rare':.05,'epic':.085,'legendary':.085}[n]
    h={'common':.14,'rare':.17,'epic':.21,'legendary':.22}[n]
    zt=.585+h
    s+=f'lid = li(box(1.2,0.8,{h},z0=0.585) | bevel(vertical,{ch}) | bevel(top_rim,{top}) | cut(box(0.78,0.40,0.05,at=(0,0,{zt}))))\n'
    s+=f'seam = gl(box(1.12,0.72,0.04,z0=0.548))\n'
    s+=f'_l = tr(box(0.10,0.05,0.16)|bevel(all,0.01))\nlatches = inst(_l,at={q4(.24,.412,.60)})\n'
    if n=='common':
        s+=f'_s = li(box(0.08,0.36,0.03)|bevel(top_rim,0.008))\nslats = inst(_s,at=[(-0.28+0.14*i,0,{zt-.018}) for i in range(5)])\n'
    if n=='rare':
        s+=f'_s = tr(box(0.07,0.36,0.03)|bevel(top_rim,0.008))\nslats = inst(_s,at=[(x,0,{zt-.012}) for x in [-0.33,-0.23,0.23,0.33]])\n'
        s+=f'gem = gl(cyl(0.10,0.05,segs=6,at=(0,0,{zt-.01})))\nbez = tr(cyl(0.14,0.04,segs=6,at=(0,0,{zt-.012})))\n'
    if n in('epic','legendary'):
        s+=f'gem = gl(revolve([(0,0),(0.115,0),(0.115,0.02),(0.06,0.075),(0,0.075)],segs=6)|move(0,0,{zt-.02}))\nbez = tr(cyl(0.16,0.05,segs=6,at=(0,0,{zt-.012})))\n'
        s+=f'vents = gl(box(0.022,0.34,0.02,at=[(x,0,{zt-.018}) for x in [-0.34,-0.28,-0.22,0.22,0.28,0.34]]))\n'
        # raised rails along the long edges
        s+=f'_f = tr(extrude2d([(-0.42,0),(0.42,0),(0.34,0.055),(-0.34,0.055)],-0.02,0.02)|rot(90,0,0))\nrail_a = _f|move(0,-0.262,{zt-.005})\nrail_b = _f|move(0,0.262,{zt-.005})\n'
    if n=='legendary':
        # crown: five points over the front latch line, front and back
        s+=f'_cr = tr(extrude2d([(-0.17,0),(0.17,0),(0.21,0.13),(0.115,0.075),(0,0.175),(-0.115,0.075),(-0.21,0.13)],-0.018,0.018)|rot(90,0,0))\ncrown_a = _cr|move(0,-0.425,0.635)\ncrown_b = _cr|move(0,0.425,0.635)\n'
        s+=f'jewel = gl(cyl(0.03,0.07,segs=6,axis=y,at={two(.43,.70)}))\n'
        s+='wing = tr(box(0.05,0.36,0.07,at=[(-0.61,0,0.66),(0.61,0,0.66)]))\n'
    s+='pivot("origin")\n'
    return s
for n,t in T.items():
    for part,f in(('body',body),('lid',lid)):
        fn=f'c_{n}_{part}'
        open(fn+'.sculta','w').write(f(n,t))
        r=subprocess.run(['npx','-y','sculta-3d@0.4.7','eval','--strict','--scene','--out',fn+'.glb',fn+'.sculta'],capture_output=True,text=True)
        print(fn,r.returncode,(r.stdout.splitlines() or [''])[0] if r.returncode==0 else (r.stdout+r.stderr)[-700:])
