import sys, numpy as np, trimesh
from mvtex import MultiView
src, mvdir, out = sys.argv[1:4]
flip = len(sys.argv) > 4 and sys.argv[4] == 'flip'
t = trimesh.load(src, force='mesh', process=False)
V = np.array(t.vertices); F = np.array(t.faces)
if flip:  # rotate 180 about y: face -z -> +z, left/right swap
    V = V * np.array([-1, 1, -1])
    F = F[:, ::-1]
m = trimesh.Trimesh(V, F, process=False)
N = np.array(m.vertex_normals)
mv = MultiView(V, mvdir)
col, ws = mv.sample(V, N)
# fill unseen vertices from nearest seen
from scipy.spatial import cKDTree
seen = ws > 1e-3
tr = cKDTree(V[seen]); _, i = tr.query(V[~seen]); col[~seen] = col[seen][i]
# then diffuse over the mesh so hidden areas (inner legs, flanks) blend instead of blotching
from scipy import sparse
e = np.vstack([m.edges_unique, m.edges_unique[:, ::-1]])
A = sparse.csr_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(len(V), len(V)))
hid = np.where(~seen)[0]
Ah = A[hid]; deg = np.maximum(np.asarray(Ah.sum(1)), 1)
for _ in range(400):
    col[hid] = (Ah @ col) / deg
print('seen', seen.mean())
m.visual.vertex_colors = np.clip(col, 0, 255).astype(np.uint8)
m.export(out)
# splat preview
def splat(P, C, ax, W=500, H=800):
    img = np.full((H, W, 3), 230, np.uint8); zb = np.full((H, W), -1e9)
    s = H * .95 / (P[:, 1].max() - P[:, 1].min())
    u = (W/2 + (P[:, 0] if ax == 'f' else P[:, 2]) * s * (1 if ax == 'f' else -1)).astype(int)
    v = (H*.98 - (P[:, 1] - P[:, 1].min()) * s).astype(int)
    d = P[:, 2] if ax == 'f' else P[:, 0] * -1
    o = np.argsort(d)
    for dx in (0, 1):
        for dy in (0, 1):
            uu = np.clip(u + dx, 0, W-1); vv = np.clip(v + dy, 0, H-1)
            img[vv[o], uu[o]] = C[o]
    return img
import PIL.Image as I
Cc = np.clip(col, 0, 255).astype(np.uint8)
I.fromarray(np.hstack([splat(V, Cc, 'f'), splat(V * np.array([-1, 1, -1]), Cc, 'f'), splat(V, Cc, 's')])).save(out + '.png')
