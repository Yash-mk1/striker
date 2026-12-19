"""Turns a downloaded Sketchfab gun (GLB, any number of materials) into a game-ready IRONX gun model:
barrel along -Z, up +Y, real size, origin at the trigger hand, the Muzzle / GripR / GripL / Mag / Sight
markers the game looks for, and ONE material (one draw call) with 1024 px textures.

    python3 -I tools/guns/convert_gun.py <id> <source.glb> <out.glb>            # uses SPECS[id]
    python3 -I tools/guns/convert_gun.py <id> <source.glb> <out.glb> --raw      # no markers, origin at the
                                                                                 # centre (for marking up)
Workflow for a new gun: convert with --raw, render a gridded side view of it, read off where the hand,
muzzle, support hand, magazine and sight line are (metres, z forward-negative / y up, centre = 0,0), put
them in SPECS, convert again.

The textures are merged without moving any UVs when the materials use separate parts of one UV layout
(the C5-P does): every texel takes the texture of the material whose triangles cover it. When the materials
overlap in UV space, each gets a square tile in a 2048 x 1024 atlas instead, sized by its share of the
surface, and its UVs are moved into the tile.
Metal/rough factors are baked into the ORM texture, because ModelFactory sets the factors to 1.
Needs numpy, pillow, opencv-python and pygltflib."""
import io
import json
import sys

import cv2
import numpy as np
from PIL import Image
from pygltflib import (GLTF2, Accessor, Attributes, Buffer, BufferView, Image as GImage, Material, Mesh,
                       Node, NormalMaterialTexture, OcclusionTextureInfo, PbrMetallicRoughness, Primitive,
                       Sampler, Scene, Texture, TextureInfo)

TEX = 1024
# rot: degrees about +Y after loading (so the barrel points -Z); len: overall length in metres.
# Marks (metres in the centred, scaled model, [z, y]; z is negative toward the muzzle):
#   grip = right hand (becomes the origin), muzzle, left = support hand, mag, sight = aim-line height (y).
SPECS = {
    "hornet": {"rot": 180.0, "len": 0.52,
               "grip": [0.07, -0.08], "muzzle": [-0.2595, 0.027], "left": [-0.13, -0.014],
               "mag": [0.19, -0.078], "sight": 0.112},
    "boar": {"rot": 180.0, "len": 0.95,
             "grip": [0.11, -0.06], "muzzle": [-0.474, 0.02], "left": [-0.164, -0.061],
             "mag": [-0.066, -0.075], "sight": 0.105},
    "heron": {"rot": 180.0, "len": 1.12,
              "grip": [0.24, -0.085], "muzzle": [-0.554, 0.03], "left": [-0.2, -0.09],
              "mag": [-0.012, -0.096], "sight": 0.103},
    "falcon": {"rot": 180.0, "len": 0.78,
               "grip": [0.205, -0.067], "muzzle": [-0.39, 0.05], "left": [-0.1, -0.075],
               "mag": [0.045, -0.107], "sight": 0.14},
    "rhino": {"rot": 180.0, "len": 0.98, "skip": ["HoloSight", "CarryHandle"],
              "grip": [0.085, -0.12], "muzzle": [-0.49, 0.01], "left": [-0.197, -0.099],
              "mag": [0.222, -0.12], "sight": 0.135},
}


def lin_to_srgb255(c):
    c = np.clip(np.asarray(c, float), 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055) * 255


class Src:
    def __init__(self, path):
        self.g = GLTF2().load(path)
        self.blob = self.g.binary_blob()

    def view(self, i):
        bv = self.g.bufferViews[i]
        return self.blob[(bv.byteOffset or 0):(bv.byteOffset or 0) + bv.byteLength]

    def acc(self, i):
        g = self.g
        a = g.accessors[i]
        bv = g.bufferViews[a.bufferView]
        dt = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a.componentType]
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a.type]
        size = n * np.dtype(dt).itemsize
        off = (bv.byteOffset or 0) + (a.byteOffset or 0)
        stride = bv.byteStride or size
        raw = np.frombuffer(self.blob, np.uint8, (a.count - 1) * stride + size, off)
        rows = np.stack([raw[k::stride][:a.count] for k in range(size)], 1)
        return np.ascontiguousarray(rows).view(dt).reshape(a.count, n).astype(np.float64 if dt == np.float32 else np.int64)

    def image(self, info):
        if info is None:
            return None
        im = self.g.images[self.g.textures[info.index].source]
        data = self.view(im.bufferView) if im.bufferView is not None else open(im.uri, 'rb').read()
        return Image.open(io.BytesIO(data)).convert('RGB')


