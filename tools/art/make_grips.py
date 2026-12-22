"""Hands fitted to every gun: the palm is pushed onto the real grip, each finger closes until it touches the
model, the index finger goes to the trigger and the thumb wraps round. Writes models/characters/agents/fp_grips.glb:
meshes <gun>_R / <gun>_L in the gun's axes, origin at the wrist, and data/grips.json: where the wrist sits in the
gun's space ("wrist") and which way the hand points ("dir", so the forearm can line up with it; "palm" is where
the palm faces). Third-person hands use the same places (scripts/agents/hold_ik.gd).

  python3 tools/art/make_grips.py [gun ...]     (numpy scipy scikit-image trimesh fast-simplification)
"""
import json
import os
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_fp_arms as A  # noqa: E402
from build_fp_hands import FINGERS  # noqa: E402

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
OUT = os.path.join(ROOT, "models/characters/agents/fp_grips.glb")
SCALE = 0.88                    # one hand size for everyone, so the fit holds for every agent

# Pistol grip as (z, y) of its top (where the web of the hand sits) and bottom; trigger (z, y);
# support hand: ("cup",) round a pistol, ("under", z) below a handguard, ("post", top, bottom) round a foregrip.
GUNS = {
    "sidekick": ((-0.002, 0.018), (0.012, -0.045), (-0.026, 0.010), ("cup",)),
    "hush": ((-0.010, 0.078), (0.002, -0.050), (-0.076, 0.060), ("cup",)),
    "hammer": ((-0.045, 0.048), (0.008, -0.040), (-0.084, 0.030), ("cup",)),
    "wasp": ((0.022, 0.045), (0.046, -0.035), (-0.050, 0.036), ("under", -0.125)),
    "hornet": ((-0.012, 0.058), (0.008, -0.010), (-0.040, 0.034), ("under", -0.185)),
    "kestrel": ((-0.020, 0.040), (0.010, -0.030), (-0.074, 0.030), ("under", -0.300)),
    "raptor": ((-0.004, 0.022), (0.004, -0.050), (-0.066, 0.014), ("under", -0.262)),
    "falcon": ((-0.010, 0.060), (0.020, -0.030), (-0.045, 0.024), ("under", -0.340)),
    "boar": ((0.000, 0.040), (0.028, -0.045), (-0.066, 0.034), ("post", (-0.285, 0.040), (-0.262, -0.055))),
    "rhino": ((-0.030, 0.060), (-0.030, -0.030), (-0.088, 0.026), ("under", -0.320)),
    "longbow": ((-0.130, 0.040), (-0.075, -0.050), (-0.170, 0.018), ("under", -0.420)),
    "heron": ((-0.022, 0.045), (0.008, -0.030), (-0.085, 0.010), ("under", -0.380)),
    "leech": ((-0.022, 0.070), (0.028, -0.040), (-0.090, 0.052), ("post", (-0.225, 0.064), (-0.180, 0.004))),
    "innate_hunter": ((-0.004, 0.040), (0.020, -0.050), (-0.055, 0.004), ("under", -0.330)),
    "knife": None,
}
unit = lambda v: np.asarray(v, float) / np.linalg.norm(v)


class Hand:
    """Canonical frame (metres, unscaled): x along the fingers, y out of the palm, z to the thumb."""

    def __init__(s, x, y, thumb):
        s.M = np.stack([unit(x), unit(y), unit(thumb)], 1); s.O = np.zeros(3)

    def out(s, p): return s.O + (np.asarray(p, float) * SCALE) @ s.M.T
    def into(s, p): return ((np.asarray(p, float) - s.O) @ s.M) / SCALE


def bend(a, L1, L2, c, pole):
    """Middle joint of a two-bone chain from a to c, bent towards pole; c is pulled in when it is out of reach."""
    d = c - a; n = np.linalg.norm(d); r = np.clip(n, abs(L1 - L2) + 1e-4, L1 + L2 - 1e-4); d /= max(n, 1e-9); c = a + d * r
    h = (L1 * L1 - L2 * L2 + r * r) / (2 * r); p = pole - d * (pole @ d); p /= max(np.linalg.norm(p), 1e-9)
    return a + d * h + p * np.sqrt(max(L1 * L1 - h * h, 0)), c


PALM = np.array([(x, y, z) for x in np.linspace(0.02, 0.084, 7) for z in np.linspace(-0.032, 0.03, 7) for y in (0.0165,)])


