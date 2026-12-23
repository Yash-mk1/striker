#!/usr/bin/env python3
"""New heads for the agents. The first bodies had about 500 lumpy triangles per head with the face painted on from
several sides at once, so eyes and mouths came out two or three times. Here a head is shaped from the outline of the
front and side drawing (HEADS below: read off the drawings, in tile pixels), gets a nose, eye sockets, lips, ears and
hair tufts, and is painted once: the face from the front drawing only, ears and hair from the side, the rest from
the back. The paint goes into a strip under the agent's texture sheet (1024 x 1024 -> 1024 x 1344).
  HEAD_SRC=<agents before this step> HEAD_TILES=<drawings> python3 tools/art/make_heads.py [id ...]
Tiles: <id>_front/right/back.png, 960 px = .36 m, top edge 1 cm above the head (tools/art/head_tiles.py).
"""
import json, os, struct, sys
import cv2
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."); OUT = os.path.join(ROOT, "models/characters/agents")
SRC = os.environ.get("HEAD_SRC", "/tmp/head_src"); TILES = os.environ.get("HEAD_TILES", "/tmp/tiles")
K = .36 / 960; TW, TH = 1024, 320; ST = 1024; NU, NV = 40, 26
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)

# W: half width, F: front without the nose, B: back; all [row, px]. nose: rows of root, tip, base, px of the tip.
HEADS = {
 "major": dict(cut=(75, 570, 600, 752), collar=(250, 545, 690, 700), cx=485, shift=-160, chin=652, W=[27,20,40,90,70,135,110,165,180,190,240,196,300,190,360,180,420,172,480,162,540,147,590,118,625,80,650,35],
   F=[27,500,60,690,110,735,200,743,270,757,330,744,420,744,480,748,510,747,560,740,600,740,635,718,652,690], B=[27,500,60,389,110,319,170,285,250,255,290,250,340,262,400,277,460,307,520,311],
   nose=(300,425,462,783), eye=(342,82), mouth=525, ear=(419,365,80,142,40), jaw=(478,520), neck=(415,105,118), tuft=0),
 "deon": dict(cut=(131, 552, 563, 692), collar=(255, 575, 640, 690), cx=473, shift=-95, chin=655, W=[45,20,60,80,90,130,130,170,180,198,240,205,300,197,340,185,400,172,480,158,540,140,590,106,630,62,652,25],
   F=[45,520,70,670,100,712,150,722,220,718,300,720,340,726,370,712,430,708,520,716,545,718,575,697,610,696,640,675,655,650], B=[45,480,60,370,100,335,150,280,220,243,300,238,360,243,430,273,480,310,520,322],
   nose=(360,490,515,763), eye=(397,82), mouth=548, ear=(441,405,75,140,38), jaw=(489,560), neck=(430,105,105), tuft=30),
 "scout": dict(cut=(83, 575, 456, 690), collar=(290, 590, 640, 690), cx=480, shift=-190, chin=664, W=[65,20,80,85,120,145,180,190,240,208,300,206,340,195,400,177,480,164,540,145,600,109,640,58,662,25],
   F=[65,520,80,640,110,690,160,718,220,720,300,718,340,724,380,713,440,708,510,722,550,726,580,709,620,707,650,680,664,655], B=[65,480,80,389,120,345,180,292,240,255,300,240,360,262,430,297,480,319,530,329],
   nose=(360,480,505,774), eye=(388,88), mouth=555, ear=(438,419,80,140,40), jaw=(480,590), neck=(440,105,105), tuft=34),
 "aria": dict(cut=(190, 655, 459, 755), collar=(205, 650, 610, 780), cx=478, shift=-60, chin=698, W=[64,20,75,85,100,135,150,170,200,184,260,190,320,190,380,186,440,180,500,165,560,147,620,112,660,62,692,25],
   F=[64,444,85,570,120,665,170,710,230,716,300,706,360,712,420,697,470,690,550,691,590,688,625,667,660,667,680,642,698,615], B=[64,440,75,360,90,280,150,228,220,198,300,176,380,183,460,194,520,228,570,273],
   nose=(400,515,540,738), eye=(417,94), mouth=590, ear=(370,419,75,140,34), jaw=(420,590), neck=(380,95,92), tuft=0, bun=1),
 "blaze": dict(cut=(295, 622, 638, 715), collar=(300, 625, 660, 700), cx=447, shift=0, chin=686, W=[27,30,50,115,100,180,160,212,230,235,290,240,350,232,400,212,450,186,500,173,560,144,620,103,660,54,684,25],
   F=[27,560,60,690,100,752,160,787,240,800,330,800,400,783,470,775,575,778,600,781,640,762,665,752,686,715], B=[27,520,40,400,80,330,150,265,220,235,300,228,400,240,470,270,530,300,580,330],
   nose=(430,540,562,828), eye=(455,95), mouth=600, ear=(508,425,80,130,40), jaw=(545,600), neck=(455,110,105), tuft=38),
 "tremor": dict(cx=414, shift=0, chin=634, W=[30,30,50,110,80,155,130,185,190,195,260,190,330,182,400,176,470,168,530,150,580,106,610,68,632,30],
   F=[30,560,45,600,80,682,130,735,200,765,260,768,300,778,340,764,400,758,480,765,510,768,560,761,600,757,634,705], B=[30,480,40,370,80,310,130,280,250,262,330,265,400,285,460,302],
   nose=(320,440,465,812), eye=(340,78), mouth=505, ear=(407,353,75,145,40), jaw=(480,520), neck=(440,135,135), tuft=30, cap=.2, front=(.08, .26), mirror=92, lim=.8, soft=(-.06, .78), brow=130),
}
u_of = lambda t: .5 + (t + .55 * np.sin(t)) / (2 * np.pi); v_of = lambda p: .5 - (p + .175 * np.sin(2 * p)) / np.pi


