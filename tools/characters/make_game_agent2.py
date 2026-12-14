#!/usr/bin/env python3
"""Turn a painted high-poly agent sculpt (<name>_styled.glb) into a game-ready rigged GLB.

Keeps the skeleton, skin joints and animations (idle/walk/run/crouch/death) of an existing game agent GLB
and replaces its body with the new sculpt:
  1. clean floaters, smooth, decimate to ~TRIS triangles
  2. xatlas UV unwrap, bake the painted vertex colours into a 1024 texture
  3. skin weights from distance to the (A-pose adapted) skeleton, smoothed over the mesh
  4. inverse-bind matrices of the arm chain adjusted so the T-pose animation rig drives an A-pose sculpt
  5. a TeamBand ring on each upper arm (the game tints the "TeamBand" material per team)

usage: make_game_agent.py <styled.glb> <skeleton_agent.glb> <out.glb> [name] [tris]
"""
import io
import os
import sys

import numpy as np
import scipy.sparse.csgraph
import trimesh
import xatlas
from PIL import Image
from pygltflib import GLTF2, Accessor, BufferView
from scipy import sparse
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree

TOP_Y = {"default": 1.767, "shifa": 1.84, "vatic": 1.80, "coatguns": 1.80, "masked": 1.80, "major": 1.80,
         "blaze": 1.80, "aria": 1.78}
RADIUS = {"pelvis": .14, "spine_01": .15, "spine_02": .16, "spine_03": .16, "clavicle": .07, "upperarm": .065,
          "lowerarm": .055, "hand": .06, "neck_01": .06, "Head": .12, "thigh": .10, "calf": .075, "foot": .06,
          "ball": .05}
CT = {5126: np.float32, 5123: np.uint16, 5121: np.uint8, 5125: np.uint32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


# ---------------------------------------------------------------- gltf helpers
def read_acc(g, blob, i):
    a = g.accessors[i]
    bv = g.bufferViews[a.bufferView]
    dt = np.dtype(CT[a.componentType])
    n = NC[a.type]
    off = (bv.byteOffset or 0) + (a.byteOffset or 0)
    stride = bv.byteStride or dt.itemsize * n
    arr = np.ndarray((a.count, n), dtype=dt, buffer=blob, offset=off, strides=(stride, dt.itemsize))
    return arr.copy()


def add_view(g, blob, data, target=None):
    while len(blob) % 4:
        blob.append(0)
    off = len(blob)
    blob.extend(data)
    g.bufferViews.append(BufferView(buffer=0, byteOffset=off, byteLength=len(data), target=target))
    return len(g.bufferViews) - 1


def add_acc(g, blob, arr, typ, comp, target=None, minmax=False):
    bvi = add_view(g, blob, arr.tobytes(), target)
    a = Accessor(bufferView=bvi, componentType=comp, count=len(arr), type=typ)
    if minmax:
        a.min = arr.min(0).astype(float).tolist()
        a.max = arr.max(0).astype(float).tolist()
    g.accessors.append(a)
    return len(g.accessors) - 1


def local_mat(n):
    if n.matrix:
        return np.array(n.matrix, float).reshape(4, 4).T
    m = np.eye(4)
    if n.rotation:
        x, y, z, w = n.rotation
        m[:3, :3] = quat_mat(x, y, z, w)
    if n.scale:
        m[:3, :3] = m[:3, :3] @ np.diag(n.scale)
    if n.translation:
        m[:3, 3] = n.translation
    return m


def quat_mat(x, y, z, w):
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def compose(t, q, s):
    m = np.eye(4)
    m[:3, :3] = quat_mat(*q) @ np.diag(s)
    m[:3, 3] = t
    return m


def slerp(a, b, t):
    d = float(np.dot(a, b))
    if d < 0:
        b = -b
        d = -d
    if d > 0.9995:
        r = a + t * (b - a)
        return r / np.linalg.norm(r)
    th = np.arccos(d)
    return (np.sin((1 - t) * th) * a + np.sin(t * th) * b) / np.sin(th)


def world_mats(g, local=None):
    parent = {}
    for i, n in enumerate(g.nodes):
        for c in n.children or []:
            parent[c] = i
    cache = {}

    def w(i):
        if i in cache:
            return cache[i]
        lm = local[i] if local is not None else local_mat(g.nodes[i])
        cache[i] = (w(parent[i]) @ lm) if i in parent else lm
        return cache[i]
    return [w(i) for i in range(len(g.nodes))]


def anim_locals(g, blob, anim_name, t):
    loc = [local_mat(n) for n in g.nodes]
    trs = {i: [np.array(n.translation or [0, 0, 0], float), np.array(n.rotation or [0, 0, 0, 1], float),
               np.array(n.scale or [1, 1, 1], float)] for i, n in enumerate(g.nodes)}
    anim = [a for a in g.animations if a.name == anim_name][0]
    for ch in anim.channels:
        s = anim.samplers[ch.sampler]
        times = read_acc(g, blob, s.input)[:, 0]
        vals = read_acc(g, blob, s.output)
        tt = min(max(t, times[0]), times[-1])
        k = int(np.searchsorted(times, tt, side="right") - 1)
        k = min(max(k, 0), len(times) - 2) if len(times) > 1 else 0
        f = 0.0 if len(times) == 1 else (tt - times[k]) / max(times[k + 1] - times[k], 1e-9)
        path = ch.target.path
        if path == "rotation":
            v = slerp(vals[k], vals[min(k + 1, len(vals) - 1)], f)
            trs[ch.target.node][1] = v
        elif path == "translation":
            trs[ch.target.node][0] = vals[k] + (vals[min(k + 1, len(vals) - 1)] - vals[k]) * f
        elif path == "scale":
            trs[ch.target.node][2] = vals[k] + (vals[min(k + 1, len(vals) - 1)] - vals[k]) * f
    for i in trs:
        loc[i] = compose(*trs[i])
    return loc


# ---------------------------------------------------------------- geometry
def point_seg(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-12), 0, 1)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1)


