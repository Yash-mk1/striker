"""Give every embedded image in the project's GLBs a stable, role-based name, so Godot extracts them to
fresh paths (<glb>_<name>.<ext>) that we can ship pre-made .import files for (VRAM compression)."""
import sys, glob, json, os
from pygltflib import GLTF2
root = sys.argv[1]
out = {}
for f in sorted(glob.glob(root + '/models/**/*.glb', recursive=True)):
    g = GLTF2().load(f)
    if not g.images:
        continue
    stem = os.path.basename(f)[:-4]
    short = stem.split('_', 1)[1] if '_' in stem else stem
    role = {}
    for m in g.materials:
        pbr = m.pbrMetallicRoughness
        def mark(ti, r):
            if ti is not None and g.textures[ti.index].source is not None:
                role.setdefault(g.textures[ti.index].source, r)
        if pbr:
            mark(pbr.baseColorTexture, 'col')
            mark(pbr.metallicRoughnessTexture, 'orm')
        mark(m.normalTexture, 'nrm')
        mark(m.occlusionTexture, 'orm')
        mark(m.emissiveTexture, 'emi')
    names = []
    for i, im in enumerate(g.images):
        r = role.get(i, 'tex')
        n = f"{short}_{r}{i}"
        im.name = n
        ext = {'image/jpeg': 'jpg', 'image/png': 'png'}.get(im.mimeType, 'png')
        names.append((f"{stem}_{n}.{ext}", r))
    g.save_binary(f)
    out[os.path.relpath(f, root)] = names
json.dump(out, open('/tmp/glb_images.json', 'w'), indent=1)
for k, v in out.items():
    print(k, v)
