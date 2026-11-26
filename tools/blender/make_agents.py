"""Original StrikeFive operative models: one shared skeleton (same height for every
agent = fair hitboxes), four role body styles, code-friendly animations, and
first-person arms. Colours are applied per agent at runtime (material overrides).

Run:  python3 tools/blender/make_agents.py models/characters
Materials (overridden in Godot): Primary, Secondary, Skin, Dark, AccentTeam, Visor.
"""
import math
import os
import sys

import bpy
from mathutils import Vector

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "models/characters"
FPS = 30

# ---------------------------------------------------------------- skeleton
# name: (head, tail, parent). Character faces -Y in Blender (+Z in Godot). +X = character's left.
BONES = {
    "root":      ((0, 0, 0.0), (0, 0, 0.25), None),
    "hips":      ((0, 0, 0.92), (0, 0, 1.02), "root"),
    "spine":     ((0, 0, 1.02), (0, 0, 1.24), "hips"),
    "chest":     ((0, 0, 1.24), (0, 0, 1.46), "spine"),
    "neck":      ((0, 0, 1.46), (0, 0, 1.55), "chest"),
    "head":      ((0, 0, 1.55), (0, 0, 1.85), "neck"),
    "upper_arm.L": ((0.21, 0, 1.42), (0.25, 0, 1.15), "chest"),
    "forearm.L":   ((0.25, 0, 1.15), (0.27, -0.02, 0.91), "upper_arm.L"),
    "hand.L":      ((0.27, -0.02, 0.91), (0.28, -0.03, 0.79), "forearm.L"),
    "upper_arm.R": ((-0.21, 0, 1.42), (-0.25, 0, 1.15), "chest"),
    "forearm.R":   ((-0.25, 0, 1.15), (-0.27, -0.02, 0.91), "upper_arm.R"),
    "hand.R":      ((-0.27, -0.02, 0.91), (-0.28, -0.03, 0.79), "forearm.R"),
    "thigh.L":   ((0.1, 0, 0.92), (0.11, 0.0, 0.5), "hips"),
    "shin.L":    ((0.11, 0.0, 0.5), (0.11, 0.02, 0.09), "thigh.L"),
    "foot.L":    ((0.11, 0.02, 0.09), (0.11, -0.12, 0.03), "shin.L"),
    "thigh.R":   ((-0.1, 0, 0.92), (-0.11, 0.0, 0.5), "hips"),
    "shin.R":    ((-0.11, 0.0, 0.5), (-0.11, 0.02, 0.09), "thigh.R"),
    "foot.R":    ((-0.11, 0.02, 0.09), (-0.11, -0.12, 0.03), "shin.R"),
}

_mats = {}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


