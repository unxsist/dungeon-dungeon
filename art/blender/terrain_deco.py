"""Hell, Inc. wall decorations (torches, braziers, lava lamps, banners, notices), modelled
procedurally in Blender. Same style and conventions as props.py.

  blender -b --factory-startup --python art/blender/terrain_deco.py -- [--only NAME,...] [--preview]

Exports game/assets/models/deco_<name>.glb and, with --preview, renders
art/work/deco/<name>.png.

Wall-mount conventions (1 Blender unit = 1 game unit; walls are 3 high, an imp ~2.6 tall):
  - the wall surface is the plane y = 0; the piece sticks out towards -Y (Godot +Z)
  - the origin is the mount point on the wall (the game puts it ~2 units above the floor)
  - material names matter: "flame" / "flame_core" get an animated flicker shader in game,
    "ember", "lava_glass", "lava_blob" are emissive, "faction" is recoloured per owner.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "models")
PREVIEW = os.path.join(ROOT, "art", "work", "deco")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
if "--only" in argv:
    ONLY = set(argv[argv.index("--only") + 1].split(","))
DO_PREVIEW = "--preview" in argv

PALETTE = {
    "iron": ((0.24, 0.22, 0.27), 0.55, 0.25),
    "iron_light": ((0.42, 0.4, 0.46), 0.5, 0.25),
    "brass": ((0.9, 0.66, 0.26), 0.35, 0.35),
    "gold_trim": ((1.0, 0.78, 0.2), 0.35, 0.3),
    "wood": ((0.55, 0.32, 0.16), 0.75, 0.0),
    "wood_dark": ((0.34, 0.19, 0.1), 0.8, 0.0),
    "cork": ((0.76, 0.56, 0.34), 0.9, 0.0),
    "paper": ((0.97, 0.95, 0.88), 0.9, 0.0),
    "paper_yellow": ((1.0, 0.88, 0.4), 0.9, 0.0),
    "red": ((0.85, 0.12, 0.1), 0.45, 0.0),
    "black": ((0.07, 0.06, 0.07), 0.6, 0.0),
    "cream": ((0.96, 0.9, 0.76), 0.7, 0.0),
    "bone": ((0.93, 0.88, 0.76), 0.6, 0.0),
    "teal": ((0.12, 0.62, 0.58), 0.55, 0.0),
    "faction": ((0.0, 1.0, 1.0), 0.7, 0.0),
    # Points of interest (poi_*)
    "cardboard": ((0.74, 0.54, 0.32), 0.9, 0.0),
    "cardboard_dark": ((0.55, 0.38, 0.2), 0.9, 0.0),
    "tape": ((0.62, 0.45, 0.24), 0.5, 0.0),
    "white": ((0.97, 0.96, 0.93), 0.6, 0.0),
    "cloud": ((0.92, 0.94, 1.0), 0.95, 0.0),
    "sky": ((0.55, 0.76, 0.96), 0.6, 0.0),
    "stone": ((0.42, 0.36, 0.38), 0.85, 0.0),
    "stone_dark": ((0.28, 0.23, 0.26), 0.85, 0.0),
    "chair_red": ((0.7, 0.14, 0.12), 0.6, 0.0),
}
EMISSIVE = {
    "flame": ((1.0, 0.42, 0.06), 5.0),
    "flame_core": ((1.0, 0.85, 0.35), 6.0),
    "ember": ((1.0, 0.3, 0.05), 1.6),
    "lava_glass": ((0.95, 0.25, 0.4), 0.5),
    "lava_blob": ((1.0, 0.6, 0.1), 1.4),
    # Points of interest (poi_*): soul fire is re-shaded green in game (PoiView)
    "soulfire": ((0.35, 1.0, 0.45), 4.0),
    "soulfire_core": ((0.85, 1.0, 0.6), 5.0),
    "soul_glow": ((0.55, 1.0, 0.85), 1.2),
    "halo": ((1.0, 0.85, 0.35), 2.5),
    "crystal_pink": ((1.0, 0.3, 0.75), 0.9),
    "crystal_cyan": ((0.25, 0.9, 1.0), 0.9),
    "crystal_violet": ((0.65, 0.4, 1.0), 0.9),
}

_mats: dict = {}
_parts: list = []


def _lin(c: tuple) -> tuple:
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


def mat(name: str) -> bpy.types.Material:
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    if name in EMISSIVE:
        col, strength = EMISSIVE[name]
        col = _lin(col)
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Emission Color"].default_value = (*col, 1.0)
        bsdf.inputs["Emission Strength"].default_value = strength
        bsdf.inputs["Roughness"].default_value = 0.4
    else:
        col, rough, metal = PALETTE[name]
        col = _lin(col)
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*col, 1.0)
    _mats[name] = m
    return m


def _finish(obj, material: str, bevel: float, segments: int = 2):
    obj.data.materials.append(mat(material))
    if bevel > 0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    for poly in obj.data.polygons:
        poly.use_smooth = True
    obj.modifiers.new("smooth", "WEIGHTED_NORMAL").keep_sharp = False
    _parts.append(obj)
    return obj


def box(size, loc, material, bevel=0.03, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, bevel)


def cyl(r, h, loc, material, verts=16, bevel=0.02, r2=None, rot=(0, 0, 0)):
    """Cylinder (or frustum with r2) centred on loc along its own axis."""
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=h, vertices=verts, location=loc, rotation=rot)
    return _finish(bpy.context.active_object, material, bevel)


def ball(r, loc, material, scale=(1, 1, 1), seg=16):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, 0)


def ring(r, thick, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=loc, rotation=rot,
                                     major_segments=20, minor_segments=8)
    return _finish(bpy.context.active_object, material, 0)


def text(body, size, loc, material, rot=(math.radians(90), 0, 0), depth=0.02):
    bpy.ops.object.text_add(location=loc, rotation=rot)
    t = bpy.context.active_object
    t.data.body = body
    t.data.size = size
    t.data.extrude = depth
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    bpy.ops.object.convert(target="MESH")
    return _finish(bpy.context.active_object, material, 0)


def flame_tongue(r, h, loc, material, lean=(0.0, 0.0), curl=0.0):
    """A teardrop tongue of flame: a sphere whose upper half is drawn up into a curved tip."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.0, location=(0, 0, 0), segments=14, ring_count=10)
    o = bpy.context.active_object
    for v in o.data.vertices:
        x, y, z = v.co
        if z > 0:
            t = z  # 0 at the equator, 1 at the pole
            k = (1.0 - t) ** 0.9 * (1.0 + 0.35 * t)  # narrows towards the tip
            x, y = x * k, y * k
            zz = t * (h / r)
            # lean and an S-curl near the tip
            x += (lean[0] * t * t + curl * math.sin(t * math.pi) * t) * (h / r)
            y += lean[1] * t * t * (h / r)
            z = zz
        else:
            z = z * 0.85
        v.co = (x * r + loc[0], y * r + loc[1], z * r + loc[2])
    return _finish(o, material, 0)


