#!/usr/bin/env python3
"""Builds the agent bodies from Quaternius "Universal Base Characters" (CC0).

The pack ships two bodies in underwear with no animations. For every agent in data/agents.json
(see its "look" block) this makes one dressed, animated, phone-sized model:

  * clothing is cut into the body along clean planes, smoothed (no muscles through the shirt) and
    puffed out a little; vest, pouches, knee pads, boots, armbands and headgear are added
  * hair, beard and brows come from the pack
  * idle / walk / run / crouch / death are retargeted from the old soldier
    (tools/art/source/soldier_anims.glb, kept only for this)
  * both bodies are scaled so the eyes sit at the shared head-hitbox height (same size for all)

Each model has four surfaces (draw calls): Kit, Skin, Eyes, Hair. Kit has no colours of its own:
every vertex points at a cell of a 16x1 palette that AgentVisuals builds from agents.json.

Run from the project root (needs numpy, Pillow, meshoptimizer, scipy):
  python3 -I tools/art/build_agents.py "<unzipped pack>/Universal Base Characters[Standard]"
Pass -I: the pack is downloaded data.
"""
import json
import os
import struct
import sys

import meshoptimizer
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy.spatial import ConvexHull

OUT = "models/characters/agents"
ANIM_SOURCE = "tools/art/source/soldier_anims.glb"
EYE_HEIGHT = 1.66          # head-hitbox centre
FPS = 30.0

# Kit palette cells (AgentVisuals.PALETTE_* must match).
JACKET, PANTS, VEST, DARK, BOOTS, TRIM, TEAM, VISOR, HELMET, METAL, SOLE = range(11)
CELLS = 16

# --------------------------------------------------------------------------- glTF reading

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Gltf:
    def __init__(self, path):
        b = open(path, "rb").read()
        if path.endswith(".glb"):
            n = struct.unpack("<I", b[12:16])[0]
            self.g = json.loads(b[20:20 + n])
            off = 20 + n
            ln = struct.unpack("<I", b[off:off + 4])[0]
            self.bufs = [b[off + 8:off + 8 + ln]]
        else:
            self.g = json.loads(b)
            self.bufs = []
            for x in self.g["buffers"]:
                uri = os.path.basename(x["uri"])
                self.bufs.append(open(os.path.join(os.path.dirname(path), uri), "rb").read())
        self.nodes = self.g["nodes"]
        self.parent = {}
        for i, n in enumerate(self.nodes):
            for c in n.get("children", []):
                self.parent[c] = i
        self.by_name = {n.get("name"): i for i, n in enumerate(self.nodes)}

    def acc(self, i):
        a = self.g["accessors"][i]
        bv = self.g["bufferViews"][a["bufferView"]]
        t = CT[a["componentType"]]
        n = NC[a["type"]]
        off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        stride = bv.get("byteStride", 0)
        size = np.dtype(t).itemsize * n
        raw = self.bufs[bv["buffer"]]
        if stride and stride != size:
            out = np.array([np.frombuffer(raw, t, n, off + k * stride) for k in range(a["count"])])
        else:
            out = np.frombuffer(raw, t, a["count"] * n, off).reshape(a["count"], n).copy()
        if a.get("normalized"):
            out = out.astype(np.float64) / np.iinfo(t).max
        return out


def qmat(q):
    x, y, z, w = np.asarray(q, float) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def mquat(m):
    t = np.trace(m)
    if t > 0:
        s = np.sqrt(t + 1) * 2
        q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, s / 4]
    else:
        i = int(np.argmax(np.diag(m)))
        j, k = (i + 1) % 3, (i + 2) % 3
        s = np.sqrt(max(m[i, i] - m[j, j] - m[k, k] + 1, 1e-12)) * 2
        q = [0, 0, 0, 0]
        q[i] = s / 4
        q[j] = (m[j, i] + m[i, j]) / s
        q[k] = (m[k, i] + m[i, k]) / s
        q[3] = (m[k, j] - m[j, k]) / s
    q = np.array(q)
    return q / np.linalg.norm(q)


def rot_between(a, b):
    """Shortest rotation taking direction a to direction b."""
    a = a / np.linalg.norm(a)
    b = b / np.linalg.norm(b)
    v = np.cross(a, b)
    c = float(a @ b)
    if c < -0.9999:
        axis = np.cross(a, [1, 0, 0] if abs(a[0]) < 0.9 else [0, 1, 0])
        axis /= np.linalg.norm(axis)
        return 2 * np.outer(axis, axis) - np.eye(3)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def orthonormal(m):
    u, _, vt = np.linalg.svd(m)
    return u @ vt


def trs(t, r, s):
    m = np.eye(4)
    m[:3, :3] = qmat(r) * np.array(s, float)
    m[:3, 3] = t
    return m


def node_local(n, override=None):
    o = override or {}
    return trs(o.get("translation", n.get("translation", [0, 0, 0])),
               o.get("rotation", n.get("rotation", [0, 0, 0, 1])),
               n.get("scale", [1, 1, 1]))


# --------------------------------------------------------------------------- mesh

class Mesh:
    """Positions, normals, UVs and dense bone weights (vertices x joints)."""

    def __init__(self, pos, nrm, uv, w, tris):
        self.pos, self.nrm, self.uv, self.w, self.tris = pos, nrm, uv, w, tris

    def copy(self):
        return Mesh(self.pos.copy(), self.nrm.copy(), self.uv.copy(), self.w.copy(), self.tris.copy())

    def subset(self, tri_mask):
        t = self.tris[tri_mask]
        used = np.unique(t)
        remap = np.full(len(self.pos), -1)
        remap[used] = np.arange(len(used))
        return Mesh(self.pos[used], self.nrm[used], self.uv[used], self.w[used], remap[t])

    def centroids(self):
        return self.pos[self.tris].mean(axis=1)

    def cut(self, value, near=None, eps=1e-4):
        """Splits every triangle crossing value(pos) == 0, so colour borders are straight lines.
        near(centroids) limits the cut to one part of the body."""
        v = value(self.pos)
        v = np.where(np.abs(v) < eps, 0.0, v)
        allowed = near(self.centroids()) if near else np.ones(len(self.tris), bool)
        pos, nrm, uv, w, vals = list(self.pos), list(self.nrm), list(self.uv), list(self.w), list(v)
        edge = {}

        def split(a, b):
            key = (min(a, b), max(a, b))
            if key not in edge:
                lo, hi = key
                t = vals[lo] / (vals[lo] - vals[hi])
                edge[key] = len(pos)
                pos.append(pos[lo] + (pos[hi] - pos[lo]) * t)
                n = nrm[lo] + (nrm[hi] - nrm[lo]) * t
                nrm.append(n / max(np.linalg.norm(n), 1e-9))
                uv.append(uv[lo] + (uv[hi] - uv[lo]) * t)
                w.append(w[lo] + (w[hi] - w[lo]) * t)
                vals.append(0.0)
            return edge[key]

        out = []
        # Edges shared with a triangle outside `near` must be split there too, or the mesh cracks.
        for ti, tri in enumerate(self.tris):
            if allowed[ti]:
                for k in range(3):
                    a, b = int(tri[k]), int(tri[(k + 1) % 3])
                    if vals[a] * vals[b] < 0:
                        split(a, b)
        for tri in self.tris:
            poly = []
            for k in range(3):
                a, b = int(tri[k]), int(tri[(k + 1) % 3])
                poly.append(a)
                key = (min(a, b), max(a, b))
                if key in edge:
                    poly.append(edge[key])
            if len(poly) == 3:
                out.append(poly)
                continue
            zero = [i for i, p in enumerate(poly) if p >= len(self.pos) or vals[p] == 0.0]
            if len(zero) >= 2:
                i, j = zero[0], zero[1]
                for part in (poly[i:j + 1], poly[j:] + poly[:i + 1]):
                    for k in range(1, len(part) - 1):
                        out.append([part[0], part[k], part[k + 1]])
            else:
                s = next(i for i, p in enumerate(poly) if p >= len(self.pos))
                poly = poly[s:] + poly[:s]
                for k in range(1, len(poly) - 1):
                    out.append([poly[0], poly[k], poly[k + 1]])
        out = [t for t in out if len(set(t)) == 3]
        self.pos, self.nrm, self.uv, self.w = (np.array(pos), np.array(nrm), np.array(uv), np.array(w))
        self.tris = np.array(out)


