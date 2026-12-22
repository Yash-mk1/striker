#!/usr/bin/env python3
"""Second pass over the painted agent models. For every models/characters/agents/agent_<id>.glb:
  * cleans the paint (<id>_col0.jpg): the blurry light patches painted into dark clothes are evened out, fine
    folds and seams are kept and sharpened. Real shine now comes from the shader.
  * bakes agent_<id>_mask.png: R ambient occlusion, G roughness, B team band on both upper arms, A = 1 - glow
  * slims the .glb: the loose arm-band geometry and the embedded pictures go (they live beside it), and every
    vertex gets a colour: R = how freely the cloth hangs there (coat tails, hat brims), G = 1
shaders/agent_body.gdshader puts it together. It needs the full .glb files with the paint inside (as they were
before this pass, in git history); point AGENT_SRC at a folder holding them.
  python3 tools/art/make_agent_maps.py [id ...]
"""
import io, json, os, struct, subprocess, sys
import cv2
import numpy as np

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
AG = os.path.join(ROOT, "models/characters/agents")
SRC = os.environ.get("AGENT_SRC", "/tmp/agent_src")
IDS = ["aria", "blaze", "major", "vatic", "scout", "tremor", "shifa", "deon"]
S = 1024
CT = {5126: ("f4", 4), 5123: ("u2", 2), 5121: ("u1", 1), 5125: ("u4", 4)}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(s, path):
        b = open(path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        s.j = json.loads(b[20:20 + n]); s.b = b[28 + n:]

    def view(s, i):
        v = s.j["bufferViews"][i]; o = v.get("byteOffset", 0); return s.b[o:o + v["byteLength"]]

    def acc(s, i):
        a = s.j["accessors"][i]; t, sz = CT[a["componentType"]]; k = NC[a["type"]]; v = s.j["bufferViews"][a["bufferView"]]
        raw = s.view(a["bufferView"])[a.get("byteOffset", 0):]; st = v.get("byteStride", 0)
        if st and st != sz * k:
            return np.stack([np.frombuffer(raw, "<" + t, k, q * st) for q in range(a["count"])])
        return np.frombuffer(raw, "<" + t, a["count"] * k).reshape(-1, k)

    def save(s, path, extra):
        """Writes only what the accessors still use, plus `extra` = [(primitive, name, array)] as new attributes."""
        j = s.j; used = set()
        for m in j["meshes"]:
            for p in m["primitives"]:
                used |= set(p["attributes"].values()) | {p["indices"]}
        for a in j.get("animations", []):
            for q in a["samplers"]: used |= {q["input"], q["output"]}
        for k in j.get("skins", []): used.add(k["inverseBindMatrices"])
        remap, acc, views, blob = {}, [], [], b""
        for i in sorted(used):
            a = dict(j["accessors"][i]); d = s.acc(i).tobytes(); v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(d)}
            t = j["bufferViews"][j["accessors"][i]["bufferView"]].get("target")
            if t: v["target"] = t
            a.pop("byteOffset", None); a["bufferView"] = len(views); views.append(v); blob += d + b"\0" * (-len(d) % 4)
            remap[i] = len(acc); acc.append(a)
        for m in j["meshes"]:
            for p in m["primitives"]:
                p["attributes"] = {k: remap[x] for k, x in p["attributes"].items()}; p["indices"] = remap[p["indices"]]
        for a in j.get("animations", []):
            for q in a["samplers"]: q["input"], q["output"] = remap[q["input"]], remap[q["output"]]
        for k in j.get("skins", []): k["inverseBindMatrices"] = remap[k["inverseBindMatrices"]]
        for p, name, arr in extra:
            d = arr.astype("<u1").tobytes(); views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(d), "target": 34962})
            p["attributes"][name] = len(acc); acc.append({"bufferView": len(views) - 1, "componentType": 5121, "normalized": True, "count": len(arr), "type": "VEC4"}); blob += d + b"\0" * (-len(d) % 4)
        j["accessors"], j["bufferViews"], j["buffers"] = acc, views, [{"byteLength": len(blob)}]
        for k in ("images", "textures", "samplers"): j.pop(k, None)
        js = json.dumps(j, separators=(",", ":")).encode(); js += b" " * (-len(js) % 4)
        open(path, "wb").write(struct.pack("<III", 0x46546C67, 2, 28 + len(js) + len(blob)) + struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(blob), 0x004E4942) + blob)


def sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def fill(img, ok, n=24):
    """Carries colours past the island edges, so filtering never picks up background."""
    img = img.astype(np.float32).copy(); w = ok.astype(np.float32)
    for _ in range(n):
        a = cv2.blur(img * (w[..., None] if img.ndim == 3 else w), (3, 3)); c = cv2.blur(w, (3, 3))
        m = (w == 0) & (c > 1e-4); img[m] = a[m] / (c[m][:, None] if img.ndim == 3 else c[m]); w[m] = 1
    return img


