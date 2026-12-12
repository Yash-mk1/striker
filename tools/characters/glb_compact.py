import sys
from pygltflib import GLTF2, BufferView
g=GLTF2().load(sys.argv[1]); blob=g.binary_blob()
used=set()
for a in g.accessors:
    if a.bufferView is not None: used.add(a.bufferView)
for i in g.images:
    if i.bufferView is not None: used.add(i.bufferView)
order=sorted(used); remap={o:n for n,o in enumerate(order)}
new=bytearray(); nbv=[]
for o in order:
    bv=g.bufferViews[o]
    while len(new)%4: new.append(0)
    start=len(new); new+=blob[bv.byteOffset or 0:(bv.byteOffset or 0)+bv.byteLength]
    nb=BufferView(buffer=0,byteOffset=start,byteLength=bv.byteLength,byteStride=bv.byteStride,target=bv.target); nbv.append(nb)
for a in g.accessors:
    if a.bufferView is not None: a.bufferView=remap[a.bufferView]
for i in g.images:
    if i.bufferView is not None: i.bufferView=remap[i.bufferView]
g.bufferViews=nbv; g.buffers[0].byteLength=len(new); g.set_binary_blob(bytes(new)); g.save(sys.argv[2])
print('compacted',len(blob),'->',len(new))