def weld_ids(pos, tol=2e-4):
    """Same id for vertices at the same place (the source splits them along UV seams)."""
    key = np.round(pos / tol).astype(np.int64)
    _, ids = np.unique(key, axis=0, return_inverse=True)
    return ids.reshape(-1)


def welded(mesh):
    ids = weld_ids(mesh.pos)
    _, first = np.unique(ids, return_index=True)
    m = Mesh(mesh.pos[first], mesh.nrm[first], mesh.uv[first], mesh.w[first], ids[mesh.tris])
    t = m.tris
    m.tris = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    return m


def vertex_normals(pos, tris):
    n = np.zeros_like(pos)
    f = np.cross(pos[tris[:, 1]] - pos[tris[:, 0]], pos[tris[:, 2]] - pos[tris[:, 0]])
    for k in range(3):
        np.add.at(n, tris[:, k], f)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def smooth(mesh, strength, iterations, fixed=None):
    """Taubin-style smoothing (keeps volume) of a welded mesh; strength is per vertex 0..1."""
    t = mesh.tris
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = np.unique(np.concatenate([e, e[:, ::-1]]), axis=0)
    deg = np.bincount(e[:, 0], minlength=len(mesh.pos)).astype(float)
    s = strength.copy()
    if fixed is not None:
        s[fixed] = 0
    for _ in range(iterations):
        for factor in (0.62, -0.64):
            acc = np.zeros_like(mesh.pos)
            np.add.at(acc, e[:, 0], mesh.pos[e[:, 1]])
            avg = acc / np.maximum(deg, 1)[:, None]
            mesh.pos = mesh.pos + (avg - mesh.pos) * (s * factor)[:, None]


def boundary_edges(tris):
    seen = {}
    for t in tris:
        for k in range(3):
            a, b = int(t[k]), int(t[(k + 1) % 3])
            if (b, a) in seen:
                del seen[(b, a)]
            else:
                seen[(a, b)] = True
    return list(seen.keys())