def flame(loc, s=1.0):
    """A chunky cartoon flame: a curling main tongue, a bright core and side licks, joined into
    one object whose origin is the flame's base (the game's flicker shader sways it from there)."""
    x, y, z = loc
    first = len(_parts)
    flame_tongue(0.16 * s, 0.5 * s, (x, y, z + 0.13 * s), "flame", lean=(0.04, 0), curl=0.05)
    flame_tongue(0.1 * s, 0.32 * s, (x + 0.01 * s, y - 0.07 * s, z + 0.1 * s), "flame_core", lean=(0.02, 0), curl=0.03)
    flame_tongue(0.08 * s, 0.3 * s, (x - 0.1 * s, y + 0.01 * s, z + 0.12 * s), "flame", lean=(-0.12, 0), curl=-0.04)
    flame_tongue(0.07 * s, 0.24 * s, (x + 0.11 * s, y + 0.02 * s, z + 0.11 * s), "flame", lean=(0.12, 0), curl=0.04)
    flame_tongue(0.06 * s, 0.18 * s, (x, y + 0.1 * s, z + 0.12 * s), "flame", lean=(0, 0.08), curl=0.0)
    pieces = _parts[first:]
    del _parts[first:]
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    for o in pieces:  # apply modifiers before joining
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = "flame"
    bpy.context.scene.cursor.location = (x, y, z)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    _parts.append(o)