def mat(name, color, metallic=0.0, rough=0.55, emit=0.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    _mats[name] = m
    return m


def palette():
    return {
        "primary": mat("Primary", (0.3, 0.32, 0.36)),
        "secondary": mat("Secondary", (0.55, 0.5, 0.42)),
        "skin": mat("Skin", (0.62, 0.45, 0.35), 0.0, 0.6),
        "dark": mat("Dark", (0.07, 0.075, 0.085), 0.3, 0.45),
        "team": mat("AccentTeam", (0.3, 0.7, 1.0), 0.0, 0.3, 1.5),
        "visor": mat("Visor", (0.95, 0.7, 0.25), 0.4, 0.15, 2.0),
    }


PARTS = []  # (object, bone)


def _finish(o, material, bone, bevel=0.0, smooth=True):
    o.data.materials.append(material)
    if bevel > 0:
        mod = o.modifiers.new("B", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    for p in o.data.polygons:
        p.use_smooth = smooth
    PARTS.append((o, bone))
    return o


def box(loc, size, material, bone, bevel=0.015, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    return _finish(o, material, bone, bevel)


def cyl(a, b, r1, r2, material, bone, verts=10):
    a, b = Vector(a), Vector(b)
    d = b - a
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=d.length, location=(a + b) / 2)
    o = bpy.context.active_object
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    bpy.ops.object.transform_apply(rotation=True)
    return _finish(o, material, bone)


def sphere(loc, r, material, bone, scale=(1, 1, 1), segs=14, rings=9):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=r, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return _finish(o, material, bone)


# ---------------------------------------------------------------- body
def base_body(P, style):
    # Legs
    for s, x in (("L", 0.105), ("R", -0.105)):
        cyl((x, 0, 0.9), (x, 0.0, 0.52), 0.085, 0.068, P["primary"], "thigh." + s)
        sphere((x, -0.015, 0.5), 0.066, P["dark"] if style != "sentinel" else P["secondary"], "shin." + s)
        cyl((x, 0.0, 0.5), (x, 0.015, 0.12), 0.064, 0.05, P["primary"], "shin." + s)
        box((x, -0.035, 0.06), (0.11, 0.24, 0.1), P["dark"], "foot." + s, 0.025)
        if style == "duelist":
            box((x, -0.06, 0.52), (0.1, 0.05, 0.12), P["secondary"], "shin." + s, 0.02)   # knee pads
    # Pelvis + belt
    box((0, 0, 0.95), (0.32, 0.2, 0.16), P["primary"], "hips", 0.03)
    box((0, 0, 1.02), (0.34, 0.215, 0.05), P["dark"], "hips", 0.01)
    box((0, -0.11, 1.02), (0.06, 0.02, 0.05), P["team"], "hips", 0.005)
    # Torso
    box((0, 0, 1.15), (0.33, 0.2, 0.22), P["primary"], "spine", 0.04)
    box((0, 0, 1.36), (0.42, 0.24, 0.24), P["secondary"], "chest", 0.05)
    box((0, -0.122, 1.36), (0.22, 0.02, 0.05), P["team"], "chest", 0.008)   # team light strip
    # Neck + head
    cyl((0, 0, 1.46), (0, 0, 1.56), 0.06, 0.055, P["skin"], "neck")
    sphere((0, -0.005, 1.67), 0.115, P["skin"], "head", (0.95, 1.0, 1.12))
    # Arms
    for s, x in (("L", 1), ("R", -1)):
        sphere((0.215 * x, 0, 1.42), 0.075, P["secondary"], "upper_arm." + s)
        cyl((0.215 * x, 0, 1.42), (0.25 * x, 0, 1.16), 0.06, 0.05, P["primary"], "upper_arm." + s)
        cyl((0.25 * x, 0, 1.16), (0.27 * x, -0.02, 0.93), 0.05, 0.042, P["primary"], "forearm." + s)
        box((0.272 * x, -0.025, 0.86), (0.06, 0.075, 0.11), P["dark"], "hand." + s, 0.02)   # gloves

    if style == "duelist":
        # Hood (shell around the back of the head) + short jacket collar
        sphere((0, 0.02, 1.69), 0.14, P["primary"], "head", (1.05, 1.05, 1.1))
        box((0, -0.115, 1.66), (0.17, 0.02, 0.04), P["visor"], "head", 0.008)    # visor band
        box((0, 0.0, 1.47), (0.26, 0.2, 0.06), P["primary"], "chest", 0.02)       # collar
        box((0, 0.13, 1.3), (0.3, 0.04, 0.3), P["dark"], "chest", 0.02)           # back plate
    elif style == "controller":
        # Long coat tails, high collar, face mask
        box((0, 0.01, 0.78), (0.36, 0.22, 0.42), P["primary"], "hips", 0.03)
        box((0, 0.0, 1.5), (0.3, 0.24, 0.1), P["secondary"], "chest", 0.03)
        box((0, -0.105, 1.63), (0.16, 0.03, 0.09), P["dark"], "head", 0.015)       # mask
        box((0, -0.12, 1.69), (0.14, 0.02, 0.025), P["visor"], "head", 0.006)
        box((0, 0.0, 1.79), (0.2, 0.2, 0.05), P["dark"], "head", 0.02)             # cap
    elif style == "initiator":
        # Backpack with antenna, goggles, chest pouches
        box((0, 0.17, 1.28), (0.28, 0.13, 0.32), P["dark"], "chest", 0.03)
        cyl((0.1, 0.2, 1.44), (0.12, 0.22, 1.78), 0.008, 0.005, P["dark"], "chest", 6)
        sphere((0.12, 0.22, 1.79), 0.018, P["visor"], "chest")
        for gx in (-0.05, 0.05):
            sphere((gx, -0.105, 1.69), 0.035, P["visor"], "head", (1, 0.6, 1))
        box((0, -0.06, 1.71), (0.22, 0.12, 0.03), P["dark"], "head", 0.01)        # goggle strap
        for px in (-0.1, 0.1):
            box((px, -0.13, 1.23), (0.08, 0.04, 0.08), P["secondary"], "spine", 0.015)
    elif style == "sentinel":
        # Helmet with visor, shoulder pauldrons, chest plate
        sphere((0, 0.0, 1.71), 0.135, P["secondary"], "head", (1.0, 1.05, 0.95))
        box((0, -0.115, 1.67), (0.19, 0.03, 0.06), P["visor"], "head", 0.01)
        for s, x in (("L", 1), ("R", -1)):
            box((0.24 * x, 0.0, 1.45), (0.16, 0.2, 0.08), P["secondary"], "upper_arm." + s, 0.03)
        box((0, -0.125, 1.3), (0.3, 0.04, 0.24), P["secondary"], "chest", 0.03)


def build_armature():
    bpy.ops.object.armature_add(location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = "Skeleton"
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    eb.remove(eb[0])
    for name, (h, t, parent) in BONES.items():
        b = eb.new(name)
        b.head = h
        b.tail = t
        if parent:
            b.parent = eb[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def skin_parts(arm, name):
    # Rigid weights: every vertex of a part follows exactly one bone.
    for o, bone in PARTS:
        vg = o.vertex_groups.new(name=bone)
        vg.add(list(range(len(o.data.vertices))), 1.0, "REPLACE")
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.ops.object.select_all(action="DESELECT")
    for o, _ in PARTS:
        o.select_set(True)
    bpy.context.view_layer.objects.active = PARTS[0][0]
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = name
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    body.parent = arm
    return body


# ---------------------------------------------------------------- animations
def pose(arm, frame, rots, root_z=0.0, root_rx=0.0):
    for pb in arm.pose.bones:
        pb.rotation_mode = "XYZ"
        r = rots.get(pb.name, (0, 0, 0))
        pb.rotation_euler = tuple(math.radians(v) for v in r)
        pb.keyframe_insert("rotation_euler", frame=frame)
    root = arm.pose.bones["root"]
    root.location = (0, root_z, 0)   # bone-local Y is world Z for an upright bone
    root.keyframe_insert("location", frame=frame)
    root.rotation_euler = (math.radians(root_rx), 0, 0)
    root.keyframe_insert("rotation_euler", frame=frame)


# Gun-holding arm pose (both hands forward at chest height).
HOLD = {
    "upper_arm.R": (-62, 0, -18), "forearm.R": (-48, 0, 8),
    "upper_arm.L": (-70, 0, 30), "forearm.L": (-40, 0, -20),
}


def merge(*ds):
    out = {}
    for d in ds:
        out.update(d)
    return out


def make_action(arm, name, keys, length):
    arm.animation_data_create()
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    for frame, rots, rz, rx in keys:
        pose(arm, frame, rots, rz, rx)
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    strip = track.strips.new(name, 1, act)
    strip.action_frame_end = length
    arm.animation_data.action = None


def animations(arm):
    breathe = {"chest": (2, 0, 0)}
    make_action(arm, "idle", [
        (1, merge(HOLD), 0, 0),
        (30, merge(HOLD, breathe), 0.005, 0),
        (60, merge(HOLD), 0, 0),
    ], 60)
    def legs(a):
        return {"thigh.L": (a, 0, 0), "shin.L": (max(0, -a) * 1.4 + 10, 0, 0),
                "thigh.R": (-a, 0, 0), "shin.R": (max(0, a) * 1.4 + 10, 0, 0)}
    for name, amp, length, bob in (("run", 38, 20, 0.04), ("walk", 22, 30, 0.015)):
        make_action(arm, name, [
            (1, merge(HOLD, legs(amp), {"spine": (6, 0, 0)}), 0, 0),
            (1 + length // 4, merge(HOLD, legs(0), {"spine": (6, 0, 0)}), bob, 0),
            (1 + length // 2, merge(HOLD, legs(-amp), {"spine": (6, 0, 0)}), 0, 0),
            (1 + 3 * length // 4, merge(HOLD, legs(0), {"spine": (6, 0, 0)}), bob, 0),
            (1 + length, merge(HOLD, legs(amp), {"spine": (6, 0, 0)}), 0, 0),
        ], 1 + length)
    crouch = {"thigh.L": (-75, 0, 0), "shin.L": (110, 0, 0), "foot.L": (-30, 0, 0),
              "thigh.R": (-60, 0, 0), "shin.R": (100, 0, 0), "foot.R": (-35, 0, 0), "spine": (12, 0, 0)}
    make_action(arm, "crouch", [(1, merge(HOLD, crouch), -0.42, 0), (40, merge(HOLD, crouch), -0.42, 0)], 40)
    make_action(arm, "death", [
        (1, merge(HOLD), 0, 0),
        (8, {"spine": (-15, 0, 0), "upper_arm.L": (-30, 0, 60), "upper_arm.R": (-30, 0, -60)}, -0.2, -40),
        (20, {"spine": (-10, 0, 0), "upper_arm.L": (10, 0, 80), "upper_arm.R": (10, 0, -80),
              "thigh.L": (-20, 0, 0), "shin.L": (30, 0, 0)}, -0.75, -90),
        (30, {"spine": (-10, 0, 0), "upper_arm.L": (10, 0, 80), "upper_arm.R": (10, 0, -80),
              "thigh.L": (-20, 0, 0), "shin.L": (30, 0, 0)}, -0.8, -90),
    ], 30)


def export(path, use_anims=True):
    bpy.context.scene.render.fps = FPS
    kwargs = dict(filepath=path, export_format="GLB", export_yup=True, export_apply=False)
    if use_anims:
        kwargs.update(export_animations=True, export_animation_mode="NLA_TRACKS", export_force_sampling=True)
    else:
        kwargs.update(export_animations=False)
    bpy.ops.export_scene.gltf(**kwargs)
    print("exported", path)


def make_body(style):
    reset()
    PARTS.clear()
    P = palette()
    base_body(P, style)
    arm = build_armature()
    body = skin_parts(arm, "Body")
    tris = sum(len(p.vertices) - 2 for p in body.data.polygons)
    animations(arm)
    export(os.path.join(OUT, f"agent_{style}.glb"))
    print(f"  {style}: ~{tris} tris")


# ---------------------------------------------------------------- first-person arms
def make_fp_arms():
    """Rigid arm parts for the first-person view. Each part starts at its joint and
    extends along +Y (Blender) = -Z (Godot), so code can aim it with look_at()."""
    reset()
    P = palette()
    sleeve = mat("Sleeve", (0.3, 0.32, 0.36))
    glove = mat("Glove", (0.08, 0.085, 0.09), 0.2, 0.5)
    cuff = mat("Cuff", (0.55, 0.5, 0.42))
    objs = []

    def part(name, build):
        before = set(bpy.context.scene.objects)
        build()
        new = [o for o in bpy.context.scene.objects if o not in before]
        for o in new:
            for m in list(o.modifiers):
                bpy.context.view_layer.objects.active = o
                bpy.ops.object.modifier_apply(modifier=m.name)
        bpy.ops.object.select_all(action="DESELECT")
        for o in new:
            o.select_set(True)
        bpy.context.view_layer.objects.active = new[0]
        if len(new) > 1:
            bpy.ops.object.join()
        o = bpy.context.active_object
        o.name = name
        objs.append(o)

    def upper():
        cyl((0, 0, 0), (0, 0.38, 0), 0.06, 0.052, sleeve, "x", 12)
        sphere((0, 0, 0), 0.062, sleeve, "x")

    def fore():
        cyl((0, 0, 0), (0, 0.33, 0), 0.05, 0.04, sleeve, "x", 12)
        cyl((0, 0.27, 0), (0, 0.36, 0), 0.046, 0.044, cuff, "x", 12)

    def hand():
        box((0, 0.05, 0), (0.07, 0.1, 0.035), glove, "x", 0.012)            # palm
        box((0, 0.115, -0.012), (0.07, 0.04, 0.035), glove, "x", 0.012,
            rot=(math.radians(-50), 0, 0))                                     # curled fingers
        box((0, 0.13, -0.04), (0.066, 0.035, 0.03), glove, "x", 0.01,
            rot=(math.radians(-100), 0, 0))
        box((0.042, 0.06, -0.01), (0.022, 0.06, 0.022), glove, "x", 0.008,
            rot=(0, 0, math.radians(-25)))                                     # thumb

    part("UpperArm", upper)
    part("Forearm", fore)
    part("Hand", hand)
    for o in objs:
        o.location = (0, 0, 0)
    export(os.path.join(OUT, "fp_arms.glb"), use_anims=False)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for style in ("duelist", "controller", "initiator", "sentinel"):
        make_body(style)
    make_fp_arms()
