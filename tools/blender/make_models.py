"""Generates StrikeFive's original low-poly weapon and training-bot models as GLB.

Run:  python3 tools/blender/make_models.py <output_dir>
Conventions (Blender space): barrel points +Y (becomes -Z / forward in Godot),
up is +Z, origin sits at the grip. Each weapon gets an empty named "Muzzle".
"""
import math
import os
import sys

import bpy
import bmesh  # noqa: F401  (available for future detail work)

OUT = sys.argv[-1] if len(sys.argv) > 1 and not sys.argv[-1].endswith(".py") else "models"

# --------------------------------------------------------------------------- utils

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mat_cache.clear()


_mat_cache = {}


def mat(name, color, metallic=0.0, rough=0.5, emission=None, strength=0.0):
    key = (name, color, metallic, rough, emission, strength)
    if key in _mat_cache:
        return _mat_cache[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = rough
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
    _mat_cache[key] = m
    return m


BEVEL_SEGMENTS = 2


def _finish(obj, material, bevel, segments=None):
    segments = segments or BEVEL_SEGMENTS
    obj.data.materials.append(material)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.harden_normals = True
    for p in obj.data.polygons:
        p.use_smooth = True
    wn = obj.modifiers.new("WN", "WEIGHTED_NORMAL")
    wn.keep_sharp = True
    return obj


def box(loc, size, material, bevel=0.003, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return _finish(o, material, bevel)


def cyl(loc, radius, depth, material, axis="Y", verts=16, bevel=0.0015, rot=None):
    r = {"X": (0, math.pi / 2, 0), "Y": (math.pi / 2, 0, 0), "Z": (0, 0, 0)}[axis]
    if rot:
        r = rot
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=r)
    o = bpy.context.active_object
    return _finish(o, material, bevel)


def sphere(loc, radius, material, scale=(1, 1, 1), segs=16, rings=10):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=radius, location=loc)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return _finish(o, material, 0)


def muzzle(y, z):
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=(0, y, z))
    bpy.context.active_object.name = "Muzzle"


def hands(grip_r, grip_l=None, mag=None):
    """Hand anchor points for the first-person arms (GripR = trigger hand,
    GripL = support hand, Mag = where the support hand goes during a reload)."""
    for name, loc in (("GripR", grip_r), ("GripL", grip_l), ("Mag", mag)):
        if loc is None:
            continue
        bpy.ops.object.empty_add(type="PLAIN_AXES", location=loc)
        bpy.context.active_object.name = name


def export(name, out_dir=None):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    # Apply modifiers then join into one mesh (one draw call per material).
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    bpy.context.active_object.name = name
    path = os.path.join(out_dir or OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=False,
                              export_apply=True, export_yup=True)
    tris = sum(len(p.vertices) - 2 for p in bpy.context.active_object.data.polygons)
    print(f"exported {path}  (~{tris} tris)")


# --------------------------------------------------------------------- materials

def palette():
    return {
        "gunmetal": mat("Gunmetal", (0.06, 0.065, 0.075), 0.85, 0.32),
        "polymer": mat("Polymer", (0.11, 0.115, 0.125), 0.0, 0.62),
        "steel": mat("Steel", (0.55, 0.57, 0.6), 1.0, 0.25),
        "tan": mat("Tan", (0.52, 0.43, 0.3), 0.0, 0.6),
        "olive": mat("Olive", (0.22, 0.26, 0.17), 0.0, 0.6),
        "accent_red": mat("AccentRed", (0.85, 0.2, 0.15), 0.2, 0.4),
        "accent_cyan": mat("AccentCyan", (0.1, 0.7, 0.75), 0.2, 0.4),
        "glass": mat("Lens", (0.05, 0.12, 0.15), 0.6, 0.1, (0.2, 0.9, 1.0), 1.5),
        "wood": mat("Wood", (0.38, 0.22, 0.12), 0.0, 0.55),
    }


# ----------------------------------------------------------------------- weapons

def trigger_guard(P, y, z, w=0.012):
    box((0, y + 0.012, z - 0.03), (w, 0.05, 0.006), P["gunmetal"], 0.002)
    box((0, y + 0.036, z - 0.015), (w, 0.006, 0.03), P["gunmetal"], 0.002)
    box((0, y + 0.005, z - 0.012), (0.004, 0.006, 0.018), P["steel"], 0.001)


