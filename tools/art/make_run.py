#!/usr/bin/env python3
"""The agents' run. One cycle (two steps) made from the path of the feet: strike under a bent knee, push off behind, heel
up, knee drive, with both feet off the ground in between. Hips and chest turn against each other. Legs are solved per
agent, so long and short legs both land on the floor. The arms keep the old swing (hands on a gun are placed by HoldIK).
Replaces the clip "run" in models/characters/agents/agent_*.glb.
  RUN_SRC=<agents with the old run> python3 tools/art/make_run.py
"""
import glob, os, sys
import numpy as np
from scipy.interpolate import CubicSpline
sys.path.insert(0, os.path.dirname(__file__)); from make_heads import Glb, OUT, unit
SRC = os.environ.get("RUN_SRC", "/tmp/head_src"); KEYS = 20; T = .60          # seconds per cycle at 6 m/s (BotCombatant.RUN_ANIM_SPEED)
STANCE = .28; D = np.pi / 180
# phase (0 = this foot lands), forward, height of the ankle above where it stands, pitch of the foot (toes up = +)
FOOT = np.array([[0, .40, .015, 12], [.05, .22, .0, 1], [.14, -.10, .0, 0], [.21, -.35, .035, -18], [.28, -.58, .115, -48], [.38, -.70, .32, -78], [.50, -.42, .47, -72], [.62, .02, .43, -45], [.74, .40, .30, -14], [.86, .55, .16, 8], [.95, .49, .055, 15]])


def wave(col):
    a = np.concatenate([FOOT[:, 0] - 1, FOOT[:, 0], FOOT[:, 0] + 1]); return CubicSpline(a, np.tile(FOOT[:, col], 3))


F, H, A = wave(1), wave(2), wave(3)
def rot(ax, a): c, s = np.cos(a), np.sin(a); return {"x": np.array([[1, 0, 0], [0, c, -s], [0, s, c]]), "y": np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]]), "z": np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])}[ax]
def frame(d, pole): d = unit(d); p = unit(pole - d * (pole @ d)); return np.stack([d, p, np.cross(d, p)], 1)


def q_of(m):
    w = np.sqrt(max(1 + m[0, 0] + m[1, 1] + m[2, 2], 0)) / 2
    if w > .1: return np.array([(m[2, 1] - m[1, 2]) / (4 * w), (m[0, 2] - m[2, 0]) / (4 * w), (m[1, 0] - m[0, 1]) / (4 * w), w])
    v, e = np.linalg.eigh(np.array([[m[0, 0] - m[1, 1] - m[2, 2], 0, 0, 0], [m[0, 1] + m[1, 0], m[1, 1] - m[0, 0] - m[2, 2], 0, 0], [m[0, 2] + m[2, 0], m[1, 2] + m[2, 1], m[2, 2] - m[0, 0] - m[1, 1], 0], [m[2, 1] - m[1, 2], m[0, 2] - m[2, 0], m[1, 0] - m[0, 1], m.trace()]]) / 3, UPLO="L"); return e[:, -1]