def seat(h, tree, target, start=0.12, sink=0.0015):
    """Moves the hand along its palm normal until the palm rests on the gun with its centre over `target`."""
    y = h.M[:, 1]; best = None
    for back in np.arange(start, -0.05, -0.0015):
        h.O = target - y * back - (np.array([0.052, 0.0165, 0.0]) * SCALE) @ h.M.T
        d = tree.query(h.out(PALM))[0]
        if np.sort(d)[:4].mean() < 0.0035 - sink: best = back; break
    return best


def close(h, tree, k, spread, lo=-25, most=(82, 105, 75)):
    """Curls finger k joint by joint until each segment touches."""
    z, lens, r = FINGERS[k]; q = np.array([0.088, -0.001, z]); pts = [q]; ang = np.radians(lo); lens = np.array(lens)
    for i, L in enumerate(lens):
        rr = r * 1.1 * (1 - 0.08 * i); a0 = ang if i == 0 else ang + np.radians(6); hit = a0
        for a in np.arange(a0, ang + np.radians(most[i] - (lo if i == 0 else 0)), np.radians(2.0)):
            d = unit([np.cos(a), np.sin(a), spread]); s = q + d * np.linspace(0.25, 1.0, 6)[:, None] * L
            rest = q + d * L + unit([np.cos(a + 0.9), np.sin(a + 0.9), spread]) * np.linspace(0, 1, 4)[:, None] * lens[i + 1:].sum()   # what follows must fit too
            hit = a
            if tree.query(h.out(s))[0].min() < rr * SCALE * 0.9 or (i < 2 and tree.query(h.out(rest))[0].min() < rr * SCALE * 0.55): break
        ang = hit; q = q + unit([np.cos(ang), np.sin(ang), spread]) * L; pts.append(q)
    return pts


def thumb(h, tree, want, seed=3):
    """Best resting pose: near `want` (gun space), touching but not sinking in."""
    q0 = np.array([0.03, 0.004, 0.036]); L = (0.038, 0.030); r = 0.0126; rng = np.random.default_rng(seed); w = h.into(want); best = (1e9, None)
    c = unit(w - q0); b = c.copy()
    for step in range(3000):
        s = 0.9 if step < 1200 else 0.18
        d1 = unit(c + rng.normal(0, s, 3)); d2 = unit(b + rng.normal(0, s, 3))
        if d1 @ d2 < 0.35 or d1[0] < -0.35: continue
        p1 = q0 + d1 * L[0]; p2 = p1 + d2 * L[1]
        P = np.concatenate([q0 + d1 * np.linspace(0.5, 1, 4)[:, None] * L[0], p1 + d2 * np.linspace(0.2, 1, 5)[:, None] * L[1]])
        d = tree.query(h.out(P))[0] / SCALE
        cost = 60 * np.maximum(r * 0.92 - d, 0).sum() + 6 * np.abs(d[-3:] - r).mean() + 1.4 * np.linalg.norm(p2 - w) + 0.012 * (1 - d1 @ d2)
        if cost < best[0]: best = (cost, [q0, p1, p2]); c, b = (d1, d2) if step > 1100 else (c, b)
        if step == 1199: c, b = unit(best[1][1] - q0), unit(best[1][2] - best[1][1])
    return best[1]