def pistol(name, suppressed=False, accent="accent_red"):
    reset(); P = palette()
    # slide, frame, grip
    box((0, 0.06, 0.035), (0.03, 0.19, 0.032), P["gunmetal"], 0.004)
    for i in range(6):  # slide serrations
        box((0, -0.02 + i * 0.008, 0.035), (0.031, 0.003, 0.026), P["polymer"], 0.0)
    box((0, 0.06, 0.008), (0.028, 0.17, 0.022), P["polymer"], 0.003)
    box((0, -0.015, -0.045), (0.027, 0.045, 0.1), P["polymer"], 0.005, rot=(math.radians(-14), 0, 0))
    box((0, -0.025, -0.045), (0.029, 0.03, 0.07), P[accent], 0.004, rot=(math.radians(-14), 0, 0))
    trigger_guard(P, 0.02, 0.0)
    box((0, 0.145, 0.054), (0.004, 0.006, 0.006), P["steel"], 0.001)   # front sight
    box((0, -0.03, 0.054), (0.014, 0.006, 0.006), P["steel"], 0.001)   # rear sight
    tip = 0.158
    cyl((0, tip, 0.03), 0.006, 0.01, P["steel"], verts=12)
    if suppressed:
        cyl((0, tip + 0.075, 0.03), 0.016, 0.14, P["gunmetal"], verts=20, bevel=0.003)
        for i in range(3):
            cyl((0, tip + 0.03 + i * 0.04, 0.03), 0.0165, 0.006, P["polymer"], verts=20, bevel=0.0)
        tip += 0.15
    muzzle(tip + 0.005, 0.03)
    hands((0, -0.012, -0.03), (-0.022, -0.004, -0.06), (0, -0.03, -0.11))
    export(name)


def revolver(name):
    reset(); P = palette()
    box((0, 0.05, 0.03), (0.026, 0.07, 0.045), P["steel"], 0.004)        # frame
    cyl((0, 0.05, 0.026), 0.024, 0.05, P["gunmetal"], verts=12, bevel=0.003)  # cylinder
    for a in range(6):
        ang = a * math.pi / 3
        cyl((math.cos(ang) * 0.015, 0.076, 0.026 + math.sin(ang) * 0.015), 0.004, 0.004, P["polymer"], verts=8, bevel=0)
    cyl((0, 0.155, 0.04), 0.009, 0.15, P["steel"], verts=14, bevel=0.002)  # barrel
    box((0, 0.155, 0.051), (0.012, 0.15, 0.008), P["steel"], 0.002)        # top rib
    box((0, 0.225, 0.058), (0.004, 0.008, 0.008), P["steel"], 0.001)
    box((0, -0.02, -0.04), (0.028, 0.045, 0.095), P["wood"], 0.006, rot=(math.radians(-18), 0, 0))
    box((0, 0.005, 0.045), (0.006, 0.02, 0.012), P["gunmetal"], 0.002, rot=(math.radians(30), 0, 0))  # hammer
    trigger_guard(P, 0.03, -0.0)
    muzzle(0.235, 0.04)
    hands((0, -0.018, -0.03), (-0.022, -0.01, -0.06), (0, 0.05, 0.026))
    export(name)


def smg(name):
    reset(); P = palette()
    box((0, 0.08, 0.03), (0.04, 0.3, 0.055), P["polymer"], 0.006)          # receiver
    box((0, 0.08, 0.061), (0.022, 0.24, 0.008), P["gunmetal"], 0.002)      # rail
    box((0, 0.2, 0.03), (0.046, 0.08, 0.05), P["accent_cyan"], 0.006)      # handguard band
    box((0, 0.02, -0.035), (0.03, 0.04, 0.085), P["polymer"], 0.005, rot=(math.radians(-12), 0, 0))
    box((0, 0.1, -0.045), (0.026, 0.035, 0.11), P["gunmetal"], 0.004, rot=(math.radians(8), 0, 0))  # mag
    trigger_guard(P, 0.045, 0.0)
    box((0, -0.13, 0.03), (0.018, 0.12, 0.02), P["gunmetal"], 0.003)       # folding stock rails
    box((0, -0.19, 0.0), (0.03, 0.02, 0.07), P["polymer"], 0.004)
    cyl((0, 0.27, 0.035), 0.012, 0.08, P["gunmetal"], verts=16)
    box((0, 0.0, 0.075), (0.02, 0.02, 0.018), P["gunmetal"], 0.002)        # rear sight
    box((0, 0.19, 0.075), (0.006, 0.01, 0.016), P["gunmetal"], 0.001)
    muzzle(0.315, 0.035)
    hands((0, 0.022, -0.03), (0, 0.2, 0.002), (0, 0.11, -0.08))
    export(name)


