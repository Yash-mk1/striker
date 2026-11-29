# Original IRONX ability icons, drawn here as simple white shapes on a 512x512 canvas.
import math, os, sys
out = sys.argv[1]
W = '#fff'
def poly(pts): return '<path fill="#fff" d="M%s Z"/>' % ' L'.join('%.1f %.1f' % p for p in pts)
def stroke(d, w, cap='round'): return '<path fill="none" stroke="#fff" stroke-width="%s" stroke-linecap="%s" stroke-linejoin="round" d="%s"/>' % (w, cap, d)
def circle(x, y, r, fill=W): return '<circle cx="%s" cy="%s" r="%s" fill="%s"/>' % (x, y, r, fill)
def save(name, body, defs=''):
    open(os.path.join(out, name + '.svg'), 'w').write(
        '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">%s%s</svg>' % (defs, body))
def cut(inner):   # a mask: white keeps, black cuts a hole
    return '<defs><mask id="m" maskUnits="userSpaceOnUse" x="0" y="0" width="512" height="512"><rect width="512" height="512" fill="#fff"/>%s</mask></defs>' % inner

# Highglide: a runner thrown straight up on rising chevrons.
b = circle(256, 70, 46)
b += poly([(214,130),(298,130),(318,250),(286,256),(276,196),(272,196),(300,330),(262,336),(256,270),(250,336),(212,330),(240,196),(236,196),(226,256),(194,250)])
b += stroke('M172 410 L256 352 L340 410', 34)
b += stroke('M196 478 L256 436 L316 478', 30)
b += stroke('M92 300 L92 150 M62 184 L92 148 L122 184', 26)
b += stroke('M420 300 L420 150 M390 184 L420 148 L450 184', 26)
save('aria_Q', b)

# Smokes: three clouds placed on three marked spots.
def cloud(x, y, s):
    return (circle(x - 48*s, y + 12*s, 40*s) + circle(x - 6*s, y - 20*s, 58*s) + circle(x + 48*s, y + 8*s, 44*s)
        + '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="#fff"/>' % (x - 86*s, y + 8*s, 176*s, 46*s, 23*s))
def pin(x, y): return poly([(x - 26, y), (x + 26, y), (x, y + 40)])
b = cloud(256, 108, 1.1) + pin(256, 190) + cloud(124, 330, 1.0) + pin(124, 406) + cloud(388, 330, 1.0) + pin(388, 406)
save('major_E', b)

# Total Lock: a solid wall sealed with a padlock.
bricks = ''
for row, y in enumerate(range(40, 470, 72)):
    off = 0 if row % 2 == 0 else -74
    x = 20 + off
    while x < 492:
        x0, x1 = max(x, 20), min(x + 136, 492)
        if x1 - x0 > 20:
            bricks += '<rect x="%d" y="%d" width="%d" height="60" rx="8" fill="#fff"/>' % (x0, y, x1 - x0)
        x += 148
hole = '<rect x="140" y="170" width="232" height="230" rx="30" fill="#000"/><path d="M186 216 V150 a70 70 0 0 1 140 0 V216" fill="none" stroke="#000" stroke-width="76"/>'
lock = '<rect x="166" y="226" width="180" height="150" rx="18" fill="#fff"/><path d="M202 232 V158 a54 54 0 0 1 108 0 V232" fill="none" stroke="#fff" stroke-width="34"/>'
keyhole = circle(256, 284, 24, '#000') + '<path d="M244 292 H268 L280 342 H232 Z" fill="#000"/>'
defs = '<defs><mask id="w" maskUnits="userSpaceOnUse" x="0" y="0" width="512" height="512"><rect width="512" height="512" fill="#fff"/>%s</mask><mask id="k" maskUnits="userSpaceOnUse" x="0" y="0" width="512" height="512"><rect width="512" height="512" fill="#fff"/>%s</mask></defs>' % (hole, keyhole)
save('scout_X', '<g mask="url(#w)">%s</g><g mask="url(#k)">%s</g>' % (bricks, lock), defs)

def star(x, y, ro, ri, n, rot=0.0):
    pts = []
    for i in range(n * 2):
        r = ro if i % 2 == 0 else ri
        a = rot + math.pi * i / n
        pts.append((x + r * math.cos(a), y + r * math.sin(a)))
    return poly(pts)

