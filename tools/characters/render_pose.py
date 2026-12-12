import sys
import numpy as np
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
from pygltflib import GLTF2
import importlib.util
import os as _os
spec = importlib.util.spec_from_file_location("m", _os.path.join(_os.path.dirname(_os.path.abspath(__file__)), "make_game_agent.py"))
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


def load(path):
    g = GLTF2().load(path)
    blob = bytearray(g.binary_blob())
    return g, blob


def posed(g, blob, anim, t):
    skin = g.skins[0]
    ibm = np.transpose(m.read_acc(g, blob, skin.inverseBindMatrices).reshape(-1, 4, 4), (0, 2, 1))
    loc = m.anim_locals(g, blob, anim, t) if anim else None
    W = m.world_mats(g, loc)
    W0 = m.world_mats(g)
    mesh_node = [i for i, n in enumerate(g.nodes) if n.mesh is not None][0]
    inv_mesh = np.linalg.inv(W0[mesh_node])
    sm = np.array([inv_mesh @ W[j] @ ibm[k] for k, j in enumerate(skin.joints)])
    out = []
    for p in g.meshes[0].primitives:
        a = p.attributes
        V = m.read_acc(g, blob, a.POSITION)
        J = m.read_acc(g, blob, a.JOINTS_0).astype(int)
        Wt = m.read_acc(g, blob, a.WEIGHTS_0)
        F = m.read_acc(g, blob, p.indices).reshape(-1, 3).astype(int)
        uv = m.read_acc(g, blob, a.TEXCOORD_0)
        vh = np.c_[V, np.ones(len(V))]
        res = np.zeros((len(V), 3))
        for k in range(4):
            res += Wt[:, k:k + 1] * np.einsum("nij,nj->ni", sm[J[:, k]], vh)[:, :3]
        out.append((res, F, uv))
    return out


def texture(g, blob):
    from PIL import Image
    import io
    bv = g.bufferViews[g.images[0].bufferView]
    off = bv.byteOffset or 0
    return np.array(Image.open(io.BytesIO(bytes(blob[off:off + bv.byteLength]))).convert("RGB"))


def sheet(path, out, poses):
    g, blob = load(path)
    tex = texture(g, blob)
    H = tex.shape[0]
    fig, axs = plt.subplots(2, len(poses), figsize=(4.5 * len(poses), 11))
    for c, (an, t) in enumerate(poses):
        parts = posed(g, blob, an, t)
        for r, (ax_i, sign) in enumerate([(0, 1), (2, 1)]):
            ax = axs[r, c]
            allp = []
            for pi, (V, F, uv) in enumerate(parts):
                cen = V[F].mean(1)
                if pi == 0:
                    uvc = uv[F].mean(1)
                    col = tex[np.clip((uvc[:, 1] * H).astype(int), 0, H - 1), np.clip((uvc[:, 0] * H).astype(int), 0, H - 1)] / 255.
                else:
                    col = np.tile([.3, .6, 1.0], (len(F), 1))
                allp.append((cen, col))
            cen = np.concatenate([a for a, _ in allp])
            col = np.concatenate([b for _, b in allp])
            depth = cen[:, 2] if r == 0 else -cen[:, 0]
            o = np.argsort(depth)
            xs = cen[:, 0] if r == 0 else cen[:, 2]
            ax.scatter(xs[o], cen[o, 1], c=col[o], s=7, linewidths=0)
            ax.set_xlim(-0.8, 0.8)
            ax.set_ylim(-0.05, 1.95)
            ax.set_aspect("equal")
            ax.axis("off")
            if r == 0:
                ax.set_title(f"{an or 'bind'} {t}", fontsize=9)
    fig.patch.set_facecolor("#ece4d4")
    fig.savefig(out, dpi=80, bbox_inches="tight", facecolor="#ece4d4")


if __name__ == "__main__":
    sheet(sys.argv[1], sys.argv[2], [("idle", 0.0), ("run", 0.25), ("crouch", 0.3)])