def rifle(name, suppressed=False):
    reset(); P = palette()
    body = P["olive"] if not suppressed else P["polymer"]
    accent = P["accent_red"] if not suppressed else P["accent_cyan"]
    box((0, 0.1, 0.03), (0.045, 0.34, 0.06), body, 0.006)                  # receiver
    box((0, 0.1, 0.066), (0.024, 0.3, 0.01), P["gunmetal"], 0.002)         # top rail
    for i in range(9):
        box((0, -0.03 + i * 0.03, 0.073), (0.026, 0.012, 0.004), P["gunmetal"], 0.0)
    box((0, 0.36, 0.028), (0.05, 0.22, 0.05), body, 0.008)                 # handguard
    for i in range(4):
        box((0.026, 0.29 + i * 0.045, 0.028), (0.003, 0.025, 0.02), P["gunmetal"], 0.001)
        box((-0.026, 0.29 + i * 0.045, 0.028), (0.003, 0.025, 0.02), P["gunmetal"], 0.001)
    box((0, 0.13, -0.05), (0.03, 0.05, 0.13), P["gunmetal"], 0.004, rot=(math.radians(12), 0, 0))  # mag
    box((0, 0.02, -0.03), (0.03, 0.04, 0.09), P["polymer"], 0.005, rot=(math.radians(-14), 0, 0))  # grip
    trigger_guard(P, 0.05, 0.0)
    box((0, -0.15, 0.025), (0.04, 0.2, 0.055), body, 0.008)                # stock
    box((0, -0.25, 0.015), (0.044, 0.03, 0.085), P["polymer"], 0.006)      # butt pad
    box((0, -0.12, 0.06), (0.03, 0.12, 0.012), accent, 0.003)              # cheek accent
    box((0, 0.005, 0.088), (0.03, 0.05, 0.035), P["gunmetal"], 0.004)      # optic body
    cyl((0, 0.005, 0.098), 0.012, 0.052, P["gunmetal"], verts=16)
    cyl((0, 0.032, 0.098), 0.011, 0.003, P["glass"], verts=16, bevel=0)
    tip = 0.5
    cyl((0, tip - 0.02, 0.03), 0.009, 0.1, P["steel"], verts=14)
    if suppressed:
        cyl((0, tip + 0.08, 0.03), 0.02, 0.17, P["gunmetal"], verts=20, bevel=0.003)
        tip += 0.165
    else:
        cyl((0, tip + 0.035, 0.03), 0.014, 0.05, P["gunmetal"], verts=8, bevel=0.002)  # brake
        tip += 0.06
    muzzle(tip, 0.03)
    hands((0, 0.022, -0.03), (0, 0.36, 0.0), (0, 0.14, -0.09))
    export(name)


def sniper(name):
    reset(); P = palette()
    box((0, 0.08, 0.03), (0.046, 0.36, 0.06), P["tan"], 0.008)
    box((0, 0.35, 0.025), (0.05, 0.2, 0.05), P["tan"], 0.01)
    box((0, -0.18, 0.02), (0.042, 0.2, 0.07), P["tan"], 0.01)
    box((0, -0.29, 0.005), (0.046, 0.03, 0.1), P["polymer"], 0.006)
    box((0, 0.02, -0.035), (0.03, 0.04, 0.09), P["polymer"], 0.005, rot=(math.radians(-14), 0, 0))
    box((0, 0.11, -0.03), (0.032, 0.06, 0.06), P["gunmetal"], 0.004)
    trigger_guard(P, 0.05, 0.0)
    cyl((0.03, 0.04, 0.05), 0.006, 0.04, P["steel"], axis="X", verts=10)    # bolt handle
    sphere((0.05, 0.04, 0.05), 0.009, P["steel"])
    cyl((0, 0.07, 0.11), 0.022, 0.3, P["gunmetal"], verts=20, bevel=0.003)  # scope
    cyl((0, 0.23, 0.11), 0.028, 0.05, P["gunmetal"], verts=20, bevel=0.003)
    cyl((0, -0.09, 0.11), 0.026, 0.05, P["gunmetal"], verts=20, bevel=0.003)
    cyl((0, 0.256, 0.11), 0.025, 0.003, P["glass"], verts=20, bevel=0)
    for y in (0.0, 0.14):
        box((0, y, 0.078), (0.02, 0.02, 0.03), P["gunmetal"], 0.002)
    cyl((0, 0.66, 0.035), 0.011, 0.46, P["gunmetal"], verts=16)
    cyl((0, 0.9, 0.035), 0.018, 0.06, P["gunmetal"], verts=8, bevel=0.002)
    muzzle(0.935, 0.035)
    hands((0, 0.022, -0.035), (0, 0.35, 0.0), (0, 0.11, -0.05))
    export(name)


