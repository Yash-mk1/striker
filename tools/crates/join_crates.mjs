// Merges each crate part by material (3-4 draw calls). npm i @gltf-transform/core @gltf-transform/functions @gltf-transform/extensions
import {NodeIO} from '@gltf-transform/core';import {ALL_EXTENSIONS} from '@gltf-transform/extensions';import {flatten,join,dedup,prune,uninstance,clearNodeTransform,mergeDocuments,unpartition} from '@gltf-transform/functions';
const io=new NodeIO().registerExtensions(ALL_EXTENSIONS);
for(const n of ['common','rare','epic','legendary']){const p={};
 for(const k of ['body','lid']){const d=await io.read(`c_${n}_${k}.glb`);await d.transform(uninstance(),dedup(),flatten(),join({keepNamed:false,keepMeshes:false}),prune());
  const prims=d.getRoot().listMeshes().flatMap(m=>m.listPrimitives());
  const r=d.getRoot();r.listNodes().forEach(x=>clearNodeTransform(x));
  // one mesh, one node
  const m=d.createMesh(k);prims.forEach(q=>m.addPrimitive(q));const sc=r.listScenes()[0];r.listNodes().forEach(x=>x.dispose());sc.addChild(d.createNode(k).setMesh(m));await d.transform(prune());
  await io.write(`crate_${n}_${k}.glb`,d);p[k]=prims.reduce((a,q)=>a+q.getIndices().getCount()/3,0)+' tris '+prims.length+' prims '+prims.map(q=>q.getMaterial().getName()).join(',')}
 console.log(n,p)}
