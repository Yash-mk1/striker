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

# ---------------------------------------------------------------- the other 24, drawn from what each ability does in the game
_n = [0]
def layer(body, holes=''):
    """White shapes with black `holes` cut out of them."""
    if not holes: return body
    _n[0] += 1; i = 'h%d' % _n[0]
    return ('<mask id="%s" maskUnits="userSpaceOnUse" x="-512" y="-512" width="1536" height="1536"><rect x="-512" y="-512" width="1536" height="1536" fill="#fff"/>%s</mask><g mask="url(#%s)">%s</g>' % (i, holes, i, body))
def path(d, fill=W): return '<path fill="%s" d="%s"/>' % (fill, d)
def line(d, w, col='#fff', cap='round'): return '<path fill="none" stroke="%s" stroke-width="%s" stroke-linecap="%s" stroke-linejoin="round" d="%s"/>' % (col, w, cap, d)
def ell(x, y, rx, ry, w=0, col=W): return '<ellipse cx="%s" cy="%s" rx="%s" ry="%s" %s/>' % (x, y, rx, ry, 'fill="none" stroke="%s" stroke-width="%s"' % (col, w) if w else 'fill="%s"' % col)
def rect(x, y, w, h, r=0, fill=W): return '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="%s"/>' % (x, y, w, h, r, fill)
def at(body, x=0, y=0, rot=0, s=1): return '<g transform="translate(%s %s) rotate(%s) scale(%s)">%s</g>' % (x, y, rot, s, body)
def ray(cx, cy, a, r0, r1, w): return at(poly([(r0, -w), (r1, 0), (r0, w)]), cx, cy, a)
def arc(cx, cy, r, a0, a1, w, col='#fff', cap='round'):
    p = [(cx + r * math.cos(math.radians(a)), cy + r * math.sin(math.radians(a))) for a in (a0, a1)]
    return line('M%.1f %.1f A%s %s 0 %d 1 %.1f %.1f' % (*p[0], r, r, abs(a1 - a0) > 180, *p[1]), w, col, cap)
FLAME = 'M6 -170 C22 -96 104 -58 104 44 C104 118 58 164 0 164 C-58 164 -104 118 -104 46 C-104 -8 -74 -34 -54 -66 C-50 -34 -40 -18 -22 -8 C-36 -66 -24 -124 6 -170 Z'      # about 210 x 334
def plus(x, y, r, w, col=W): return rect(x - w, y - r, 2 * w, 2 * r, 6, col) + rect(x - r, y - w, 2 * r, 2 * w, 6, col)
def person(s=1.0):                                         # standing, feet at 0 0, about 250 tall
    return at(circle(0, -212, 40) + path('M-56 -92 C-56 -142 -36 -160 0 -160 C36 -160 56 -142 56 -92 L44 -74 H34 L26 0 H-26 L-34 -74 H-44 Z'), s=s)

# Smokescreen: a cloud nobody can see through.
puff = circle(142, 312, 104) + circle(232, 188, 130) + circle(372, 232, 108) + circle(394, 344, 90) + rect(120, 270, 300, 164, 80)
eye = path('M96 296 C156 206 356 206 416 296 C356 386 156 386 96 296 Z', '#000')
slash = line('M150 416 L372 168', 78, '#000')
save('aria_C', layer(puff, eye + slash) + line('M150 416 L372 168', 32))

# Excel: a burst of speed, arrowheads growing out of streaks.
b = ''.join(poly([(x, 256 - h), (x + 64, 256 - h), (x + 64 + h * .72, 256), (x + 64, 256 + h), (x, 256 + h), (x + h * .72, 256)]) for x, h in ((104, 104), (196, 146), (296, 190)))
b += line('M26 256 H112', 28) + line('M56 176 H84', 24) + line('M56 336 H84', 24)
save('aria_E', b)

# Enraged Gust: three streams tearing forward, curling at the end.
b = line('M28 214 H330 C400 214 424 160 398 116 C376 80 318 84 306 128', 44)
b += line('M28 300 H414 C486 300 502 384 452 412 C416 430 376 408 380 370', 44)
b += line('M92 386 H262 C310 386 322 438 286 456 C262 468 236 454 236 430', 36) + line('M70 130 H196', 34)
save('aria_X', b)

