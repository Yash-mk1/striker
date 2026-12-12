import sys, numpy as np, cv2
from scipy import ndimage as ndi
src, outdir, order = sys.argv[1], sys.argv[2], sys.argv[3].split(',')
im = cv2.imread(src, cv2.IMREAD_COLOR)[..., ::-1].astype(np.float32)
H, W = im.shape[:2]
# background colour from the border
border = np.concatenate([im[0], im[-1], im[:, 0], im[:, -1]])
bg = np.median(border, 0)
d = np.linalg.norm(im - bg, axis=2)
fg = d > float(sys.argv[4]) if len(sys.argv) > 4 else d > 14
fg = ndi.binary_closing(ndi.binary_opening(fg, iterations=1), iterations=3)
fg = ndi.binary_fill_holes(fg)
lab, n = ndi.label(fg)
sz = ndi.sum(fg, lab, range(1, n + 1))
keep = np.isin(lab, 1 + np.where(sz > 3000)[0])
cols = keep.any(0)
# split into figures by column gaps
segs, s = [], None
for x in range(W):
    if cols[x] and s is None: s = x
    if not cols[x] and s is not None:
        segs.append([s, x]); s = None
if s is not None: segs.append([s, W])
# merge tiny gaps (<12 px)
m = []
for a in segs:
    if m and a[0] - m[-1][1] < 12: m[-1][1] = a[1]
    else: m.append(a)
m = [a for a in m if a[1] - a[0] > 60]
print('segments', m)
assert len(m) == len(order), len(m)
alpha_full = cv2.GaussianBlur(keep.astype(np.float32), (0, 0), 0.8)
S = 2
big = cv2.resize(im, None, fx=S, fy=S, interpolation=cv2.INTER_LANCZOS4)
abig = cv2.resize(alpha_full, None, fx=S, fy=S, interpolation=cv2.INTER_CUBIC)
fh = None
crops = {}
for (a, b), nm in zip(m, order):
    pad = 6
    x0, x1 = max(a - pad, 0), min(b + pad, W)
    msk = keep[:, x0:x1]
    ys, xs = np.where(msk)
    crops[nm] = (x0, x1, ys.min(), ys.max())
    print(nm, 'bbox h', ys.max() - ys.min(), 'w', xs.max() - xs.min())
hf = crops['front'][3] - crops['front'][2]
sc = 900.0 / hf
import os; os.makedirs(outdir, exist_ok=True)
for nm, (x0, x1, y0, y1) in crops.items():
    rgb = big[y0 * S:(y1 + 1) * S, x0 * S:(x1 + 1) * S]
    al = abig[y0 * S:(y1 + 1) * S, x0 * S:(x1 + 1) * S]
    h, w = al.shape
    nh, nw = int(round(h * sc / S)), int(round(w * sc / S))
    rgb = cv2.resize(rgb, (nw, nh), interpolation=cv2.INTER_AREA)
    al = cv2.resize(al, (nw, nh), interpolation=cv2.INTER_AREA)
    # defringe: replace edge colours by eroded interior colours
    can = np.zeros((1024, 1024, 4), np.uint8)
    xs = np.where(al.max(0) > 0.5)[0]
    cx = (xs.min() + xs.max()) // 2
    ox = 512 - cx; oy = 961 - nh
    for yy in range(nh):
        pass
    ys0, ys1 = max(oy, 0), min(oy + nh, 1024)
    xs0, xs1 = max(ox, 0), min(ox + nw, 1024)
    sub = rgb[ys0 - oy:ys1 - oy, xs0 - ox:xs1 - ox]
    sa = al[ys0 - oy:ys1 - oy, xs0 - ox:xs1 - ox]
    can[ys0:ys1, xs0:xs1, :3] = np.clip(sub, 0, 255).astype(np.uint8)
    can[ys0:ys1, xs0:xs1, 3] = np.clip(sa * 255, 0, 255).astype(np.uint8)
    cv2.imwrite(f'{outdir}/{nm}.png', can[..., [2, 1, 0, 3]])
    print('wrote', nm, nh, nw)