def rot_z(phi):
    c, s = np.cos(phi), np.sin(phi)
    m = np.eye(4)
    m[:2, :2] = [[c, -s], [s, c]]
    return m


def about(R, c):
    t = np.eye(4)
    t[:3, 3] = c
    ti = np.eye(4)
    ti[:3, 3] = -c
    return t @ R @ ti


def raster(uv, F, pos3, size):
    """Per-pixel 3D position from the uv layout. Returns (size,size,3), mask."""
    P = np.zeros((size, size, pos3.shape[1]), np.float32)
    M = np.zeros((size, size), bool)
    px = uv * size
    for f in F:
        a, b, c = px[f[0]], px[f[1]], px[f[2]]
        x0, x1 = int(np.floor(min(a[0], b[0], c[0]))), int(np.ceil(max(a[0], b[0], c[0])))
        y0, y1 = int(np.floor(min(a[1], b[1], c[1]))), int(np.ceil(max(a[1], b[1], c[1])))
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12:
            continue
        l1 = ((b[1] - c[1]) * (xs - c[0]) + (c[0] - b[0]) * (ys - c[1])) / d
        l2 = ((c[1] - a[1]) * (xs - c[0]) + (a[0] - c[0]) * (ys - c[1])) / d
        l3 = 1 - l1 - l2
        inside = (l1 >= -.02) & (l2 >= -.02) & (l3 >= -.02)
        if not inside.any():
            continue
        p = l1[..., None] * pos3[f[0]] + l2[..., None] * pos3[f[1]] + l3[..., None] * pos3[f[2]]
        yy, xx = np.nonzero(inside)
        P[y0 + yy, x0 + xx] = p[yy, xx]
        M[y0 + yy, x0 + xx] = True
    return P, M



def region_decimate(mm, tris, boost, name):
    """Decimate with extra detail around the face: the area is magnified radially before the quadric
    simplification (so errors there count more) and mapped back afterwards."""
    V = np.array(mm.vertices, float); F = np.array(mm.faces, int)
    c = np.array([0.0, 1.585, 0.03])
    r0, r1 = 0.10, 0.85

    sig = float(__import__("os").environ.get("SIGMA", 0.2))

    def fac(r):
        return 1 + (boost - 1) * np.exp(-(r / sig) ** 2)

    rt = np.linspace(0, 3.0, 6001)
    gt = rt * fac(rt)
    assert np.all(np.diff(gt) > 0), "warp folds, lower boost"
    d = V - c
    r = np.linalg.norm(d, axis=1)
    Vw = c + d * (fac(r))[:, None]
    lo = trimesh.Trimesh(Vw, F, process=False).simplify_quadric_decimation(face_count=tris)
    Vl = np.array(lo.vertices); dl = Vl - c
    rl = np.linalg.norm(dl, axis=1)
    ro = np.interp(rl, gt, rt)
    Vo = c + dl * (ro / np.maximum(rl, 1e-12))[:, None]
    cn = Vo[np.array(lo.faces)].mean(1)
    infc = (np.abs(cn[:, 1] - 1.58) < .10) & (np.abs(cn[:, 0]) < .10) & (cn[:, 2] > -.02)
    print(name, "decimated to", len(lo.faces), "tris; ~face region tris", int(infc.sum()))
    return trimesh.Trimesh(Vo, np.array(lo.faces), process=False)