def inv(f, y, lo, hi):
    x = np.linspace(lo, hi, 4001); g = f(x); return np.interp(y, g, x) if g[-1] > g[0] else np.interp(y, g[::-1], x[::-1])


class Glb:
    T = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; N = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}

    def __init__(s, f):
        b = open(f, "rb").read(); n = struct.unpack("<I", b[12:16])[0]; s.j, s.b, s.new = json.loads(b[20:20 + n]), b[28 + n:], {}

    def acc(s, i):
        a = s.j["accessors"][i]; v = s.j["bufferViews"][a["bufferView"]]; d = np.dtype(s.T[a["componentType"]]); c = s.N[a["type"]]
        return np.ndarray((a["count"], c), d, s.b, v.get("byteOffset", 0) + a.get("byteOffset", 0), (v.get("byteStride", d.itemsize * c), d.itemsize)).copy()

    def save(s, f):
        j = s.j; views, blob = [], b""
        for i, a in enumerate(j["accessors"]):
            x = s.new.get(i); x = s.acc(i) if x is None else x; d = np.dtype(s.T[a["componentType"]])
            if i in s.new and a["type"] == "SCALAR" and a["componentType"] != 5126: a["componentType"], d = 5123, np.dtype("<u2")
            x = x.astype(d); v = {"buffer": 0, "byteOffset": len(blob), "byteLength": x.nbytes}; t = j["bufferViews"][a["bufferView"]].get("target")
            if t: v["target"] = t
            a.pop("byteOffset", None); a["bufferView"] = len(views); a["count"] = len(x); views.append((v)); blob += x.tobytes() + b"\0" * (-x.nbytes % 4)
            if i in s.new and "min" in a: a["min"], a["max"] = x.min(0).astype(float).tolist(), x.max(0).astype(float).tolist()
            s.keep = 1
        j["bufferViews"], j["buffers"] = views, [{"byteLength": len(blob)}]; js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
        open(f, "wb").write(b"glTF" + struct.pack("<III", 2, 28 + len(js) + len(blob), len(js)) + b"JSON" + js + struct.pack("<I", len(blob)) + b"BIN\0" + blob)


def solid(im, er):
    """The drawing with its outline shaved off and the colours carried outwards, so an edge never samples paper."""
    ok = (im[..., 3] > 200).astype(np.uint8); ok = cv2.erode(ok, np.ones((er, er), np.uint8)); rgb = im[..., :3].astype(np.float32); w = ok.astype(np.float32); out = rgb * w[..., None]
    lv = [(out, w)]
    while min(lv[-1][1].shape) > 4: lv.append((cv2.pyrDown(lv[-1][0]), cv2.pyrDown(lv[-1][1])))
    c = lv[-1][0] / np.maximum(lv[-1][1], 1e-3)[..., None]
    for o, ww in lv[-2::-1]:
        c = cv2.resize(c, (ww.shape[1], ww.shape[0])); m = np.clip(ww * 1.0, 0, 1)[..., None]; c = np.where(ww[..., None] > 1e-3, o / np.maximum(ww, 1e-3)[..., None], c) * np.minimum(1, m * 4) + c * (1 - np.minimum(1, m * 4))
    return c


def look(im, x, y): return cv2.remap(im, x.astype(np.float32), y.astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)


def curve(k): a = np.array(k, float).reshape(-1, 2); g = np.arange(0, 960.); return gaussian_filter(np.interp(g, a[:, 0], a[:, 1]), 5)


