"""Original seated tiger statue, sculpted from smooth-blended primitives (SDF) and
meshed with marching cubes. Writes raw arrays that tiger_build.gd turns into a Godot mesh.
Vertex colours: bronze with darker stripes and darker crevices (cheap baked patina)."""
import numpy as np, struct, sys
from skimage import measure

S = 1.25          # overall scale -> ~2.5 m tall, origin at plinth top, facing +Z

def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)

def ell(p, c, r):
    q = (p - np.array(c)) / np.array(r)
    k0 = np.linalg.norm(q, axis=-1)
    k1 = np.linalg.norm(q / np.array(r), axis=-1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)

def cap(p, a, b, r):
    a = np.array(a); b = np.array(b)
    pa = p - a; ba = b - a
    h = np.clip((pa @ ba) / (ba @ ba), 0, 1)
    return np.linalg.norm(pa - h[..., None] * ba, axis=-1) - r

def tiger(p):
    d = ell(p, (0.0, 0.5, -0.42), (0.56, 0.48, 0.52))                 # hindquarters
    for sx in (-1, 1):
        d = smin(d, ell(p, (0.34 * sx, 0.42, -0.4), (0.27, 0.4, 0.48)), 0.12)    # haunches
        d = smin(d, ell(p, (0.37 * sx, 0.07, -0.08), (0.14, 0.075, 0.24)), 0.06)  # hind paws
        d = smin(d, ell(p, (0.25 * sx, 1.12, 0.26), (0.21, 0.32, 0.27)), 0.1)    # heavy shoulders
        d = smin(d, cap(p, (0.2 * sx, 1.0, 0.3), (0.19 * sx, 0.1, 0.5), 0.13), 0.08)   # thick forelegs
        d = smin(d, ell(p, (0.19 * sx, 0.08, 0.58), (0.15, 0.085, 0.18)), 0.05)  # big front paws
        d = smin(d, ell(p, (0.29 * sx, 1.64, 0.5), (0.19, 0.18, 0.16)), 0.07)    # cheek ruff
        d = smin(d, ell(p, (0.24 * sx, 1.96, 0.33), (0.07, 0.065, 0.04)), 0.04) # short round ears
    d = smin(d, cap(p, (0.0, 0.62, -0.36), (0.0, 1.06, 0.16), 0.38), 0.15)       # long torso
    d = smin(d, ell(p, (0.0, 1.08, 0.3), (0.34, 0.4, 0.28)), 0.12)               # deep chest
    d = smin(d, cap(p, (0.0, 1.24, 0.22), (0.0, 1.58, 0.42), 0.28), 0.1)        # thick neck, forward
    d = smin(d, ell(p, (0.0, 1.78, 0.46), (0.3, 0.25, 0.3)), 0.09)               # broad, flatter skull
    d = smin(d, ell(p, (0.0, 1.88, 0.66), (0.24, 0.07, 0.08)), 0.05)             # brow ridge
    d = smin(d, ell(p, (0.0, 1.65, 0.76), (0.19, 0.13, 0.21)), 0.06)              # long square muzzle
    d = smin(d, ell(p, (0.0, 1.72, 0.95), (0.08, 0.05, 0.045)), 0.03)            # nose
    d = smin(d, ell(p, (0.0, 1.55, 0.74), (0.13, 0.06, 0.1)), 0.04)              # chin
    pts = [(0.0, 0.22, -0.9), (0.45, 0.11, -0.78), (0.7, 0.09, -0.32), (0.68, 0.09, 0.14), (0.48, 0.1, 0.46)]
    for a, b in zip(pts[:-1], pts[1:]):
        d = smin(d, cap(p, a, b, 0.085), 0.05)                                   # thick tail around the side
    for sx in (-1, 1):
        d = np.maximum(d, -ell(p, (0.13 * sx, 1.8, 0.77), (0.055, 0.03, 0.05)))  # eye sockets
    d = np.maximum(d, -ell(p, (0.0, 1.58, 0.86), (0.11, 0.012, 0.06)))           # mouth line
    return d


def sdf(p):
    return tiger(p / S) * S

res = 0.022 * S
lo = np.array([-1.0, -0.05, -1.05]) * S
hi = np.array([1.0, 2.25, 1.05]) * S
xs = np.arange(lo[0], hi[0], res); ys = np.arange(lo[1], hi[1], res); zs = np.arange(lo[2], hi[2], res)
X, Y, Z = np.meshgrid(xs, ys, zs, indexing="ij")
P = np.stack([X, Y, Z], -1)
V = sdf(P.reshape(-1, 3)).reshape(X.shape)
V = np.maximum(V, -(Y - 0.0))        # flat base on the plinth
verts, faces, normals, _ = measure.marching_cubes(V, 0.0, spacing=(res, res, res))
verts += lo