def slab(outline, thick, y, material, bevel=0.015):
    """A flat piece from a 2D outline in the XZ plane (x, z), thick along Y, centred on y."""
    verts = [(x, y + thick / 2, z) for (x, z) in outline] + [(x, y - thick / 2, z) for (x, z) in outline]
    n = len(outline)
    faces = [list(range(n)), list(range(2 * n - 1, n - 1, -1))]
    faces += [[i, (i + 1) % n, n + (i + 1) % n, n + i] for i in range(n)]
    me = bpy.data.meshes.new("slab")
    me.from_pydata(verts, [], faces)
    me.update()
    o = bpy.data.objects.new("slab", me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.object.mode_set(mode="OBJECT")
    return _finish(o, material, bevel)


def wall_plate(w, h, loc, material="iron"):
    box((w, 0.06, h), (loc[0], -0.03, loc[2]), material, bevel=0.02)
    for sx in (-1, 1):  # rivets
        ball(0.03, (loc[0] + sx * (w / 2 - 0.06), -0.065, loc[2] + h / 2 - 0.07), "iron_light")
        ball(0.03, (loc[0] + sx * (w / 2 - 0.06), -0.065, loc[2] - h / 2 + 0.07), "iron_light")


PROPS = {}


def prop(fn):
    PROPS[fn.__name__] = fn
    return fn


@prop
def torch():
    wall_plate(0.3, 0.46, (0, 0, 0))
    box((0.07, 0.36, 0.07), (0, -0.2, 0.0), "iron", bevel=0.015)       # arm
    ring(0.09, 0.03, (0, -0.36, 0.02), "iron")                           # holder ring
    tilt = math.radians(-18)
    cyl(0.065, 0.62, (0, -0.38, 0.12), "wood", verts=10, bevel=0.015, rot=(tilt, 0, 0))
    for zz in (0.08, 0.2):  # cloth wraps
        cyl(0.075, 0.05, (0, -0.38 - zz * math.sin(-tilt), 0.12 + zz), "wood_dark", verts=10, bevel=0.01,
            rot=(tilt, 0, 0))
    top = Vector((0, -0.38 - 0.31 * math.sin(-tilt), 0.12 + 0.31 * math.cos(tilt)))
    cyl(0.1, 0.14, (top.x, top.y, top.z + 0.02), "iron", verts=12, bevel=0.015, r2=0.13)  # cup
    flame((top.x, top.y, top.z + 0.08), 1.0)


@prop
def brazier():
    wall_plate(0.42, 0.5, (0, 0, -0.15))
    for sx in (-1, 1):
        box((0.06, 0.5, 0.06), (sx * 0.16, -0.25, -0.3), "iron", bevel=0.012, rot=(math.radians(-28), 0, 0))
    # Basket bowl: a squat frustum with a rim and bars.
    cyl(0.18, 0.24, (0, -0.48, 0.0), "iron", verts=16, bevel=0.02, r2=0.32)
    ring(0.32, 0.035, (0, -0.48, 0.12), "iron")
    rnd = random.Random(4)
    for i in range(9):  # coals
        a = rnd.random() * math.tau
        d = rnd.uniform(0.0, 0.22)
        ball(rnd.uniform(0.06, 0.09), (math.cos(a) * d, -0.48 + math.sin(a) * d, 0.14), rnd.choice(["ember", "black"]),
             scale=(1, 1, 0.7), seg=8)
    flame((0, -0.48, 0.14), 1.5)


@prop
def lava_lamp():
    # A corporate lava lamp on a little wall shelf.
    box((0.62, 0.36, 0.06), (0, -0.2, 0.0), "wood", bevel=0.02)
    for sx in (-1, 1):
        box((0.05, 0.05, 0.22), (sx * 0.24, -0.04, -0.12), "iron", bevel=0.01)
        box((0.05, 0.26, 0.05), (sx * 0.24, -0.15, -0.2), "iron", bevel=0.01, rot=(math.radians(40), 0, 0))
    cyl(0.14, 0.18, (0, -0.2, 0.12), "brass", verts=16, bevel=0.02, r2=0.08)   # base
    cyl(0.08, 0.4, (0, -0.2, 0.41), "lava_glass", verts=16, bevel=0, r2=0.12)  # glass
    ball(0.118, (0, -0.2, 0.62), "lava_glass", scale=(1, 1, 0.55))
    cyl(0.09, 0.1, (0, -0.2, 0.69), "brass", verts=16, bevel=0.015, r2=0.05)   # cap
    for (bx, bz, r) in ((0.0, 0.3, 0.06), (0.02, 0.47, 0.045), (-0.03, 0.58, 0.035)):
        ball(r, (bx, -0.2 - 0.06, bz), "lava_blob", scale=(1, 0.6, 1.2), seg=10)
    # Office mug next to it
    cyl(0.06, 0.12, (0.2, -0.22, 0.09), "cream", verts=12, bevel=0.01)
    ring(0.035, 0.012, (0.27, -0.22, 0.09), "cream", rot=(math.radians(90), 0, 0))


@prop
def banner():
    # The owner's banner: faction cloth with a gold crest, hung from an iron rod.
    cyl(0.03, 1.0, (0, -0.1, 0.7), "iron", verts=8, bevel=0, rot=(0, math.radians(90), 0))
    for sx in (-1, 1):
        ball(0.05, (sx * 0.52, -0.1, 0.7), "gold_trim", seg=10)
        box((0.04, 0.1, 0.04), (sx * 0.3, -0.05, 0.7), "iron", bevel=0.01)
    # Cloth with a swallowtail notch.
    slab([(-0.41, 0.66), (0.41, 0.66), (0.41, -0.82), (0.0, -0.5), (-0.41, -0.82)], 0.05, -0.12, "faction")
    box((0.86, 0.06, 0.08), (0, -0.13, 0.66), "gold_trim", bevel=0.015)        # top hem
    # Crest: a shield with little horns, a pitchfork painted on.
    slab([(-0.2, 0.36), (0.2, 0.36), (0.2, 0.0), (0.0, -0.2), (-0.2, 0.0)], 0.04, -0.16, "gold_trim")
    for sx in (-1, 1):
        cyl(0.055, 0.2, (sx * 0.17, -0.16, 0.44), "bone", verts=8, bevel=0, r2=0.0, rot=(0, sx * 0.5, 0))
    box((0.035, 0.03, 0.36), (0, -0.19, 0.08), "black", bevel=0)
    box((0.2, 0.03, 0.035), (0, -0.19, 0.2), "black", bevel=0)
    for sx in (-1, 0, 1):
        box((0.035, 0.03, 0.1), (sx * 0.085, -0.19, 0.26), "black", bevel=0)


@prop
def notice():
    # "DAYS WITHOUT INCIDENT: 0" board, the branch's proudest achievement.
    box((1.0, 0.07, 0.72), (0, -0.035, 0.1), "wood_dark", bevel=0.03)
    box((0.9, 0.04, 0.62), (0, -0.08, 0.1), "paper_yellow", bevel=0.01)
    text("DAYS WITHOUT", 0.11, (0, -0.11, 0.33), "black")
    text("INCIDENT", 0.11, (0, -0.11, 0.2), "black")
    box((0.34, 0.03, 0.26), (0, -0.105, -0.02), "paper", bevel=0.01)
    text("0", 0.24, (0, -0.13, -0.03), "red")
    for sx in (-1, 1):  # hazard corners
        box((0.12, 0.03, 0.06), (sx * 0.38, -0.105, -0.15), "black", bevel=0, rot=(0, sx * 0.6, 0))


@prop
def clock():
    # Horned office wall clock. Time is souls.
    cyl(0.34, 0.1, (0, -0.05, 0.1), "red", verts=24, bevel=0.03, rot=(math.radians(90), 0, 0))
    cyl(0.28, 0.04, (0, -0.1, 0.1), "cream", verts=24, bevel=0.01, rot=(math.radians(90), 0, 0))
    for i in range(12):
        a = i / 12 * math.tau
        box((0.03, 0.02, 0.06 if i % 3 else 0.09), (math.sin(a) * 0.22, -0.125, 0.1 + math.cos(a) * 0.22), "black",
            bevel=0, rot=(0, a, 0))
    box((0.03, 0.02, 0.18), (0.05, -0.135, 0.17), "black", bevel=0, rot=(0, math.radians(30), 0))
    box((0.025, 0.02, 0.24), (-0.07, -0.14, 0.12), "red", bevel=0, rot=(0, math.radians(-100), 0))
    ball(0.03, (0, -0.15, 0.1), "brass", seg=8)
    for sx in (-1, 1):
        cyl(0.07, 0.24, (sx * 0.22, -0.05, 0.47), "bone", verts=10, bevel=0, r2=0.0, rot=(0, sx * 0.55, 0))


# --- Points of interest (floor props: origin on the floor at the tile centre, Z up) -----------
# A tile is 4 x 4 units; an imp stands about 2.6 tall.

def soul_flame(loc, s=1.0):
    """Like flame(), in soul-fire materials (the game swaps them for a green flicker)."""
    x, y, z = loc
    first = len(_parts)
    flame_tongue(0.16 * s, 0.55 * s, (x, y, z + 0.13 * s), "soulfire", lean=(0.03, 0), curl=0.06)
    flame_tongue(0.1 * s, 0.36 * s, (x + 0.01 * s, y - 0.06 * s, z + 0.1 * s), "soulfire_core", lean=(0.02, 0), curl=0.03)
    flame_tongue(0.08 * s, 0.32 * s, (x - 0.1 * s, y + 0.01 * s, z + 0.12 * s), "soulfire", lean=(-0.12, 0), curl=-0.05)
    flame_tongue(0.07 * s, 0.26 * s, (x + 0.11 * s, y + 0.02 * s, z + 0.11 * s), "soulfire", lean=(0.12, 0), curl=0.04)
    pieces = _parts[first:]
    del _parts[first:]
    for o in pieces:
        bpy.context.view_layer.objects.active = o
        for m in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.ops.object.select_all(action="DESELECT")
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = "soulfire"
    bpy.context.scene.cursor.location = (x, y, z)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    _parts.append(o)


def crystal(r, h, loc, material, tilt=(0.0, 0.0)):
    """A hexagonal crystal prism with a pointed tip, standing on loc."""
    x, y, z = loc
    rot = (tilt[0], tilt[1], 0)
    body = h * 0.72
    dx = math.sin(tilt[1]) * body * 0.5
    dy = -math.sin(tilt[0]) * body * 0.5
    cyl(r, body, (x + dx, y + dy, z + body * 0.5 * math.cos(max(abs(tilt[0]), abs(tilt[1])))), material, verts=6,
        bevel=0.01, rot=rot)
    tip = h * 0.3
    k = body + tip * 0.5
    cyl(r, tip, (x + math.sin(tilt[1]) * k, y - math.sin(tilt[0]) * k, z + k * math.cos(max(abs(tilt[0]), abs(tilt[1])))),
        material, verts=6, bevel=0.0, r2=0.0, rot=rot)


@prop
def poi_crate():
    # Lost Property: a taped cardboard box, an umbrella and a single red shoe poking out.
    box((1.7, 1.5, 1.25), (0, 0, 0.63), "cardboard", bevel=0.05)
    box((1.74, 0.22, 1.27), (0, 0, 0.635), "tape", bevel=0.01)            # tape band
    for sx in (-1, 1):                                                       # open flaps
        box((0.8, 1.48, 0.05), (sx * 0.95, 0, 1.38), "cardboard_dark", bevel=0.01, rot=(0, sx * math.radians(-35), 0))
    # Umbrella: shaft and crook handle.
    cyl(0.05, 1.5, (0.35, 0.2, 1.45), "black", verts=8, bevel=0, rot=(math.radians(-12), math.radians(14), 0))
    ring(0.16, 0.05, (0.53, 0.06, 2.22), "wood", rot=(math.radians(90), 0, 0))
    cyl(0.2, 0.7, (0.3, 0.24, 1.25), "red", verts=8, bevel=0.01, r2=0.06, rot=(math.radians(-12), math.radians(14), 0))
    # A red high-heel shoe.
    ball(0.2, (-0.42, -0.1, 1.42), "red", scale=(1.6, 0.8, 0.7))
    cyl(0.04, 0.3, (-0.7, -0.1, 1.32), "red", verts=8, bevel=0)
    # A paper tag on a string, and a "LOST PROPERTY" label on the front.
    box((0.34, 0.03, 0.22), (0.62, -0.78, 0.85), "paper", bevel=0.01, rot=(0, math.radians(12), 0))
    box((1.2, 0.03, 0.34), (0, -0.765, 0.7), "paper_yellow", bevel=0.01)
    text("LOST PROPERTY", 0.16, (0, -0.79, 0.7), "black")


@prop
def poi_vent():
    # A soul vent: a cast-iron grate ring in the floor with green soul fire licking out.
    cyl(1.25, 0.22, (0, 0, 0.11), "stone_dark", verts=24, bevel=0.04)
    ring(1.05, 0.12, (0, 0, 0.24), "iron")
    cyl(0.95, 0.06, (0, 0, 0.2), "black", verts=24, bevel=0)
    for k in range(5):                                                       # grate bars
        box((0.08, 1.9, 0.08), (-0.76 + k * 0.38, 0, 0.27), "iron", bevel=0.01)
    box((1.9, 0.08, 0.08), (0, 0, 0.29), "iron", bevel=0.01)
    for a in range(8):                                                       # rivets
        t = a / 8 * math.tau
        ball(0.06, (math.cos(t) * 1.05, math.sin(t) * 1.05, 0.36), "iron_light", seg=8)
    soul_flame((0, 0, 0.25), 2.2)
    soul_flame((0.45, 0.25, 0.25), 1.2)
    soul_flame((-0.4, -0.3, 0.25), 1.3)
    ball(0.6, (0, 0, 0.22), "soul_glow", scale=(1.4, 1.4, 0.15))


@prop
def poi_outpost():
    # A Heavenly field office: a white pavilion on a cloud, gold trim, a floating halo.
    for (bx, by, r) in ((0, 0, 1.2), (0.9, 0.5, 0.75), (-0.9, 0.4, 0.8), (0.6, -0.8, 0.7), (-0.7, -0.7, 0.75), (0, 0.95, 0.7)):
        ball(r, (bx, by, 0.25), "cloud", scale=(1, 1, 0.45))
    cyl(1.05, 1.3, (0, 0, 1.05), "white", verts=16, bevel=0.03)
    ring(1.06, 0.06, (0, 0, 1.68), "gold_trim")
    ring(1.06, 0.06, (0, 0, 0.42), "gold_trim")
    cyl(1.3, 1.1, (0, 0, 2.25), "white", verts=16, bevel=0.03, r2=0.08)    # roof
    for k in range(8):                                                       # roof stripes
        t = k / 8 * math.tau
        box((0.06, 0.06, 1.25), (math.cos(t) * 0.68, math.sin(t) * 0.68, 2.25), "gold_trim", bevel=0,
            rot=(math.sin(t) * 0.86, -math.cos(t) * 0.86, 0))
    cyl(0.04, 0.6, (0, 0, 3.05), "gold_trim", verts=8, bevel=0)              # flag pole
    slab([(0.0, 0.0), (0.42, -0.08), (0.0, -0.22)], 0.03, 0.0, "sky", bevel=0.005)
    _parts[-1].location = (0.02, 0, 3.32)
    ring(0.45, 0.06, (0, 0, 3.6), "halo")                                    # the halo
    # The door flap, a little "IN" tray and a blue sash.
    box((0.62, 0.05, 0.95), (0, -1.04, 0.95), "sky", bevel=0.02)
    box((0.5, 0.36, 0.08), (0.75, -1.25, 0.55), "gold_trim", bevel=0.01)
    box((0.42, 0.3, 0.12), (0.75, -1.25, 0.64), "paper", bevel=0.01)


@prop
def poi_gem():
    # A cluster of gem crystals growing out of the top of a gem seam.
    ball(0.45, (0, 0, 0.05), "stone_dark", scale=(1.3, 1.1, 0.5), seg=10)
    crystal(0.22, 1.35, (0, 0, 0.1), "crystal_pink", (0.1, 0.05))
    crystal(0.17, 1.0, (0.35, 0.15, 0.05), "crystal_cyan", (0.25, 0.45))
    crystal(0.15, 0.85, (-0.33, 0.1, 0.05), "crystal_violet", (0.2, -0.5))
    crystal(0.12, 0.6, (0.1, -0.35, 0.05), "crystal_cyan", (-0.45, 0.1))
    crystal(0.1, 0.5, (-0.2, -0.3, 0.05), "crystal_pink", (-0.4, -0.35))


@prop
def poi_rubble():
    # The remains of an office: fallen stones, a toppled swivel chair and loose memos.
    rnd = random.Random(7)
    for k in range(7):
        a = rnd.random() * math.tau
        d = rnd.uniform(0.3, 1.2)
        ball(rnd.uniform(0.18, 0.34), (math.cos(a) * d, math.sin(a) * d, 0.1), rnd.choice(["stone", "stone_dark"]),
             scale=(1.2, 1.0, 0.7), seg=8)
    # Toppled chair: seat, back and a five-star base on its side.
    box((0.62, 0.6, 0.12), (0.2, 0.1, 0.36), "chair_red", bevel=0.04, rot=(math.radians(80), 0, math.radians(20)))
    box((0.6, 0.12, 0.7), (0.25, -0.35, 0.33), "chair_red", bevel=0.04, rot=(0, math.radians(75), math.radians(20)))
    cyl(0.05, 0.6, (0.62, 0.35, 0.3), "iron", verts=8, bevel=0, rot=(0, math.radians(90), math.radians(20)))
    for k in range(4):
        a = rnd.random() * math.tau
        d = rnd.uniform(0.2, 1.0)
        box((0.32, 0.42, 0.012), (math.cos(a) * d - 0.4, math.sin(a) * d, 0.02 + k * 0.01), "paper", bevel=0,
            rot=(0, 0, rnd.random() * 3))


@prop
def poi_sign():
    # "CLOSED" A-frame board in front of an abandoned branch office.
    for sy in (-1, 1):
        box((0.9, 0.06, 1.1), (0, sy * 0.22, 0.55), "wood", bevel=0.02, rot=(sy * math.radians(14), 0, 0))
    box((0.78, 0.03, 0.5), (0, -0.27, 0.68), "paper_yellow", bevel=0.01, rot=(math.radians(-14), 0, 0))
    text("CLOSED", 0.17, (0, -0.3, 0.74), "red", rot=(math.radians(76), 0, 0))
    text("SINCE 1666", 0.08, (0, -0.31, 0.55), "black", rot=(math.radians(76), 0, 0))


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _parts.clear()


def export(name: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in _parts:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "deco_" + name + ".glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True)


def preview(name: str) -> None:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
    shading.show_cavity = True
    shading.show_object_outline = True
    scene.render.resolution_x = 480
    scene.render.resolution_y = 480
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.color = (0.2, 0.12, 0.11)
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in _parts:
        for c in o.bound_box:
            v = o.matrix_world @ Vector(c)
            mins = Vector(map(min, mins, v))
            maxs = Vector(map(max, maxs, v))
    center = (mins + maxs) / 2
    size = max((maxs - mins).length, 0.8)
    bpy.ops.mesh.primitive_plane_add(size=size * 4, location=(0, 0.001, center.z), rotation=(math.radians(90), 0, 0))
    wall = bpy.context.active_object
    wm = bpy.data.materials.new("preview_wall")
    wm.diffuse_color = (0.45, 0.3, 0.26, 1.0)
    wall.data.materials.append(wm)
    bpy.ops.object.camera_add(location=center + Vector((size * 0.7, -size * 1.4, size * 0.45)))
    cam = bpy.context.active_object
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    os.makedirs(PREVIEW, exist_ok=True)
    scene.render.filepath = os.path.join(PREVIEW, name + ".png")
    bpy.ops.render.render(write_still=True)


def main() -> None:
    for n in [n for n in PROPS if not ONLY or n in ONLY]:
        reset()
        PROPS[n]()
        export(n)
        if DO_PREVIEW:
            preview(n)
        print("DECO", n, len(_parts), "parts")


main()