def shoulders(id, g):
    """Sleeves and jacket are separate shells: raise an arm and a gap opens. A rounded shoulder of the same cloth sits just under them."""
    pr = g.j["meshes"][0]["primitives"][0]; at = pr["attributes"]; get = lambda k: g.new.get(at[k], g.acc(at[k]) if at[k] not in g.new else None)
    A = {k: get(k) for k in at}; I = g.new.get(pr["indices"]); I = (g.acc(pr["indices"]) if I is None else I).reshape(-1, 3); P, UV, J, W = A["POSITION"], A["TEXCOORD_0"], A["JOINTS_0"], A["WEIGHTS_0"]; unitw = 1.0 if W.dtype.kind == "f" else np.iinfo(W.dtype).max
    sk = g.j["skins"][0]; names = [g.j["nodes"][n]["name"] for n in sk["joints"]]; bind = np.linalg.inv(g.acc(sk["inverseBindMatrices"]).astype(float).reshape(-1, 4, 4).transpose(0, 2, 1))
    pic = cv2.blur(cv2.imread(os.path.join(OUT, "agent_%s_%s_col0.jpg" % (id, id))), (9, 9)).astype(np.float32); hh, ww = pic.shape[:2]; add = {k: [] for k in at}; tr = []; n0 = len(P)
    for s in "lr":
        ju, jl, jc = [names.index(n + "_" + s) for n in ("upperarm", "lowerarm", "clavicle")]; S, E = bind[ju][:3, 3], bind[jl][:3, 3]; ax = unit(E - S); wa = np.where(J == ju, W / unitw, 0).sum(1); t = (P - S) @ ax; m = (wa > .6) & (t > .02) & (t < .10); q = P[m] - t[m][:, None] * ax; c = (np.percentile(q, 4, 0) + np.percentile(q, 96, 0)) / 2; r = np.percentile(np.linalg.norm(q - c, axis=1), 35) * .9
        # sleeve points that hung on the torso follow the arm (they trailed behind it as torn flaps)
        L = np.linalg.norm(E - S); dist = np.linalg.norm(P - S - np.outer(t, ax) - (c - S - ((c - S) @ ax) * ax), axis=1); arm = np.isin(J, [i for i, n_ in enumerate(names) if n_.endswith("_" + s) and not n_.startswith(("clav", "thigh", "calf", "foot", "ball"))]); have = np.where(arm, W / unitw, 0).sum(1)
        want = ss(-.01, .055, t) * ss(r * 1.95, r * 1.6, dist) * (t < L + .02) * (np.sign(P[:, 0]) == np.sign(S[0])); fix = np.where((want > have + .02) & (np.arange(len(P)) < n0))[0]
        for i in fix:
            keep = 1 - want[i]; w_ = {}
            for j_, x_ in zip(J[i], W[i] / unitw): w_[int(j_)] = w_.get(int(j_), 0) + (0 if arm[i][list(J[i]).index(j_)] else x_ * keep / max(1 - have[i], 1e-3))
            w_[ju] = w_.get(ju, 0) + want[i]; b_ = sorted(w_.items(), key=lambda q: -q[1])[:J.shape[1]]; tot = sum(x_ for _, x_ in b_); J[i] = 0; W[i] = 0
            for k_, (j_, x_) in enumerate(b_): J[i, k_] = j_; W[i, k_] = x_ / tot * unitw if unitw == 1 else round(x_ / tot * unitw)
            if unitw != 1: W[i, 0] += unitw - W[i].astype(int).sum()
        # neighbours share the bend: averages the weights over the surface round the shoulder, so no single point sticks out
        if s == "l":
            key = {}; same = np.array([key.setdefault(tuple(np.round(x, 4)), len(key)) for x in P]); nk_ = len(key); full = np.zeros((len(P), len(names))); np.add.at(full, (np.arange(len(P))[:, None], J), W / unitw); Fm = np.zeros((nk_, len(names))); cnt_ = np.bincount(same, minlength=nk_); np.add.at(Fm, same, full); Fm /= cnt_[:, None]
            Pm = np.zeros((nk_, 3)); Pm[same] = P; ed = same[np.concatenate([I[:, [0, 1]], I[:, [1, 2]], I[:, [2, 0]]])]; ed = np.unique(np.sort(ed[ed[:, 0] != ed[:, 1]], 1), axis=0); jj = [bind[names.index("upperarm_" + z)][:3, 3] for z in "lr"]; dj = np.minimum(np.linalg.norm(Pm - jj[0], axis=1), np.linalg.norm(Pm - jj[1], axis=1)); k_ = ss(.19, .13, dj)[:, None]
            for _ in range(10):
                acc_ = np.zeros_like(Fm); np.add.at(acc_, ed[:, 0], Fm[ed[:, 1]]); np.add.at(acc_, ed[:, 1], Fm[ed[:, 0]]); deg = np.bincount(ed.ravel(), minlength=nk_)[:, None]; Fm = Fm * (1 - .6 * k_) + acc_ / np.maximum(deg, 1) * .6 * k_ * (deg > 0) + Fm * .6 * k_ * (deg == 0)
            ch = np.where(k_[same, 0] > 0)[0]; new = Fm[same[ch]]; top_ = np.argsort(-new, 1)[:, :J.shape[1]]; val = np.take_along_axis(new, top_, 1); val /= val.sum(1, keepdims=True); J[ch] = top_
            if unitw == 1: W[ch] = val
            else: val = np.floor(val * unitw); val[:, 0] += unitw - val.sum(1); W[ch] = val
        print("   sleeve points moved to the arm:", len(fix))
        lum = pic[np.clip((UV[m][:, 1] * hh).astype(int), 0, hh - 1), np.clip((UV[m][:, 0] * ww).astype(int), 0, ww - 1)].sum(1); uv = UV[m][np.argsort(lum)[int(len(lum) * .4)]]; sx = np.sign(S[0]); inn = np.array([-sx, -.12, 0]); a, b = c + inn * .055, c + ax * .035; d = unit(b - a); u = unit(np.cross(d, [0, 0, 1.])); v = np.cross(d, u); pts, nr, wt = [], [], []
        for k, (al, rad) in enumerate([(-1, 0), (-.72, .7), (0, 1), (1, .98), (1.62, .72), (1.95, 0)]):
            o = a + (b - a) * np.clip(al, 0, 1) + d * r * (min(al, 0) if al < 0 else max(al - 1, 0)) * (1 if al < 0 else 1.0)
            for i in range(9): an = 2 * np.pi * i / 9; e = u * np.cos(an) + v * np.sin(an); pts.append(o + e * r * rad); nr.append(unit(e * max(rad, .05) + d * (min(al, 0) + max(al - 1, 0)))); wt.append(np.clip(al * .8 + .1, 0, 1))
        base = n0 + sum(len(x) for x in add["POSITION"]); f = []
        for k in range(5):
            for i in range(9): i2 = (i + 1) % 9; x0, x1, x2, x3 = k * 9 + i, k * 9 + i2, k * 9 + 9 + i, k * 9 + 9 + i2; f += ([] if k == 0 else [[x0, x2, x1]]) + ([] if k == 4 else [[x1, x2, x3]])
        f = np.array(f); pts, nr, wt = np.array(pts), np.array(nr), np.array(wt); fn = np.cross(pts[f[:, 1]] - pts[f[:, 0]], pts[f[:, 2]] - pts[f[:, 0]]); fl = (fn * nr[f].sum(1)).sum(1) < 0; f[fl] = f[fl][:, ::-1]; tr.append(f + base); n = len(pts)
        jn = np.zeros((n, J.shape[1]), J.dtype); jn[:, 0], jn[:, 1] = ju, jc; wn = np.zeros((n, W.shape[1])); wn[:, 0], wn[:, 1] = wt, 1 - wt
        if unitw != 1: wn = np.round(wn * unitw); wn[:, 0] = unitw - wn[:, 1]
        col = np.zeros((n, 4), A["COLOR_0"].dtype); col[:, 1] = col[:, 3] = 255; tn = np.tile([1, 0, 0, 1], (n, 1)).astype("f4")
        for k_, x in (("POSITION", pts), ("NORMAL", nr), ("TEXCOORD_0", np.tile(uv, (n, 1))), ("TANGENT", tn), ("JOINTS_0", jn), ("WEIGHTS_0", wn), ("COLOR_0", col)): add[k_].append(x)
        print("   shoulder %s r %.3f" % (s, r))
    for k in at: g.new[at[k]] = np.concatenate([A[k]] + add[k])
    g.new[pr["indices"]] = np.concatenate([I] + tr).reshape(-1, 1)