# Stun Grenade: the canister standing up, pressure rings on both sides.
can = rect(180, 150, 152, 330, 26) + rect(206, 84, 100, 78, 12)
hol = rect(170, 196, 172, 18, 0, '#000') + rect(170, 416, 172, 18, 0, '#000') + ''.join(circle(x, y, 17, '#000') for y in (262, 316, 370) for x in (222, 290))
b = layer(can, hol) + line('M300 92 H344 L374 130 V262', 26) + '<circle cx="176" cy="84" r="34" fill="none" stroke="#fff" stroke-width="20"/>'
b += arc(256, 316, 150, 148, 212, 26) + arc(256, 316, 214, 150, 210, 26) + arc(256, 330, 168, -26, 32, 26) + arc(256, 330, 226, -24, 28, 26)
save('major_C', b)

# Molotov: a bottle with a burning rag, fire on its label.
b = path('M214 214 H298 V268 C298 300 362 314 362 366 V462 C362 484 348 496 328 496 H184 C164 496 150 484 150 462 V366 C150 314 214 300 214 268 Z')
b = layer(b, at(path(FLAME, '#000'), 256, 408, 0, .36) + rect(200, 236, 112, 16, 0, '#000'))
b += at(path(FLAME), 262, 108, 8, .56) + line('M300 206 C340 206 344 238 330 262', 24)
save('major_Q', b)

# Artillery Strike: shells coming down on a marked circle.
shell = path('M-46 -120 H46 V34 C46 84 22 122 0 146 C-22 122 -46 84 -46 34 Z') + poly([(-46, -108), (-84, -168), (-30, -138)]) + poly([(46, -108), (84, -168), (30, -138)]) + rect(-26, -176, 52, 60, 6)
shell = layer(at(shell, 256, 210), rect(200, 118, 112, 16, 0, '#000') + rect(200, 236, 112, 16, 0, '#000'))
small = path('M-22 -56 H22 V14 C22 40 10 58 0 70 C-10 58 -22 40 -22 14 Z')
b = layer(ell(256, 412, 214, 70, 30) + line('M22 412 H92', 28) + line('M420 412 H490', 28), path('M190 270 H322 V360 L256 420 L190 360 Z', '#000'))
b += shell + at(small, 98, 228, 0, 1.1) + line('M98 60 V126', 22) + at(small, 414, 228, 0, 1.1) + line('M414 60 V126', 22) + ell(256, 416, 62, 17)
save('major_X', b)

# Recon Drone: seen from above, four rotors round a camera.
b = ''.join(line('M256 256 L%d %d' % p, 40) for p in ((112, 112), (400, 112), (112, 400), (400, 400)))
b = layer(b + ''.join('<circle cx="%d" cy="%d" r="78" fill="none" stroke="#fff" stroke-width="26"/>' % p for p in ((108, 108), (404, 108), (108, 404), (404, 404))), circle(256, 256, 110, '#000'))
b += ''.join(circle(x, y, 24) for x in (108, 404) for y in (108, 404)) + layer(rect(166, 166, 180, 180, 54), circle(256, 256, 58, '#000')) + circle(256, 256, 32)
save('scout_C', b)

# Seeker: a missile that turned a corner to reach the target it has locked.
rocket = path('M0 -140 C46 -98 52 -44 52 0 V78 H-52 V0 C-52 -44 -46 -98 0 -140 Z') + poly([(-52, 0), (-108, 72), (-108, 116), (-52, 86)]) + poly([(52, 0), (108, 72), (108, 116), (52, 86)])
b = at(layer(rocket, circle(0, -36, 22, '#000') + rect(-60, 44, 120, 15, 0, '#000')), 296, 216, 45) + line('M196 316 C112 388 62 404 56 478', 34) + line('M242 366 C190 404 152 424 144 478', 24)
b += line('M356 36 H476 V156', 34)
save('scout_Q', b)

# Recon Gun: the dart stuck in the ground, calling out what it sees.
b = path('M238 178 H274 V372 L256 432 L238 372 Z') + poly([(238, 196), (186, 134), (186, 62), (238, 118)]) + poly([(274, 196), (326, 134), (326, 62), (274, 118)]) + rect(244, 60, 24, 130, 8)
b += line('M70 446 H196', 30) + line('M316 446 H442', 30)
b += arc(256, 300, 104, 140, 220, 28) + arc(256, 300, 104, -40, 40, 28) + arc(256, 300, 176, 142, 218, 28) + arc(256, 300, 176, -38, 38, 28)
save('scout_E', b)

# Blight Field: a circle on the ground giving off fumes.
b = layer(ell(256, 402, 222, 84, 34), ''.join(rect(x - 27, 280, 54, 150, 0, '#000') for x in (142, 256, 370))) + ell(256, 402, 120, 34)
for x, y, s in ((142, 344, .88), (256, 316, 1.12), (370, 344, .88)):
    b += line('M%s %s c%s %s %s %s 0 %s c%s %s %s %s 0 %s' % (x, y, -62 * s, -44 * s, 62 * s, -66 * s, -110 * s, -52 * s, -40 * s, 40 * s, -56 * s, -92 * s), 36)
