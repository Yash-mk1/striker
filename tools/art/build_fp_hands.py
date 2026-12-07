"""Procedural gloved first-person hands for ViewArms (replaces HandR / HandL / HandP in fp_arms_*.glb).

Each hand is built in a canonical frame (wrist at the origin, x = along the fingers, y = out of the palm,
z = towards the thumb for a right hand) from a palm block, a back-of-hand guard, a cuff, four three-joint
fingers and a two-joint thumb, curled to wrap the grip it holds, then turned into the gun's frame with the same
finger / palm directions as HANDS in build_agents.py.

  python3 -I tools/art/build_fp_hands.py
"""
import numpy as np
import trimesh

OUT = "models/characters/agents/fp_arms_%s.glb"
SCALE = {"male": 0.86, "female": 0.8}

# name, thumb side (+1 right hand / -1 left), finger dir, palm dir, per-finger curl (index, middle, ring, pinky), thumb curl
HANDS = [
    ("HandR", +1, (0.0, -0.45, -1.0), (-1.0, 0.0, 0.0), (0.5, 1.0, 1.0, 1.0), 0.35),   # trigger hand on the grip
    ("HandL", -1, (0.8, 0.0, -0.6), (0.0, 1.0, 0.0), (0.85, 0.85, 0.85, 0.85), 0.6),   # under a rifle handguard
    ("HandP", -1, (0.0, -0.5, -1.0), (1.0, 0.0, 0.0), (0.9, 0.9, 0.9, 0.9), 0.5),      # cupping a pistol grip
    ("HandK", +1, (-0.6, 0.8, 0.0), (0.8, 0.6, 0.0), (1.0, 1.0, 1.0, 1.0), 0.45),     # fist round a knife handle (handle runs along the blade axis)
]
FINGERS = [   # z offset on the knuckle line, segment lengths, radius
    (0.031, (0.036, 0.024, 0.020), 0.0098),
    (0.011, (0.039, 0.026, 0.022), 0.0102),
    (-0.010, (0.036, 0.024, 0.020), 0.0098),
    (-0.029, (0.029, 0.019, 0.017), 0.0088),
]
CURL = (50.0, 66.0, 42.0)   # degrees per joint at curl 1.0


def capsule(a, b, r0, r1=None):
    """Tapered capsule between points a and b."""
    r1 = r0 if r1 is None else r1
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    L = np.linalg.norm(d)
    cyl = trimesh.creation.cylinder(radius=1.0, height=L, sections=6)
    v = cyl.vertices.copy()
    t = (v[:, 2] / L) + 0.5
    r = r0 + (r1 - r0) * t
    v[:, 0] *= r
    v[:, 1] *= r
    cyl.vertices = v
    z = d / L
    x = np.cross([0, 1, 0], z) if abs(z[1]) < 0.95 else np.cross([1, 0, 0], z)
    x /= np.linalg.norm(x)
    y = np.cross(z, x)
    M = np.eye(4)
    M[:3, :3] = np.stack([x, y, z], axis=1)
    M[:3, 3] = (a + b) / 2
    cyl.apply_transform(M)
    parts = [cyl]
    for p, r_ in ((b, r1),):   # one round joint per segment end; the previous segment (or the palm) covers the start
        s = trimesh.creation.uv_sphere(radius=r_, count=[4, 6])
        s.apply_translation(p)
        parts.append(s)
    return trimesh.util.concatenate(parts)


def finger(base, lengths, radius, curl_deg, spread=0.0):
    p = np.array(base, float)
    ang = 0.0
    out = []
    for i, L in enumerate(lengths):
        ang += np.radians(CURL[i] * curl_deg)
        d = np.array([np.cos(ang), np.sin(ang), spread])
        d /= np.linalg.norm(d)
        q = p + d * L
        out.append(capsule(p, q, radius * (1.0 - 0.07 * i), radius * (1.0 - 0.07 * (i + 1))))
        p = q
    return out