def build(id):
    if id not in HEADS:                                  # hats and hoods keep their heads
        g = Glb(os.path.join(SRC, "agent_%s.glb" % id)); shoulders(id, g); g.save(os.path.join(OUT, "agent_%s.glb" % id)); return
    h = HEADS[id]; g = Glb(os.path.join(SRC, "agent_%s.glb" % id)); pr = g.j["meshes"][0]["primitives"][0]; at = pr["attributes"]
    P, N, UV, J, WT, C, I = [g.acc(at[k]) for k in ("POSITION", "NORMAL", "TEXCOORD_0", "JOINTS_0", "WEIGHTS_0", "COLOR_0")] + [g.acc(pr["indices"]).ravel()]
    names = [g.j["nodes"][n]["name"] for n in g.j["skins"][0]["joints"]]; hd, nk = names.index("Head"), names.index("neck_01"); top = P[:, 1].max() + .01
    W, F, B = curve(h["W"]), curve(h["F"]) , curve(h["B"]); crown = h["W"][0]; chin = h["chin"]; ey, ex = h["eye"]; jx, jy = h["jaw"]; nx, nd, nw = h["neck"]; zc = (F[ey] + B[ey]) / 2 + 12; oy = ey + 25; end = chin + 135
    at_ = lambda a, y: np.interp(y, np.arange(960), a)
    # ---- the surface as a distance from a point inside the head
    uu, vv = np.meshgrid((np.arange(TW) + .5) / TW, (np.arange(TH) + .5) / TH); T, PH = inv(u_of, uu, -np.pi, np.pi), inv(v_of, vv, -np.pi / 2, np.pi / 2)
    t2, p2 = T[::2, ::2], PH[::2, ::2]; D = np.dstack([np.sin(t2) * np.cos(p2), -np.sin(p2), np.cos(t2) * np.cos(p2)])      # y counts rows downwards

    def inside(x, y, z):
        w, f, b = at_(W, y), at_(F, y), at_(B, y); dz = z - zc; d = np.where(dz > 0, f - zc, zc - b); q = np.where(dz > 0, 2.35, 2.05)
        s = (np.abs(x) / np.maximum(w, 1)) ** np.where(dz > 0, 2.5, 2.1) + (np.abs(dz) / np.maximum(d, 1)) ** q < 1
        under = y > jy + (z - jx) * (chin - jy) / (h["F"][-1] - jx); s &= (y > crown) & (y < chin) & ~under
        lean = nx + (y - jy) * -.12; n = ((x / nw) ** 2 + ((z - lean) / nd) ** 2 < 1) & (y > oy) & (y < end); return s | n
    R = np.zeros(t2.shape); r = np.arange(20, 420, 1.5)
    for a in r:
        q = D * a; R = np.where(inside(q[..., 0], q[..., 1] + oy, q[..., 2] + zc), a, R)
    R = gaussian_filter(R, (3.2, 5), mode=("nearest", "wrap")); R = cv2.resize(R.astype(np.float32), (TW, TH), interpolation=cv2.INTER_CUBIC)
    D = np.dstack([np.sin(T) * np.cos(PH), -np.sin(PH), np.cos(T) * np.cos(PH)]); Q = D * R[..., None]; x, y, z = Q[..., 0], Q[..., 1] + oy, Q[..., 2] + zc
    xn = x / np.maximum(at_(W, y), 8); zn = np.where(z > zc, (z - zc) / (at_(F, y) - zc), (z - zc) / (zc - at_(B, y)))
    # ---- features, pushed along z
    face = ss(.35, .7, zn); n0, n1, n2, ntip = h["nose"]; gs = lambda a, s: np.exp(-(a / s) ** 2)
    t = np.clip((y - n0) / (n1 - n0), 0, 1); rise = np.where(y < n1, t ** 1.35, 1 - ss(n1, n2 + 6, y)) * (y > n0); wd = np.interp(y, [n0, n1, n2], [15, 25, 28]); nose = rise * (ntip - F[n1]) * np.exp(-np.abs(x / wd) ** 2.3)
    wing = 9 * (gs(np.abs(x) - 24, 11) * gs(y - n1 - 8, 13)); bridge = 9 * gs(x, 13) * gs(y - (n0 + 14), 26)
    socket = -15 * gs(np.abs(x) - ex * .92, 40) * gs(y - ey - 3, 22) + 5 * gs(np.abs(x) - ex, 24) * gs(y - ey, 13); brow = 7 * gs(np.abs(x) - ex * .8, 48) * gs(y - ey + 34, 14)
    m = h["mouth"]; lips = 6 * gs(x, 38) * (gs(y - m + 9, 8) + gs(y - m - 11, 9)) - 5 * gs(x, 42) * gs(y - m, 4) - 4 * gs(x, 40) * gs(y - m - 30, 11); chn = 6 * gs(x, 34) * gs(y - chin + 32, 20); cheek = 7 * gs(np.abs(x) - ex * 1.12, 34) * gs(y - ey - 62, 34)
    fine = z + face * (nose + wing + bridge + socket + brow + lips + chn + cheek)
    # ---- paint
    art = {}
    for n in ("front", "right", "back"):
        f = os.path.join(TILES, "%s_%s.png" % (id, n)); f = f if os.path.exists(f) else f[:-4] + "_m.png"; im = cv2.imread(f, -1); art[n] = solid(im, 23 if n == "front" else 13)
    p45 = np.radians(48); j45 = int(np.argmin(np.abs(PH[:, 0] - p45))); up = np.clip((PH - p45) / (np.pi / 2 - p45), 0, 1); hi = PH > p45
    ys = np.where(hi, y[j45][None] * (1 - up) + (crown + 34) * up, y); xs = np.where(hi, xn[j45][None] * (1 - up), xn); zs = np.where(hi, zn[j45][None] * (1 - up), zn); zk = np.where(hi, zn[j45][None], zn)
    cap = h.get("cap", .46); squeeze = lambda v: np.where(v > cap - .15, cap - .15 + .15 * (1 - np.exp(-(v - cap + .15) / .15)), v)      # the drawn profile has an eye too: stay behind it
    lim = np.where(y > chin - 6, .8, h.get("lim", .95)); xq = np.abs(xs); xq = np.where(xq > .7, .7 + .24 * (1 - np.exp(-(xq - .7) / .24)), xq); xa = np.sign(xs) * np.minimum(xq, lim) * at_(W, ys)
    if h.get("mirror"): xa = np.where(xa > h["mirror"], -xa, xa)
    za = np.where(zs > 0, zc + np.clip(squeeze(zs), 0, .9) * (at_(F, ys) - zc), zc + np.clip(zs, -.93, 0) * (zc - at_(B, ys)))
    col = {"front": look(art["front"], h["cx"] + xa, ys), "right": look(art["right"], za, ys), "back": look(art["back"], (960 - h["cx"] if id in ("blaze", "tremor") else h["cx"]) - xa, ys)}
    wf = ss(*h.get("front", (.30, .46)), zk); wb = ss(-.5, -.72, zk); paint = col["front"] * wf[..., None] + (col["right"] * (1 - wb[..., None]) + col["back"] * wb[..., None]) * (1 - wf[..., None])
    if "collar" in h:                                   # inside the collar: shirt, not a drawing of the collar
        x0, y0_, x1, y1_ = h["collar"]; line = y0_ + (z - x0) * (y1_ - y0_) / (x1 - x0); shirt = look(art["front"], h["cx"] + np.clip(x / nw, -1, 1) * nw * .5, np.maximum(y, chin + 24)); k_ = ss(line - 5, line + 7, y)[..., None]; paint = paint * (1 - k_) + shirt * k_
    # where the two drawings meet the paint is stretched: streaks become a soft shadow
    f0, f1 = h.get("front", (.30, .46)); pad = np.concatenate([paint[:, -60:], paint, paint[:, :60]], 1).astype(np.float32); soft = cv2.GaussianBlur(pad, (0, 0), sigmaX=12, sigmaY=8)[:, 60:-60]
    m0, m1 = h.get("soft", (f0 - .16, f1 + .24)); soft = cv2.GaussianBlur(pad, (0, 0), sigmaX=16, sigmaY=16)[:, 60:-60] if id == "tremor" else soft; k_ = ss(m0, m0 + .16, zk) * ss(m1, m1 - .16, zk) * ss(ey - h.get("brow", 26), ey - h.get("brow", 26) + 32, y) * ss(chin + 10, chin - 20, y); k_ = (k_ * (.55 if id in ("scout", "major") else .9))[..., None]; paint = paint * (1 - k_) + soft * k_
    # ---- drawn detail as relief
    lum = paint @ np.array([.11, .59, .3], np.float32) / 255; hb = lum - cv2.GaussianBlur(lum, (0, 0), 7); hb = cv2.GaussianBlur(hb, (0, 0), 1.2); hairy = ss(ey - 60, ey - 110, y) + ss(.3, .1, zn) * (y < ey + 60); hairy = np.clip(hairy, 0, 1)
    relief = hb * (1.2 + 5.5 * hairy)                    # px
    rr = np.maximum(R, 20) * np.maximum(np.cos(PH), .12); du = rr * np.abs(np.gradient(T, axis=1)); dv = np.maximum(R, 20) * np.abs(np.gradient(PH, axis=0)); cu = np.clip(-np.gradient(relief, axis=1) / du, -.9, .9); cv_ = np.clip(np.gradient(relief, axis=0) / dv, -.9, .9)
    # ---- mesh
    Z = fine; Yw, Xw, Zw = y, x, Z; surf = np.dstack([Xw, Yw, Zw]).astype(np.float32); surfs = cv2.GaussianBlur(np.concatenate([surf[:, -16:], surf, surf[:, :16]], 1), (0, 0), 3)[:, 16:-16]
    tu = np.gradient(surfs, axis=1); tv = np.gradient(surfs, axis=0); nf = unit(np.cross(tv, tu)); nf[..., 1] *= -1; sgn = np.sign((nf * np.dstack([D[..., 0], -D[..., 1], D[..., 2]])).sum(-1, keepdims=True)); nf = nf * np.where(sgn == 0, 1, sgn)
    gu, gv = np.linspace(0, 1, NU + 1), np.linspace(0, 1, NV + 1); GU, GV = np.meshgrid(gu, gv); smp = lambda a: np.dstack([map_coordinates(np.concatenate([a[..., k]] * 3, 1), [GV * TH - .5, GU * TW - .5 + TW], order=1, mode="nearest") for k in range(a.shape[2])])
    V, VN = smp(surf).reshape(-1, 3), unit(smp(nf).reshape(-1, 3)); VUV = np.stack([GU, GV], -1).reshape(-1, 2); q = np.arange((NU + 1) * (NV + 1)).reshape(NV + 1, NU + 1); a, b, c, d = q[:-1, :-1].ravel(), q[:-1, 1:].ravel(), q[1:, :-1].ravel(), q[1:, 1:].ravel(); tri = np.concatenate([np.stack([a, c, b], 1), np.stack([b, c, d], 1)])
    ok = [len({tuple(np.round(V[i], 2)) for i in f}) == 3 for f in tri]; tri = tri[np.array(ok)]
    vs, ns, uvs, ts = [V], [VN], [VUV], [tri]; cnt = len(V)

    def add(p, n, uv, t_):
        nonlocal cnt; vs.append(p); ns.append(n); uvs.append(uv); ts.append(np.asarray(t_) + cnt); cnt += len(p)
    # ---- ears: a leaf that starts flat at the cheek and stands off towards the back
    ecx, ecy, ew, eh, eo = h["ear"]
    for sx in (-1, 1):
        mk = (np.sign(x) == sx) & (np.abs(zn) < .75); idx = np.argwhere(mk); pz, py_ = z[mk], y[mk]; pts, uvp = [], []; rings = [(0, 1), (.62, 8), (1, 10)]
        for rad, n in rings:
            for k in range(n):
                an = 2 * np.pi * k / n; ez, eyy = rad * np.cos(an), rad * np.sin(an); wv = ew / 2 * (1 - .22 * max(eyy, 0)); zz, yy = ecx + ez * wv, ecy + eyy * eh / 2; i = np.argmin((pz - zz) ** 2 + (py_ - yy) ** 2); r_, c_ = idx[i]
                out = eo * ss(.9, -.8, ez) * (1 if rad == 1 else (.8 if rad else .45)); pts.append([x[r_, c_] + sx * (out + 1), yy, zz - .25 * out]); uvp.append([(c_ + .5) / TW, (r_ + .5) / TH])
        t_ = [[0, 1 + k, 1 + (k + 1) % 8] for k in range(8)]; o8 = lambda k: 1 + k % 8; o10 = lambda k: 9 + k % 10; i_ = k_ = 0
        while i_ < 8 or k_ < 10:
            if k_ < 10 and (i_ >= 8 or (k_ + 1) / 10 <= (i_ + 1) / 8): t_.append([o8(i_), o10(k_), o10(k_ + 1)]); k_ += 1
            else: t_.append([o8(i_), o10(i_ and k_ or k_), o8(i_ + 1)]); i_ += 1
        pts = np.array(pts); nn = np.tile([sx * .9, .1, .25], (len(pts), 1)); ctr = pts[0]; nn[9:] += unit(pts[9:] - ctr) * [1, -1, 1] * .5; add(pts, unit(nn), np.array(uvp), t_)
    # ---- Aria's buns: balls painted from the front and back drawing; the paint sits in rows the neck never shows
    if h.get("bun"):
        bx, by, bz, br = -208, 165, 196, 104; y0 = int(TH * .89); hgt = TH - y0
        for n, k0 in (("front", 0), ("back", 160)):
            gy, gx = np.mgrid[0:hgt, 0:160]; a_, b_ = (gx + .5) / 80 - 1, (gy + .5) / hgt * 2 - 1; q_ = np.minimum(1, .9 / np.maximum(np.hypot(a_, b_), 1e-3)); sg = 1 if n == "front" else -1
            paint[y0:, k0:k0 + 160] = look(art[n], h["cx"] + sg * (bx + 0) + sg * a_ * q_ * br, by + b_ * q_ * br)
        for sx in (-1, 1):
            la, lo = np.meshgrid(np.linspace(-np.pi / 2, np.pi / 2, 8), np.linspace(0, 2 * np.pi, 13)); d_ = np.stack([np.cos(la) * np.sin(lo), np.sin(la), np.cos(la) * np.cos(lo)], -1).reshape(-1, 3); wv = 1 + .05 * np.sin(6 * lo.ravel() + 5 * la.ravel()); pts = d_ * (br * wv)[:, None] * [1, 1.06, 1] + [sx * -bx, by, bz]; pts[:, 1] += 6
            f_ = []
            for i in range(12):
                for j_ in range(7): a_, b_ = i * 8 + j_, (i + 1) * 8 + j_; f_ += [[a_, b_, a_ + 1], [a_ + 1, b_, b_ + 1]]
            f_ = np.array(f_); side = d_[f_][..., 2].mean(1) >= 0
            for sd_, k0 in ((side, 0), (~side, 160)):
                fs = f_[sd_]; us = np.unique(fs); mp = np.zeros(len(d_), int); mp[us] = np.arange(len(us)); uvq = np.stack([(k0 + 80 + d_[us, 0] * (-sx if k0 == 0 else sx) * 74) / TW, (y0 + hgt / 2 + d_[us, 1] * hgt * .45) / TH], 1); add(pts[us], d_[us], uvq, mp[fs])
    # ---- hair tufts: curved spikes that grow out of the drawn hair and take its colour
    rng = np.random.default_rng(len(id) * 7 + 3); done = []; tries = 0
    while len(done) < h["tuft"] and tries < 4000:
        tries += 1; r_, c_ = rng.integers(4, int(TH * .62)), rng.integers(0, TW); yy, zz = y[r_, c_], zn[r_, c_]
        if yy > (ey - 95 if zz > .25 else ey + 25 + 60 * (zz < -.3)) or (abs(zz) < .35 and yy > ey - 55): continue
        p = np.array([x[r_, c_], yy, z[r_, c_]]); dn = np.array([x[r_, c_], 0, (z[r_, c_] - zc)]); 
        if any(np.linalg.norm(p - e) < 40 for e in done): continue
        n_ = nf[r_, c_] * [1, -1, 1]; fl = np.array([dn[0] * .9, 60. + max(0, yy - 150) * .8, dn[2] * .9]); fl = unit(fl - n_ * (fl @ n_)); sd = np.cross(n_, fl); L = rng.uniform(58, 98); w_ = rng.uniform(18, 29); bend = rng.uniform(-.35, .35); done.append(p); lift = rng.uniform(.28, .5)
        c0 = p - n_ * 9; mid = c0 + fl * L * .55 + n_ * L * lift * .75 + sd * bend * L * .2; tip = c0 + fl * L * 1.05 + n_ * L * lift * .95 + sd * bend * L * .55
        ring = lambda o_, s_: [o_ + sd * w_ * s_, o_ + n_ * w_ * .7 * s_, o_ - sd * w_ * s_, o_ - n_ * w_ * .35 * s_]
        pts = np.array(ring(c0, 1) + ring(mid, .72) + [tip]); f_ = [];
        for k in range(4): k2 = (k + 1) % 4; f_ += [[k, k + 4, k2], [k2, k + 4, k2 + 4], [k + 4, 8, k2 + 4]]
        lay = np.array([sd, n_ * .9 + fl * .1, -sd, -n_] * 2 + [fl + n_ * .5]); lay[:8] += n_ * .55; du_ = w_ / du[r_, c_] / TW * .9; dv_ = L / dv[r_, c_] / TH * .5
        b0 = np.array([(c_ + .5) / TW, (r_ + .5) / TH]); uvq = np.array([[du_, 0], [0, 0], [-du_, 0], [0, 0], [du_ * .7, dv_ * .5], [0, dv_ * .5], [-du_ * .7, dv_ * .5], [0, dv_ * .5], [0, dv_]]) + b0; uvq[:, 0] = np.clip(uvq[:, 0], .002, .998); uvq[:, 1] = np.clip(uvq[:, 1], .01, .99); add(pts, unit(lay), uvq, f_)
    V, VN, VUV, tri = np.concatenate(vs), np.concatenate(ns), np.concatenate(uvs), np.concatenate(ts); VN = VN.copy()
    # down-pointing rows -> metres, y up (nf already has y up; ears and tufts were made in rows)
    first = (NU + 1) * (NV + 1); tu0 = first + 2 * 19; VN[tu0:, 1] *= -1
    M = np.stack([V[:, 0] * K + ((h["cx"] - 480) * K if id in ("blaze", "tremor") else 0), top - V[:, 1] * K, (V[:, 2] + h["shift"] - 480) * K], 1)
    tn = np.zeros((len(M), 4), 'f4'); tn[:, 0], tn[:, 2], tn[:, 3] = VN[:, 2], -VN[:, 0], 1; tn[:, :3] = unit(tn[:, :3]); e1, e2 = M[tri[:, 1]] - M[tri[:, 0]], M[tri[:, 2]] - M[tri[:, 0]]; fl_ = (np.cross(e1, e2) * VN[tri].sum(1)).sum(1) < 0; tri[fl_] = tri[fl_][:, ::-1]
    # ---- take the old head out, put the new one in
    unitw = 1.0 if WT.dtype.kind == "f" else np.iinfo(WT.dtype).max; hw = np.where(J == hd, WT / unitw, 0).sum(1); T0 = I.reshape(-1, 3); cen = P[T0].mean(1); gone = (hw[T0] > .5).all(1)
    if "cut" in h:                                       # all of the old head and throat above a line along the top of the collar
        x0, y0_, x1, y1_ = h["cut"]; px_, py_ = cen[:, 2] / K + 480, (top - P[T0][..., 1].min(1)) / K; gone |= ((hw[T0] > .05).any(1) | (np.abs(cen[:, 0]) < .1)) & (py_ < y0_ + (px_ - x0) * (y1_ - y0_) / (x1 - x0))
    T0 = T0[~gone]; use = np.unique(T0); rm = np.full(len(P), -1); rm[use] = np.arange(len(use)); T0 = rm[T0]
    yr = V[:, 1]; nb = ss(chin - 25, chin + 70, yr); nb[first:] = 0; jn = np.zeros((len(V), J.shape[1]), J.dtype); jn[:, 0] = hd; jn[:, 1] = nk; wn = np.zeros((len(V), WT.shape[1])); wn[:, 0] = 1 - nb; wn[:, 1] = nb; wn = wn if unitw == 1 else np.round(wn * unitw); wn[:, 0] = unitw - wn[:, 1]
    scale = ST / (ST + TH); UV2 = UV[use].copy(); UV2[:, 1] *= scale; VUV = VUV.copy(); VUV[:, 1] = scale + VUV[:, 1] * (1 - scale)
    ccol = np.zeros((len(V), 4), C.dtype); ccol[:, 1] = ccol[:, 3] = 255; n = len(use)
    for k, v in (("POSITION", np.concatenate([P[use], M])), ("NORMAL", np.concatenate([N[use], VN])), ("TANGENT", np.concatenate([g.acc(at["TANGENT"])[use], tn])), ("TEXCOORD_0", np.concatenate([UV2, VUV])), ("JOINTS_0", np.concatenate([J[use], jn])), ("WEIGHTS_0", np.concatenate([WT[use], wn])), ("COLOR_0", np.concatenate([C[use], ccol]))): g.new[at[k]] = v
    g.new[pr["indices"]] = np.concatenate([T0, tri + n]).reshape(-1, 1)
    # ---- texture sheets
    nm = "agent_%s_%s" % (id, id); pic = np.clip(paint, 0, 255).astype(np.uint8); old = cv2.imread(os.path.join(SRC, nm + "_col0.jpg")); cv2.imwrite(os.path.join(OUT, nm + "_col0.jpg"), np.vstack([old, pic]), [cv2.IMWRITE_JPEG_QUALITY, 94])
    nn = unit(np.dstack([cu, cv_, np.ones_like(cu)])); old = cv2.imread(os.path.join(SRC, nm + "_nrm1.png")); cv2.imwrite(os.path.join(OUT, nm + "_nrm1.png"), np.vstack([old, ((nn[..., ::-1] * .5 + .5) * 255 + .5).astype(np.uint8)]))
    ao = 1 - .45 * ss(.1, .8, -nf[..., 1]) * ss(chin - 90, chin, y) - .25 * face * gs(np.abs(x) - ex * .9, 34) * gs(y - ey + 6, 16) - .35 * ss(chin + 5, chin + 60, y); ao = np.clip(ao + np.clip(hb, -.12, 0) * 2 * hairy, .3, 1); rough = .56 + .1 * hairy
    hsv = cv2.cvtColor(pic, cv2.COLOR_BGR2HSV).astype(np.float32); glow = np.zeros_like(ao)
    if id == "scout": glow = ss(.4, .56, hsv[..., 1] / 255) * ss(.6, .78, hsv[..., 2] / 255) * ((hsv[..., 0] * 2 > 170) & (hsv[..., 0] * 2 < 215)); glow = cv2.GaussianBlur(glow.astype(np.float32), (0, 0), .8)
    ms = np.dstack([np.zeros_like(ao), rough, ao, 1 - glow]); old = cv2.imread(os.path.join(SRC, "agent_%s_mask.png" % id), -1); cv2.imwrite(os.path.join(OUT, "agent_%s_mask.png" % id), np.vstack([old, (np.clip(ms, 0, 1) * 255 + .5).astype(np.uint8)]))
    shoulders(id, g); g.save(os.path.join(OUT, "agent_%s.glb" % id))
    print("%-7s head %d triangles (%d tufts), body %d -> %d" % (id, len(tri), len(done), len(I) // 3, len(T0) + len(tri)))


if __name__ == "__main__":
    for id in (sys.argv[1].split(",") if len(sys.argv) > 1 else list(HEADS) + ["shifa", "vatic"]): build(id)