# Flashorb: a flare that has swept round a curved path and is bursting.
b = star(330, 168, 150, 82, 10, 0.2) + circle(330, 168, 62)
trail = ''
steps = 7
for i in range(steps):
    t = i / (steps - 1)
    # quadratic curve from bottom left, bending up and right into the burst
    p0, p1, p2 = (64, 470), (40, 210), (236, 180)
    x = (1-t)**2*p0[0] + 2*(1-t)*t*p1[0] + t*t*p2[0]
    y = (1-t)**2*p0[1] + 2*(1-t)*t*p1[1] + t*t*p2[1]
    trail += circle(round(x,1), round(y,1), round(13 + 17*t, 1))
b += trail
b += stroke('M236 440 C360 440 440 392 462 318 M424 344 L464 312 L484 360', 26)
save('blaze_Q', b)

# Blessing of the Holyfire: a flame crowned with a halo.
b = '<ellipse cx="256" cy="74" rx="126" ry="40" fill="none" stroke="#fff" stroke-width="30"/>'
flame = 'M262 136 C292 206 392 240 392 352 C392 436 330 490 256 490 C182 490 120 436 120 354 C120 296 152 262 182 232 C180 276 196 302 220 312 C206 244 232 180 262 136 Z'
plus = '<path d="M230 330 H282 V366 H318 V418 H282 V454 H230 V418 H194 V366 H230 Z" fill="#000"/>'
save('blaze_X', '<path mask="url(#m)" fill="#fff" d="%s"/>%s' % (flame, ''), cut(plus))
open(os.path.join(out, 'blaze_X.svg')).read()
s = open(os.path.join(out, 'blaze_X.svg')).read().replace('</svg>', b + '</svg>')
open(os.path.join(out, 'blaze_X.svg'), 'w').write(s)

# Shatterflash: a charge on one side of a wall, the burst coming out of the other.
b = '<rect x="196" y="24" width="64" height="464" rx="10" fill="#fff"/>'
b += circle(118, 256, 52) + stroke('M118 204 C118 150 70 150 66 108', 20)
b += stroke('M150 256 H190', 22, 'butt')
for a in range(-72, 73, 24):
    r = math.radians(a)
    inner, outer = 92, 224 if a % 48 == 0 else 180
    cx, cy = 268, 256
    b += poly([(cx + inner*math.cos(r - 0.085), cy + inner*math.sin(r - 0.085)),
               (cx + outer*math.cos(r), cy + outer*math.sin(r)),
               (cx + inner*math.cos(r + 0.085), cy + inner*math.sin(r + 0.085))])
b += '<path fill="#fff" d="M272 190 A66 66 0 0 1 272 322 Z"/>'
save('tremor_Q', b)

# Leech: a heavy pistol that gives health back.
gun = poly([(34,200),(398,200),(398,170),(430,170),(430,200),(452,200),(452,274),(290,274),(272,330),(206,330),(172,468),(66,468),(112,274),(34,274)])
slots = ''.join('<path d="M%d 214 L%d 258 H%d L%d 214 Z" fill="#000"/>' % (x, x-14, x+2, x+16) for x in (336, 372, 408))
trigger = '<path d="M196 276 H268 L256 312 H188 Z" fill="#000"/>'
b = '<g mask="url(#m)">%s</g>' % gun
b += stroke('M206 274 C226 292 226 304 214 322', 14)
b += '<path fill="#fff" d="M356 330 H410 V372 H452 V426 H410 V468 H356 V426 H314 V372 H356 Z"/>'
b += stroke('M300 64 C240 66 214 112 218 160 M196 134 L218 166 L248 140', 24)
b += circle(352, 70, 24) + poly([(330,62),(352,22),(374,62)])
save('deon_Q', b, cut(slots + trigger))

# Zap Rift: a ring on the floor with a bolt rising out of it.
b = '<ellipse cx="256" cy="394" rx="218" ry="82" fill="none" stroke="#fff" stroke-width="34"/>'
b += '<ellipse cx="256" cy="394" rx="118" ry="36" fill="none" stroke="#fff" stroke-width="22"/>'
bolt = [(298,18),(150,236),(236,236),(196,402),(378,170),(282,170),(356,18)]
halo = '<path d="M%s Z" fill="#000" stroke="#000" stroke-width="44" stroke-linejoin="round"/>' % ' L'.join('%d %d' % p for p in bolt)
save('deon_E', '<g mask="url(#m)">%s</g>%s' % (b, poly(bolt)), cut(halo))