b += circle(66, 236, 24) + circle(446, 236, 24) + circle(196, 74, 17) + circle(332, 84, 22)
save('shifa_C', b)

# Boost: the needle at full speed.
b = arc(256, 310, 194, 150, 390, 46, cap='butt')
b = layer(b, ''.join(at(rect(150, -9, 90, 18, 0, '#000'), 256, 310, a) for a in (186, 222, 258, 294, 330)))
b += at(poly([(-34, -24), (150, -7), (150, 7), (-34, 24)]), 256, 310, -38) + layer(circle(256, 310, 46), circle(256, 310, 18, '#000')) + line('M196 466 L256 416 L316 466', 34)
save('shifa_Q', b)

# Healing Orb: an orb with a cross in it, light turning round it.
b = layer(circle(256, 256, 128), plus(256, 256, 78, 27, '#000'))
for a in (0, 180):
    b += at(arc(0, 0, 196, -152, -38, 32) + poly([(116, -194), (212, -172), (150, -92)]), 256, 256, a)
save('shifa_E', b)

# Resurrection: someone rising with the sun behind them.
b = ''.join(ray(256, 356, a, 214, 326 if i % 2 == 0 else 280, 17) for i, a in enumerate(range(-172, 0, 23)))
b += layer(path('M80 402 A176 176 0 0 1 432 402 Z'), at(circle(0, -232, 66, '#000') + path('M-92 20 V-94 C-92 -160 -60 -182 0 -182 C60 -182 92 -160 92 -94 V20 Z', '#000'), 256, 404, 0, .98))
b += circle(256, 208, 44) + path('M192 402 V318 C192 278 216 262 256 262 C296 262 320 278 320 318 V402 Z') + line('M36 446 H476', 32)
save('shifa_X', b)

# Firewall: flames racing forward in a line, each one taller.
b = ''
for x, s in ((64, .42), (170, .66), (328, 1.06)):
    b += layer(at(path(FLAME), x + 14, 388 - 164 * s, 6, s), at(path(FLAME, '#000'), x + 18, 392 - 74 * s, 6, s * .44) if s > .6 else '')
b += line('M34 446 H452', 34) + line('M412 396 L468 446 L412 494', 34)
save('blaze_C', b)

# Flames: a fireball coming down, the ground catching fire.
b = path('M470 30 C404 70 330 78 262 134 C196 188 178 250 204 300 C232 354 306 366 356 326 C404 288 398 236 432 178 C408 188 392 190 376 188 C416 142 440 92 470 30 Z')
b = layer(b, circle(286, 256, 50, '#000')) + circle(286, 256, 24) + line('M232 120 L300 58', 24) + line('M432 268 L468 214', 24)
b += line('M44 470 H468', 34) + at(path(FLAME), 92, 398, -6, .4) + at(path(FLAME), 420, 406, 6, .34) + at(path(FLAME), 178, 428, 0, .2)
save('blaze_E', b)

# Foresight: breaking up over there, whole again over here.
b = layer(at(person(), 104, 446, 0, 1.36), ''.join(rect(0, y, 210, 22, 0, '#000') for y in (150, 196, 242, 288, 334, 380, 424)))
b += at(person(), 408, 446, 0, 1.36) + line('M204 266 H304', 34) + line('M262 214 L314 266 L262 318', 34)
save('vatic_C', b)

# Dread Vision: a slit eye bristling and weeping darkness.
b = layer(path('M22 250 C106 130 406 130 490 250 C406 370 106 370 22 250 Z'), path('M84 250 C150 176 362 176 428 250 C362 324 150 324 84 250 Z', '#000'))
b += layer(circle(256, 250, 66), path('M256 186 C280 226 280 274 256 314 C232 274 232 226 256 186 Z', '#000'))
b += ''.join(ray(256, 300, a, 184, r, 24) for a, r in ((-136, 268), (-113, 268), (-90, 278), (-67, 268), (-44, 268)))
b += ''.join(line('M%d %d V%d' % p, w) for p, w in (((168, 336, 424), 28), ((256, 350, 478), 34), ((344, 336, 400), 28)))
save('vatic_Q', b)

# Veil: a standing dome of dark smoke, currents rolling through it.
b = circle(256, 214, 176) + circle(112, 304, 84) + circle(404, 296, 92) + circle(72, 398, 58) + circle(446, 398, 54) + rect(60, 300, 400, 156, 56)
h = line('M478 330 C420 260 330 250 268 286 C206 322 214 396 270 398 C318 398 326 346 288 340', 30, '#000') + line('M56 330 C120 300 150 236 196 188 C240 144 306 146 324 186 C338 222 296 244 272 220', 30, '#000')
save('vatic_E', layer(b, h))

