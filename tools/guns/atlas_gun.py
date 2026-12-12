"""Packs a multi-material gun GLB into ONE material (one texture atlas), so it costs one draw call
instead of one per material. Used on gun_raptor.glb (14 materials). Geometry is unchanged.

    python3 -I tools/guns/atlas_gun.py models/weapons/gun_raptor.glb
    python3 -I tools/characters/rename_glb_images.py .    (only if image names change)

Bakes what the game actually shows: Godot samples every map with UV0, and ModelFactory overrides the
metallic/roughness factors, so a material without a metal/rough texture gets white (factor x 1).
Flat colours and emission factors become small solid tiles."""
import sys, io, numpy as np
from PIL import Image
from pygltflib import (GLTF2, Buffer, BufferView, Accessor, Image as GImage, Texture, TextureInfo,
                       Material, PbrMetallicRoughness, NormalMaterialTexture, Primitive, Attributes)

W, H, PAD = 2048, 1024, 6
# name -> (x, y, size). Big textured parts keep 512 px; small ones share the last two 512 slots.
SLOTS = {
    'MainPlasticPart': (0, 0, 512), 'HandleFabric': (512, 0, 512), 'DirtyMetal2': (1024, 0, 512),
    'Metal2': (1536, 0, 512), 'DarkerPlastic': (0, 512, 512), 'DirtyMetal': (512, 512, 512),
    'OrangePartsTextured': (1024, 512, 256), 'DarkerPlasticInside': (1280, 512, 256),
    'Screen': (1024, 768, 256), 'Screen2': (1280, 768, 256),
    'OrangeParts': (1536, 512, 128), 'Emitter': (1664, 512, 128),
    'GreenCable': (1792, 512, 128), 'BlueCable2': (1920, 512, 128),
}

def srgb(c):
    c = np.clip(np.array(c[:3], float), 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055) * 255

def main(path):
    g = GLTF2().load(path)
    blob = g.binary_blob()
    if len(g.materials) == 1:
        sys.exit('already atlased')

    def view(i):
        bv = g.bufferViews[i]
        return blob[bv.byteOffset or 0:(bv.byteOffset or 0) + bv.byteLength]

    def acc(i):
        a = g.accessors[i]
        bv = g.bufferViews[a.bufferView]
        dt = {5126: np.float32, 5123: np.uint16, 5125: np.uint32, 5121: np.uint8}[a.componentType]
        n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a.type]
        off = (bv.byteOffset or 0) + (a.byteOffset or 0)
        stride = bv.byteStride or n * dt().itemsize
        raw = np.frombuffer(blob, np.uint8, (a.count - 1) * stride + n * dt().itemsize, off)
        rows = np.stack([raw[k::stride][:a.count] for k in range(n * dt().itemsize)], 1)
        return np.ascontiguousarray(rows).view(dt).reshape(a.count, n)

    def tex(info):
        if info is None:
            return None
        im = g.images[g.textures[info.index].source]
        return Image.open(io.BytesIO(view(im.bufferView))).convert('RGB')

    col = np.zeros((H, W, 3), np.uint8)
    orm = np.zeros((H, W, 3), np.uint8); orm[:] = (255, 255, 255)
    nrm = np.zeros((H, W, 3), np.uint8); nrm[:] = (128, 128, 255)
    emi = np.zeros((H, W, 3), np.uint8)

    def put(dst, slot, src, flat):
        x, y, s = slot
        if src is None:
            dst[y:y + s, x:x + s] = np.clip(np.round(flat), 0, 255).astype(np.uint8)
            return
        a = np.array(src.resize((s - 2 * PAD,) * 2, Image.LANCZOS))
        # wrap padding: the original sampler repeats, and some UVs sit a hair outside 0..1
        dst[y:y + s, x:x + s] = np.pad(a, ((PAD, PAD), (PAD, PAD), (0, 0)), mode='wrap')

    pos, nor, uvs, idx = [], [], [], []
    base = 0
    for p in g.meshes[0].primitives:
        m = g.materials[p.material]
        slot = SLOTS[m.name]
        pbr = m.pbrMetallicRoughness or PbrMetallicRoughness()
        factor = pbr.baseColorFactor or [1, 1, 1, 1]
        ct = tex(pbr.baseColorTexture)
        assert ct is None or np.allclose(factor, 1), m.name
        put(col, slot, ct, srgb(factor))
        put(orm, slot, tex(pbr.metallicRoughnessTexture), (255, 255, 255))
        put(nrm, slot, tex(m.normalTexture), (128, 128, 255))
        ef = m.emissiveFactor or [0, 0, 0]
        et = tex(m.emissiveTexture)
        assert et is None or np.allclose(ef, 1), m.name
        put(emi, slot, et, srgb(ef))

        v = acc(p.attributes.POSITION); n = acc(p.attributes.NORMAL)
        uv = acc(p.attributes.TEXCOORD_0).astype(np.float64)
        x, y, s = slot
        if ct is None and et is None:
            uv = np.full_like(uv, 0.5)
        out = np.stack([(x + PAD + uv[:, 0] * (s - 2 * PAD)) / W, (y + PAD + uv[:, 1] * (s - 2 * PAD)) / H], 1)
        pos.append(v); nor.append(n); uvs.append(out.astype(np.float32))
        idx.append(acc(p.indices).ravel().astype(np.uint32) + base)
        base += len(v)
    pos, nor, uvs, idx = map(np.concatenate, (pos, nor, uvs, idx))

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

    attrs = Attributes(POSITION=add_acc(pos.astype(np.float32), 'VEC3', 5126, 34962, True),
                       NORMAL=add_acc(nor.astype(np.float32), 'VEC3', 5126, 34962),
                       TEXCOORD_0=add_acc(uvs, 'VEC2', 5126, 34962))
    ind = add_acc(idx, 'SCALAR', 5125, 34963)

    images, textures = [], []
    # normal and emission maps carry little detail here: half / quarter size
    for i, (role, arr, size) in enumerate((('col', col, (W, H)), ('orm', orm, (W, H)),
                                            ('nrm', nrm, (W // 2, H // 2)), ('emi', emi, (W // 4, H // 4)))):
        b = io.BytesIO()
        Image.fromarray(arr).resize(size, Image.LANCZOS).save(b, 'JPEG', quality=93)
        images.append(GImage(bufferView=add_view(b.getvalue()), mimeType='image/jpeg', name=f'raptor_{role}{i}'))
        textures.append(Texture(source=i, sampler=0))

    g.materials = [Material(
        name='Raptor', doubleSided=True,
        pbrMetallicRoughness=PbrMetallicRoughness(baseColorTexture=TextureInfo(index=0),
                                                  metallicRoughnessTexture=TextureInfo(index=1),
                                                  metallicFactor=1.0, roughnessFactor=1.0),
        normalTexture=NormalMaterialTexture(index=2),
        emissiveTexture=TextureInfo(index=3), emissiveFactor=[1.0, 1.0, 1.0])]
    g.meshes[0].primitives = [Primitive(attributes=attrs, indices=ind, material=0)]
    g.images, g.textures = images, textures
    g.accessors, g.bufferViews = accessors, views
    g.buffers = [Buffer(byteLength=len(data))]
    g.set_binary_blob(bytes(data))
    g.save_binary(path)
    print(path, len(pos), 'verts', len(idx) // 3, 'tris, 1 material')

main(sys.argv[1])