# Cheap quadric-free decimation: vertex clustering on a coarser grid.
cell = 0.046 * S
key = np.floor(verts / cell).astype(np.int64)
uniq, inv = np.unique(key, axis=0, return_inverse=True)
inv = inv.reshape(-1)
cv = np.zeros((len(uniq), 3)); cnt = np.zeros(len(uniq))
np.add.at(cv, inv, verts); np.add.at(cnt, inv, 1); cv /= cnt[:, None]
f = inv[faces]
f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]   # drop collapsed triangles
verts = cv
# normals from the SDF gradient (smooth)
e = 0.01
g = np.stack([sdf(verts + [e, 0, 0]) - sdf(verts - [e, 0, 0]),
              sdf(verts + [0, e, 0]) - sdf(verts - [0, e, 0]),
              sdf(verts + [0, 0, e]) - sdf(verts - [0, 0, e])], -1)
n = g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
# Ambient occlusion from the SDF (5 taps along the normal)
ao = np.ones(len(verts))
for i, dist in enumerate([0.03, 0.06, 0.1, 0.16, 0.24]):
    ds = dist * S
    ao -= (ds - sdf(verts + n * ds)) * (0.5 ** i) * 2.2
ao = np.clip(ao, 0.25, 1.0)
# Stripes: thin wavy bands wrapping around the spine (hip -> shoulder), fading out on the belly;
# thin vertical lines on the forehead, horizontal bars on the cheeks, rings on the tail.
q = verts / S
hip = np.array([0.0, 0.55, -0.55]); sho = np.array([0.0, 1.3, 0.22])
ax = (sho - hip) / np.linalg.norm(sho - hip)
t = (q - hip) @ ax
radial = q - hip - t[:, None] * ax
ang = np.arctan2(radial[:, 0], radial[:, 1] + 1e-6)          # 0 = along the back, +-pi = belly
band = np.sin(t * 34.0 + np.sin(ang * 3.0) * 0.9 + np.sin(q[:, 1] * 9.0) * 0.6)
side = np.clip(1.2 - np.abs(np.abs(ang) - 1.2) * 0.9, 0, 1)   # strongest on the flanks
thin = 0.86 - 0.18 * side
stripe = (band > thin) & (np.abs(ang) < 2.3)
head = q[:, 1] > 1.55
fore = head & (q[:, 1] > 1.83) & (np.abs(q[:, 0]) < 0.2)
stripe = np.where(head, False, stripe)
stripe |= fore & (np.sin(q[:, 0] * 70.0) > 0.7)
cheek = head & (np.abs(q[:, 0]) > 0.2) & (q[:, 1] < 1.8)
stripe |= cheek & (np.sin(q[:, 1] * 55.0 + np.abs(q[:, 0]) * 8.0) > 0.6)
tail = (q[:, 1] < 0.28) & (np.linalg.norm(q[:, [0, 2]], axis=1) > 0.62)
stripe = np.where(tail, np.sin(np.arctan2(q[:, 2], q[:, 0]) * 12.0) > 0.5, stripe)
legs = (q[:, 1] < 1.0) & (q[:, 2] > 0.3) & (np.abs(q[:, 0]) < 0.36)
stripe |= legs & (q[:, 1] > 0.2) & (np.sin(q[:, 1] * 30.0) > 0.82) & (np.abs(q[:, 0]) > 0.24)
stripe = stripe.astype(float)
bronze = np.array([0.62, 0.42, 0.22]); dark = np.array([0.16, 0.1, 0.055])
col = bronze * (1 - stripe[:, None]) + dark * stripe[:, None]
col *= (0.35 + 0.65 * ao)[:, None]
col = np.clip(col, 0, 1)

out = sys.argv[1]
with open(out, "wb") as fh:
    fh.write(struct.pack("<ii", len(verts), len(f)))
    fh.write(verts.astype("<f4").tobytes()); fh.write(n.astype("<f4").tobytes())
    fh.write(col.astype("<f4").tobytes()); fh.write(f.astype("<i4").tobytes())
print("verts", len(verts), "tris", len(f), "height", verts[:, 1].max(), "x", verts[:, 0].min(), verts[:, 0].max(), "z", verts[:, 2].min(), verts[:, 2].max())