def field(fingers, th):
    """make_fp_arms' glove round explicit joints."""
    S, B, C, T = A.smin, A.rbox, A.cone, A.tube
    def f(p):
        palm = B(p, (0.046, 0.0, 0.0), (0.045, 0.0165, 0.043), 0.013)
        palm = S(palm, C(p, (0.084, -0.002, 0.034), (0.082, -0.002, -0.031), 0.0145, 0.0125), 0.01)
        palm = S(palm, C(p, (0.022, 0.006, 0.03), (0.05, 0.008, 0.036), 0.0185, 0.014), 0.014)
        body = S(palm, C(p, (-0.02, 0, 0), (0.02, 0, 0), 0.025, 0.026), 0.02); plates = []
        for (z, lens, r), J in zip(FINGERS, fingers):
            fin = None; rr = r * 1.1
            for i in range(3):
                a, b = J[i], J[i + 1]; seg = C(p, a, b, rr * (1.04 - 0.08 * i), rr * (0.96 - 0.08 * i)); fin = seg if fin is None else S(fin, seg, 0.004)
                if i < 2:
                    d = unit(b - a); nx = J[i + 2] - b if i < 1 else b - J[i - 1]
                    back = np.array([d[1], -d[0], 0.0]); back -= d * (back @ d)
                    if np.linalg.norm(back) < 0.2: back = np.cross(d, [0, 0, 1.0])
                    back = unit(back); side = np.cross(d, back)
                    plates.append(B(p, (a + b) / 2 + back * rr * 0.92, (np.linalg.norm(b - a) * 0.36, 0.0032, rr * 0.72), 0.0022, [d, back, side]))
            body = S(body, fin, 0.0035)
        t = S(C(p, th[0], th[1], 0.0138, 0.0128), C(p, th[1], th[2], 0.0126, 0.0108), 0.005); body = S(body, t, 0.009)
        guard = B(p, (0.0525, -0.0185, -0.001), (0.0235, 0.0055, 0.032), 0.0045)
        groove = np.abs(((p[..., 2] + 0.0005) / 0.0165 + 0.5) % 1.0 - 0.5) * 0.0165
        guard = np.maximum(guard, -np.maximum(0.0011 - groove, -(p[..., 1] + 0.0222)))
        bar = C(p, (0.083, -0.0135, 0.034), (0.081, -0.0125, -0.031), 0.0078, 0.0068)
        ball = np.linalg.norm(p * [1.0, 1.1, 1.0], axis=-1) - 0.0275
        cuff = S(ball, T(p, 0.0, 0.013, 0.0262, 0.0318, 0.004), 0.008); strap = T(p, 0.0125, 0.0225, 0.0245, 0.0445, 0.0022)
        buckle = B(p, (0.0165, -0.0245, 0.02), (0.0065, 0.0028, 0.009), 0.0016)
        return A.pick([(body, A.LEATHER), (guard, A.ARMOUR), (bar, A.ARMOUR), (cuff, A.FABRIC), (strap, A.LEATHER), (buckle, A.ACCENT)] + [(q, A.ARMOUR) for q in plates])
    P = np.concatenate([np.array(J) for J in fingers] + [np.array(th)])
    return f, np.minimum(P.min(0) - 0.018, [-0.035, -0.036, -0.056]), np.maximum(P.max(0) + 0.018, [0.1, 0.03, 0.055])


def build(h, fingers, th):
    f, lo, hi = field(fingers, th); v, t, n, c = A.sculpt(f, lo, hi, 0.0014, 3200)
    if np.linalg.det(h.M) < 0: t = t[:, ::-1]
    return A.mesh((v * SCALE) @ h.M.T, t, n @ h.M.T, c), h.O.copy()


def on_post(top, bottom, side, phi, tree, drop=0.036):
    """Hand round an upright handle. side = +1: palm on the right (right hand), -1: left hand."""
    a = np.array([0, top[1] - bottom[1], top[0] - bottom[0]]); a = unit(a); y = np.array([-side * np.cos(phi), 0, -np.sin(phi)]); y = unit(y - a * (y @ a))
    h = Hand(np.cross(y, a) * side, y, a); mid = np.array([0, top[1], top[0]]) - a * drop
    return h, mid, a