# Prophecy Gate: an upright portal with a guiding star in it.
b = ell(256, 238, 150, 206, 40) + ''.join(at(rect(-15, -262, 30, 40, 6), 256 + 0, 238, a) for a in ())
b += path('M256 96 C266 200 284 226 346 238 C284 250 266 276 256 380 C246 276 228 250 166 238 C228 226 246 200 256 96 Z')
b += line('M66 128 C36 196 36 280 66 348', 28) + line('M446 128 C476 196 476 280 446 348', 28) + path('M118 490 L158 446 H354 L394 490 Z')
save('vatic_X', b)

# Seismic Charge: a charge on the wall, three blasts out of the far side.
b = rect(148, 24, 70, 464, 8)
b = layer(b, ''.join(rect(140, y, 90, 14, 0, '#000') for y in (112, 206, 292, 386)))
b += layer(rect(34, 188, 100, 136, 18), circle(84, 238, 20, '#000') + rect(58, 282, 52, 16, 6, '#000')) + line('M84 182 C84 134 48 140 48 96', 20)
b += arc(214, 256, 96, -56, 56, 40) + arc(214, 256, 176, -52, 52, 40) + arc(214, 256, 256, -48, 48, 40)
save('tremor_C', b)

# Fault Spike: the spike in the ground and the fault running away from it.
b = path('M58 34 H214 L192 96 H80 Z') + path('M86 114 H186 L160 350 L136 412 L112 350 Z')
b += line('M28 340 H76', 34) + line('M200 340 H252 L294 268 L348 424 L402 268 L432 340 H484', 40)
b += line('M104 430 L66 478', 28) + line('M168 430 L206 478', 28) + poly([(268, 196), (306, 134), (338, 200)]) + poly([(384, 204), (430, 128), (458, 212)])
save('tremor_E', b)

# Rolling Thunder: a wave through the ground, slabs heaving up higher and higher.
slab = lambda x, y, w, h, a: at(poly([(-w / 2, 0), (-w / 2 + 6, -h), (-w * .12, -h - 22), (w * .16, -h + 10), (w / 2, -h - 12), (w / 2, 0)]), x, y, a)
b = slab(84, 420, 92, 64, 14) + slab(204, 420, 112, 150, 16) + slab(360, 424, 142, 250, 18)
b = layer(b, line('M160 330 L206 352 L240 334', 16, '#000') + line('M316 300 L366 270 L398 306 L460 280', 18, '#000') + rect(0, 408, 512, 200, 0, '#000'))
b += line('M28 440 H128 L158 474 L196 430 L236 474 L270 440 H484', 34)
b += poly([(52, 292), (92, 236), (124, 300)]) + poly([(168, 176), (222, 112), (250, 190)]) + poly([(290, 92), (330, 30), (362, 104)]) + poly([(212, 62), (240, 26), (262, 72)])
save('tremor_X', b)

# Watcher: a lens on three legs, sweeping what is near.
b = line('M256 262 L140 476', 34) + line('M256 262 L372 476', 34) + line('M256 262 V486', 34)
b = layer(b, circle(256, 200, 126, '#000')) + layer(circle(256, 200, 106), circle(256, 200, 68, '#000')) + circle(256, 200, 38) + rect(222, 52, 68, 34, 10)
b += arc(256, 200, 160, 152, 208, 28) + arc(256, 200, 160, -28, 28, 28) + arc(256, 200, 222, 154, 206, 28) + arc(256, 200, 222, -26, 26, 28)
save('deon_C', b)

# Innate Hunter: the dead in the sniper's scope.
b = '<circle cx="256" cy="256" r="196" fill="none" stroke="#fff" stroke-width="32"/>' + ''.join(at(rect(170, -15, 78, 30, 6), 256, 256, a) for a in (0, 90, 180, 270))
sk = path('M256 128 C330 128 366 176 366 236 C366 276 348 296 324 308 V372 H188 V308 C164 296 146 276 146 236 C146 176 182 128 256 128 Z')
h = circle(210, 238, 32, '#000') + circle(306, 238, 22, '#000') + poly([(256, 268), (238, 304), (274, 304)]).replace('#fff', '#000') + ''.join(rect(x, 334, 13, 44, 0, '#000') for x in (218, 249, 281)) + line('M286 126 L272 164 L300 180', 14, '#000')
save('deon_X', layer(b, circle(256, 256, 0, '#000')) + layer(sk, h))