def simplify(pos, tris, ratio, error=0.02):
    """Returns a smaller triangle list over the same vertices; open borders stay put."""
    if len(tris) < 24 or ratio >= 0.99:
        return tris
    idx = tris.astype(np.uint32).reshape(-1)
    dest = np.zeros_like(idx)
    verts = pos.astype(np.float32)
    n = meshoptimizer.simplify(dest, idx, verts, target_index_count=max(36, int(len(idx) * ratio) // 3 * 3),
                               target_error=error, options=meshoptimizer.SIMPLIFY_LOCK_BORDER)
    return dest[:n].reshape(-1, 3).astype(np.int64)


# --------------------------------------------------------------------------- the pack

DROP_JOINT = ("_leaf",)


class Skeleton:
    def __init__(self, g):
        skin = g.g["skins"][0]
        joints = skin["joints"]
        keep = [j for j in joints if not any(s in g.nodes[j]["name"] for s in DROP_JOINT)]
        self.names = [g.nodes[j]["name"] for j in keep]
        self.index = {n: i for i, n in enumerate(self.names)}
        self.parent = []
        self.rest = []          # 4x4 global
        for j in keep:
            p = g.parent.get(j)
            pname = g.nodes[p]["name"] if p is not None else None
            self.parent.append(self.index.get(pname, -1))
            m = np.eye(4)
            cur = j
            while cur is not None:
                m = node_local(g.nodes[cur]) @ m
                cur = g.parent.get(cur)
            self.rest.append(m)
        self.rest = np.array(self.rest)

    def p(self, name):
        return self.rest[self.index[name]][:3, 3].copy()


def read_prims(g, skel):
    """All skinned primitives of a file as Mesh objects keyed by material name."""
    out = {}
    for n in g.nodes:
        if "mesh" not in n:
            continue
        joints = [g.nodes[j]["name"] for j in g.g["skins"][n["skin"]]["joints"]]
        for p in g.g["meshes"][n["mesh"]]["primitives"]:
            a = p["attributes"]
            pos = g.acc(a["POSITION"]).astype(float)
            jj = g.acc(a["JOINTS_0"]).astype(int)
            ww = g.acc(a["WEIGHTS_0"]).astype(float)
            dense = np.zeros((len(pos), len(skel.names)))
            for k in range(4):
                for v in range(len(pos)):
                    if ww[v, k] <= 0:
                        continue
                    name = joints[jj[v, k]]
                    if name not in skel.index:          # a leaf bone: give it to its parent
                        node = g.by_name[name]
                        name = g.nodes[g.parent[node]]["name"]
                    dense[v, skel.index[name]] += ww[v, k]
            dense /= np.maximum(dense.sum(axis=1, keepdims=True), 1e-9)
            tris = g.acc(p["indices"]).astype(int).reshape(-1, 3)
            mat = g.g["materials"][p["material"]]["name"]
            out[mat] = Mesh(pos, g.acc(a["NORMAL"]).astype(float), g.acc(a["TEXCOORD_0"]).astype(float), dense, tris)
    return out


# --------------------------------------------------------------------------- dressing

class Parts:
    """Collects kit geometry: (mesh, palette cell per triangle, normal group)."""

    def __init__(self, nj):
        self.items = []
        self.nj = nj

    def add(self, mesh, cell, group):
        cells = np.full(len(mesh.tris), cell) if np.isscalar(cell) else np.asarray(cell)
        self.items.append((mesh, cells, group))

    def solid(self, verts, tris, cell, bone_weights, group):
        verts = np.asarray(verts, float)
        tris = np.asarray(tris, int)
        w = np.tile(bone_weights, (len(verts), 1))
        self.add(Mesh(verts, vertex_normals(verts, tris), np.zeros((len(verts), 2)), w, tris), cell, group)


def bone_w(skel, name):
    w = np.zeros(len(skel.names))
    w[skel.index[name]] = 1.0
    return w


def bevel_box(center, size, bevel, basis=None):
    """A box with cut corners: the convex hull of three overlapping boxes."""
    hx, hy, hz = np.array(size) * 0.5
    b = min(bevel, hx * 0.9, hy * 0.9, hz * 0.9)
    pts = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (-1, 1):
                pts += [(sx * hx, sy * (hy - b), sz * (hz - b)), (sx * (hx - b), sy * hy, sz * (hz - b)),
                        (sx * (hx - b), sy * (hy - b), sz * hz)]
    return hull(np.array(pts), center, basis)


def hull(pts, center=(0, 0, 0), basis=None):
    h = ConvexHull(pts)
    tris = h.simplices.copy()
    mid = pts[h.vertices].mean(axis=0)
    for i, t in enumerate(tris):
        n = np.cross(pts[t[1]] - pts[t[0]], pts[t[2]] - pts[t[0]])
        if n @ (pts[t].mean(axis=0) - mid) < 0:
            tris[i] = t[::-1]
    used = np.unique(tris)
    remap = np.full(len(pts), -1)
    remap[used] = np.arange(len(used))
    v = pts[used]
    if basis is not None:
        v = v @ np.asarray(basis).T
    return v + np.asarray(center), remap[tris]


def faceted(verts, tris):
    """One vertex per corner, so flat faces stay flat."""
    v = verts[tris.reshape(-1)]
    return v, np.arange(len(v)).reshape(-1, 3)


def shell(surface, tri_mask, offset, lip=0.018, snap=None):
    """A copy of part of the clothing pushed outward, with a side wall down to the body."""
    sub = surface.subset(tri_mask)
    nsub = vertex_normals(sub.pos, sub.tris)
    out = sub.copy()
    out.pos = sub.pos + nsub * offset
    if snap:
        snap(sub.pos, out.pos)
    pos, w, tris = list(out.pos), list(out.w), []
    for a, b in boundary_edges(sub.tris):
        base = len(pos)
        for v in (a, b):
            pos.append(sub.pos[v] + nsub[v] * (offset - lip))
            w.append(sub.w[v])
        tris += [[b, a, base], [b, base, base + 1]]
    rim = Mesh(np.array(pos), np.zeros((len(pos), 3)), np.zeros((len(pos), 2)), np.array(w),
               np.array(tris if tris else np.zeros((0, 3), int)))
    out.nrm = vertex_normals(out.pos, out.tris)
    return out, rim


def dress(skel, body):
    """Splits the bare body into head skin and clothing, and adds the kit on top."""
    J = skel.p
    neck, pelvis = J("neck_01"), J("pelvis")
    wrist_x = abs(J("hand_l")[0])
    shoulder_x = abs(J("upperarm_l")[0])
    elbow_x = abs(J("lowerarm_l")[0])
    knee_y = J("calf_l")[1]
    ankle_y = J("foot_l")[1]
    collar = neck[1] + 0.028
    waist = pelvis[1] + 0.075
    belt_lo = pelvis[1] + 0.022
    boot_top = ankle_y + 0.17
    glove = wrist_x - 0.022
    cuff = wrist_x - 0.058
    band0 = shoulder_x + 0.1
    band1 = shoulder_x + 0.148

    # Arms are straight out to the sides in the rest pose, so |x| runs along them.
    torso_col = shoulder_x - 0.01
    central = lambda c: (np.abs(c[:, 0]) < shoulder_x + 0.05) & (c[:, 1] > pelvis[1])
    arm = lambda c: (np.abs(c[:, 0]) > shoulder_x) & (c[:, 1] > pelvis[1] + 0.2)
    low = lambda c: c[:, 1] < pelvis[1] + 0.2
    hips = lambda c: (c[:, 1] < pelvis[1] + 0.2) & (c[:, 1] > pelvis[1] - 0.2)

    b = body.copy()
    b.cut(lambda p: p[:, 1] - collar, central)
    b.cut(lambda p: p[:, 1] - (collar - 0.03), central)
    for x in (glove, cuff, band0, band1):
        b.cut(lambda p, x=x: np.abs(p[:, 0]) - x, arm)
    b.cut(lambda p: p[:, 1] - waist, hips)
    b.cut(lambda p: p[:, 1] - belt_lo, hips)
    b.cut(lambda p: p[:, 1] - boot_top, low)

    c = b.centroids()
    skin_mask = (c[:, 1] > collar) & (np.abs(c[:, 0]) < shoulder_x + 0.02)
    head_skin = b.subset(skin_mask)

    cloth = welded(b.subset(~skin_mask))
    c = cloth.centroids()
    ax = np.abs(c[:, 0])
    is_arm = (ax > torso_col) & (c[:, 1] > pelvis[1] + 0.25)
    zone = np.full(len(cloth.tris), JACKET)
    zone[(~is_arm) & (c[:, 1] < waist)] = PANTS
    zone[(~is_arm) & (c[:, 1] < waist) & (c[:, 1] > belt_lo)] = DARK
    zone[(~is_arm) & (c[:, 1] < boot_top)] = BOOTS
    zone[(~is_arm) & (c[:, 1] > collar - 0.03)] = TRIM
    zone[is_arm & (ax > cuff)] = TRIM
    zone[is_arm & (ax > glove)] = DARK
    zone[is_arm & (ax > band0) & (ax < band1)] = TEAM

    # Smooth the anatomy away. Hands keep their shape so they can wrap round a gun.
    p = cloth.pos
    rest_pos = p.copy()
    on_arm = (np.abs(p[:, 0]) > shoulder_x) & (p[:, 1] > pelvis[1] + 0.2)
    borders = []                                       # (axis, value, vertex mask)
    for y, where in ((waist, ~on_arm), (belt_lo, ~on_arm), (boot_top, p[:, 1] < pelvis[1]),
                     (collar - 0.03, np.abs(p[:, 0]) < shoulder_x + 0.05)):
        borders.append((1, y, where & (np.abs(rest_pos[:, 1] - y) < 2e-4)))
    for x in (glove, cuff, band0, band1):
        borders.append((0, x, on_arm & (np.abs(np.abs(rest_pos[:, 0]) - x) < 2e-4)))
    hands = np.abs(p[:, 0]) > glove - 0.01
    strength = np.where(hands & (p[:, 1] > pelvis[1] + 0.25), 0.0, 1.0)
    edge = np.unique(np.array(boundary_edges(cloth.tris)).reshape(-1))
    smooth(cloth, strength, 22, fixed=edge)
    nrm = vertex_normals(cloth.pos, cloth.tris)
    p = cloth.pos
    arm_v = (np.abs(p[:, 0]) > torso_col) & (p[:, 1] > pelvis[1] + 0.25)
    off = np.full(len(p), 0.009)
    off[arm_v] = 0.008
    off[(~arm_v) & (p[:, 1] < waist)] = 0.01
    legs = (~arm_v) & (p[:, 1] < belt_lo) & (p[:, 1] > boot_top)
    off[legs] = 0.014
    # trousers bunch up where they tuck into the boots, and hang a little loose below the knee
    off[legs] += 0.013 * np.exp(-((p[legs, 1] - boot_top - 0.04) / 0.032) ** 2)
    off[legs] += 0.005 * np.exp(-((p[legs, 1] - knee_y + 0.11) / 0.07) ** 2)
    off[(~arm_v) & (p[:, 1] <= boot_top + 1e-3)] = 0.016
    off[arm_v & (np.abs(p[:, 0]) > glove - 0.001)] = 0.0022
    off[arm_v & (np.abs(p[:, 0]) > band0 - 0.004) & (np.abs(p[:, 0]) < band1 + 0.004)] = 0.017
    off[edge] = 0.002
    cloth.pos = cloth.pos + nrm * off[:, None]
    for axis, value, mask in borders:
        cloth.pos[mask, axis] = value if axis == 1 else np.sign(rest_pos[mask, 0]) * value

    kit = Parts(len(skel.names))

    # --- boots: the toes go, replaced by one solid boot per foot
    c = cloth.centroids()
    footwear = (c[:, 1] < ankle_y + 0.035)
    body_mask = ~footwear
    for side, sign in (("l", 1), ("r", -1)):
        sel = (b.pos[:, 1] < ankle_y + 0.05) & (b.pos[:, 0] * sign > 0)
        pts = b.pos[sel]
        cen = pts.mean(axis=0)
        grown = cen + (pts - cen) * np.array([1.13, 1.04, 1.07])
        grown[:, 1] = np.maximum(grown[:, 1], 0.004)
        v, t = hull(grown)
        t2 = simplify(v, t, 0.45, 0.06)
        used = np.unique(t2)
        remap = np.full(len(v), -1)
        remap[used] = np.arange(len(used))
        v, t = v[used], remap[t2]
        w = np.zeros((len(v), len(skel.names)))
        for i, q in enumerate(v):                       # weights from the nearest bit of real foot
            near = np.argmin(((pts - q) ** 2).sum(axis=1))
            w[i] = b.w[sel][near]
        fv, ft = faceted(v, t)
        fw = w[t.reshape(-1)]
        m = Mesh(fv, vertex_normals(fv, ft), np.zeros((len(fv), 2)), fw, ft)
        cz = m.centroids()[:, 1]
        kit.add(m, np.where(cz < 0.028, SOLE, BOOTS), "boot_" + side)

    base = cloth.subset(body_mask)
    base_zone = zone[body_mask]

    # --- vest: a second layer over chest and back
    vest_src = cloth.copy()
    vlo, vhi = waist + 0.085, neck[1] - 0.035
    mid = lambda cc: (np.abs(cc[:, 0]) < shoulder_x + 0.02) & (cc[:, 1] > pelvis[1]) & (cc[:, 1] < collar + 0.05)
    strap_x = shoulder_x * 0.66
    vest_src.cut(lambda q: q[:, 1] - vlo, mid)
    vest_src.cut(lambda q: q[:, 1] - vhi, mid)
    vest_src.cut(lambda q: np.abs(q[:, 0]) - strap_x, mid)
    vee = lambda q: q[:, 1] - (neck[1] - 0.115 + 1.45 * np.abs(q[:, 0]))
    front_top = lambda cc: mid(cc) & (cc[:, 2] > neck[2] + 0.02) & (np.abs(cc[:, 0]) < 0.075) & (cc[:, 1] > neck[1] - 0.14)
    vest_src.cut(vee, front_top)
    vc = vest_src.centroids()
    vmask = (vc[:, 1] > vlo) & (vc[:, 1] < vhi) & (np.abs(vc[:, 0]) < strap_x)
    vmask &= ~((vee(vc) > 0) & (vc[:, 2] > neck[2] + 0.02))

    def snap_vest(before, after):
        for y in (vlo, vhi):
            m = np.abs(before[:, 1] - y) < 2e-4
            after[m, 1] = y
        m = np.abs(np.abs(before[:, 0]) - strap_x) < 2e-4
        after[m, 0] = np.sign(before[m, 0]) * strap_x

    vest, rim = shell(vest_src, vmask, 0.017, snap=snap_vest)
    vest.tris = simplify(vest.pos, vest.tris, 0.42, 0.03)
    kit.add(vest, VEST, "vest")
    if len(rim.tris):
        kit.add(rim, DARK, "vest_rim")

    # --- pouches, buckle, back pack, holster: rigid boxes sitting on the surface
    def surface_z(y, x, front, mesh=vest):
        sel = (np.abs(mesh.pos[:, 1] - y) < 0.05) & (np.abs(mesh.pos[:, 0] - x) < 0.055)
        if not sel.any():
            mesh = cloth
            sel = (np.abs(mesh.pos[:, 1] - y) < 0.05) & (np.abs(mesh.pos[:, 0] - x) < 0.055)
        z = mesh.pos[sel, 2]
        return z.max() if front else z.min()

    def near_w(q):
        return cloth.w[np.argmin(((cloth.pos - q) ** 2).sum(axis=1))]

    def box(center, size, cell, bevel=0.012, weights=None):
        v, t = bevel_box(center, size, bevel)
        fv, ft = faceted(v, t)
        kit.solid(fv, ft, cell, weights if weights is not None else near_w(np.array(center)), "gear%d" % len(kit.items))

    py = vlo + 0.06
    for px in (-0.07, 0.0, 0.07):
        box((px, py, surface_z(py, px, True) + 0.017), (0.056, 0.095, 0.04), VEST)
        box((px, py + 0.042, surface_z(py, px, True) + 0.036), (0.05, 0.022, 0.014), DARK, 0.005)
    ry = vhi - 0.075
    box((0.062, ry, surface_z(ry, 0.062, True) + 0.012), (0.062, 0.042, 0.022), DARK, 0.007)
    bky = (waist + belt_lo) * 0.5
    box((0.0, bky, surface_z(bky, 0.0, True, cloth) + 0.007), (0.05, 0.036, 0.016), METAL, 0.005)
    pack_y = (vlo + vhi) * 0.5 + 0.015
    box((0.0, pack_y, surface_z(pack_y, 0.0, False) - 0.036), (0.19, 0.23, 0.075), VEST, 0.032, bone_w(skel, "spine_03"))
    box((0.0, pack_y - 0.035, surface_z(pack_y, 0.0, False) - 0.08), (0.13, 0.095, 0.03), DARK, 0.012, bone_w(skel, "spine_03"))
    for sign in (-1, 1):
        sel = (np.abs(cloth.pos[:, 1] - bky) < 0.04) & (np.abs(cloth.pos[:, 0]) < torso_col)
        hx = (cloth.pos[sel, 0] * sign).max()
        box((sign * (hx + 0.016), bky - 0.012, pelvis[2] + 0.01), (0.04, 0.08, 0.07), DARK)
    for side, sign in (("l", 1), ("r", -1)):
        kx = J("calf_" + side)[0]
        sel = (np.abs(cloth.pos[:, 1] - knee_y) < 0.04) & (np.abs(cloth.pos[:, 0] - kx) < 0.03)
        kz = cloth.pos[sel, 2].max()
        box((kx, knee_y - 0.012, kz - 0.001), (0.092, 0.112, 0.034), DARK, 0.026, bone_w(skel, "calf_" + side))
        box((kx, knee_y - 0.012, kz + 0.018), (0.06, 0.074, 0.012), HELMET, 0.016, bone_w(skel, "calf_" + side))

    thigh_y = knee_y + (pelvis[1] - knee_y) * 0.6
    sel = (np.abs(cloth.pos[:, 1] - thigh_y + 0.03) < 0.04) & (cloth.pos[:, 0] > 0)
    lx = cloth.pos[sel, 0].max()
    box((lx - 0.004, thigh_y - 0.035, J("thigh_l")[2] + 0.012), (0.036, 0.125, 0.095), PANTS, 0.014, bone_w(skel, "thigh_l"))
    box((lx + 0.002, thigh_y + 0.032, J("thigh_l")[2] + 0.012), (0.034, 0.026, 0.102), TRIM, 0.008, bone_w(skel, "thigh_l"))
    sel = (np.abs(cloth.pos[:, 1] - thigh_y) < 0.04) & (cloth.pos[:, 0] < 0)
    tx = cloth.pos[sel, 0].min()
    box((tx - 0.018, thigh_y, J("thigh_r")[2] + 0.015), (0.042, 0.15, 0.085), DARK, 0.016, bone_w(skel, "thigh_r"))
    box((tx - 0.012, thigh_y + 0.09, J("thigh_r")[2] + 0.015), (0.04, 0.03, 0.1), BOOTS, 0.008, bone_w(skel, "thigh_r"))

    # shrink the clothing, one colour zone at a time so the borders keep matching
    parts_tris, parts_cell = [], []
    for z in np.unique(base_zone):
        sel = base.tris[base_zone == z]
        hand = (np.abs(base.pos[sel].mean(axis=1)[:, 0]) > glove) & (base.pos[sel].mean(axis=1)[:, 1] > pelvis[1] + 0.25)
        for tri_set, ratio, err in ((sel[hand], 0.34, 0.02), (sel[~hand], 0.36, 0.03)):
            if len(tri_set):
                t = simplify(base.pos, tri_set, ratio, err)
                parts_tris.append(t)
                parts_cell.append(np.full(len(t), z))
    base.tris = np.concatenate(parts_tris)
    kit.add(base, np.concatenate(parts_cell), "cloth")
    return head_skin, kit, cloth


def headgear(kit, skel, head_skin, eyes, gear, cloth):
    """Role headgear, rigid on the head bone."""
    hw = bone_w(skel, "Head")
    ey = eyes.pos[:, 1].mean()
    ez = eyes.pos[:, 2].max()
    hp = head_skin.pos[head_skin.pos[:, 1] > ey - 0.03]
    top = head_skin.pos[:, 1].max()
    half_w = np.percentile(np.abs(hp[:, 0]), 96)
    zmax, zmin = hp[:, 2].max(), hp[:, 2].min()
    zc = (zmax + zmin) * 0.5

    def face_z(y, x):
        sel = (np.abs(head_skin.pos[:, 1] - y) < 0.014) & (np.abs(head_skin.pos[:, 0] - x) < 0.018)
        return head_skin.pos[sel, 2].max() if sel.any() else ez

    def band(y, height, radius_pad, arc, cell, name, thick=0.012):
        """A curved strip wrapped round the front of the head."""
        n = 12
        verts = []
        rx, rz = half_w + radius_pad, ez + 0.014 + radius_pad - zc
        for i in range(n + 1):
            a = -arc + 2 * arc * i / n
            for r in (1.0, 1.0 - thick / rz):
                x, z = np.sin(a) * rx * r, zc + np.cos(a) * rz * r
                verts += [(x, y - height / 2, z), (x, y + height / 2, z)]
        tris = []
        for i in range(n):
            o, q = i * 4, (i + 1) * 4          # 0 outer low, 1 outer high, 2 inner low, 3 inner high
            for a_, b_, c_, d_ in ((o, q, q + 1, o + 1), (q + 2, o + 2, o + 3, q + 3),
                                   (o + 1, q + 1, q + 3, o + 3), (o + 2, q + 2, q, o)):
                tris += [[a_, b_, c_], [a_, c_, d_]]
        for o, flip in ((0, False), (n * 4, True)):
            quad = [o, o + 1, o + 3, o + 2]
            if flip:
                quad = quad[::-1]
            tris += [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]
        v, t = faceted(np.array(verts), np.array(tris))
        kit.solid(v, t, cell, hw, name)

    def lens(x, y, r, depth, cell, name):
        pts = []
        for i in range(10):
            a = i / 10 * 2 * np.pi
            for z, s in ((0.0, 1.0), (depth, 0.82)):
                pts.append((x + np.cos(a) * r * s, y + np.sin(a) * r * s, face_z(ey, x) + 0.012 + z))
        v, t = hull(np.array(pts))
        v, t = faceted(v, t)
        kit.solid(v, t, cell, hw, name)

    def small(center, size, cell, name, bevel=0.008):
        v, t = bevel_box(center, size, bevel)
        v, t = faceted(v, t)
        kit.solid(v, t, cell, hw, name)

    for g in gear:
        if g == "visor":
            band(ey + 0.004, 0.026, 0.006, 1.15, VISOR, "visor")
        elif g == "glasses":
            for sx in (-0.032, 0.032):
                small((sx, ey, face_z(ey, sx) + 0.016), (0.044, 0.022, 0.008), VISOR, "lens%d" % int(sx > 0), 0.004)
                small((sx, ey + 0.012, face_z(ey, sx) + 0.017), (0.05, 0.006, 0.01), METAL, "rim%d" % int(sx > 0), 0.002)
            small((0, ey + 0.008, face_z(ey, 0) + 0.014), (0.022, 0.005, 0.006), METAL, "bridge", 0.002)
        elif g == "goggles":
            for sx in (-0.033, 0.033):
                lens(sx, ey + 0.001, 0.027, 0.018, DARK, "gog%d" % int(sx > 0))
                lens(sx, ey + 0.001, 0.019, 0.023, VISOR, "gogl%d" % int(sx > 0))
            band(ey + 0.004, 0.018, 0.003, 2.9, DARK, "strap", 0.008)
        elif g == "headset":
            for sx in (-1, 1):
                small((sx * (half_w + 0.012), ey - 0.012, zc + 0.006), (0.034, 0.066, 0.052), HELMET, "ear%d" % (sx > 0), 0.015)
            small((half_w + 0.004, ey - 0.062, zc + 0.052), (0.012, 0.012, 0.09), DARK, "mic_arm", 0.004)
            small((half_w * 0.62, ey - 0.066, zc + 0.102), (0.028, 0.018, 0.018), VISOR, "mic", 0.006)
        elif g == "mask":
            m = head_skin.copy()
            my = ey - 0.026
            m.cut(lambda q: q[:, 1] - my)
            c = m.centroids()
            sel = (c[:, 1] < my) & (c[:, 1] > ey - 0.15) & (c[:, 2] > zc + 0.005)
            sh, rim = shell(welded(m.subset(sel)), np.ones(len(welded(m.subset(sel)).tris), bool), 0.007, 0.006)
            sh.tris = simplify(sh.pos, sh.tris, 0.5, 0.03)
            sh.w[:] = hw
            kit.add(sh, DARK, "mask")
        elif g == "hood":
            cy, cz = ey + 0.012, zc - 0.012
            radii = np.array([half_w + 0.036, top - cy + 0.036, (zmax - zmin) * 0.5 + 0.034])
            rows, cols = 9, 16
            verts, tris = [], []
            for r in range(rows + 1):
                phi = -0.85 + (np.pi / 2 + 0.85) * r / rows              # bottom (neck) to crown
                for k in range(cols + 1):
                    th = -np.pi + 2 * np.pi * k / cols                    # 0 = front
                    d = np.array([np.sin(th) * np.cos(phi), np.sin(phi), np.cos(th) * np.cos(phi)])
                    q = np.array([0, cy, cz]) + d * radii
                    drape = max(0.0, -phi / 0.85)                       # flares out towards the shoulders
                    q[0] *= 1 + 0.42 * drape ** 1.4
                    q[2] -= 0.03 * drape
                    q[1] -= 0.02 * drape
                    if r == rows:
                        q[2] += 0.018                                     # a little peak
                    verts.append(q)
            for r in range(rows):
                for k in range(cols):
                    a = r * (cols + 1) + k
                    quad = [a, a + 1, a + cols + 2, a + cols + 1]
                    cen = np.mean([verts[i] for i in quad], axis=0)
                    face_open = cen[2] > cz + radii[2] * 0.45 and cen[1] < ey + 0.052 and abs(cen[0]) < half_w + 0.012
                    if face_open:
                        continue
                    tris += [[quad[0], quad[1], quad[2]], [quad[0], quad[2], quad[3]]]
            verts, tris = np.array(verts), np.array(tris)
            kit.solid(verts, tris, JACKET, hw, "hood")
            inner = verts + (np.array([0, cy, cz]) - verts) * 0.06
            kit.solid(inner, tris[:, ::-1], DARK, hw, "hood_in")


# --------------------------------------------------------------------------- animation

SRC_BONE = {"pelvis": "CC_Base_Hip", "spine_01": "CC_Base_Waist", "spine_02": "CC_Base_Spine01",
            "spine_03": "CC_Base_Spine02", "neck_01": "CC_Base_NeckTwist01", "Head": "CC_Base_Head"}
for _s, _S in (("l", "L"), ("r", "R")):
    for _a, _b in (("clavicle", "Clavicle"), ("upperarm", "Upperarm"), ("lowerarm", "Forearm"), ("hand", "Hand"),
                   ("thigh", "Thigh"), ("calf", "Calf"), ("foot", "Foot"), ("ball", "ToeBase")):
        SRC_BONE["%s_%s" % (_a, _s)] = "CC_Base_%s_%s" % (_S, _b)
    for _a, _b in (("thumb", "Thumb"), ("index", "Index"), ("middle", "Mid"), ("ring", "Ring"), ("pinky", "Pinky")):
        for _k in (1, 2, 3):
            SRC_BONE["%s_0%d_%s" % (_a, _k, _s)] = "CC_Base_%s_%s%d" % (_S, _b, _k)

# Limbs are first turned so they point the same way as the source's rest pose (T-pose vs A-pose).
ALIGN = {}
for _s in ("l", "r"):
    ALIGN["upperarm_" + _s] = "lowerarm_" + _s
    ALIGN["lowerarm_" + _s] = "hand_" + _s
    ALIGN["hand_" + _s] = "middle_01_" + _s
    ALIGN["thigh_" + _s] = "calf_" + _s
    ALIGN["calf_" + _s] = "foot_" + _s
    for _a in ("thumb", "index", "middle", "ring", "pinky"):
        ALIGN["%s_01_%s" % (_a, _s)] = "%s_02_%s" % (_a, _s)
        ALIGN["%s_02_%s" % (_a, _s)] = "%s_03_%s" % (_a, _s)


class Source:
    def __init__(self, path):
        self.g = Gltf(path)
        self.anims = {a["name"]: a for a in self.g.g["animations"] if a["name"] != "Default"}
        self.rest = self.pose({})

    def pose(self, overrides):
        cache = {}

        def glob(i):
            if i not in cache:
                m = node_local(self.g.nodes[i], overrides.get(i))
                p = self.g.parent.get(i)
                cache[i] = glob(p) @ m if p is not None else m
            return cache[i]

        return {n.get("name"): glob(i) for i, n in enumerate(self.g.nodes)}

    def sample(self, name):
        a = self.anims[name]
        tracks = []
        length = 0.0
        for ch in a["channels"]:
            s = a["samplers"][ch["sampler"]]
            t = self.g.acc(s["input"]).reshape(-1).astype(float)
            v = self.g.acc(s["output"]).astype(float)
            length = max(length, t[-1])
            tracks.append((ch["target"]["node"], ch["target"]["path"], t, v))
        frames = int(np.ceil(length * FPS - 1e-6))
        times = [min(f / FPS, length) for f in range(frames + 1)]
        poses = []
        for tm in times:
            over = {}
            for node, path, t, v in tracks:
                i = int(np.clip(np.searchsorted(t, tm, side="right") - 1, 0, len(t) - 1))
                j = min(i + 1, len(t) - 1)
                u = 0.0 if j == i else float(np.clip((tm - t[i]) / (t[j] - t[i]), 0, 1))
                a0, a1 = v[i], v[j]
                if path == "rotation" and a0 @ a1 < 0:
                    a1 = -a1
                val = a0 + (a1 - a0) * u
                over.setdefault(node, {})[path] = val
            poses.append(self.pose(over))
        return times, poses


def retarget(source, skel, scale):
    n = len(skel.names)
    rest_pos = skel.rest[:, :3, 3] * scale
    rest_rot = np.array([orthonormal(m[:3, :3]) for m in skel.rest])
    local_rest_rot = []
    local_rest_pos = []
    for i in range(n):
        p = skel.parent[i]
        if p < 0:
            local_rest_rot.append(rest_rot[i])
            local_rest_pos.append(rest_pos[i])
        else:
            local_rest_rot.append(rest_rot[p].T @ rest_rot[i])
            local_rest_pos.append(rest_rot[p].T @ (rest_pos[i] - rest_pos[p]))
    srest = source.rest
    align = [np.eye(3) for _ in range(n)]
    for name, child in ALIGN.items():
        i, ci = skel.index[name], skel.index[child]
        dt = rest_pos[ci] - rest_pos[i]
        ds = srest[SRC_BONE[child]][:3, 3] - srest[SRC_BONE[name]][:3, 3]
        align[i] = rot_between(dt, ds)
    for s in ("l", "r"):
        for a in ("thumb", "index", "middle", "ring", "pinky"):
            align[skel.index["%s_03_%s" % (a, s)]] = align[skel.index["%s_02_%s" % (a, s)]]
    hip_ratio = rest_pos[skel.index["pelvis"]][1] / srest["CC_Base_Hip"][1, 3]
    feet = ["foot_l", "foot_r", "ball_l", "ball_r"]
    out = {}
    for anim in source.anims:
        times, poses = source.sample(anim)
        rots = np.zeros((len(times), n, 4))
        pelvis_t = np.zeros((len(times), 3))
        for f, sp in enumerate(poses):
            G = [None] * n
            P = [None] * n
            for i, name in enumerate(skel.names):
                p = skel.parent[i]
                prot = G[p] if p >= 0 else np.eye(3)
                ppos = P[p] if p >= 0 else np.zeros(3)
                pos = ppos + prot @ local_rest_pos[i]
                rot = prot @ local_rest_rot[i]
                src = SRC_BONE.get(name)
                if src:
                    delta = orthonormal(sp[src][:3, :3]) @ orthonormal(srest[src][:3, :3]).T
                    rot = delta @ align[i] @ rest_rot[i]
                if name == "pelvis":
                    pos = rest_pos[i] + (sp[src][:3, 3] - srest[src][:3, 3]) * hip_ratio
                G[i], P[i] = rot, pos
            if anim != "death":
                # Keep the soles where the source's soles are.
                want = min(sp[SRC_BONE[b]][1, 3] - srest[SRC_BONE[b]][1, 3] for b in feet)
                got = min(P[skel.index[b]][1] - rest_pos[skel.index[b]][1] for b in feet)
                dy = np.array([0, want - got, 0])
                P = [q + dy for q in P]
            for i in range(n):
                p = skel.parent[i]
                local = (G[p].T if p >= 0 else np.eye(3)) @ G[i]
                q = mquat(local)
                if f and q @ rots[f - 1, i] < 0:
                    q = -q
                rots[f, i] = q
            pi = skel.index["pelvis"]
            pp = skel.parent[pi]
            pelvis_t[f] = G[pp].T @ (P[pi] - P[pp])
        out[anim] = (np.array(times), rots, pelvis_t)
    return out, local_rest_rot, local_rest_pos, rest_rot, rest_pos


# --------------------------------------------------------------------------- GLB writing

class Writer:
    def __init__(self):
        self.bin = bytearray()
        self.views, self.accessors = [], []

    def add(self, arr, ctype, kind, target=None, minmax=False, normalized=False):
        arr = np.ascontiguousarray(arr, CT[ctype])
        while len(self.bin) % 4:
            self.bin.append(0)
        view = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": arr.nbytes}
        if target:
            view["target"] = target
        self.bin += arr.tobytes()
        self.views.append(view)
        a = {"bufferView": len(self.views) - 1, "componentType": ctype, "count": len(arr), "type": kind}
        if minmax:
            flat = arr.reshape(len(arr), -1)
            a["min"] = [float(x) for x in flat.min(axis=0)]
            a["max"] = [float(x) for x in flat.max(axis=0)]
        if normalized:
            a["normalized"] = True
        self.accessors.append(a)
        return len(self.accessors) - 1

    def save(self, path, gltf):
        gltf["bufferViews"] = self.views
        gltf["accessors"] = self.accessors
        while len(self.bin) % 4:
            self.bin.append(0)
        gltf["buffers"] = [{"byteLength": len(self.bin)}]
        js = json.dumps(gltf, separators=(",", ":")).encode()
        while len(js) % 4:
            js += b" "
        total = 12 + 8 + len(js) + 8 + len(self.bin)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sII", b"glTF", 2, total))
            f.write(struct.pack("<I4s", len(js), b"JSON") + js)
            f.write(struct.pack("<I4s", len(self.bin), b"BIN\0") + bytes(self.bin))


def top4(w):
    order = np.argsort(-w, axis=1)[:, :4]
    vals = np.take_along_axis(w, order, axis=1)
    vals /= np.maximum(vals.sum(axis=1, keepdims=True), 1e-9)
    return order.astype(np.uint8), vals.astype(np.float32)


def compact(pos, nrm, uv, col, w, tris):
    used = np.unique(tris)
    remap = np.full(len(pos), -1)
    remap[used] = np.arange(len(used))
    return (pos[used], nrm[used], uv[used], None if col is None else col[used], w[used], remap[tris])


def surface(writer, pos, nrm, uv, col, w, tris):
    j, jw = top4(w)
    attrs = {
        "POSITION": writer.add(pos, 5126, "VEC3", 34962, minmax=True),
        "NORMAL": writer.add(nrm, 5126, "VEC3", 34962),
        "TEXCOORD_0": writer.add(uv, 5126, "VEC2", 34962),
        "JOINTS_0": writer.add(j, 5121, "VEC4", 34962),
        "WEIGHTS_0": writer.add(jw, 5126, "VEC4", 34962),
    }
    if col is not None:
        attrs["COLOR_0"] = writer.add(col, 5126, "VEC3", 34962)
    return {"attributes": attrs, "indices": writer.add(tris.reshape(-1), 5123, "SCALAR", 34963)}


def kit_arrays(kit, scale):
    """Merges every kit part: one vertex per (position, cell), smooth normals within a part."""
    P, N, U, C, W, T = [], [], [], [], [], []
    base = 0
    rng = np.random.default_rng(7)
    for mesh, cells, _group in kit.items:
        if not len(mesh.tris):
            continue
        sn = vertex_normals(mesh.pos, mesh.tris)
        for cell in np.unique(cells):
            t = mesh.tris[cells == cell]
            used = np.unique(t)
            remap = np.full(len(mesh.pos), -1)
            remap[used] = np.arange(len(used))
            pos = mesh.pos[used] * scale
            nrm = sn[used]
            uv = np.tile([(cell + 0.5) / CELLS, 0.5], (len(used), 1))
            # Baked shading: darker underneath, faint cloth variation. No textures needed.
            shade = 0.9 + 0.1 * np.clip(nrm[:, 1] + 0.55, 0, 1)
            if cell in (JACKET, PANTS, VEST):
                cellkey = np.round(pos / 0.045).astype(int)
                noise = ((cellkey @ np.array([73, 151, 283])) % 11) / 11.0
                shade = shade * (0.955 + 0.07 * noise)
            col = np.repeat(shade[:, None], 3, axis=1)
            P.append(pos), N.append(nrm), U.append(uv), C.append(col), W.append(mesh.w[used]), T.append(remap[t] + base)
            base += len(used)
    del rng
    return tuple(np.concatenate(a) for a in (P, N, U, C, W, T))


def merge(meshes):
    base, P, N, U, W, T = 0, [], [], [], [], []
    for m in meshes:
        P.append(m.pos), N.append(m.nrm), U.append(m.uv), W.append(m.w), T.append(m.tris + base)
        base += len(m.pos)
    return Mesh(*(np.concatenate(a) for a in (P, N, U, W, T)))


def write_agent(path, name, skel, anim_data, surfaces, scale):
    anims, lrr, lrp, rest_rot, rest_pos = anim_data
    w = Writer()
    nodes = []
    for i, bone in enumerate(skel.names):
        nodes.append({"name": bone, "translation": [float(x) for x in lrp[i]],
                      "rotation": [float(x) for x in mquat(lrr[i])]})
    for i in range(len(skel.names)):
        kids = [k for k in range(len(skel.names)) if skel.parent[k] == i]
        if kids:
            nodes[i]["children"] = kids
    ibm = []
    for i in range(len(skel.names)):
        m = np.eye(4)
        m[:3, :3] = rest_rot[i]
        m[:3, 3] = rest_pos[i]
        ibm.append(np.linalg.inv(m).T.reshape(16))
    prims, mats = [], []
    for mat_name, arrays in surfaces:
        pr = surface(w, *arrays)
        pr["material"] = len(mats)
        double = mat_name == "Hair"
        mats.append({"name": mat_name, "doubleSided": double,
                     "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.8}})
        prims.append(pr)
    mesh_node = len(nodes)
    nodes.append({"name": "AgentBody", "mesh": 0, "skin": 0})
    arm_node = len(nodes)
    roots = [i for i in range(len(skel.names)) if skel.parent[i] < 0]
    nodes.append({"name": "Armature", "children": roots + [mesh_node]})
    out_anims = []
    for aname, (times, rots, pelvis_t) in anims.items():
        samplers, channels = [], []
        tin = w.add(times.reshape(-1, 1), 5126, "SCALAR", minmax=True)
        for i, bone in enumerate(skel.names):
            if bone not in SRC_BONE:
                continue
            samplers.append({"input": tin, "output": w.add(rots[:, i], 5126, "VEC4"), "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": i, "path": "rotation"}})
        samplers.append({"input": tin, "output": w.add(pelvis_t, 5126, "VEC3"), "interpolation": "LINEAR"})
        channels.append({"sampler": len(samplers) - 1, "target": {"node": skel.index["pelvis"], "path": "translation"}})
        out_anims.append({"name": aname, "samplers": samplers, "channels": channels})
    gltf = {
        "asset": {"version": "2.0", "generator": "IRONX build_agents.py"},
        "scene": 0, "scenes": [{"nodes": [arm_node]}], "nodes": nodes,
        "meshes": [{"name": "AgentBody", "primitives": prims}], "materials": mats,
        "skins": [{"joints": list(range(len(skel.names))),
                   "inverseBindMatrices": w.add(np.array(ibm), 5126, "MAT4")}],
        "animations": out_anims,
    }
    w.save(path, gltf)


# --------------------------------------------------------------------------- first-person arms

def posed_hand(skel, cloth, side, curl=1.0):
    """The gloved hand with its fingers curled into a grip (same curl as HoldIK)."""
    n = len(skel.names)
    rest = np.array([np.eye(4) for _ in range(n)])
    for i in range(n):
        rest[i][:3, :3] = orthonormal(skel.rest[i][:3, :3])
        rest[i][:3, 3] = skel.rest[i][:3, 3]
    glob = rest.copy()
    wrist = rest[skel.index["hand_" + side]][:3, 3]
    f = rest[skel.index["middle_01_" + side]][:3, 3] - wrist
    f /= np.linalg.norm(f)
    palm = np.array([0.0, -1.0, 0.0])             # palms face down in the T-pose
    palm -= f * (f @ palm)
    palm /= np.linalg.norm(palm)
    axis = np.cross(f, palm)

    def rot_axis(ax, ang):
        ax = ax / np.linalg.norm(ax)
        k = np.array([[0, -ax[2], ax[1]], [ax[2], 0, -ax[0]], [-ax[1], ax[0], 0]])
        return np.eye(3) + np.sin(ang) * k + (1 - np.cos(ang)) * k @ k

    chains = [("index", [48, 62, 40]), ("middle", [55, 70, 45]), ("ring", [58, 72, 45]),
              ("pinky", [60, 72, 45]), ("thumb", [8, 24, 28])]
    for finger, angles in chains:
        acc = np.eye(3)
        prev_pos = None
        for k in (1, 2, 3):
            i = skel.index["%s_0%d_%s" % (finger, k, side)]
            pos = rest[i][:3, 3]
            if k == 1:
                new_pos = pos
            else:
                pi = skel.index["%s_0%d_%s" % (finger, k - 1, side)]
                new_pos = prev_pos + glob[pi][:3, :3] @ rest[pi][:3, :3].T @ (pos - rest[pi][:3, 3])
            acc = rot_axis(axis, np.radians(angles[k - 1] * curl)) @ acc
            glob[i][:3, :3] = acc @ rest[i][:3, :3]
            glob[i][:3, 3] = new_pos
            prev_pos = new_pos
    mats = np.array([glob[i] @ np.linalg.inv(rest[i]) for i in range(n)])
    vh = np.c_[cloth.pos, np.ones(len(cloth.pos))]
    blended = np.einsum("vj,jab,vb->va", cloth.w, mats, vh)[:, :3]
    return blended


def hand_frame(wrist, middle, index, pinky, right):
    f = middle - wrist
    f /= np.linalg.norm(f)
    a, b = index - wrist, pinky - wrist
    nrm = np.cross(a, b) if right else np.cross(b, a)
    nrm -= f * (f @ nrm)
    nrm /= np.linalg.norm(nrm)
    return np.stack([f, nrm, np.cross(f, nrm)], axis=1)


def fp_arms(path, skel, cloth, scale):
    """UpperArm / Forearm / Hand for ViewArms: origin at the near joint, the limb runs along -Z.
    HAND_AXES is how the old soldier's first-person hand sat in that space, so the grip rolls in
    view_arms.gd still apply."""
    wrist = skel.p("hand_r")
    elbow = skel.p("lowerarm_r")
    shoulder = skel.p("upperarm_r")
    # straight sleeve ends: cut the arm cleanly before splitting it into parts
    cloth = cloth.copy()
    wx, ex, sx = abs(wrist[0]), abs(elbow[0]), abs(shoulder[0])
    arms_only = lambda c: (np.abs(c[:, 0]) > sx) & (c[:, 1] > skel.p("pelvis")[1] + 0.2)
    for x in (sx + 0.02, ex - 0.02, ex + 0.015, wx - 0.05, wx - 0.012):
        cloth.cut(lambda p, x=x: np.abs(p[:, 0]) - x, arms_only)
    zone_c = cloth.centroids()

    def cells_for(m):
        c = m.centroids()
        x = np.abs(c[:, 0])
        cell = np.full(len(m.tris), JACKET)
        cell[x > abs(wrist[0]) - 0.058] = TRIM
        cell[x > abs(wrist[0]) - 0.022] = DARK
        sh = abs(shoulder[0])
        cell[(x > sh + 0.1) & (x < sh + 0.148)] = TEAM
        return cell

    def limb(a, b, length, lo, hi, name):
        sel = (zone_c[:, 0] * np.sign(wrist[0]) > lo) & (zone_c[:, 0] * np.sign(wrist[0]) < hi) \
            & (zone_c[:, 1] > skel.p("pelvis")[1] + 0.25)
        m = cloth.subset(sel)
        cell = cells_for(m)
        axis = b - a
        real = np.linalg.norm(axis)
        axis /= real
        up = np.array([0.0, 1.0, 0.0]) - axis * axis[1]
        up /= np.linalg.norm(up)
        right = np.cross(axis, up)
        R = np.stack([right, up, -axis])          # rows: new x, y, z
        local = (m.pos - a) @ R.T
        local[:, 2] *= length / real
        local[:, :2] *= scale
        m.pos = local
        tris, cc = [], []
        for z in np.unique(cell):
            t = simplify(m.pos, m.tris[cell == z], 0.55, 0.03)
            tris.append(t), cc.append(np.full(len(t), z))
        m.tris = np.concatenate(tris)
        k = Parts(len(skel.names))
        k.add(m, np.concatenate(cc), name)
        return k

    ax = lambda p: abs(p[0])
    # lengths = ViewArms.UPPER and FORE, so the sleeve ends exactly at the wrist
    upper = limb(shoulder, elbow, 0.38, ax(shoulder) + 0.02, ax(elbow) + 0.015, "UpperArm")
    fore = limb(elbow, wrist, 0.36, ax(elbow) - 0.02, ax(wrist) - 0.012, "Forearm")

    hands = []
    for node_name, side, finger_dir, palm_dir, curl in HANDS:
        wr = skel.p("hand_" + side)
        posed = cloth.copy()
        posed.pos = posed_hand(skel, cloth, side, curl)
        sel = (zone_c[:, 0] * np.sign(wr[0]) > abs(wr[0]) - 0.05) & (zone_c[:, 1] > skel.p("pelvis")[1] + 0.25)
        m = posed.subset(sel)
        c = cloth.subset(sel).centroids()
        cell = np.where(np.abs(c[:, 0]) > abs(wr[0]) - 0.022, HELMET, TRIM)   # lighter than the guns
        H = hand_frame(wr, skel.p("middle_01_" + side), skel.p("index_01_" + side), skel.p("pinky_01_" + side),
                       side == "r")
        f = np.array(finger_dir, float)
        f /= np.linalg.norm(f)
        n = np.array(palm_dir, float)
        n -= f * (f @ n)
        n /= np.linalg.norm(n)
        T = np.stack([f, n, np.cross(f, n)], axis=1)
        R = T @ H.T
        m.pos = (m.pos - wr) @ R.T * scale
        tris, cc = [], []
        for z in np.unique(cell):
            t = simplify(m.pos, m.tris[cell == z], 0.5, 0.02)
            tris.append(t), cc.append(np.full(len(t), z))
        m.tris = np.concatenate(tris)
        part = Parts(len(skel.names))
        part.add(m, np.concatenate(cc), node_name)
        hands.append((node_name, part))

    w = Writer()
    nodes, meshes = [], []
    for name, parts in [("UpperArm", upper), ("Forearm", fore)] + hands:
        pos, n_, uv, col, _w, tris = kit_arrays(parts, 1.0)
        prim = {"attributes": {
            "POSITION": w.add(pos, 5126, "VEC3", 34962, minmax=True),
            "NORMAL": w.add(n_, 5126, "VEC3", 34962),
            "TEXCOORD_0": w.add(uv, 5126, "VEC2", 34962),
            "COLOR_0": w.add(col, 5126, "VEC3", 34962)},
            "indices": w.add(tris.reshape(-1), 5123, "SCALAR", 34963), "material": 0}
        meshes.append({"name": name, "primitives": [prim]})
        nodes.append({"name": name, "mesh": len(meshes) - 1})
    nodes.append({"name": "FPArms", "children": list(range(len(meshes)))})
    w.save(path, {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [len(meshes)]}], "nodes": nodes,
                  "meshes": meshes, "materials": [{"name": "Kit"}]})