def fit(name, gun_pts):
    spec = GUNS[name]; tree = cKDTree(gun_pts); res = {}
    if name == "knife":
        h = Hand((0, -1, 0), (-1, 0, 0), (0, 0, -1)); seat(h, tree, np.array([0, -0.004, 0.0]))
        F = [close(h, tree, k, -FINGERS[k][0] * 0.6) for k in range(4)]; T = thumb(h, tree, np.array([-0.022, 0.006, -0.045]))
        return {"R": (h, F, T)}
    top, bottom, trig, sup = spec
    h, mid, a = on_post(top, bottom, 1, np.radians(18), tree)
    near = gun_pts[(np.abs((gun_pts - mid) @ a) < 0.03) & (np.abs(gun_pts[:, 2] - mid[2]) < 0.06)]
    front = np.percentile((near - mid) @ h.M[:, 0], 97) if len(near) else 0.02
    front = min(front, 0.034)
    seat(h, tree, mid + h.M[:, 0] * (front - 0.030 * SCALE))      # knuckles just past the front of the grip
    F = [None] + [close(h, tree, k, -FINGERS[k][0] * 0.6) for k in (1, 2, 3)]
    # index: along the side of the gun, last joint across the trigger
    tz, ty = trig; at = gun_pts[(np.abs(gun_pts[:, 2] - tz) < 0.02) & (np.abs(gun_pts[:, 1] - ty) < 0.02)]; hw = min(max(np.percentile(at[:, 0], 96) if len(at) else 0.01, 0.006), 0.022)
    k0 = np.array([0.088, -0.001, FINGERS[0][0]]); L = FINGERS[0][1]; D = h.into([hw + 0.008, ty, tz - 0.002]); E = h.into([-0.004, ty - 0.001, tz - 0.007])
    m, D = bend(k0, L[0] * 1.12, L[1] * 1.12, D, h.M.T @ np.array([1.0, 0.1, 0])); e = D + unit(E - D) * L[2]; F[0] = [k0, m, D, e]
    left_side = gun_pts[(np.abs(gun_pts[:, 1] - (top[1] - 0.012)) < 0.012) & (np.abs(gun_pts[:, 2] - top[0]) < 0.03)]; lw = min(-np.percentile(left_side[:, 0], 5), 0.03) if len(left_side) else 0.015
    T = thumb(h, tree, np.array([-lw - 0.010, top[1] - 0.010, top[0] - 0.012])); res["R"] = (h, F, T)
    if sup[0] == "cup":
        own = build(h, F, T); both = np.concatenate([gun_pts, own[0].sample(30000) + own[1]]); t2 = cKDTree(both)
        g, m2, a2 = on_post((top[0], top[1] - 0.012), (bottom[0], bottom[1] - 0.012), -1, np.radians(8), t2, 0.040)
        tilt = np.radians(-14); x, y, z = g.M.T; g = Hand(x * np.cos(tilt) + z * np.sin(tilt), y, z * np.cos(tilt) - x * np.sin(tilt))
        seat(g, t2, m2 + g.M[:, 0] * (front + 0.004 - 0.030 * SCALE)); F2 = [close(g, t2, k, -FINGERS[k][0] * 0.4) for k in range(4)]
        T2 = thumb(g, t2, np.array([-lw - 0.012, top[1] + 0.006, top[0] - 0.062]))
    elif sup[0] == "post":
        g, m2, a2 = on_post(sup[1], sup[2], -1, np.radians(12), tree, 0.040); near = gun_pts[(np.abs((gun_pts - m2) @ a2) < 0.02) & (np.abs(gun_pts[:, 2] - m2[2]) < 0.035)]
        fr = min(np.percentile((near - m2) @ g.M[:, 0], 97), 0.03); seat(g, tree, m2 + g.M[:, 0] * (fr - 0.030 * SCALE)); F2 = [close(g, tree, k, -FINGERS[k][0] * 0.6) for k in range(4)]
        T2 = thumb(g, tree, np.array([0.012, sup[1][1] - 0.008, sup[1][0] + 0.012]))
    else:
        z = sup[1]; near = gun_pts[np.abs(gun_pts[:, 2] - z) < 0.03]; bot = np.percentile(near[:, 1], 1.0); psi, al = np.radians(28), np.radians(38)
        y = np.array([np.sin(psi), np.cos(psi), 0]); x0 = np.array([np.cos(psi), -np.sin(psi), 0]); f = np.array([0, 0, -1.0])
        g = Hand(x0 * np.cos(al) + f * np.sin(al), y, f * np.cos(al) - x0 * np.sin(al)); low = near[near[:, 1] < bot + 0.04]; wd = min(np.percentile(low[:, 0], 95), 0.04)
        seat(g, tree, np.array([wd * 0.1 - 0.012, bot + 0.012, z])); F2 = [close(g, tree, k, -FINGERS[k][0] * 0.6) for k in range(4)]
        T2 = thumb(g, tree, np.array([-wd - 0.012, bot + 0.045, z - 0.055]))
    res["L"] = (g, F2, T2)
    return res


def main():
    only = sys.argv[1:] or list(GUNS); scene = trimesh.Scene(); info = {}
    for name in only:
        m = trimesh.load(os.path.join(ROOT, "models/weapons/gun_%s.glb" % name)).to_geometry(); np.random.seed(1); pts = m.sample(160000)
        for side, (h, F, T) in fit(name, pts).items():
            me, wrist = build(h, F, T); info.setdefault(name, {})[side] = {"wrist": wrist.round(4).tolist(), "dir": h.M[:, 0].round(3).tolist(), "palm": h.M[:, 1].round(3).tolist()}
            scene.add_geometry(me, node_name="%s_%s" % (name, side), geom_name="%s_%s" % (name, side)); print(name, side, len(me.faces), "wrist", wrist.round(3))
    out = OUT if not sys.argv[1:] else "/tmp/grips_some.glb"; scene.export(out, include_normals=True); print("wrote", out)
    if not sys.argv[1:]: json.dump(info, open(os.path.join(ROOT, "data/grips.json"), "w"), indent=1)


if __name__ == "__main__":
    main()
