"""First-person arms for ViewArms, sculpted as distance fields: gloved hands with blended knuckles, padded guards
and a strapped cuff; sleeves with folds and an armoured bracer. Replaces build_fp_hands.py's box-and-tube hands
(which had no normals, so light could not shape them).

Writes models/characters/agents/fp_arms_{male,female}.glb with UpperArm, Forearm (origin at the near joint, limb
along -Z) and HandR / HandL / HandP / HandK (origin at the wrist, turned into the gun's frame).
Vertex colour is data for shaders/viewmodel_arm.gdshader: R = part (0 fabric, 85 leather, 170 armour, 255 accent),
G = ambient occlusion, B = convexity (edge wear).

  python3 tools/art/make_fp_arms.py        (numpy, scikit-image, trimesh, fast-simplification)
"""
import os
import sys

import fast_simplification
import numpy as np
import trimesh
from skimage.measure import marching_cubes

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_fp_hands import CURL, FINGERS, HANDS, OUT, SCALE, frame  # noqa: E402

FABRIC, LEATHER, ARMOUR, ACCENT = 0, 85, 170, 255


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def cone(p, a, b, r0, r1):
    """Tapered capsule."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    ab = b - a
    t = np.clip((p - a) @ ab / (ab @ ab), 0, 1)
    return np.linalg.norm(p - a - t[..., None] * ab, axis=-1) - (r0 + (r1 - r0) * t)


def rbox(p, c, half, r, axes=None):
    """Rounded box; axes = rows of its local frame."""
    q = p - np.asarray(c, float)
    if axes is not None:
        q = q @ np.asarray(axes, float).T
    d = np.abs(q) - (np.asarray(half, float) - r)
    return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - r


def tube(p, x0, x1, ry, rz, r):
    """Elliptic tube along x, rounded ends."""
    rad = (np.sqrt((p[..., 1] / ry) ** 2 + (p[..., 2] / rz) ** 2) - 1.0) * min(ry, rz)
    ax = np.abs(p[..., 0] - (x0 + x1) / 2) - (x1 - x0) / 2
    d = np.stack([rad + r, ax + r], -1)
    return np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - r


def pick(layers):
    """Hard union of [(sdf, part)]: distance and the part that is nearest."""
    ds = np.stack([l[0] for l in layers])
    i = ds.argmin(0)
    return ds.min(0), np.array([l[1] for l in layers])[i]


def hand_field(curls, thumb_curl):
    """x along the fingers, y out of the palm, z towards the thumb."""
    def f(p):
        palm = rbox(p, (0.046, 0.0, 0.0), (0.045, 0.0165, 0.043), 0.013)
        palm = smin(palm, cone(p, (0.084, -0.002, 0.034), (0.082, -0.002, -0.031), 0.0145, 0.0125), 0.01)
        palm = smin(palm, cone(p, (0.022, 0.006, 0.03), (0.05, 0.008, 0.036), 0.0185, 0.014), 0.014)
        palm = smin(palm, cone(p, (-0.02, 0, 0), (0.02, 0, 0), 0.025, 0.026), 0.02)
        body = palm
        plates = []
        for (z, lens, r), c in zip(FINGERS, curls):
            q0 = np.array([0.088, -0.001, z])
            ang = 0.0
            fin = None
            for i, L in enumerate(lens):
                ang += np.radians(CURL[i] * c)
                d = np.array([np.cos(ang), np.sin(ang), -z * 0.6])
                d /= np.linalg.norm(d)
                q1 = q0 + d * L
                rr = r * 1.1
                seg = cone(p, q0, q1, rr * (1.04 - 0.08 * i), rr * (0.96 - 0.08 * i))
                fin = seg if fin is None else smin(fin, seg, 0.004)
                if i < 2:                                  # padded plate on the back of the segment
                    back = np.array([np.sin(ang), -np.cos(ang), 0.0])
                    back -= d * (back @ d)
                    back /= np.linalg.norm(back)
                    side = np.cross(d, back)
                    plates.append(rbox(p, (q0 + q1) / 2 + back * rr * 0.92, (L * 0.36, 0.0032, rr * 0.72), 0.0022, [d, back, side]))
                q0 = q1
            body = smin(body, fin, 0.0045)
        base = np.array([0.72, 0.18, 0.66])
        base /= np.linalg.norm(base)
        q0, ang, th = np.array([0.03, 0.004, 0.036]), 0.0, None
        for i, (L, r) in enumerate(((0.037, 0.0135), (0.029, 0.0118))):
            ang += np.radians((22.0 if i == 0 else 40.0) * thumb_curl)
            d = base * np.cos(ang) + np.array([0, 1.0, 0]) * np.sin(ang)
            d /= np.linalg.norm(d)
            q1 = q0 + d * L
            seg = cone(p, q0, q1, r, r * 0.9)
            th = seg if th is None else smin(th, seg, 0.005)
            q0 = q1
        body = smin(body, th, 0.009)
        # Guard over the back of the hand: a shell with three grooves, and a knuckle bar.
        guard = rbox(p, (0.0525, -0.0185, -0.001), (0.0235, 0.0055, 0.032), 0.0045)
        groove = np.abs(((p[..., 2] + 0.0005) / 0.0165 + 0.5) % 1.0 - 0.5) * 0.0165
        guard = np.maximum(guard, -np.maximum(0.0011 - groove, -(p[..., 1] + 0.0222)))
        bar = cone(p, (0.083, -0.0135, 0.034), (0.081, -0.0125, -0.031), 0.0078, 0.0068)
        ball = np.linalg.norm(p * [1.0, 1.1, 1.0], axis=-1) - 0.0275       # the sleeve's end closes round this
        cuff = smin(ball, tube(p, 0.0, 0.013, 0.0262, 0.0318, 0.004), 0.008)
        strap = tube(p, 0.0125, 0.0225, 0.0245, 0.0445, 0.0022)
        buckle = rbox(p, (0.0165, -0.0245, 0.02), (0.0065, 0.0028, 0.009), 0.0016)
        return pick([(body, LEATHER), (guard, ARMOUR), (bar, ARMOUR), (cuff, FABRIC), (strap, LEATHER), (buckle, ACCENT)]
                    + [(q, ARMOUR) for q in plates])
    return f, np.array([-0.035, -0.045, -0.062]), np.array([0.2, 0.125, 0.115])


def folds(t, a, seed, amp):
    """Cloth folds: slanted ridges that bunch towards the joints (t 0..1 along the limb, a = angle)."""
    rng = np.random.default_rng(seed)
    out = np.zeros(np.broadcast_shapes(np.shape(t), np.shape(a)))
    for _ in range(9):
        c, w = rng.random(), rng.uniform(0.03, 0.07)
        slant, ph, span = rng.uniform(-0.09, 0.09), rng.uniform(0, 6.28), rng.uniform(0.7, 1.6)
        ridge = np.exp(-((t - c - slant * np.sin(a - ph)) / w) ** 2)
        out += ridge * (0.5 + 0.5 * np.cos(a - ph)) ** span * rng.uniform(0.5, 1.0)
    return out * amp


def limb(length, r0, r1, seed, bracer):
    """Sleeve as a lathe, straps as bands and plates as curved patches with a bevel: clean edges, few triangles."""
    V, T, N, C = [], [], [], []

    def radius(t):
        return r0 + (r1 - r0) * t ** 0.85 + 0.004 * np.sin(np.pi * np.clip(t * 1.4, 0, 1))

    def cloth_r(t, a):
        calm = np.exp(-((t - 0.55) / 0.25) ** 2) if bracer else 0.0
        pinch = sum(0.0035 * np.exp(-((t * length - zs) / 0.011) ** 2) for zs in STRAPS) if bracer else 0.0
        return radius(t) - pinch + folds(t, a, seed, 0.0085 if bracer else 0.0105) * (1 - 0.7 * calm)

    def add(P, part, ao, wear, inside=False):
        """P: grid (rows, cols, 3)."""
        h, w = P.shape[:2]
        i = np.arange(h * w).reshape(h, w)
        q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
        t = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        v = P.reshape(-1, 3)
        fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        mid = v[t].mean(1) * [1, 1, 0]
        if (np.einsum("ij,ij->i", fn, mid).sum() < 0) != inside:      # face away from the arm's axis
            t = t[:, ::-1]
        fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        n = np.zeros_like(v)
        for k in range(3):
            np.add.at(n, t[:, k], fn)
        if np.allclose(P[:, 0], P[:, -1], atol=1e-6):      # closed round the arm: weld the seam's normals
            g = n.reshape(h, w, 3)
            g[:, 0] = g[:, -1] = g[:, 0] + g[:, -1]
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        base = sum(len(x) for x in V)
        V.append(v), T.append(t + base), N.append(n)
        c = np.stack([np.full(h * w, part), np.broadcast_to(ao, (h, w)).ravel() * 255,
                      np.broadcast_to(wear, (h, w)).ravel() * 255, np.full(h * w, 255)], -1)
        C.append(np.clip(c, 0, 255).astype(np.uint8))

    ring = lambda r, a, z: np.stack([r * np.cos(a), r * np.sin(a) * 0.96, np.broadcast_to(z, np.shape(r * a))], -1)
    # cloth
    rows, cols = (46, 41) if bracer else (22, 29)
    a = np.linspace(0, 2 * np.pi, cols)[None, :]
    a = a - np.pi / 2                                     # seam underneath
    t = np.linspace(0, 1, rows)[:, None]
    r = cloth_r(t, a)
    mean = r.mean(1, keepdims=True)
    ao = np.clip(0.72 + (r - mean) * 110, 0.35, 1.0)
    if bracer:
        for zs in STRAPS:
            ao = ao * (1 - 0.45 * np.exp(-((t * length - zs) / 0.012) ** 2))
    add(ring(r, a, -t * length), FABRIC, ao, 0.0)
    start = np.linspace(0.0, np.pi / 2, 4)[:, None]       # rounded near end (elbow / shoulder)
    add(ring(cloth_r(np.zeros((1, 1)), a) * np.sin(start), a, 0.035 * np.cos(start)), FABRIC, 0.8, 0.0)
    if bracer:
        # Rolled hem, then the dark inside of the sleeve closing in on the wrist.
        h = np.linspace(-0.5, 1.5, 7)[:, None] * np.pi / 2
        rr = cloth_r(np.ones((1, 1)), a)
        add(ring(rr + 0.0035 * np.cos(h) + 0.0005, a, -length + 0.004 - 0.006 * np.sin(h)), FABRIC, 0.95, 0.4)
        k = np.linspace(0, 1, 3)[:, None]
        add(ring(rr * (1 - k * 0.5), a, -length - 0.001 - k * 0.001), FABRIC, 0.35, 0.0, True)
        # Straps
        prof = np.array([[0.0, -1.0], [0.0032, -0.85], [0.0032, 0.85], [0.0, 1.0]])
        for zs in STRAPS:
            tt = zs / length
            base_r = radius(np.array(tt)) + 0.0012
            for j in range(3):                             # hard edges: each strip has its own vertices
                add(ring(base_r + prof[j:j + 2, 0:1], a, -zs - prof[j:j + 2, 1:2] * 0.009), LEATHER, 0.9, float(j != 1))
        # Plates over the back of the forearm (+Y)
        def plate(z0, z1, w0, w1, lift, thick, part, nx=13, nz=6, bow=0.0, notch=0.0):
            u = np.linspace(0, 1, nz)[:, None]
            x = np.linspace(-1, 1, nx)[None, :]
            wid = w0 + (w1 - w0) * u
            z = z0 + (z1 - z0) * u + bow * (1 - x ** 2) * (1 - 2 * u) * -1 + notch * np.abs(x) ** 3 * (1 - u)
            def surf(inset, up):
                xx = x * (1 - inset / (wid * r1))
                zz = z + inset * (1 - 2 * u) * 1.0
                ang = np.pi / 2 - xx * wid
                rad = radius(np.clip(zz / length, 0, 1)) + lift + up
                return ring(rad, ang, -zz)
            top, rim = surf(0.0022, thick), surf(0.0, thick - 0.0022)
            foot = surf(0.0, -0.002)
            crown = np.clip(1 - np.maximum(np.abs(x) ** 6, np.abs(2 * u - 1) ** 8), 0, 1)
            add(top, part, 1.0, 0.5 * (1 - crown))
            loop = lambda g: np.concatenate([g[0], g[1:, -1], g[-1, ::-1][1:], g[::-1, 0][1:]])
            add(np.stack([loop(rim), loop(top)]), part, 1.0, 1.0)
            add(np.stack([loop(foot), loop(rim)]), part, np.array([[0.4], [0.9]]), 0.2)
        plate(0.098, 0.186, 1.0, 0.86, 0.0052, 0.0052, ARMOUR, nz=6, bow=0.006)
        plate(0.192, 0.262, 0.84, 0.74, 0.0056, 0.0052, ARMOUR, nz=5, bow=0.003)
        plate(0.268, 0.318, 0.72, 0.6, 0.0060, 0.0052, ARMOUR, nz=4, bow=0.003)
        plate(0.112, 0.172, 0.1, 0.1, 0.0100, 0.0022, ACCENT, nx=3, nz=4)
        plate(0.206, 0.248, 0.3, 0.27, 0.0100, 0.0030, LEATHER, nx=7, nz=4)
        plate(0.284, 0.302, 0.17, 0.17, 0.0106, 0.0022, ACCENT, nx=4, nz=3)
    v, t, n, c = np.concatenate(V), np.concatenate(T), np.concatenate(N), np.concatenate(C)
    return v, t, n, c


STRAPS = (0.089, 0.327)


def sculpt(field, lo, hi, vox, faces):
    f = field
    n = np.ceil((hi - lo) / vox).astype(int) + 1
    g = np.stack(np.meshgrid(*[lo[i] + np.arange(n[i]) * vox for i in range(3)], indexing="ij"), -1)
    d = f(g)[0]
    d[[0, -1]] = np.maximum(d[[0, -1]], vox)           # close anything that touches the border
    d[:, [0, -1]] = np.maximum(d[:, [0, -1]], vox)
    d[:, :, [0, -1]] = np.maximum(d[:, :, [0, -1]], vox)
    v, t, _, _ = marching_cubes(d, 0.0, spacing=(vox,) * 3)
    v = v + lo
    v, t = fast_simplification.simplify(v.astype(np.float32), t.astype(np.int32), target_count=faces, agg=4)
    v = v.astype(float)
    e = 0.0011
    dist = lambda q: f(q)[0]

    def normal(v):
        grad = np.stack([dist(v + np.eye(3)[i] * e) - dist(v - np.eye(3)[i] * e) for i in range(3)], -1)
        return grad / np.maximum(np.linalg.norm(grad, axis=1, keepdims=True), 1e-9)

    nrm = normal(v)
    v = v - nrm * np.clip(dist(v), -0.001, 0.001)[:, None]    # back onto the surface after the reduction
    nrm = normal(v)
    # One part per triangle: vertices on a seam are doubled, so parts never blend into each other.
    tp = f(v[t].mean(1))[1]
    key, inv = np.unique(np.stack([t.ravel(), np.repeat(tp, 3)], 1), axis=0, return_inverse=True)
    v, nrm, part, t = v[key[:, 0]], nrm[key[:, 0]], key[:, 1], inv.reshape(-1, 3)
    ao = np.ones(len(v))
    for h, w in ((0.004, 0.35), (0.010, 0.4), (0.022, 0.35)):
        ao -= w * np.clip(1 - dist(v + nrm * h) / h, 0, 1)
    lap = sum(dist(v + s * np.eye(3)[i] * 0.0025) for i in range(3) for s in (-1, 1)) - 6 * dist(v)
    wear = np.clip(lap / 0.006, 0, 1)
    if np.einsum("ij,ij->i", np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), nrm[t[:, 0]]).mean() < 0:
        t = t[:, ::-1]
    col = np.stack([part, np.clip(ao, 0.12, 1) * 255, wear * 255, np.full(len(v), 255)], -1).astype(np.uint8)
    return v, t, nrm, col


def mesh(v, t, n, c):
    m = trimesh.Trimesh(v, t, vertex_normals=n, process=False)
    m.visual = trimesh.visual.ColorVisuals(mesh=m, vertex_colors=c)
    return m


def main():
    hands = {}
    for name, side, fdir, ndir, curls, thumb in HANDS:
        f, lo, hi = hand_field(curls, thumb)
        hands[name] = (sculpt(f, lo, hi, 0.0011, 4600), side, frame(fdir, ndir))
        print(name, len(hands[name][0][1]), "faces")
    slim = {"male": 1.0, "female": 0.9}
    for sex, sc in SCALE.items():
        scene = trimesh.Scene()
        for name, args in (("UpperArm", (0.38, 0.066, 0.056, 5, False)), ("Forearm", (0.364, 0.054, 0.0315, 8, True))):
            v, t, n, c = limb(*args)
            v = v * [slim[sex], slim[sex], 1.0]
            print(sex, name, len(t), "faces")
            scene.add_geometry(mesh(v, t, n, c), node_name=name, geom_name=name)
        for name, ((v, t, n, c), side, fr) in hands.items():
            mir = np.array([1.0, 1.0, side])                # left hand = mirror of the right
            scene.add_geometry(mesh((v * mir * sc) @ fr.T, t if side > 0 else t[:, ::-1], (n * mir) @ fr.T, c),
                               node_name=name, geom_name=name)
        scene.export(OUT % sex, include_normals=True)
        print("wrote", OUT % sex)


if __name__ == "__main__":
    main()