def masked_blur(a, ok, s):
    w = cv2.GaussianBlur(ok.astype(np.float32), (0, 0), s) + 1e-4
    return cv2.GaussianBlur(a * (ok[..., None] if a.ndim == 3 else ok), (0, 0), s) / (w[..., None] if a.ndim == 3 else w)


class Body3D:
    """Smooths over the body's surface instead of over the texture sheet, where unrelated scraps lie side by side."""
    def __init__(s, P, ok):
        s.ok, s.c = ok, .012; q = P[ok]; s.lo = q.min(0) - .3; s.n = np.ceil((q.max(0) + .3 - s.lo) / s.c).astype(int)
        s.f = (q - s.lo) / s.c - .5; i = np.floor(s.f).astype(int); s.t = s.f - i
        s.i = [np.ravel_multi_index(tuple((i + d).T), s.n) for d in np.ndindex(2, 2, 2)]
        s.w = [np.prod(np.where(np.array(d), s.t, 1 - s.t), 1) for d in np.ndindex(2, 2, 2)]
        s.cnt = {}

    def grid(s, v, sig):
        from scipy.ndimage import gaussian_filter
        g = sum(np.bincount(i, w * v, minlength=int(np.prod(s.n))) for i, w in zip(s.i, s.w)); return gaussian_filter(g.reshape(s.n).astype(np.float32), sig / s.c, truncate=2.5).ravel()

    def __call__(s, a, sig):
        if a.ndim == 3: return np.dstack([s(a[..., k], sig) for k in range(a.shape[2])])
        if sig not in s.cnt: s.cnt[sig] = s.grid(np.ones(len(s.t)), sig)
        g = s.grid(a[s.ok], sig) / np.maximum(s.cnt[sig], 1e-6); o = np.zeros(a.shape, np.float32); o[s.ok] = sum(g[i] * w for i, w in zip(s.i, s.w)); return o


def seg_dist(p, a, b):
    ab = b - a; t = np.clip(((p - a) @ ab) / (ab @ ab), 0, 1); return np.linalg.norm(p - a - t[..., None] * ab, axis=-1), t