def m_of(q): x, y, z, w = q / np.linalg.norm(q); return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)], [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def run(path):
    g = Glb(path); s = Glb(os.path.join(SRC, os.path.basename(path))); j = g.j; nodes = j["nodes"]; sk = j["skins"][0]; joints = sk["joints"]; name = {n: nodes[n]["name"] for n in joints}; idx = {v: k for k, v in name.items()}
    par = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}; bind = np.linalg.inv(g.acc(sk["inverseBindMatrices"]).astype(float).reshape(-1, 4, 4).transpose(0, 2, 1)); B = {n: bind[i] for i, n in enumerate(joints)}
    old = next(a for a in s.j["animations"] if a["name"] == "run"); snode = {n["name"]: i for i, n in enumerate(s.j["nodes"])}; tr = {}
    for c in old["channels"]:
        k = old["samplers"][c["sampler"]]; tr[(s.j["nodes"][c["target"]["node"]].get("name"), c["target"]["path"])] = (s.acc(k["input"]).ravel(), s.acc(k["output"]).astype(float))
    olen = max(t[-1] for t, _ in tr.values())
    P = lambda n: B[idx[n]][:3, 3]; legs = {x: dict(hip=P("thigh_" + x), knee=P("calf_" + x), ank=P("foot_" + x)) for x in "lr"}; l1, l2 = [np.linalg.norm(legs["l"][a] - legs["l"][b]) for a, b in (("hip", "knee"), ("knee", "ank"))]; k = (l1 + l2) / .83; stand = legs["l"]["ank"][1]
    order = []; todo = [n for n in joints if par.get(n) not in name]
    while todo: n = todo.pop(0); order.append(n); todo += [c for c in nodes[n].get("children", []) if c in name]
    q_rest = {n: np.array(nodes[n].get("rotation", [0, 0, 0, 1]), float) for n in joints}; loc_t = {}
    for n in joints: loc_t[n] = (np.linalg.inv(B[par[n]]) @ B[n])[:3, 3] if par.get(n) in name else B[n][:3, 3]
    out = {n: [] for n in joints}; pel = []; reach = 0
    for i in range(KEYS + 1):
        ph = (i % KEYS) / KEYS; w = 2 * np.pi * ph; G = {}; two = np.cos(4 * np.pi * (ph - .13))          # +1 in the middle of each stance
        drop = np.array([.012 * np.sin(w + .3), -.052 - .034 * two, -.02]) * k; yaw = -9 * D * np.cos(w - .2); roll = 3.5 * D * np.sin(w + .4); Rp = rot("y", yaw) @ rot("z", roll) @ rot("x", 9 * D)
        for n in order:
            nm = name[n]; p = par.get(n); R0 = B[n][:3, :3]
            if p not in name: base = np.eye(4); base[:3, :3] = R0; base[:3, 3] = B[n][:3, 3]
            else: base = G[p] @ np.vstack([np.hstack([np.eye(3), loc_t[n][:, None]]), [0, 0, 0, 1]])
            M = base.copy()
            if nm == "pelvis": M[:3, 3] = B[n][:3, 3] + drop; M[:3, :3] = Rp @ R0
            elif nm.startswith("spine_0"):
                f = int(nm[-1]) / 3; M[:3, :3] = rot("y", yaw * (1 - f) - 10 * D * -np.cos(w - .2) * f) @ rot("z", roll * (1 - f)) @ rot("x", (9 + 3 * f) * D) @ R0
            elif nm == "neck_01": M[:3, :3] = rot("y", 3 * D * np.cos(w)) @ rot("x", 4 * D) @ R0
            elif nm == "Head": M[:3, :3] = rot("x", 1 * D) @ R0
            elif nm.startswith("thigh_"):
                x = nm[-1]; q = (ph + (0 if x == "r" else .5)) % 1; hip = M[:3, 3]; sx = np.sign(legs[x]["hip"][0]); tgt = np.array([sx * .062 * k + drop[0] * .5, stand + .016 + float(H(q)) * k, legs[x]["hip"][2] + float(F(q)) * k]); d = tgt - hip; L = np.linalg.norm(d); lim = (l1 + l2) * .985; reach = max(reach, L / (l1 + l2))
                if L > lim: d *= lim / L; L = lim
                u = unit(d); pole = unit(np.array([sx * .10, 0, 1.0])); pole = unit(pole - u * (pole @ u)); al = (l1 * l1 - l2 * l2 + L * L) / (2 * L); kn = hip + u * al + pole * np.sqrt(max(l1 * l1 - al * al, 0)); leg = legs[x]; fw = np.array([0, 0, 1.])
                M[:3, :3] = frame(kn - hip, pole) @ frame(leg["knee"] - leg["hip"], fw).T @ R0; G["calf_" + x] = frame(hip + d - kn, pole) @ frame(leg["ank"] - leg["knee"], fw).T; G["ph_" + x] = q
            elif nm.startswith("calf_"): M[:3, :3] = G["calf_" + nm[-1]] @ R0
            elif nm.startswith("foot_"): M[:3, :3] = rot("x", -float(A(G["ph_" + nm[-1]])) * D) @ R0
            elif nm.startswith("ball_"): q = G["ph_" + nm[-1]]; M[:3, :3] = rot("x", -(float(A(q)) + 34 * np.exp(-((q - .25) / .07) ** 2)) * D) @ R0
            elif (nm, "rotation") in tr and p in name:       # arms and fingers: the old swing
                t_, v = tr[(nm, "rotation")]; tt = ((ph + .40) % 1) * olen; a = min(np.searchsorted(t_, tt, "right") - 1, len(t_) - 2) if len(t_) > 1 else 0; r = v[a] if len(t_) < 2 else (lambda f, x_, y_: x_ * (1 - f) + (y_ if x_ @ y_ > 0 else -y_) * f)(np.clip((tt - t_[a]) / max(t_[a + 1] - t_[a], 1e-6), 0, 1), v[a], v[a + 1]); M[:3, :3] = G[p][:3, :3] @ m_of(r)
            G[n] = M; lr = (np.linalg.inv(G[p][:3, :3]) if p in name else np.eye(3)) @ M[:3, :3]; q = q_of(lr); out[n].append(q if not out[n] or q @ out[n][-1] > 0 else -q)
            if nm == "pelvis": pel.append((np.linalg.inv(G[p]) @ np.append(M[:3, 3], 1))[:3] if p in name else M[:3, 3])
    an = next(a for a in j["animations"] if a["name"] == "run")

    def add(arr, typ, view):
        j["accessors"].append({"bufferView": view, "componentType": 5126, "count": len(arr), "type": typ, "min": [0], "max": [0]}); g.new[len(j["accessors"]) - 1] = np.asarray(arr, "f4"); return len(j["accessors"]) - 1
    v0 = j["accessors"][an["samplers"][0]["output"]]["bufferView"]; times = add((np.arange(KEYS + 1) / KEYS * T)[:, None], "SCALAR", v0); keep = []
    for c in an["channels"]:
        n = c["target"]["node"]; k_ = an["samplers"][c["sampler"]]; pth = c["target"]["path"]
        if n not in name: continue
        if pth == "rotation": k_["input"], k_["output"] = times, add(out[n], "VEC4", v0)
        elif pth == "translation" and name[n] == "pelvis": k_["input"], k_["output"] = times, add(pel, "VEC3", v0)
        else: v = g.acc(k_["output"])[:1]; k_["input"], k_["output"] = times, add(np.repeat(v, KEYS + 1, 0), {3: "VEC3", 4: "VEC4"}[v.shape[1]], v0)
        k_["interpolation"] = "LINEAR"
    g.floats = True; g.save(path); print(os.path.basename(path), "legs %.2f + %.2f, longest reach %.2f" % (l1, l2, reach))


if __name__ == "__main__":
    for f in sorted(glob.glob(os.path.join(OUT, "agent_*.glb"))): run(f)