def knife(name):
    reset(); P = palette()
    box((0, -0.02, 0.0), (0.024, 0.1, 0.03), P["polymer"], 0.008)          # handle
    for i in range(4):
        box((0, -0.06 + i * 0.025, 0.0), (0.026, 0.006, 0.032), P["accent_red"], 0.002)
    box((0, 0.035, 0.0), (0.03, 0.012, 0.05), P["gunmetal"], 0.003)        # guard
    # Blade: tapered box via scaled cube + a tip wedge
    box((0, 0.11, 0.004), (0.004, 0.14, 0.032), P["steel"], 0.0015)
    box((0, 0.19, 0.012), (0.004, 0.035, 0.016), P["steel"], 0.0015, rot=(math.radians(-30), 0, 0))
    muzzle(0.21, 0.0)
    hands((0, -0.02, 0.0))
    export(name)


# ------------------------------------------------------------------- training bot

def taper(loc, bottom, top, height, material, bevel=0.02, segments=None):
    """A box whose top face has its own size and offset: bottom=(w, d), top=(w, d, shift_y)."""
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.active_object
    for v in o.data.vertices:
        up = v.co.z > 0
        w, d = (top[0], top[1]) if up else bottom
        v.co.x *= w
        v.co.y = v.co.y * d + (top[2] if up and len(top) > 2 else 0.0)
        v.co.z *= height
    return _finish(o, material, bevel, segments)


def ring(loc, radius, thick, material, rot=(math.pi / 2, 0, 0), segs=24):
    bpy.ops.mesh.primitive_torus_add(major_radius=radius, minor_radius=thick, major_segments=segs, minor_segments=4,
                                     location=loc, rotation=rot)
    return _finish(bpy.context.active_object, material, 0)


