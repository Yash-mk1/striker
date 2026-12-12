# Gun model conversion

The supplied gun models (GLB/FBX/OBJ) were converted to `models/weapons/gun_*.glb` with these
two Godot scripts, run in a separate scratch project that holds the original downloads under
`res://src/<weapon>/` (the originals are not kept in this repo; they're large).

- `gun_common.gd.txt`: loads each source and normalises it: barrel along -Z, up +Y, real size.
- `export_guns.gd.txt`: sets the origin at the trigger hand, adds `GripR`, `GripL`, `Mag`, `Muzzle`
  and `Sight` markers, shrinks textures (256–1024 px, JPEG), and writes the GLB.

They are saved as `.txt` so the game project doesn't try to compile them.
To redo a gun: put the source in the scratch project, adjust its entry in `SPECS` / `MARKS`,
run `godot --headless -s export.gd`.

## Draw calls: one material per gun

`gun_raptor.glb` came with 14 materials (14 draw calls for every Raptor on screen). `atlas_gun.py`
packs them into one atlas without changing the look or the triangles. Run it again if the Raptor is
ever re-exported:

    python3 -I tools/guns/atlas_gun.py models/weapons/gun_raptor.glb

It needs numpy, pillow and pygltflib. The material-to-atlas slots are listed at the top of the script.
