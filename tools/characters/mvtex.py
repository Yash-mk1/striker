"""Sample colour for arbitrary 3D points straight from four orthographic turnaround views."""
import numpy as np
from PIL import Image
from scipy import ndimage as ndi

class MultiView:
    CFG = {'front': (0, 1, (0, 0, 1.), 2, 1), 'back': (0, -1, (0, 0, -1.), 2, -1),
           'right': (2, 1, (-1., 0, 0), 0, -1), 'left': (2, -1, (1., 0, 0), 0, 1)}

    def __init__(self, V0, d):
        self.vmin, self.vmax = V0.min(0), V0.max(0)
        self.H = self.vmax[1] - self.vmin[1]
        self.v = {}
        import os
        self.CFG = {k: v for k, v in self.CFG.items() if os.path.exists(f'{d}/view_{k}_hi.png')}
        for n in self.CFG:
            a = np.array(Image.open(f'{d}/view_{n}_hi.png').convert('RGBA'))
            ys, xs = np.where(a[..., 3] > 128)
            x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
            sc = (y1 - y0 + 1) / self.H
            hax, hs, dirv, dax, dsg = self.CFG[n]
            u, vv = self._uv(V0, hax, hs, x0, x1, y1, sc)
            dep = dsg * V0[:, dax]
            k = 2
            zb = np.full((a.shape[0] // k + 1, a.shape[1] // k + 1), -1e9)
            ui = np.clip((u / k).astype(int), 0, zb.shape[1] - 1)
            vi = np.clip((vv / k).astype(int), 0, zb.shape[0] - 1)
            o = np.argsort(dep)
            zb[vi[o], ui[o]] = dep[o]
            zb = ndi.maximum_filter(zb, size=5)
            self.v[n] = dict(a=a, x0=x0, x1=x1, y1=y1, sc=sc, zb=zb, k=k)

    def _uv(self, P, hax, hs, x0, x1, y1, sc):
        hc = (self.vmax[hax] + self.vmin[hax]) / 2
        return (x0 + x1) / 2 + hs * (P[:, hax] - hc) * sc, y1 - (P[:, 1] - self.vmin[1]) * sc

    def sample_view(self, P, N, name, tol=0.025):
        hax, hs, dirv, dax, dsg = self.CFG[name]
        c = self.v[name]; a = c['a']; ih, iw = a.shape[:2]
        u, vv = self._uv(P, hax, hs, c['x0'], c['x1'], c['y1'], c['sc'])
        k = c['k']; zb = c['zb']
        ui = np.clip((u / k).astype(int), 0, zb.shape[1] - 1); vi = np.clip((vv / k).astype(int), 0, zb.shape[0] - 1)
        vis = dsg * P[:, dax] >= zb[vi, ui] - tol
        uu = np.clip(u, 0, iw - 1.001); v2 = np.clip(vv, 0, ih - 1.001)
        rgb = np.stack([ndi.map_coordinates(a[..., ch].astype(float), [v2, uu], order=1) for ch in range(3)], 1)
        al = ndi.map_coordinates(a[..., 3].astype(float), [v2, uu], order=1) / 255
        return rgb, vis & (al > 0.9), np.clip(N @ np.array(dirv), 0, 1)

    def sample(self, P, N, tol=0.025):
        acc = np.zeros((len(P), 3)); ws = np.zeros(len(P))
        for n, (hax, hs, dirv, dax, dsg) in self.CFG.items():
            c = self.v[n]; a = c['a']; ih, iw = a.shape[:2]
            u, vv = self._uv(P, hax, hs, c['x0'], c['x1'], c['y1'], c['sc'])
            k = c['k']; zb = c['zb']
            ui = np.clip((u / k).astype(int), 0, zb.shape[1] - 1); vi = np.clip((vv / k).astype(int), 0, zb.shape[0] - 1)
            vis = dsg * P[:, dax] >= zb[vi, ui] - tol
            w = vis * np.clip(N @ np.array(dirv), 0, 1) ** 2.5
            uu = np.clip(u, 0, iw - 1.001); v2 = np.clip(vv, 0, ih - 1.001)
            rgb = np.stack([ndi.map_coordinates(a[..., ch].astype(float), [v2, uu], order=1) for ch in range(3)], 1)
            al = ndi.map_coordinates(a[..., 3].astype(float), [v2, uu], order=1) / 255
            w = w * (al > 0.9)
            acc += rgb * w[:, None]; ws += w
        return acc / np.maximum(ws, 1e-9)[:, None], ws