def training_bot():
    """Range target: a plated android. The silhouette follows TrainingBot's hitboxes (head r 0.2 at 1.66,
    torso 0.5 x 0.65 at 1.2, legs to 0.87), so what you aim at is what you hit."""
    global BEVEL_SEGMENTS
    BEVEL_SEGMENTS = 1          # twenty of these stand on the range: weighted normals hide the low count
    reset()
    shell = mat("BotShell", (0.5, 0.52, 0.56), 0.15, 0.36)
    plate = mat("BotPlate", (0.2, 0.225, 0.27), 0.55, 0.38)
    joint = mat("BotJoint", (0.05, 0.055, 0.065), 0.7, 0.45)
    accent = mat("Accent", (0.95, 0.45, 0.2), 0.0, 0.4, (0.95, 0.45, 0.2), 1.0)
    visor = mat("AccentVisor", (0.95, 0.45, 0.2), 0.0, 0.2, (0.95, 0.45, 0.2), 2.0)
    # Blender: front faces -Y
    for s in (-1, 1):
        x = 0.115 * s
        taper((x, -0.035, 0.045), (0.12, 0.27), (0.09, 0.17, 0.03), 0.09, plate, 0.018)     # boot
        cyl((x, 0.01, 0.11), 0.042, 0.13, joint, axis="X", verts=12, bevel=0.006)           # ankle
        taper((x, 0.015, 0.27), (0.085, 0.1), (0.125, 0.15), 0.28, shell, 0.03)             # shin
        taper((x, -0.055, 0.29), (0.05, 0.03), (0.08, 0.04), 0.2, plate, 0.01)              # shin plate
        box((x, -0.078, 0.36), (0.045, 0.008, 0.012), accent, 0.002)
        cyl((x, 0, 0.465), 0.062, 0.14, joint, axis="X", verts=12, bevel=0.008)             # knee
        taper((x, -0.05, 0.47), (0.075, 0.05), (0.06, 0.04), 0.1, shell, 0.015)             # knee cap
        taper((x, 0, 0.67), (0.12, 0.14), (0.155, 0.185), 0.31, shell, 0.035)               # thigh
        taper((x + 0.066 * s, 0, 0.68), (0.03, 0.09), (0.035, 0.12), 0.2, plate, 0.01)      # outer panel
        sphere((x, 0, 0.85), 0.075, joint, segs=12, rings=8)                                # hip
    taper((0, 0, 0.91), (0.2, 0.17), (0.32, 0.2), 0.13, plate, 0.03)                        # pelvis
    taper((0, -0.1, 0.9), (0.07, 0.03), (0.12, 0.04), 0.11, shell, 0.01)
    for i in range(3):                                                                       # ribbed waist
        cyl((0, 0, 1.0 + i * 0.035), 0.115 - 0.004 * i, 0.026, joint, axis="Z", verts=14, bevel=0.006)
    taper((0, 0, 1.24), (0.3, 0.19), (0.45, 0.25), 0.36, shell, 0.055, 3)                    # chest
    for s in (-1, 1):
        taper((0.115 * s, -0.115, 1.3), (0.15, 0.04), (0.2, 0.05), 0.17, shell, 0.018)       # pecs
        taper((0.085 * s, -0.095, 1.125), (0.085, 0.03), (0.12, 0.035), 0.12, plate, 0.01)   # abs
        box((0.19 * s, -0.08, 1.17), (0.012, 0.09, 0.1), accent, 0.002)                      # side vents
    cyl((0, -0.135, 1.27), 0.062, 0.04, joint, axis="Y", verts=12, bevel=0.006)              # target core
    ring((0, -0.158, 1.27), 0.052, 0.007, accent)
    cyl((0, -0.158, 1.27), 0.02, 0.012, accent, axis="Y", verts=12, bevel=0.002)
    taper((0, 0.13, 1.25), (0.2, 0.06), (0.28, 0.08), 0.28, plate, 0.02)                     # back unit
    for s in (-1, 1):
        cyl((0.07 * s, 0.17, 1.25), 0.022, 0.2, joint, axis="Z", verts=10, bevel=0.004)
    taper((0, 0, 1.43), (0.24, 0.17), (0.15, 0.13), 0.05, plate, 0.012)                      # collar
    cyl((0, 0, 1.49), 0.05, 0.09, joint, axis="Z", verts=12, bevel=0.004)                    # neck
    sphere((0, 0.005, 1.7), 0.135, shell, (0.93, 1.08, 1.0), 16, 10)                         # skull
    taper((0, -0.02, 1.605), (0.13, 0.15), (0.2, 0.22), 0.11, shell, 0.03)                   # jaw
    taper((0, -0.115, 1.685), (0.19, 0.07), (0.2, 0.06, 0.012), 0.085, joint, 0.02)          # face glass
    box((0, -0.147, 1.695), (0.155, 0.012, 0.026), visor, 0.004)                             # eye line
    box((0, 0.0, 1.832), (0.022, 0.15, 0.014), accent, 0.004)                                # crown stripe
    for s in (-1, 1):
        cyl((0.128 * s, 0.01, 1.675), 0.042, 0.03, plate, axis="X", verts=12, bevel=0.006)   # ears
        sphere((0.27 * s, 0, 1.375), 0.07, joint, segs=12, rings=8)                          # shoulder joint
        sphere((0.285 * s, 0, 1.39), 0.098, shell, (0.9, 1.0, 0.86), 12, 8)                  # shoulder cap
        ring((0.3 * s, 0, 1.345), 0.082, 0.006, accent, (0, 0, 0), 18)
        taper((0.31 * s, 0, 1.2), (0.075, 0.085), (0.09, 0.105), 0.2, plate, 0.02)           # upper arm
        cyl((0.315 * s, 0, 1.075), 0.045, 0.1, joint, axis="X", verts=14, bevel=0.006)       # elbow
        taper((0.32 * s, -0.02, 0.945), (0.07, 0.075), (0.105, 0.115), 0.22, shell, 0.025)   # forearm
        box((0.372 * s, -0.02, 0.96), (0.008, 0.03, 0.11), accent, 0.002)
        taper((0.32 * s, -0.03, 0.78), (0.045, 0.07), (0.06, 0.085), 0.12, joint, 0.015)     # hand
        box((0.295 * s, -0.075, 0.8), (0.022, 0.025, 0.07), joint, 0.006)                    # thumb
    char_dir = os.path.join(OUT, "..", "characters")
    os.makedirs(char_dir, exist_ok=True)
    export("training_bot", char_dir)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    pistol("pistol_light")
    pistol("pistol_suppressed", suppressed=True, accent="accent_cyan")
    revolver("revolver")
    smg("smg")
    rifle("rifle_heavy")
    rifle("rifle_suppressed", suppressed=True)
    sniper("sniper")
    knife("knife")
    training_bot()