# First-person hands, in the gun's frame (barrel -Z, up +Y, right +X), same grips as HoldIK:
# node name, body side, direction wrist -> knuckles, direction out of the palm, finger curl.
HANDS = [
    ("HandR", "r", (0.0, -0.45, -1.0), (-1.0, 0.0, 0.0), 1.0),   # trigger hand on the grip
    ("HandL", "l", (0.8, 0.0, -0.6), (0.0, 1.0, 0.0), 0.8),      # under a rifle's handguard
    ("HandP", "l", (0.0, -0.5, -1.0), (1.0, 0.0, 0.0), 0.85),    # cupping a pistol grip
]


# --------------------------------------------------------------------------- textures

def save_textures(pack, skin_uses):
    tex = os.path.join(pack, "Base Characters", "Textures")
    # (The pack's "light" / "dark" variants only change the underwear colour.) Only the head and
    # neck show, so everything else in the atlas is painted flat.
    for sex, src in (("male", "T_Superhero_Male_Ligh.png"), ("female", "T_Superhero_Female_Light_BaseColor.png")):
        im = Image.open(os.path.join(tex, src)).convert("RGB").resize((1024, 1024), Image.LANCZOS)
        uv, tris = skin_uses[sex]
        mask = Image.new("L", im.size, 0)
        draw = ImageDraw.Draw(mask)
        for t in tris:
            draw.polygon([tuple(uv[i] * 1023) for i in t], fill=255, outline=255)
        used = np.asarray(im)[np.asarray(mask) > 0] / 255.0
        ref = np.median(used, axis=0)
        flat = Image.new("RGB", im.size, tuple(int(round(c * 255)) for c in ref))
        flat.paste(im, mask=mask.filter(ImageFilter.MaxFilter(9)))
        flat.save(os.path.join(OUT, "skin_%s.jpg" % sex), quality=90)
        print("skin_%s reference colour" % sex, ref.round(3))
    Image.open(os.path.join(tex, "T_Eye_Brown.png")).convert("RGB").resize((128, 128), Image.LANCZOS) \
        .save(os.path.join(OUT, "eyes.png"))
    atlas = Image.new("L", (1024, 512))
    for i, src in enumerate(("T_Hair_1_BaseColor.png", "T_Hair_2_BaseColor.png")):
        g = np.asarray(Image.open(os.path.join(tex, src)).convert("L").resize((512, 512), Image.LANCZOS)).astype(float)
        lo, hi = np.percentile(g, 1), np.percentile(g, 99)
        g = 120 + 135 * np.clip((g - lo) / max(hi - lo, 1), 0, 1)
        atlas.paste(Image.fromarray(g.astype(np.uint8)), (i * 512, 0))
    atlas.convert("RGB").save(os.path.join(OUT, "hair.jpg"), quality=88)


