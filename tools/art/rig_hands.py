"""Puts the arm joints of the agent bodies inside their arms, and ties hands and fingers to their own bones.
The bodies came with elbow, wrist and finger joints up to 10 cm away from the mesh and almost no finger weights,
so hands never sat on what they held. This finds shoulder, elbow, wrist and fingertips in the mesh, moves the joints there (rest pose, bind pose and
the constant offsets in the animations) and writes new weights by position along the arm. Everything is edited in place.
  RIG_SRC=/tmp/rig_src python3 tools/art/rig_hands.py        (numpy; RIG_SRC = the agent_*.glb before this step)
"""
import glob, json, os, struct
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."); SRC = os.environ.get("RIG_SRC", "/tmp/rig_src"); OUT = os.path.join(ROOT, "models/characters/agents")
T = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}; NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
FINGER = {"index": .30, "middle": .10, "ring": -.10, "pinky": -.29}       # across the hand, in hand lengths / 2
ss = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1)); unit = lambda v: v / np.linalg.norm(v)


class Glb:
    def __init__(s, f):
        b = bytearray(open(f, "rb").read()); n = struct.unpack("<I", b[12:16])[0]; s.head, s.j, s.b, s.o = n, json.loads(b[20:20 + n]), b, 28 + n

    def view(s, i):
        a = s.j["accessors"][i]; v = s.j["bufferViews"][a["bufferView"]]; d = np.dtype(T[a["componentType"]]); c = NC[a["type"]]; o = s.o + v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.ndarray((a["count"], c), d, s.b, o, (v.get("byteStride", d.itemsize * c), d.itemsize)), a

    def save(s, f):
        js = json.dumps(s.j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4); rest = bytes(s.b[20 + s.head:])
        open(f, "wb").write(b"glTF" + struct.pack("<II", 2, 20 + len(js) + len(rest)) + struct.pack("<I", len(js)) + b"JSON" + js + rest)