# ---------------------------------------------------------------- main
def main(styled, skel_glb, out, name, tris, tex_size=2048):
    g = GLTF2().load(skel_glb)
    blob = bytearray(g.binary_blob())
    skin = g.skins[0]
    jn = [g.nodes[j].name for j in skin.joints]
    ibm = read_acc(g, blob, skin.inverseBindMatrices).reshape(-1, 4, 4)
    ibm = np.transpose(ibm, (0, 2, 1))  # column-major -> normal
    jb = np.array([np.linalg.inv(m) for m in ibm])  # bind-world of every joint, mesh space
    pos = {n: jb[i][:3, 3].copy() for i, n in enumerate(jn)}
    old_body = read_acc(g, blob, g.meshes[0].primitives[0].attributes.POSITION)
    import os as _oo
    if _oo.environ.get("ARM_RAD"):
        for _k in ("upperarm", "lowerarm", "hand"):
            RADIUS[_k] = RADIUS[_k] * float(_oo.environ["ARM_RAD"])
    if _oo.environ.get("SHOULDER_DX"):
        # widen the skeleton's shoulders (arm chain moved outward) for bulky characters
        _dx = float(_oo.environ["SHOULDER_DX"])
        _idx = {n: i for i, n in enumerate(jn)}
        for _sd in ("l", "r"):
            _sx = 1.0 if pos["upperarm_" + _sd][0] > 0 else -1.0
            _d = np.array([_sx * _dx, 0.0, 0.0])
            for i, n in enumerate(jn):
                if n.endswith("_" + _sd) and n.split("_")[0] in ("upperarm", "lowerarm", "hand", "index", "middle", "pinky",
                                                                  "ring", "thumb"):
                    jb[i][:3, 3] += _d
                    pos[n] = jb[i][:3, 3].copy()
            _ci = _idx["clavicle_" + _sd]
            _loc = np.linalg.inv(jb[_ci][:3, :3]) @ _d
            _nd = g.nodes[skin.joints[_idx["upperarm_" + _sd]]]
            _nd.translation = [float(a) + float(b) for a, b in zip(_nd.translation or [0, 0, 0], _loc)]
        print(name, "shoulders widened by", _dx)

    # --- sculpt
    t = trimesh.load(styled, force="mesh", process=False)
    V0 = np.array(t.vertices, float)
    C0 = np.array(t.visual.vertex_colors)[:, :3].astype(float)
    mm = trimesh.Trimesh(V0, np.array(t.faces), process=True)
    parts = mm.split(only_watertight=False)
    big = max(len(p.faces) for p in parts)
    parts = [p for p in parts if len(p.faces) > 0.02 * big]
    mm = trimesh.util.concatenate(parts)
    mm.remove_unreferenced_vertices()
    import os as _o3
    trimesh.smoothing.filter_taubin(mm, lamb=0.5, nu=-0.53, iterations=int(_o3.environ.get('TAUBIN', 8)))
    # align: scale to height, feet on the ground, torso centred on the old body's torso
    top = TOP_Y.get(name, TOP_Y["default"])
    s = top / (mm.vertices[:, 1].max() - mm.vertices[:, 1].min())
    y0 = mm.vertices[:, 1].min()

    def T(v):
        return (v - [0, y0, 0]) * s

    hv = T(mm.vertices)
    band = (hv[:, 1] > .9) & (hv[:, 1] < 1.3)
    ob = (old_body[:, 1] > .9) & (old_body[:, 1] < 1.3) & (np.abs(old_body[:, 0]) < .2)
    shift = np.array([-np.median(hv[band, 0]), 0, np.median(old_body[ob, 2]) - np.median(hv[band, 2])])
    hi_pos = T(V0) + shift
    mm = trimesh.Trimesh(hv + shift, mm.faces, process=False)
    import os as _o2
    if _o2.environ.get("REGION"):
        lo = region_decimate(mm, tris, float(_o2.environ.get("BOOST", 3.0)), name)
    else:
        lo = mm.simplify_quadric_decimation(face_count=tris)
    V, F = np.array(lo.vertices), np.array(lo.faces)
    if _o2.environ.get("DROP_ISLANDS"):
        comps = trimesh.Trimesh(V, F, process=False).split(only_watertight=False)
        keep = [c for c in comps if len(c.faces) >= 60 or c.vertices[:, 1].mean() > 1.45]
        lo = trimesh.util.concatenate(keep)
        V, F = np.array(lo.vertices), np.array(lo.faces)
        print(name, "dropped", len(comps) - len(keep), "stray islands")
    print(name, "sculpt", len(mm.faces), "->", len(F), "tris, scale", round(s, 4))

    # --- arm angle: farthest outer points from each shoulder
    thetas = {}
    for side in ("l", "r"):
        S = pos["upperarm_" + side]
        sx = np.sign(S[0])
        m = (sx * V[:, 0] > abs(S[0]) + .02) & (V[:, 1] > .55) & (V[:, 1] < S[1] + .05)
        if m.sum() < 5:
            thetas[side] = 0.0
            continue
        th = np.arctan2(S[1] - V[m][:, 1].mean(), abs(V[m][:, 0].mean() - S[0]))
        for _ in range(3):  # refine on the points close to the current arm line
            dirv = np.array([sx * np.cos(th), -np.sin(th), 0.0])
            rel = V - S
            al = rel @ dirv
            pd = np.linalg.norm(rel - al[:, None] * dirv, axis=1)
            k = (al > .08) & (al < .8) & (pd < .11) & (sx * V[:, 0] > abs(S[0]) - .03)
            if k.sum() < 20:
                break
            pts = V[k] - V[k].mean(0)
            u = np.linalg.svd(pts[:, :2], full_matrices=False)[2][0]
            if u[0] * sx < 0:
                u = -u
            if u[1] > 0:
                u = -u
            th = float(np.arctan2(-u[1], abs(u[0])))
        thetas[side] = float(np.clip(th, 0, np.radians(85)))
    import os as _os
    if _os.environ.get("ARM_DEG") is not None:
        thetas = {k: float(np.radians(float(_os.environ["ARM_DEG"]))) for k in thetas}
    print(name, "arm angles", {k: round(np.degrees(v), 1) for k, v in thetas.items()})

    # --- optional: lengthen the sculpt's arms to the skeleton's (ARM_STRETCH=1 auto, or a factor)
    str_prm = {}
    if _os.environ.get("ARM_STRETCH"):
        for side in ("l", "r"):
            S = pos["upperarm_" + side]; sx = np.sign(S[0]); th = thetas[side]
            dd = np.array([sx * np.cos(th), -np.sin(th), 0.0])
            rel = V - S; tt = rel @ dd; pdd = np.linalg.norm(rel - tt[:, None] * dd, axis=1)
            kk_ = (tt > .10) & (pdd < .10) & (sx * V[:, 0] > abs(S[0]) - .03)
            Ltip = float(np.percentile(tt[kk_], 99.7)); t_w = Ltip - .16
            wl = float(np.linalg.norm(pos["hand_" + side] - S))
            E = wl / t_w if _os.environ["ARM_STRETCH"] == "1" else float(_os.environ["ARM_STRETCH"])
            E = float(np.clip(E, 1.0, 2.0))
            str_prm[side] = (S, sx, dd, .10, t_w, E)
            print(name, "arm stretch", side, "sculpt shoulder->wrist", round(t_w, 3), "skeleton", round(wl, 3), "factor", round(E, 3))

    def stretch_fwd(P):
        P = np.array(P, float); out = P.copy()
        for side, (S, sx, dd, t0, t_w, E) in str_prm.items():
            rel = P - S; tt = rel @ dd; pdd = np.linalg.norm(rel - tt[:, None] * dd, axis=1)
            tn = np.where(tt < t0, tt, np.where(tt < t_w, t0 + E * (tt - t0), tt + (E - 1) * (t_w - t0)))
            wm = np.clip((.17 - pdd) / .05, 0, 1) * np.clip((sx * P[:, 0] - (abs(S[0]) - .02)) / .04, 0, 1)
            out += (wm * (tn - tt))[:, None] * dd
        return out

    def stretch_inv(Q):
        Q = np.array(Q, float); P = Q.copy()
        for _ in range(8):
            P = Q - (stretch_fwd(P) - P)
        return P

    if str_prm:
        V = stretch_fwd(V)
        hi_pos = stretch_fwd(hi_pos)

    # --- A-pose skeleton
    chain = {"l": [], "r": []}
    for i, n in enumerate(jn):
        for side in ("l", "r"):
            if n.endswith("_" + side) and (n.split("_")[0] in ("upperarm", "lowerarm", "hand", "index", "middle", "pinky",
                                                                 "ring", "thumb")):
                chain[side].append(i)
    MA = {}
    posA = dict(pos)
    KM = {}
    for side in ("l", "r"):
        S = pos["upperarm_" + side]
        sx = np.sign(S[0])
        kk = 1.0
        if _os.environ.get("ARM_FIT"):
            # fit the skeleton's arm length to the sculpt's reach (the skeleton is rebuilt shorter/longer to match)
            armv = V[(np.abs(V[:, 1] - S[1]) < .13) & (sx * V[:, 0] > abs(S[0]))]
            reach = np.percentile(sx * armv[:, 0], 99.7) - abs(S[0]) if len(armv) else None
            skel = abs(pos["hand_" + side][0] - S[0]) + .55 * abs(pos["hand_" + side][0] - pos["lowerarm_" + side][0])
            if reach:
                kk = float(np.clip(reach / skel, .5, 1.4))
        Kmat = np.eye(4); Kmat[:3, :3] *= kk; Kmat[:3, 3] = S - kk * S
        KM[side] = (Kmat, kk)
        print(name, "arm length factor", side, round(kk, 3))
        MA[side] = about(rot_z(-sx * thetas[side]), S)
        for i in chain[side]:
            posA[jn[i]] = (MA[side] @ Kmat @ np.append(pos[jn[i]], 1))[:3]
    seg = {"pelvis": ("pelvis", "spine_01"), "spine_01": ("spine_01", "spine_02"),
           "spine_02": ("spine_02", "spine_03"), "spine_03": ("spine_03", "neck_01"), "neck_01": ("neck_01", "Head")}
    bones = []
    for n, (a, b) in seg.items():
        bones.append((n, posA[a], posA[b], RADIUS[n]))
    bones.append(("Head", posA["Head"], posA["Head"] + [0, .13, 0], RADIUS["Head"]))
    for side in ("l", "r"):
        bones += [("clavicle_" + side, posA["clavicle_" + side], posA["upperarm_" + side], RADIUS["clavicle"]),
                  ("upperarm_" + side, posA["upperarm_" + side], posA["lowerarm_" + side], RADIUS["upperarm"]),
                  ("lowerarm_" + side, posA["lowerarm_" + side], posA["hand_" + side], RADIUS["lowerarm"]),
                  ("hand_" + side, posA["hand_" + side],
                   posA["hand_" + side] + (posA["hand_" + side] - posA["lowerarm_" + side]) * float(_os.environ.get("HAND_LEN", .55)), RADIUS["hand"]),
                  ("thigh_" + side, posA["thigh_" + side], posA["calf_" + side], RADIUS["thigh"]),
                  ("calf_" + side, posA["calf_" + side], posA["foot_" + side], RADIUS["calf"]),
                  ("foot_" + side, posA["foot_" + side], posA["ball_" + side], RADIUS["foot"]),
                  ("ball_" + side, posA["ball_" + side], posA["ball_" + side] + [0, 0, .08], RADIUS["ball"])]
    names = [b[0] for b in bones]
    sc = np.stack([point_seg(V, b[1], b[2]) / b[3] for b in bones], 1)
    W = np.exp(-1.6 * (sc ** 2 - sc.min(1, keepdims=True) ** 2))
    W /= W.sum(1, keepdims=True)
    # smooth over the mesh
    n = len(V)
    E = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    A = sparse.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), shape=(n, n))
    A = ((A + A.T) > 0).astype(float)
    A = sparse.diags(1 / np.maximum(A.sum(1).A1, 1)) @ A
    for _ in range(6):
        W = .5 * W + .5 * (A @ W)
    # --- cut limbs that are fused to the body in the sculpt, then cap the cuts (so a raised arm does not drag the hip)
    cmap = np.zeros(len(names), int)
    for i, nm in enumerate(names):
        if nm[-2:] in ("_l", "_r"):
            base, sd = nm[:-2], nm[-1]
            if base in ("upperarm", "lowerarm", "hand"):
                cmap[i] = 0 if _os.environ.get("ARM_NOCUT") else (1 if sd == "l" else 2)
            elif base in ("thigh", "calf", "foot", "ball"):
                cmap[i] = 3 if sd == "l" else 4
    soft = np.zeros(n, bool)
    for sd in ("l", "r"):
        soft |= np.linalg.norm(V - posA["upperarm_" + sd], axis=1) < .09
        soft |= np.linalg.norm(V - posA["thigh_" + sd], axis=1) < .08
    cl = cmap[W.argmax(1)]
    Aun = (A > 0).astype(float)
    for _ in range(2):
        oh = np.eye(5)[cl]
        cl = np.where(soft, cl, np.argmax(Aun @ oh + oh * .5, 1))
    hard = np.where(soft, -1, cl)
    if _os.environ.get("ARM_MINY"):
        _non2 = np.where(~np.isin(cmap, (1, 2)))[0]
        _bad2 = np.isin(hard, (1, 2)) & (V[:, 1] < float(_os.environ["ARM_MINY"]))
        if _bad2.any():
            hard[_bad2] = cmap[_non2[np.argmax(W[_bad2][:, _non2], 1)]]
            print(name, "arm cluster: reassigned", int(_bad2.sum()), "verts below ARM_MINY")
    if _os.environ.get("ARM_FAR"):
        _far = float(_os.environ["ARM_FAR"])
        _arm_idx = np.where(np.isin(cmap, (1, 2)))[0]
        _non = np.where(~np.isin(cmap, (1, 2)))[0]
        _dm = np.stack([sc[:, [i for i in _arm_idx if cmap[i] == k]].min(1) for k in (1, 2)], 1)
        for _j, _k in enumerate((1, 2)):
            _bad = (hard == _k) & (_dm[:, _j] > _far)
            if _bad.any():
                _bb = _non[np.argmax(W[_bad][:, _non], 1)]
                hard[_bad] = cmap[_bb]
                print(name, "arm cluster: reassigned", int(_bad.sum()), "far verts on side", _k)
    for k in range(5):
        vs = (hard == k)
        al = (cmap == k)
        Wk = W[vs] * al
        zero = Wk.sum(1) < 1e-6
        if zero.any():
            fb = np.zeros_like(Wk[zero])
            best = np.where(al)[0][np.argmin(sc[vs][zero][:, al], 1)]
            fb[np.arange(len(best)), best] = 1
            Wk[zero] = fb
        W[vs] = Wk / Wk.sum(1, keepdims=True)
    if _os.environ.get('DUMP'):
        np.savez(_os.environ['DUMP'], V=V, F=F, W=W, hard=hard, names=np.array(names), posA=np.array([posA[k] for k in sorted(posA)]), pk=np.array(sorted(posA)))
    c3 = hard[F]
    big = np.where(c3 >= 0, c3, 99).min(1)
    small = np.where(c3 >= 0, c3, -1).max(1)
    mixed = (small >= 0) & (big < 99) & (big != small)
    import os as _o
    if _o.environ.get("THIGH_NOCUT"):
        lb = (big == 0) & (small >= 3)
        if _o.environ.get('CAP_SPLIT'):
            lb = lb & ~np.isin(c3, (1, 2)).any(1)
        hiy = V[F].mean(1)[:, 1] > posA["calf_l"][1] + .05
        mixed = mixed & ~(lb & hiy)
    Fk = F[~mixed]
    code = Fk[:, [0, 1, 2]].astype(np.int64) * n
    e0 = np.concatenate([Fk[:, 0], Fk[:, 1], Fk[:, 2]]).astype(np.int64)
    e1 = np.concatenate([Fk[:, 1], Fk[:, 2], Fk[:, 0]]).astype(np.int64)
    codes = e0 * n + e1
    bmask = ~np.isin(e1 * n + e0, codes)
    be0, be1 = e0[bmask], e1[bmask]
    if _o.environ.get("CAP_SPLIT") and len(be0):
        _cc = cmap[W.argmax(1)]
        _okb = (_cc[be0] == _cc[be1])
        print(name, "cap split: skipped", int((~_okb).sum()), "cross-class boundary edges")
        be0, be1 = be0[_okb], be1[_okb]
    if len(be0):
        gv = np.unique(np.concatenate([be0, be1]))
        remap = {v: i for i, v in enumerate(gv)}
        gg = sparse.coo_matrix((np.ones(len(be0)), ([remap[a] for a in be0], [remap[b] for b in be1])),
                               shape=(len(gv), len(gv)))
        ncomp, lab = sparse.csgraph.connected_components(gg, directed=False)
        newV, newW, newF = [], [], []
        for ci in range(ncomp):
            members = gv[lab == ci]
            sel = np.isin(be0, members)
            if sel.sum() < 3:
                continue
            cidx = n + len(newV)
            newV.append(V[members].mean(0))
            newW.append(W[members].mean(0))
            for a, b in zip(be0[sel], be1[sel]):
                newF.append([b, a, cidx])
        if newV:
            V = np.vstack([V, np.array(newV)])
            W = np.vstack([W, np.array(newW)])
            Fk = np.vstack([Fk, np.array(newF)])
    F = Fk
    if _o.environ.get("HAND_FIX"):
        n2 = len(V)
        Ee = np.concatenate([F[:, [0, 1]], F[:, [1, 2]]])
        Ag = sparse.coo_matrix((np.ones(len(Ee)), (Ee[:, 0], Ee[:, 1])), shape=(n2, n2))
        nc, lab = sparse.csgraph.connected_components(Ag, directed=False)
        usedv = np.zeros(n2, bool); usedv[F.ravel()] = True
        for ci in np.unique(lab[usedv]):
            mem = np.where((lab == ci) & usedv)[0]
            ntri = int(np.isin(F[:, 0], mem).sum())
            cen = V[mem].mean(0)
            if _o.environ.get("HAND_DBG"):
                print("comp", ntri, np.round(cen, 2), names[int(np.argmax(W[mem].mean(0)))])
            if ntri > 2500:
                continue
            for sd in ("l", "r"):
                a_, h_ = posA["lowerarm_" + sd], posA["hand_" + sd]
                dd_ = float(point_seg(cen[None], a_, h_ + (h_ - a_) * .8)[0])
                if dd_ < .5 and ntri < 200 and cen[1] < 1.3 and np.sign(cen[0]) == (1 if sd == "l" else -1) * np.sign(posA["hand_l"][0]):
                    W[mem] = 0
                    W[mem, names.index("hand_" + sd)] = 1.0
                    print(name, "hand-fix island", sd, ntri, "tris", np.round(cen, 2))
                    if _o.environ.get("HAND_DROP"):
                        F = F[~np.isin(F[:, 0], mem)]
    print(name, "cut", int(mixed.sum()), "tris, capped", len(newV) if len(be0) and newV else 0, "holes")
    top4 = np.argsort(-W, 1)[:, :4]
    Wt = np.take_along_axis(W, top4, 1)
    Wt /= Wt.sum(1, keepdims=True)
    jidx = {nm: i for i, nm in enumerate(jn)}
    J = np.vectorize(lambda k: jidx[names[k]])(top4).astype(np.uint8)

    # --- uv + texture
    vmap, idx, uv = xatlas.parametrize(V.astype(np.float32), F.astype(np.uint32))
    Vn = V[vmap]
    Wn, Jn = Wt[vmap].astype(np.float32), J[vmap]
    Fn = idx.astype(np.int64)
    ln = trimesh.Trimesh(Vn, Fn, process=False)
    # normals on the welded mesh, so UV seams do not show as hard shading breaks
    Nw = np.array(trimesh.Trimesh(V, F, process=False).vertex_normals, np.float64)
    adj = trimesh.Trimesh(V, F, process=False).vertex_neighbors
    hd = V[:, 1] > 1.45
    for _ in range(3):
        sm = np.array([Nw[a].mean(0) if len(a) else Nw[i] for i, a in enumerate(adj)])
        Nw = np.where(hd[:, None], 0.5 * Nw + 0.5 * sm, Nw)
        Nw /= np.maximum(np.linalg.norm(Nw, axis=1, keepdims=True), 1e-9)
    Nn = Nw[vmap].astype(np.float32)
    # tangent frame from the UVs (glTF: T = dP/du, B = image-up = -dP/dv)
    p0, p1, p2 = Vn[Fn[:, 0]], Vn[Fn[:, 1]], Vn[Fn[:, 2]]
    q0, q1, q2 = uv[Fn[:, 0]], uv[Fn[:, 1]], uv[Fn[:, 2]]
    e1, e2 = p1 - p0, p2 - p0
    du1, dv1, du2, dv2 = q1[:, 0] - q0[:, 0], q1[:, 1] - q0[:, 1], q2[:, 0] - q0[:, 0], q2[:, 1] - q0[:, 1]
    det = du1 * dv2 - du2 * dv1
    det = np.where(np.abs(det) < 1e-12, 1e-12, det)
    dPdu = (e1 * dv2[:, None] - e2 * dv1[:, None]) / det[:, None]
    dPdv = (-e1 * du2[:, None] + e2 * du1[:, None]) / det[:, None]
    Tv = np.zeros_like(Vn); Bv = np.zeros_like(Vn)
    for k in range(3):
        np.add.at(Tv, Fn[:, k], dPdu); np.add.at(Bv, Fn[:, k], -dPdv)
    Tv = Tv - Nn * (Tv * Nn).sum(1, keepdims=True); Tv /= np.maximum(np.linalg.norm(Tv, axis=1, keepdims=True), 1e-9)
    Bv = Bv - Nn * (Bv * Nn).sum(1, keepdims=True); Bv -= Tv * (Bv * Tv).sum(1, keepdims=True)
    Bv /= np.maximum(np.linalg.norm(Bv, axis=1, keepdims=True), 1e-9)
    wsg = np.where((np.cross(Nn, Tv) * Bv).sum(1) < 0, -1.0, 1.0)
    tang = np.hstack([Tv, wsg[:, None]]).astype(np.float32)
    ATT, M = raster(uv.astype(np.float64), Fn, np.hstack([Vn, Nn, Tv, Bv]).astype(np.float64), tex_size)
    P = ATT[..., :3]
    tr = cKDTree(hi_pos)
    img = np.zeros((tex_size, tex_size, 3), np.float32)
    q = P[M]
    d, ii = tr.query(q, k=3)
    wt = 1 / np.maximum(d, 1e-5)
    img[M] = (C0[ii] * wt[..., None]).sum(1) / wt.sum(1, keepdims=True)
    import os
    nrm_png = None
    Nt = ATT[..., 3:6][M]; Tt = ATT[..., 6:9][M]; Bt = ATT[..., 9:12][M]
    Nt /= np.maximum(np.linalg.norm(Nt, axis=1, keepdims=True), 1e-9)
    if os.environ.get("MV_DIR"):
        from mvtex import MultiView
        mv = MultiView(V0, os.environ["MV_DIR"])
        Po = ((stretch_inv(q) if str_prm else q) - shift) / s + [0, y0, 0]
        col, ws = mv.sample(Po, Nt)
        good = ws > 0.004
        print(name, "direct view bake covers", round(float(good.mean()), 3))
        sel = np.where(M)
        cur = img[M]
        blend = np.clip(ws / 0.05, 0, 1)[:, None]
        cur = np.where(good[:, None], col * blend + cur * (1 - blend), cur)
        img[M] = cur
        fm = np.zeros(len(q))
        if os.environ.get("FACE_DIR"):
            # clean face: the front painting only (no side-view mixing), feathered into the rest
            mf = MultiView(V0, os.environ["FACE_DIR"])
            frgb, fvis, fnz = mf.sample_view(Po, Nt, "front")
            ss = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))
            fx = 1 - ss(np.abs(q[:, 0]), .075, .105)
            ftop = float(os.environ.get("FACE_TOP", 1.69))
            fy = ss(q[:, 1], 1.485, 1.515) * (1 - ss(q[:, 1], ftop - .025, ftop))
            seen_f = fvis if os.environ.get("FACE_STRICT") else (fvis | (fnz > .05))
            fm = fx * fy * ss(fnz, .0, .3) * seen_f
            img[M] = img[M] * (1 - fm[:, None]) + frgb * fm[:, None]
            print(name, "face override texels", int((fm > .5).sum()))
        if os.environ.get("CHEEK_CLEAN"):
            # loose hair strands and outline strokes painted across the cheeks read as cracks in game
            y0c, y1c = [float(v) for v in os.environ["CHEEK_CLEAN"].split(",")]
            cur = img[M]; lum = cur @ np.array([.299, .587, .114])
            ax_ = np.abs(q[:, 0])
            ref_ = (ax_ > .02) & (ax_ < .05) & (q[:, 1] > y0c + .03) & (q[:, 1] < y1c) & (q[:, 2] > .02) & (lum > 80) & (lum < 200) & (cur[:, 0] > cur[:, 2] + 20)
            skin_c = np.median(cur[ref_], 0); sl = skin_c @ np.array([.299, .587, .114])
            ss = lambda x, a, b: np.clip((x - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((x - a) / (b - a), 0, 1))
            reg = ss(ax_, .027, .037) * (1 - ss(ax_, .085, .1)) * ss(q[:, 1], y0c, y0c + .012) * (1 - ss(q[:, 1], y1c - .008, y1c)) * ss(q[:, 2], -.035, -.015)
            off = 1 - ss(lum, sl * .72, sl * .92)          # darker than skin
            off = np.maximum(off, ss(cur[:, 2] - cur[:, 0], -18, -4))   # or grey/blue
            if os.environ.get("CHIN_CLEAN"):
                c0, c1 = [float(v) for v in os.environ["CHIN_CLEAN"].split(",")]
                chin = (1 - ss(ax_, .03, .045)) * ss(q[:, 1], c0, c0 + .006) * (1 - ss(q[:, 1], c1 - .006, c1)) * ss(q[:, 2], .0, .02)
                reg = np.maximum(reg, chin)
                fm = np.maximum(fm, chin)
            w_ = (reg * off)[:, None]
            img[M] = cur * (1 - w_) + skin_c * w_
            fm = np.maximum(fm, reg)
            print(name, "cheek clean skin", skin_c.round(), "texels", int((reg * off > .5).sum()))
        # normal map from the high-detail sculpt
        hn = np.array(trimesh.Trimesh(hi_pos, t.faces, process=False).vertex_normals, np.float32)
        d8, i8 = tr.query(q, k=10)
        nb = hn[i8]
        ok = ((nb * Nt[:, None, :]).sum(2) > 0.35) & (d8 < 0.05)
        wgt = ok / np.maximum(d8, 1e-4)
        nh = (nb * wgt[..., None]).sum(1)
        nl = np.linalg.norm(nh, axis=1)
        nh = np.where((nl > 1e-6)[:, None], nh / np.maximum(nl, 1e-9)[:, None], Nt)
        if fm.any():
            nh = nh * (1 - .85 * fm)[:, None] + Nt * (.85 * fm)[:, None]
            nh /= np.maximum(np.linalg.norm(nh, axis=1, keepdims=True), 1e-9)
        Tt = Tt - Nt * (Tt * Nt).sum(1, keepdims=True); Tt /= np.maximum(np.linalg.norm(Tt, axis=1, keepdims=True), 1e-9)
        Bt = Bt - Nt * (Bt * Nt).sum(1, keepdims=True) - Tt * (Bt * Tt).sum(1, keepdims=True)
        Bt /= np.maximum(np.linalg.norm(Bt, axis=1, keepdims=True), 1e-9)
        nt = np.stack([(nh * Tt).sum(1), (nh * Bt).sum(1), (nh * Nt).sum(1)], 1)
        nt[:, 2] = np.maximum(nt[:, 2], 0.2); nt /= np.linalg.norm(nt, axis=1, keepdims=True)
        nimg = np.zeros((tex_size, tex_size, 3), np.float32); nimg[..., 2] = 1
        nimg[M] = nt
    _, (iy, ix) = distance_transform_edt(~M, return_indices=True)
    img = img[iy, ix]
    buf = io.BytesIO()
    Image.fromarray(np.clip(img, 0, 255).astype(np.uint8)).save(buf, "JPEG", quality=92)
    if os.environ.get("MV_DIR"):
        nimg = nimg[iy, ix]
        from scipy.ndimage import gaussian_filter
        nimg = np.stack([gaussian_filter(nimg[..., c], 0.8) for c in range(3)], -1)
        nimg /= np.maximum(np.linalg.norm(nimg, axis=2, keepdims=True), 1e-9)
        nb_ = io.BytesIO()
        Image.fromarray(np.clip((nimg * 0.5 + 0.5) * 255, 0, 255).astype(np.uint8)).save(nb_, "PNG", optimize=True)
        nrm_png = nb_.getvalue()

    # --- team bands
    bv, bn, bj, bw, bi = [], [], [], [], []
    for side in ("l", "r"):
        a, b = posA["upperarm_" + side], posA["lowerarm_" + side]
        ax = (b - a) / np.linalg.norm(b - a)
        c = a + (b - a) * .45
        rel = V - c
        along = rel @ ax
        perp = np.linalg.norm(rel - along[:, None] * ax, axis=1)
        sxs = np.sign(a[0])
        near = (np.abs(along) < .04) & (perp < .17) & (sxs * V[:, 0] > abs(a[0]) - .1)
        if near.sum() > 8:
            c = c + (V[near].mean(0) - c) - ((V[near].mean(0) - c) @ ax) * ax
            rel = V[near] - c
            pp = np.linalg.norm(rel - (rel @ ax)[:, None] * ax, axis=1)
            rad = min(np.quantile(pp, .6) + .008, .075)
        else:
            rad = .07
        u = np.cross(ax, [0, 0, 1.0])
        u /= np.linalg.norm(u)
        w = np.cross(ax, u)
        base = len(bv)
        for h in (-.035, .035):
            for k in range(16):
                ang = 2 * np.pi * k / 16
                dirv = np.cos(ang) * u + np.sin(ang) * w
                bv.append(c + ax * h + dirv * rad)
                bn.append(dirv)
        for k in range(16):
            k2 = (k + 1) % 16
            q0, q1, q2, q3 = base + k, base + k2, base + 16 + k, base + 16 + k2
            bi += [q0, q2, q1, q1, q2, q3, q0, q1, q2, q1, q3, q2]
        for _ in range(32):
            bj.append([jidx["upperarm_" + side], 0, 0, 0])
            bw.append([1, 0, 0, 0])
    bv, bn = np.array(bv, np.float32), np.array(bn, np.float32)
    bj, bw, bi = np.array(bj, np.uint8), np.array(bw, np.float32), np.array(bi, np.uint16)

    # --- IBM with the arm chain bound in the A-pose
    ibm2 = ibm.copy()
    for side in ("l", "r"):
        for i in chain[side]:
            jbp = jb[i].copy()
            S_ = pos["upperarm_" + side]
            jbp[:3, 3] = S_ + KM[side][1] * (jb[i][:3, 3] - S_)  # translation scaled, rotation untouched
            ibm2[i] = np.linalg.inv(MA[side] @ jbp)
            if not jn[i].startswith("upperarm") and KM[side][1] != 1.0:
                nd = g.nodes[skin.joints[i]]
                nd.translation = [float(c) * KM[side][1] for c in (nd.translation or [0, 0, 0])]
    ibm_out = np.transpose(ibm2, (0, 2, 1)).reshape(-1, 16).astype(np.float32)

    # --- write
    prim = g.meshes[0].primitives
    tex_i = g.textures[0].source
    prim[0].attributes.POSITION = add_acc(g, blob, Vn.astype(np.float32), "VEC3", 5126, 34962, True)
    prim[0].attributes.NORMAL = add_acc(g, blob, Nn, "VEC3", 5126, 34962)
    prim[0].attributes.TEXCOORD_0 = add_acc(g, blob, uv.astype(np.float32), "VEC2", 5126, 34962)
    if nrm_png is not None:
        prim[0].attributes.TANGENT = add_acc(g, blob, tang, "VEC4", 5126, 34962)
    prim[0].attributes.JOINTS_0 = add_acc(g, blob, Jn.astype(np.uint8), "VEC4", 5121, 34962)
    prim[0].attributes.WEIGHTS_0 = add_acc(g, blob, Wn, "VEC4", 5126, 34962)
    prim[0].indices = add_acc(g, blob, Fn.reshape(-1).astype(np.uint16 if len(Vn) < 65535 else np.uint32), "SCALAR",
                              5123 if len(Vn) < 65535 else 5125, 34963)
    prim[1].attributes.POSITION = add_acc(g, blob, bv, "VEC3", 5126, 34962, True)
    prim[1].attributes.NORMAL = add_acc(g, blob, bn, "VEC3", 5126, 34962)
    prim[1].attributes.TEXCOORD_0 = add_acc(g, blob, np.zeros((len(bv), 2), np.float32), "VEC2", 5126, 34962)
    prim[1].attributes.JOINTS_0 = add_acc(g, blob, bj, "VEC4", 5121, 34962)
    prim[1].attributes.WEIGHTS_0 = add_acc(g, blob, bw, "VEC4", 5126, 34962)
    prim[1].indices = add_acc(g, blob, bi, "SCALAR", 5123, 34963)
    skin.inverseBindMatrices = add_acc(g, blob, ibm_out.reshape(-1, 16), "MAT4", 5126)
    g.images[tex_i].bufferView = add_view(g, blob, buf.getvalue())
    g.images[tex_i].mimeType = "image/jpeg"
    g.images[tex_i].uri = None
    g.materials[0].name = name.capitalize() + "Body"
    if nrm_png is not None:
        from pygltflib import Image as GImage, Texture, NormalMaterialTexture
        g.images.append(GImage(bufferView=add_view(g, blob, nrm_png), mimeType="image/png"))
        g.textures.append(Texture(source=len(g.images) - 1, sampler=g.textures[0].sampler))
        g.materials[0].normalTexture = NormalMaterialTexture(index=len(g.textures) - 1, scale=1.0)
    g.buffers[0].byteLength = len(blob)
    g.set_binary_blob(bytes(blob))
    g.save_binary(out)
    # also a sheet of baked colours for checking
    np.save(out + ".debug.npy", {"V": Vn, "F": Fn, "uv": uv, "img": np.clip(img, 0, 255).astype(np.uint8)},
            allow_pickle=True)
    print(name, "saved", out, len(Vn), "verts", len(Fn), "tris")


if __name__ == "__main__":
    a = sys.argv
    main(a[1], a[2], a[3], a[4] if len(a) > 4 else "agent", int(a[5]) if len(a) > 5 else 14000, int(os.environ.get("TEX", 2048)))