def run(id):
    src = os.path.join(SRC, "agent_%s.glb" % id)
    g = Glb(src); prims = g.j["meshes"][0]["primitives"]; body, band = prims[0], prims[1]
    pos = g.acc(body["attributes"]["POSITION"]); nrm = g.acc(body["attributes"]["NORMAL"]); uv = g.acc(body["attributes"]["TEXCOORD_0"]); idx = g.acc(body["indices"]).ravel()
    img = next(i for i in g.j["images"] if i["mimeType"] == "image/jpeg")
    paint = cv2.imdecode(np.frombuffer(g.view(img["bufferView"]), np.uint8), 1)[..., ::-1].astype(np.float32) / 255
    # --- bake
    rec = np.concatenate([pos[idx].reshape(-1, 9), nrm[idx].reshape(-1, 9), uv[idx].reshape(-1, 6), np.zeros((len(idx) // 3, 1))], 1).astype("<f4")
    rec.tofile("/tmp/agent_tris.bin")
    subprocess.check_call(["/tmp/bake_agent", "/tmp/agent_tris.bin", "/tmp/agent_out.bin", str(S), "160"])
    o = np.fromfile("/tmp/agent_out.bin", "<f4").reshape(S, S, 6); ok = o[..., 4] > 0; P = o[..., 1:4]; ao = o[..., 0]
    # --- bones in bind pose
    ibm = g.acc(g.j["skins"][0]["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    names = [g.j["nodes"][n]["name"] for n in g.j["skins"][0]["joints"]]
    J = {n: np.linalg.inv(m)[:3, 3] for n, m in zip(names, ibm)}
    # --- team band: where the old loose band sat along each upper arm
    bp = g.acc(band["attributes"]["POSITION"]); team = np.zeros((S, S), np.float32)
    for s in "lr":
        a, b = J["upperarm_" + s], J["lowerarm_" + s]; near = bp[np.sign(bp[:, 0]) == np.sign(b[0])]
        _, tb = seg_dist(near, a, b); mid = float(np.clip((tb.min() + tb.max()) / 2, .4, .62)); L = np.linalg.norm(b - a); half = .036 / L
        d, t = seg_dist(P, a, b); on = sstep(half + .012, half, np.abs(t - mid)) * (d < .2) * (np.abs(P[..., 0]) > min(abs(a[0]), abs(b[0])) * .9)
        team = np.maximum(team, on)
        print("  ", s, "band at %.2f of the upper arm, %d texels" % (mid, (on > .5).sum()))
    # --- paint: even out blurry light in dark clothes, keep and sharpen the drawing
    head = sstep(J["Head"][1] - .06, J["Head"][1] - .02, P[..., 1])
    lum = paint @ np.array([.3, .59, .11], np.float32); mx, mn = paint.max(-1), paint.min(-1); sat = (mx - mn) / np.maximum(mx, .04)
    soft = Body3D(P, ok)
    base = soft(lum, .02); wide = soft(lum, .09)
    chroma = soft(sat * mx, .012)
    dark = sstep(.36, .2, base) * sstep(.26, .12, chroma) * (1 - head)
    flat = np.where(base > wide, wide + (base - wide) * .25, base * .55 + wide * .45)
    fine = lum - base
    want = np.clip(flat + fine * np.where(fine > 0, .75, 1.15), .012, 1)
    grey = soft(paint, .09); grey = grey / np.maximum(grey @ np.array([.3, .59, .11]), .02)[..., None]
    tint = .45 * paint / np.maximum(lum, .02)[..., None] + .55 * grey
    clean = np.clip(tint * want[..., None], 0, 1)
    out = paint * (1 - dark[..., None]) + clean * dark[..., None]
    sharp = out - masked_blur(out, ok, 1.3)
    out = np.clip(out + sharp * (.55 + .25 * head[..., None]), 0, 1)
    # --- roughness: skin, hair, bright metal, leather and plastic, cloth
    hue = cv2.cvtColor((paint * 255).astype(np.uint8), cv2.COLOR_RGB2HSV)[..., 0].astype(np.float32) * 2
    skin = sstep(.22, .34, lum) * sstep(.2, .3, sat) * sstep(.72, .6, sat) * ((hue < 36) | (hue > 345)) * np.maximum(head, sstep(.75, .95, np.abs(P[..., 0]) / max(abs(J["hand_l"][0]), .1)) * .9)
    detail = masked_blur(np.abs(lum - masked_blur(lum, ok, 2)), ok, 4)
    metal = sstep(.42, .6, lum) * sstep(.2, .1, sat) * (1 - head)
    leather = sstep(.26, .12, soft(lum, .012)) * sstep(.3, .18, chroma)
    rough = .86 - .3 * leather - .26 * skin - .42 * metal + .25 * np.clip(detail * 6, 0, .4)
    rough = np.clip(masked_blur(rough, ok, 1.5), .3, .95)
    # --- glow: vivid light spots that stand well clear of what is round them (visors, lava seams, suit lights)
    vivid = sstep(.62, .8, sat) * sstep(.55, .75, mx) * sstep(.1, .24, mx - soft(mx, .05)) * (1 - skin)
    glow = masked_blur(vivid, ok, .8)
    lo, hi = {"aria": (185, 225), "vatic": (65, 130), "tremor": (22, 52), "scout": (170, 215)}.get(id, (1, 0))      # what is really a lamp
    lo_s, lo_v = {"aria": (.42, .6), "vatic": (.55, .4), "scout": (.4, .6), "tremor": (.76, .8)}.get(id, (9, 9))
    glow = np.maximum(glow, sstep(lo_s, lo_s + .16, sat) * sstep(lo_v, lo_v + .18, mx))
    glow = glow * ((hue > lo) & (hue < hi))
    mask = np.dstack([ao, rough, team, 1 - glow])
    out, mask = fill(out, ok), fill(mask, ok)
    nm = "agent_%s_%s" % (id, id)
    cv2.imwrite(os.path.join(AG, nm + "_col0.jpg"), (np.clip(out, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 93])
    m8 = (np.clip(mask, 0, 1) * 255 + .5).astype(np.uint8); cv2.imwrite(os.path.join(AG, "agent_%s_mask.png" % id), m8[..., [2, 1, 0, 3]])
    # --- hanging cloth: skirts of coats that stand away from the legs, wide brims
    leg = np.minimum.reduce([seg_dist(pos, J["thigh_" + s], J["calf_" + s])[0] for s in "lr"] + [seg_dist(pos, J["calf_" + s], J["foot_" + s])[0] for s in "lr"])
    hip = J["pelvis"][1]; hang = sstep(.125, .22, leg) * sstep(hip + .02, hip - .25, pos[:, 1]) * (np.abs(pos[:, 0]) < .45)
    brim = sstep(.17, .26, np.linalg.norm(pos[:, [0, 2]] - J["Head"][[0, 2]], axis=1)) * (pos[:, 1] > J["Head"][1]) * .35
    col = np.zeros((len(pos), 4), np.uint8); col[:, 0] = np.clip(np.maximum(hang, brim), 0, 1) * 255; col[:, 1] = 255; col[:, 3] = 255
    print("  hanging verts", int((col[:, 0] > 60).sum()), "glow texels", int((glow[ok] > .5).sum()), "texel %.2f mm" % (np.median(o[..., 5][ok]) * 1000), "ao", ao[ok].mean().round(2))
    g.j["meshes"][0]["primitives"] = [body]; mat = g.j["materials"][body["material"]]
    mat["pbrMetallicRoughness"].pop("baseColorTexture", None); mat.pop("normalTexture", None)
    g.save(os.path.join(AG, "agent_%s.glb" % id), [(body, "COLOR_0", col)])
    return out, m8


if __name__ == "__main__":
    subprocess.check_call(["gcc", "-O3", "-march=native", "-ffast-math", "-fopenmp", "-w", "-o", "/tmp/bake_agent", os.path.join(ROOT, "tools/art/bake_agent.c"), "-lm"])
    for id in sys.argv[1:] or IDS:
        print(id); run(id)