def quat(q): x, y, z, w = q; return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def rig(name):
    g = Glb(os.path.join(SRC, "agent_%s.glb" % name)); j = g.j; sk = j["skins"][0]; nodes = j["nodes"]; names = [nodes[n]["name"] for n in sk["joints"]]; ix = {n: i for i, n in enumerate(names)}
    ibm, _ = g.view(sk["inverseBindMatrices"]); bind = np.linalg.inv(ibm.astype(float).reshape(-1, 4, 4).transpose(0, 2, 1)); pr = j["meshes"][0]["primitives"][0]["attributes"]
    P = g.view(pr["POSITION"])[0].astype(float); Jv, _ = g.view(pr["JOINTS_0"]); Wv, wa = g.view(pr["WEIGHTS_0"]); unitw = 1.0 if wa["componentType"] == 5126 else float(np.iinfo(T[wa["componentType"]]).max)
    J, W = Jv.astype(int), Wv.astype(float) / unitw; full = np.zeros((len(P), len(names))); np.add.at(full, (np.arange(len(P))[:, None], J), W); new = {}
    for s, sx in (("r", -1), ("l", 1)):
        fb = [n for n in names if n.endswith("_" + s) and n.split("_")[0] in ("index", "middle", "ring", "pinky", "thumb")]; arm = ["upperarm_" + s, "lowerarm_" + s, "hand_" + s] + fb; ai = [ix[n] for n in arm]
        S = bind[ix["upperarm_" + s]][:3, 3].copy(); H0 = bind[ix["hand_" + s]][:3, 3]; aw = full[:, ai].sum(1); mine = (aw > .45) & (P[:, 0] * sx > 0); core0 = mine.copy()
        if name == "shifa": mine |= (P[:, 0] * sx > .27) & (P[:, 1] > 1.12) & (P[:, 1] < 1.5)      # sleeve ends that hung in the air
        d = unit(H0 - S); Q = P[core0]
        for _ in range(4):                                       # arm direction from the mesh itself
            t = (Q - S) @ d; tip = Q[t > np.percentile(t, 98.5)].mean(0); d = unit(tip - S)
        L = ((Q - S) @ d).max(); core = lambda a, w=.022: Q[np.abs((Q - S) @ d - a * L) < w]
        mid = lambda p: (p.min(0) + p.max(0)) / 2
        S[2] = .5 * S[2] + .5 * mid(core(.2))[2]; El, Wr = mid(core(.43)), mid(core(.76, .016))
        if name == "shifa": El = S + (Wr - S) * .56; El[1] -= .004              # long sleeves hang under the elbow
        hl = np.linalg.norm(tip - Wr); fd = unit(tip - Wr); hv = Q[((Q - Wr) @ fd > .1 * hl)]
        bones = lambda n: bind[ix[n + "_" + s]][:3, 3]; a, b = bones("index_01") - H0, bones("pinky_01") - H0; nb = np.cross(a, b) if s == "r" else np.cross(b, a); lb = bones("index_01") - bones("pinky_01")
        c = hv - hv.mean(0); c -= np.outer(c @ fd, fd); _, _, v = np.linalg.svd(c, full_matrices=False); lat = v[0] - fd * (v[0] @ fd); lat = unit(lat); flat = np.ptp(c @ v[0]) / max(np.ptp(c @ v[1]), 1e-6)
        if name == "tremor" or flat < 1.15: lat = unit(lb - fd * (lb @ fd))      # a round fist says nothing: trust the skeleton
        if lat @ lb < 0: lat = -lat
        pos = {"upperarm_" + s: S, "lowerarm_" + s: El, "hand_" + s: Wr}; half = hl / 2; pn = np.cross(fd, lat); pn = pn if pn @ nb > 0 else -pn
        for n, off in FINGER.items():
            for k, a in ((1, .50), (2, .70), (3, .85)): pos["%s_0%d_%s" % (n, k, s)] = Wr + fd * hl * a + lat * off * half
        for k, (a, o) in ((1, (.14, .26)), (2, (.34, .46)), (3, (.50, .52))): pos["thumb_0%d_%s" % (k, s)] = Wr + fd * hl * a + lat * o * half + pn * .012
        new.update(pos); print("%-7s %s arm %.2f  hand %.3f  flat %.2f  moved elbow %.3f wrist %.3f  palm.bone %.2f lat.bone %.2f" % (name, s, L, hl, flat, np.linalg.norm(El - bones("lowerarm")), np.linalg.norm(Wr - H0), pn @ unit(nb), lat @ unit(lb)))
        # weights along the arm
        a1, a2 = unit(El - S), unit(Wr - El); fe = ss(-.045, .045, (P - El) @ unit(a1 + a2)); fw = ss(-.022, .018, (P - Wr) @ unit(a2 + fd)); far = (((P - S) @ d > .70 * L) & mine) | (mine & ~core0)
        q = P - Wr; al, la = (q @ fd) / hl, (q @ lat) / half; w = np.zeros((len(P), len(names))); I = lambda n: ix[n + "_" + s]
        f1, f2, f3 = ss(.45, .55, al), ss(.66, .74, al), ss(.82, .88, al); f1 = f1 * (name != "tremor"); fing = np.array(list(FINGER)); near = np.abs(la[:, None] - np.array(list(FINGER.values()))[None]).argmin(1)
        w[:, I("upperarm")] = 1 - fe; w[:, I("lowerarm")] = fe * (1 - fw); h = fe * fw; w[:, I("hand")] = h * (1 - f1)
        for k, n in enumerate(fing):
            m = near == k; w[m, I(n + "_01")] = (h * f1 * (1 - f2))[m]; w[m, I(n + "_02")] = (h * f1 * f2 * (1 - f3))[m]; w[m, I(n + "_03")] = (h * f1 * f2 * f3)[m]
        th = h * ss(.20, .30, (q @ pn) / hl) * ss(.12, .22, al) * (name != "tremor"); w[:, ai] *= np.where(h > .5, 1 - th, 1)[:, None]; w[:, I("thumb_02")] += np.where(h > .5, th, 0)     # the thumb stands off the palm
        keep = full.copy(); keep[:, ai] = 0; body = keep.sum(1); body[far] = 0; keep[far] = 0
        full[mine] = (keep + w * (1 - body)[:, None])[mine]
    top = np.argsort(-full, 1)[:, :Jv.shape[1]]; val = np.take_along_axis(full, top, 1); val[val < .01] = 0; val /= val.sum(1, keepdims=True); top[val == 0] = 0; Jv[:] = top
    if unitw == 1.0: Wv[:] = val
    else:
        r = np.round(val * unitw); r[:, 0] += unitw - r.sum(1); Wv[:] = r
    # joints: same directions, new places
    parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}; nid = {nodes[n]["name"]: n for n in sk["joints"]}; delta = {}; bind2 = bind.copy()
    for n, p in new.items(): bind2[ix[n]][:3, 3] = p
    for n in names:
        pn_ = nodes[parent[nid[n]]]["name"]
        if n in new or pn_ in new:
            loc = np.linalg.inv(bind2[ix[pn_]]) @ bind2[ix[n]]; old = np.array(nodes[nid[n]].get("translation", [0, 0, 0])); nodes[nid[n]]["translation"] = loc[:3, 3].tolist(); delta[nid[n]] = loc[:3, 3] - old
    ibm[:] = np.linalg.inv(bind2).transpose(0, 2, 1).reshape(-1, 16); done = set()
    for an in j["animations"]:
        for ch in an["channels"]:
            t = ch["target"]
            if t["path"] == "translation" and t["node"] in delta:
                o = an["samplers"][ch["sampler"]]["output"]; assert o not in done; done.add(o); v, a = g.view(o); assert np.ptp(v, 0).max() < .02, (nodes[t["node"]]["name"], np.ptp(v, 0)); v[:] = v + delta[t["node"]].astype("f4")
                if "min" in a: a["min"] = v.min(0).astype(float).tolist(); a["max"] = v.max(0).astype(float).tolist()
    g.save(os.path.join(OUT, "agent_%s.glb" % name))


for f in sorted(glob.glob(os.path.join(SRC, "agent_*.glb"))): rig(os.path.basename(f)[6:-4])