def node_matrix(n):
    if n.matrix:
        return np.array(n.matrix, float).reshape(4, 4).T
    m = np.eye(4)
    if n.scale:
        m = np.diag(list(n.scale) + [1.0]) @ m
    if n.rotation:
        x, y, z, w = n.rotation
        r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                      [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                      [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
        rm = np.eye(4)
        rm[:3, :3] = r
        m = rm @ m
    if n.translation:
        t = np.eye(4)
        t[:3, 3] = n.translation
        m = t @ m
    return m


def gather(src, skip=()):
    """[(material index, positions, normals, uvs, indices)] in model space. Nodes whose name starts with one
    of `skip` are left out with everything under them (spare attachments a model ships lying beside it)."""
    g = src.g
    out = []

    def walk(ni, parent):
        n = g.nodes[ni]
        if any((n.name or "").startswith(k) for k in skip):
            return
        m = parent @ node_matrix(n)
        if n.mesh is not None:
            for p in g.meshes[n.mesh].primitives:
                v = src.acc(p.attributes.POSITION)
                nr = src.acc(p.attributes.NORMAL)
                uv = src.acc(p.attributes.TEXCOORD_0)
                idx = src.acc(p.indices).ravel() if p.indices is not None else np.arange(len(v))
                v = (m @ np.c_[v, np.ones(len(v))].T).T[:, :3]
                nm = np.linalg.inv(m[:3, :3]).T
                nr = (nm @ nr.T).T
                nr /= np.maximum(np.linalg.norm(nr, axis=1, keepdims=True), 1e-9)
                if np.linalg.det(m[:3, :3]) < 0:
                    idx = idx.reshape(-1, 3)[:, ::-1].ravel()
                out.append((p.material, v, nr, uv, idx))
        for c in n.children or []:
            walk(c, m)

    for r in g.scenes[g.scene or 0].nodes:
        walk(r, np.eye(4))
    return out


def merge_textures(src, prims):
    """One colour / ORM / normal / emission set for all materials, by UV coverage. Returns 4 uint8 arrays."""
    g = src.g
    mats = sorted({p[0] for p in prims})
    owner = np.full((TEX, TEX), -1, np.int32)
    claims = np.zeros((TEX, TEX), np.int32)
    masks = {}
    for mi in mats:
        mask = np.zeros((TEX, TEX), np.uint8)
        for (m, v, nr, uv, idx) in prims:
            if m != mi:
                continue
            tri = uv[idx.reshape(-1, 3)] * TEX
            cv2.fillPoly(mask, [np.round(t * 8).astype(np.int32) for t in tri], 1, lineType=cv2.LINE_8, shift=3)
        masks[mi] = mask
        claims += mask
        owner[mask > 0] = mi
    overlap = int((claims > 1).sum()) / max(int((claims > 0).sum()), 1)
    if overlap > 0.02:
        return None   # the materials share UV space: pack them into tiles instead (tile_textures)
    # Grow each island a few texels so mip-mapping and filtering don't bleed the wrong material in.
    filled = owner.copy()
    for _ in range(6):
        grown = cv2.dilate((filled + 1).astype(np.uint16), np.ones((3, 3), np.uint8)).astype(np.int32) - 1
        filled = np.where(filled < 0, grown, filled)
    filled[filled < 0] = mats[0]

    col = np.zeros((TEX, TEX, 3), np.uint8)
    orm = np.zeros((TEX, TEX, 3), np.uint8)
    nrm = np.zeros((TEX, TEX, 3), np.uint8)
    emi = np.zeros((TEX, TEX, 3), np.uint8)
    for mi in mats:
        c, o, n, e = material_maps(src, mi, TEX)
        sel = filled == mi
        col[sel] = c[sel]
        orm[sel] = o[sel]
        nrm[sel] = n[sel]
        emi[sel] = e[sel]
    return col, orm, nrm, emi


def material_maps(src, mi, size):
    """A material's colour / ORM / normal / emission at size x size, factors baked in (uint8 arrays)."""
    m = src.g.materials[mi]
    pbr = m.pbrMetallicRoughness or PbrMetallicRoughness()

    def fit(im, fill):
        if im is None:
            return np.broadcast_to(np.array(fill, np.uint8), (size, size, 3)).copy()
        return cv2.resize(np.array(im), (size, size), interpolation=cv2.INTER_AREA)

    f = np.array((pbr.baseColorFactor or [1, 1, 1, 1])[:3], float)
    if pbr.baseColorTexture:
        c = np.clip(fit(src.image(pbr.baseColorTexture), (255, 255, 255)).astype(float) * f, 0, 255)
    else:
        c = np.broadcast_to(lin_to_srgb255(f), (size, size, 3))   # a flat colour factor is linear
    mr = fit(src.image(pbr.metallicRoughnessTexture), (255, 255, 255)).astype(float)
    rough = 1.0 if pbr.roughnessFactor is None else pbr.roughnessFactor
    metal = 1.0 if pbr.metallicFactor is None else pbr.metallicFactor
    ao = fit(src.image(m.occlusionTexture), (255, 255, 255)).astype(float)[..., 0]
    o = np.stack([ao, mr[..., 1] * rough, mr[..., 2] * metal], -1)
    n = fit(src.image(m.normalTexture), (128, 128, 255))
    ef = np.array(m.emissiveFactor or [0, 0, 0], float)
    if m.emissiveTexture:
        e = fit(src.image(m.emissiveTexture), (255, 255, 255)).astype(float) * ef
    else:
        e = np.broadcast_to(ef * 255, (size, size, 3))
    u8 = lambda a: np.clip(a, 0, 255).astype(np.uint8)
    return u8(c), u8(o), u8(n), u8(e)


def tile_textures(src, prims):
    """Materials that share UV space: each gets its own square tile in a 2048 x 1024 atlas, sized by how much
    of the gun's surface it covers. Returns the four maps and {material: (u0, v0, du, dv)} to move its UVs."""
    W, H, PAD = 2 * TEX, TEX, 6
    area = {}
    for (m, v, nr, uv, idx) in prims:
        t = v[idx.reshape(-1, 3)]
        area[m] = area.get(m, 0.0) + 0.5 * np.linalg.norm(np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0]), axis=1).sum()
    total = sum(area.values())
    sizes = {}
    for m, a in area.items():
        s = 64
        while s < TEX and (2 * s) ** 2 <= W * H * a / total * 1.4:
            s *= 2
        sizes[m] = s
    while sum(s * s for s in sizes.values()) > W * H:
        big = max(sizes, key=lambda k: sizes[k])
        sizes[big] //= 2
    # Spare room: grow the tiles that have the most surface per texel first.
    grown = True
    while grown:
        grown = False
        for m in sorted(sizes, key=lambda k: -area[k] / sizes[k] ** 2):
            if area[m] / total >= 0.05 and sizes[m] < TEX and sum(s * s for s in sizes.values()) + 3 * sizes[m] ** 2 <= W * H:
                sizes[m] *= 2
                grown = True
                break
    # Quadtree packing of power-of-two squares into two TEX x TEX roots.
    free = [(0, 0, TEX), (TEX, 0, TEX)]
    slot = {}
    for m in sorted(sizes, key=lambda k: -sizes[k]):
        s = sizes[m]
        free.sort(key=lambda f: (f[2], f[1], f[0]))
        i = next(k for k, f in enumerate(free) if f[2] >= s)
        x, y, fs = free.pop(i)
        while fs > s:
            fs //= 2
            free += [(x + fs, y, fs), (x, y + fs, fs), (x + fs, y + fs, fs)]
        slot[m] = (x, y, s)
    maps = [np.zeros((H, W, 3), np.uint8) for _ in range(4)]
    xform = {}
    for m, (x, y, s) in slot.items():
        for dst, a in zip(maps, material_maps(src, m, s - 2 * PAD)):
            # wrap padding: UVs that sit a hair outside 0..1 keep sampling the same texture
            dst[y:y + s, x:x + s] = np.pad(a, ((PAD, PAD), (PAD, PAD), (0, 0)), mode='wrap')
        xform[m] = ((x + PAD) / W, (y + PAD) / H, (s - 2 * PAD) / W, (s - 2 * PAD) / H)
    print("tiles:", {src.g.materials[m].name: slot[m] for m in slot}, file=sys.stderr)
    return maps[0], maps[1], maps[2], maps[3], xform