# --------------------------------------------------------------------------- main

def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    pack = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    agents = json.load(open("data/agents.json"))["agents"]
    source = Source(ANIM_SOURCE)
    base_dir = os.path.join(pack, "Base Characters", "Godot - UE")
    hair_dir = os.path.join(pack, "Hairstyles", "Rigged to Head Bone", "glTF (Godot -Unreal)")
    bodies = {}
    skin_uses = {}
    for sex in ("female", "male"):
        g = Gltf(os.path.join(base_dir, "Superhero_%s_FullBody.gltf" % sex.title()))
        skel = Skeleton(g)
        prims = read_prims(g, skel)
        eyes = prims["MI_Eyes"]
        body = prims["MI_Superhero_%s" % sex.title()]
        brows = next(v for k, v in prims.items() if k.startswith("MI_Hair"))
        brow_atlas = 0 if "MI_Hair_1" in prims else 1
        scale = EYE_HEIGHT / eyes.pos[:, 1].mean()
        head = dress(skel, body)[0]
        skin_uses[sex] = (head.uv, head.tris)
        bodies[sex] = (skel, eyes, body, brows, brow_atlas, scale, retarget(source, skel, scale))
        print(sex, "scale %.3f  height %.3f m" % (scale, body.pos[:, 1].max() * scale))

    for a in agents:
        look = a["look"]
        skel, eyes, body, brows, brow_atlas, scale, anim = bodies[look["body"]]
        head_skin, kit, cloth = dress(skel, body)
        headgear(kit, skel, head_skin, eyes, look.get("gear", []), cloth)
        K = kit_arrays(kit, scale)

        hs = head_skin.copy()
        hs.tris = simplify(hs.pos, hs.tris, 0.62, 0.012)
        skin = compact(hs.pos * scale, hs.nrm, hs.uv, None, hs.w, hs.tris)

        et = simplify(eyes.pos, eyes.tris, 0.42, 0.04)
        ey = compact(eyes.pos * scale, eyes.nrm, eyes.uv, None, eyes.w, et)

        hair_meshes = []

        def add_hair(mesh, atlas_index, ratio):
            m = mesh.copy()
            m.uv = m.uv * [0.5, 1.0] + [0.5 * atlas_index, 0.0]
            m.tris = simplify(m.pos, m.tris, ratio, 0.03)
            hair_meshes.append(m)

        add_hair(brows, brow_atlas, 0.3)
        for hname in look.get("hair", []):
            hg = Gltf(os.path.join(hair_dir, hname + ".gltf"))
            prim = read_prims(hg, skel)
            mname, mesh = next(iter(prim.items()))
            atlas_index = 0 if mname.endswith("_1") else 1
            add_hair(mesh, atlas_index, 0.5 if len(mesh.tris) > 2000 else 0.7)
        h = merge(hair_meshes)
        hair = compact(h.pos * scale, h.nrm, h.uv, None, h.w, h.tris)

        surfaces = [("Kit", K), ("Skin", skin), ("Eyes", ey), ("Hair", hair)]
        write_agent(os.path.join(OUT, "agent_%s.glb" % a["id"]), a["id"], skel, anim, surfaces, scale)
        counts = [len(s[1][5]) for s in surfaces]
        print("%-7s %-6s tris %5d  (kit %d, skin %d, eyes %d, hair %d)"
              % (a["id"], look["body"], sum(counts), *counts))

    for sex in ("female", "male"):
        skel, eyes, body, brows, brow_atlas, scale, anim = bodies[sex]
        _head, _kit, cloth = dress(skel, body)
        fp_arms(os.path.join(OUT, "fp_arms_%s.glb" % sex), skel, cloth, scale)
    save_textures(pack, skin_uses)


if __name__ == "__main__":
    main()