def hand(side, curls, thumb_curl):
    parts = []
    palm = trimesh.creation.box(extents=[0.092, 0.030, 0.090])
    palm.apply_translation([0.046, 0.0, 0.0])
    parts.append(palm)
    # knuckle bulge and heel of the thumb give the block a hand-like silhouette
    ridge = trimesh.creation.capsule(radius=0.0145, height=0.075, count=[4, 6])
    ridge.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [1, 0, 0]))
    ridge.apply_translation([0.086, 0.0, 0.0])
    parts.append(ridge)
    heel = trimesh.creation.uv_sphere(radius=0.022, count=[4, 6])
    heel.apply_translation([0.032, 0.006, 0.036])
    parts.append(heel)
    guard = trimesh.creation.box(extents=[0.056, 0.010, 0.074])   # padded back-of-hand plate
    guard.apply_translation([0.052, -0.020, 0.0])
    parts.append(guard)
    # cuff: short flared tube the sleeve slides into
    for x0, l, rr in ((-0.012, 0.05, 1.0), (-0.036, 0.016, 1.12)):
        cuff = trimesh.creation.cylinder(radius=0.031 * rr, height=l, sections=10)
        cuff.apply_transform(trimesh.transformations.rotation_matrix(np.pi / 2, [0, 1, 0]))
        v = cuff.vertices.copy()
        v[:, 2] *= 1.12   # wider than deep
        v[:, 1] *= 0.86
        cuff.vertices = v
        cuff.apply_translation([x0, 0.0, 0.0])
        parts.append(cuff)
    for (z, lens, r), c in zip(FINGERS, curls):
        parts += finger([0.088, 0.0, z], lens, r, c, spread=-z * 0.6)
    # thumb: leaves the heel of the palm towards the front and the thumb side, then bends over the grip
    tb = np.array([0.030, 0.004, 0.040])
    base_dir = np.array([0.72, 0.18, 0.66])
    base_dir /= np.linalg.norm(base_dir)
    p = tb
    ang = 0.0
    for i, (L, r) in enumerate(((0.034, 0.0115), (0.029, 0.0105))):
        ang += np.radians((22.0 if i == 0 else 40.0) * thumb_curl)
        d = base_dir * np.cos(ang) + np.array([0.0, 1.0, 0.0]) * np.sin(ang)
        d /= np.linalg.norm(d)
        q = p + d * L
        parts.append(capsule(p, q, r, r * 0.92))
        p = q
    m = trimesh.util.concatenate(parts)
    m.vertices[:, 2] *= side          # left hand = mirror of the right
    if side < 0:
        m.invert()                    # keep triangle winding outward after the mirror
    return m


def frame(f, n):
    f = np.array(f, float)
    f /= np.linalg.norm(f)
    n = np.array(n, float)
    n -= f * (f @ n)
    n /= np.linalg.norm(n)
    return np.stack([f, n, np.cross(f, n)], axis=1)


def main():
    for sex, sc in SCALE.items():
        path = OUT % sex
        scene = trimesh.load(path, force="scene")
        for name, side, fdir, ndir, curls, thumb in HANDS:
            m = hand(side, curls, thumb)
            m.vertices = (m.vertices * sc) @ frame(fdir, ndir).T
            m.fix_normals()
            m.visual = trimesh.visual.ColorVisuals(mesh=m, vertex_colors=np.tile([60, 64, 72, 255], (len(m.vertices), 1)))
            key = [k for k in scene.geometry if k.startswith(name)]
            if not key and name == "HandK":   # new mesh: add it as a node next to HandR
                scene.add_geometry(m, node_name="HandK", geom_name="HandK")
            else:
                assert key, (name, list(scene.geometry))
                scene.geometry[key[0]] = m
            print(sex, name, len(m.faces), "faces")
        for k, g in list(scene.geometry.items()):   # trimesh trips over the arms' RGB vertex colours: write them as RGBA
            if not k.startswith("Hand"):
                g.visual = trimesh.visual.ColorVisuals(mesh=g, vertex_colors=np.tile([60, 64, 72, 255], (len(g.vertices), 1)))
        scene.export(path)


if __name__ == "__main__":
    main()