def rot_y(deg):
    r = np.radians(deg)
    return np.array([[np.cos(r), 0, np.sin(r)], [0, 1, 0], [-np.sin(r), 0, np.cos(r)]])


def main():
    gid, src_path, out_path = sys.argv[1:4]
    raw = "--raw" in sys.argv
    spec = SPECS[gid]
    src = Src(src_path)
    prims = gather(src, spec.get("skip", ()))
    R = rot_y(float(spec["rot"]))
    allv = np.concatenate([(R @ p[1].T).T for p in prims])
    lo, hi = allv.min(0), allv.max(0)
    scale = float(spec["len"]) / (hi[2] - lo[2])
    centre = (lo + hi) * 0.5 * scale
    origin = np.zeros(3) if raw else np.array([0.0, spec["grip"][1], spec["grip"][0]])
    shift = -centre - origin

    merged = merge_textures(src, prims)
    xform = None
    if merged is None:
        *merged, xform = tile_textures(src, prims)
    col, orm, nrm, emi = merged
    pos, nor, uvs, idx = [], [], [], []
    base = 0
    for (m, v, nr, uv, ix) in prims:
        pos.append((R @ v.T).T * scale + shift)
        nor.append((R @ nr.T).T)
        if xform is not None:
            u0, v0, du, dv = xform[m]
            uv = np.c_[u0 + uv[:, 0] * du, v0 + uv[:, 1] * dv]
        uvs.append(uv)
        idx.append(ix + base)
        base += len(v)
    pos = np.concatenate(pos).astype(np.float32)
    nor = np.concatenate(nor).astype(np.float32)
    uvs = np.concatenate(uvs).astype(np.float32)
    idx = np.concatenate(idx).astype(np.uint32)
    has_emi = emi.max() > 8

    data = bytearray()
    views, accessors = [], []

    def add_view(b, target=None):
        while len(data) % 4:
            data.append(0)
        views.append(BufferView(buffer=0, byteOffset=len(data), byteLength=len(b), target=target))
        data.extend(b)
        return len(views) - 1

    def add_acc(arr, typ, ctype, target, mm=False):
        a = Accessor(bufferView=add_view(arr.tobytes(), target), componentType=ctype, count=len(arr), type=typ)
        if mm:
            a.min, a.max = arr.min(0).tolist(), arr.max(0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    attrs = Attributes(POSITION=add_acc(pos, 'VEC3', 5126, 34962, True), NORMAL=add_acc(nor, 'VEC3', 5126, 34962),
                       TEXCOORD_0=add_acc(uvs, 'VEC2', 5126, 34962))
    ind = add_acc(idx, 'SCALAR', 5125, 34963)
    images, textures = [], []
    # The normal map at half size and the (mostly black) emission map at a quarter: little detail is lost and
    # they cost a phone much less memory.
    roles = [('col', col, 92, 1), ('orm', orm, 92, 1), ('nrm', nrm, 95, 2)] + ([('emi', emi, 90, 4)] if has_emi else [])
    for i, (role, arr, q, div) in enumerate(roles):
        b = io.BytesIO()
        im = Image.fromarray(arr)
        if div > 1:
            im = im.resize((arr.shape[1] // div, arr.shape[0] // div), Image.LANCZOS)
        im.save(b, 'JPEG', quality=q)
        images.append(GImage(bufferView=add_view(b.getvalue()), mimeType='image/jpeg', name=f'{gid}_{role}{i}'))
        textures.append(Texture(source=i, sampler=0))
    mat = Material(name=gid.capitalize(), doubleSided=True,
                   pbrMetallicRoughness=PbrMetallicRoughness(baseColorTexture=TextureInfo(index=0),
                                                             metallicRoughnessTexture=TextureInfo(index=1),
                                                             metallicFactor=1.0, roughnessFactor=1.0),
                   normalTexture=NormalMaterialTexture(index=2), occlusionTexture=OcclusionTextureInfo(index=1))
    if has_emi:
        mat.emissiveTexture = TextureInfo(index=3)
        mat.emissiveFactor = [1.0, 1.0, 1.0]

    nodes = [Node(name="Body", mesh=0)]
    if not raw:
        def mark(name, z, y):
            nodes.append(Node(name=name, translation=[0.0, float(y - origin[1]), float(z - origin[2])]))
        mark("GripL", spec["left"][0], spec["left"][1])
        mark("GripR", spec["grip"][0], spec["grip"][1])
        mark("Mag", spec["mag"][0], spec["mag"][1])
        mark("Muzzle", spec["muzzle"][0], spec["muzzle"][1])
        nodes.append(Node(name="Sight", translation=[0.0, float(spec["sight"] - origin[1]), 0.0]))
    nodes.append(Node(name=gid, children=list(range(len(nodes)))))
    out = GLTF2(asset={"version": "2.0", "generator": "IRONX convert_gun.py"}, scene=0,
                scenes=[Scene(nodes=[len(nodes) - 1])], nodes=nodes,
                meshes=[Mesh(name=gid, primitives=[Primitive(attributes=attrs, indices=ind, material=0)])],
                materials=[mat], images=images, textures=textures, samplers=[Sampler(magFilter=9729, minFilter=9987)],
                accessors=accessors, bufferViews=views, buffers=[Buffer(byteLength=len(data))])
    out.set_binary_blob(bytes(data))
    out.save_binary(out_path)
    print(json.dumps({"id": gid, "verts": len(pos), "tris": len(idx) // 3, "kb": len(data) // 1024,
                      "size": (pos.max(0) - pos.min(0)).round(3).tolist(), "emission": bool(has_emi)}))


if __name__ == "__main__":
    main()
