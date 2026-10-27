"""Hell, Inc. room kits, modelled procedurally in Blender.

  blender -b --factory-startup --python art/blender/props.py -- [--only NAME,...] [--preview]

Exports one glTF binary per prop to game/assets/models/<name>.glb and, with --preview,
renders art/work/props/<name>.png. (The heart and portals are built by another script.)

Conventions (1 Blender unit = 1 game unit; a tile is 4x4, walls are 3 high, an imp is
about 2.6 tall):
  - the prop stands on z = 0, centred on the origin
  - its FRONT faces -Y in Blender, which is +Z in Godot (where users stand)
  - static parts are joined into one mesh ("body") so a prop costs a few draw calls
  - moving parts are separate objects whose names tell the game how to animate them
    (Godot axes: x right, y up, z towards the front; see game/src/view/room_life.gd):
      spin_<axis>_<deg per s>_<tag>          constant rotation about the object origin
      sway_<axis>_<deg>_<period ms>_<tag>    pendulum swing
      bob_<cm>_<period ms>_<tag>             vertical bobbing
      fill_<tag>                             scaled by the room's stored gold
      flame_<tag>                            a flame (the game adds a flicker shader)
  - empties mark effects: fx_<steam|sparks|smoke|embers|sparkle|motes|bubbles>_<n>
    and light_<kind>_<n> (a key light, capped in the game)
  - material names matter: "faction" is recoloured per owner, "snack_window" dims when a
    vending machine is sold out, "blanket" is tinted per bed, "flame" / "lava_lamp" / "led"
    / "magic" / "coals" get animated shaders in the game.
Style: chunky, toy-like shapes with soft bevels and saturated colours; the game adds an
ink outline to match the paper characters. Metals stay low-metallic: the dungeon has no
sky to reflect, so fully metallic surfaces would render black.
"""
import math
import os
import random
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "models")
PREVIEW = os.path.join(ROOT, "art", "work", "props")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
if "--only" in argv:
    ONLY = set(argv[argv.index("--only") + 1].split(","))
DO_PREVIEW = "--preview" in argv

# --- palette -------------------------------------------------------------------

PALETTE = {
    "pearl": ((0.86, 0.85, 0.9), 0.25, 0.0),
    "sky": ((0.56, 0.83, 1.0), 0.6, 0.0),
    "gold": ((1.0, 0.76, 0.16), 0.3, 0.35),
    "gold_dark": ((0.78, 0.48, 0.05), 0.4, 0.35),
    "wood": ((0.55, 0.32, 0.16), 0.75, 0.0),
    "wood_dark": ((0.34, 0.19, 0.1), 0.8, 0.0),
    "wood_light": ((0.78, 0.55, 0.32), 0.7, 0.0),
    "iron": ((0.3, 0.3, 0.36), 0.5, 0.3),
    "steel": ((0.66, 0.68, 0.74), 0.4, 0.35),
    "chrome": ((0.82, 0.84, 0.9), 0.25, 0.4),
    "brass": ((0.88, 0.66, 0.28), 0.35, 0.35),
    "copper": ((0.85, 0.45, 0.25), 0.35, 0.35),
    "red": ((0.82, 0.12, 0.1), 0.45, 0.0),
    "red_dark": ((0.5, 0.06, 0.06), 0.5, 0.0),
    "purple": ((0.42, 0.18, 0.62), 0.8, 0.0),
    "purple_dark": ((0.24, 0.1, 0.38), 0.85, 0.0),
    "purple_light": ((0.65, 0.42, 0.85), 0.8, 0.0),
    "cloth_white": ((0.95, 0.92, 0.86), 0.9, 0.0),
    "teal": ((0.12, 0.62, 0.58), 0.55, 0.0),
    "teal_dark": ((0.06, 0.36, 0.36), 0.6, 0.0),
    "cream": ((0.96, 0.9, 0.76), 0.7, 0.0),
    "white": ((0.94, 0.94, 0.92), 0.5, 0.0),
    "black": ((0.06, 0.05, 0.06), 0.6, 0.0),
    "stone": ((0.42, 0.36, 0.38), 0.9, 0.0),
    "stone_dark": ((0.26, 0.22, 0.25), 0.9, 0.0),
    "stone_light": ((0.62, 0.56, 0.56), 0.85, 0.0),
    "marble": ((0.88, 0.84, 0.82), 0.35, 0.0),
    "brick": ((0.66, 0.27, 0.18), 0.9, 0.0),
    "brick_dark": ((0.42, 0.16, 0.12), 0.9, 0.0),
    "coal": ((0.1, 0.08, 0.09), 0.9, 0.0),
    "paper": ((0.97, 0.95, 0.88), 0.9, 0.0),
    "parchment": ((0.93, 0.83, 0.6), 0.9, 0.0),
    "bone": ((0.93, 0.88, 0.76), 0.6, 0.0),
    "green": ((0.22, 0.6, 0.3), 0.6, 0.0),
    "green_dark": ((0.1, 0.36, 0.2), 0.6, 0.0),
    "felt": ((0.1, 0.48, 0.3), 0.95, 0.0),
    "blue": ((0.18, 0.32, 0.72), 0.6, 0.0),
    "blue_light": ((0.4, 0.62, 0.95), 0.6, 0.0),
    "navy": ((0.1, 0.14, 0.32), 0.7, 0.0),
    "orange": ((1.0, 0.45, 0.08), 0.6, 0.0),
    "pink": ((1.0, 0.45, 0.65), 0.6, 0.0),
    "yellow": ((1.0, 0.82, 0.12), 0.6, 0.0),
    "rope": ((0.86, 0.72, 0.46), 0.95, 0.0),
    "burlap": ((0.78, 0.62, 0.4), 0.95, 0.0),
    "leather": ((0.6, 0.22, 0.12), 0.6, 0.0),
    "terracotta": ((0.8, 0.4, 0.22), 0.85, 0.0),
    "plant": ((0.44, 0.58, 0.18), 0.7, 0.0),
    "plant_dead": ((0.62, 0.5, 0.2), 0.8, 0.0),
    "rubber": ((0.12, 0.12, 0.14), 0.8, 0.0),
    "mat_blue": ((0.2, 0.42, 0.85), 0.8, 0.0),
    "shirt": ((0.96, 0.96, 0.98), 0.8, 0.0),
    "khaki": ((0.6, 0.55, 0.42), 0.85, 0.0),
    "blanket": ((0.55, 0.25, 0.75), 0.9, 0.0),
    "wax": ((0.97, 0.92, 0.8), 0.6, 0.0),
    "glass": ((0.62, 0.82, 0.95), 0.15, 0.0),
    "water": ((0.35, 0.68, 1.0), 0.15, 0.0),
    "faction": ((0.0, 1.0, 1.0), 0.4, 0.0),
}
EMISSIVE = {
    "holy_glow": ((0.55, 0.8, 1.0), 0.9),
    "glow": ((1.0, 0.45, 0.08), 6.0),
    "coals": ((1.0, 0.36, 0.06), 5.0),
    "flame": ((1.0, 0.62, 0.18), 6.0),
    "snack_window": ((0.75, 0.92, 1.0), 1.6),
    "lamp": ((1.0, 0.8, 0.45), 4.0),
    "screen": ((0.35, 0.95, 0.6), 2.0),
    "led": ((1.0, 0.25, 0.2), 3.0),
    "magic": ((0.45, 0.7, 1.0), 4.0),
    "lava_lamp": ((1.0, 0.35, 0.5), 2.5),
    "hot_metal": ((1.0, 0.5, 0.12), 4.0),
}
BOOK_COLORS = ["red", "blue", "green", "purple", "orange", "yellow", "teal", "red_dark", "pink"]

_mats: dict = {}


def _lin(c: tuple) -> tuple:
    """Palette values are sRGB (as picked by eye); Blender material colours are linear."""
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
        m.diffuse_color = (*col, 1.0)
    else:
        col, rough, metal = PALETTE[name]
        col = _lin(col)
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        m.diffuse_color = (*col, 1.0)
    _mats[name] = m
    return m


# --- primitives ------------------------------------------------------------------

_parts: list = []    # static parts, joined into "body" on export
_groups: list = []   # (name, parts, pivot): moving parts, one object each
_markers: list = []  # empties (effects, lights)


def _finish(obj, material: str, bevel: float, segments: int = 2) -> bpy.types.Object:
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


def box(size, loc, material, bevel=0.06, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, bevel)


def cyl(r, h, loc, material, verts=20, bevel=0.04, r2=None, rot=(0, 0, 0)):
    """Cylinder (or cone/frustum with r2) standing on loc (unrotated)."""
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts,
                                            location=(loc[0], loc[1], loc[2] + h / 2), rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=h, vertices=verts,
                                        location=(loc[0], loc[1], loc[2] + h / 2), rotation=rot)
    return _finish(bpy.context.active_object, material, bevel)


def rod(p0, p1, r, material, verts=12, bevel=0.0, r2=None):
    """A cylinder (or cone) from point p0 to p1."""
    a, b = Vector(p0), Vector(p1)
    d = b - a
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d.length, vertices=verts, location=(a + b) / 2)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=d.length, vertices=verts, location=(a + b) / 2)
    o = bpy.context.active_object
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return _finish(o, material, bevel)


def disc(r, h, center, material, axis="y", verts=24, bevel=0.03):
    """A cylinder centred on `center` with its axis along x, y or z."""
    rot = {"x": (0, math.radians(90), 0), "y": (math.radians(90), 0, 0), "z": (0, 0, 0)}[axis]
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts, location=center, rotation=rot)
    return _finish(bpy.context.active_object, material, bevel)


def ball(r, loc, material, scale=(1, 1, 1), seg=16, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2, rotation=rot)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, 0)


def ring(r, thick, loc, material, rot=(0, 0, 0), seg=24):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=loc, rotation=rot,
                                     major_segments=seg, minor_segments=10)
    return _finish(bpy.context.active_object, material, 0)


def tube(points, r, material, closed=False, res=6):
    """A rope / cable / chain through `points` (a smooth curve with a round profile)."""
    cu = bpy.data.curves.new("tube", "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = r
    cu.bevel_resolution = 2
    cu.resolution_u = res
    sp = cu.splines.new("NURBS" if len(points) > 2 else "POLY")
    sp.points.add(len(points) - 1)
    for i, p in enumerate(points):
        sp.points[i].co = (*p, 1.0)
    sp.use_endpoint_u = True
    sp.use_cyclic_u = closed
    if len(points) > 2:
        sp.order_u = 3
    o = bpy.data.objects.new("tube", cu)
    bpy.context.collection.objects.link(o)
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.convert(target="MESH")
    return _finish(bpy.context.active_object, material, 0)


def text(body, size, loc, material, rot=(math.radians(90), 0, 0), depth=0.03):
    bpy.ops.object.text_add(location=loc, rotation=rot)
    t = bpy.context.active_object
    t.data.body = body
    t.data.size = size
    t.data.extrude = depth
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    bpy.ops.object.convert(target="MESH")
    return _finish(bpy.context.active_object, material, 0)


def coin(loc, tilt=0.0, spin=0.0, r=0.17):
    return cyl(r, 0.06, loc, "gold", verts=10, bevel=0, rot=(tilt, 0, spin))


def flame(loc, s=1.0, tag="a"):
    """A flame: a teardrop of two layers, its own object so the game can flicker it."""
    with anim("flame_" + tag, loc):
        x, y, z = loc
        ball(0.16 * s, (x, y, z + 0.14 * s), "flame", scale=(1, 1, 1.0))
        cyl(0.155 * s, 0.42 * s, (x, y, z + 0.14 * s), "flame", verts=12, r2=0.0, bevel=0)
        ball(0.08 * s, (x, y - 0.06 * s, z + 0.12 * s), "lamp", scale=(1, 1, 1.4))


def candle(loc, h=0.35, r=0.07, tag="a", lit=True):
    x, y, z = loc
    cyl(r, h, (x, y, z), "wax", verts=10, bevel=0.015)
    ball(r * 0.75, (x + r * 0.6, y - r * 0.5, z + h * 0.8), "wax", scale=(0.6, 0.6, 1.4))  # drip
    cyl(0.012, 0.06, (x, y, z + h), "black", verts=6, bevel=0)
    if lit:
        flame((x, y, z + h + 0.02), s=r / 0.11, tag=tag)


class anim:
    """Parts created inside `with anim(name, pivot):` become one moving object."""

    def __init__(self, name, pivot=(0, 0, 0)):
        self.name = name
        self.pivot = pivot

    def __enter__(self):
        self.start = len(_parts)
        return self

    def __exit__(self, *exc):
        objs = _parts[self.start:]
        del _parts[self.start:]
        _groups.append((self.name, objs, self.pivot))


def marker(name, loc):
    bpy.ops.object.empty_add(type="PLAIN_AXES", radius=0.2, location=loc)
    o = bpy.context.active_object
    o.name = name
    _markers.append(o)


# --- props -------------------------------------------------------------------------

PROPS = {}


def prop(fn):
    PROPS[fn.__name__] = fn
    return fn


# === Treasury ========================================================================

def _heap(radius: float, height: float, coins: int, seed: int, stacks: list, base=(0, 0, 0), loose=6) -> None:
    """A heap built from coins: a low gold mound fully shingled with tilted coins."""
    rnd = random.Random(seed)
    bx, by, bz = base
    mr, mh = radius * 0.92, height * 0.92          # mound ellipsoid radii
    cz = height * 0.9 - mh                         # centre below ground, top at 0.9 * height
    ball(mr, (bx, by, bz + cz), "gold", scale=(1, 1, mh / mr), seg=20)

    def surface(d: float) -> float:
        return cz + mh * math.sqrt(max(0.0, 1 - (d / mr) ** 2))

    for i in range(coins):
        a = rnd.random() * math.tau
        d = math.sqrt(rnd.random()) * mr * 0.97
        z = max(0.0, surface(d))
        # Tilt each coin to follow the slope of the mound.
        slope = math.atan2(mh * (d / mr), mr * math.sqrt(max(0.05, 1 - (d / mr) ** 2))) if d > 0 else 0
        tilt = slope + rnd.uniform(-0.2, 0.2)
        cyl(0.2, 0.06, (bx + math.cos(a) * d, by + math.sin(a) * d, bz + z - 0.03), "gold", verts=10, bevel=0,
            rot=(-tilt * math.sin(a), tilt * math.cos(a), rnd.random() * 6))
    for (x, y, n) in stacks:
        for i in range(n):
            cyl(0.2, 0.065, (bx + x + rnd.uniform(-0.02, 0.02), by + y + rnd.uniform(-0.02, 0.02), bz + i * 0.07),
                "gold", verts=10, bevel=0)
    for i in range(loose):  # loose coins around the base
        a = rnd.random() * math.tau
        d = radius + rnd.uniform(0.05, 0.35)
        cyl(0.2, 0.06, (bx + math.cos(a) * d, by + math.sin(a) * d, bz), "gold", verts=10, bevel=0)


def gem(loc, color, r=0.13):
    ball(r, loc, color, scale=(1, 1, 0.8), seg=8)


@prop
def coins_small():
    _heap(0.8, 0.55, 40, 1, [(0.85, -0.5, 5)])
    gem((-0.25, -0.3, 0.42), "green", 0.09)
    marker("fx_sparkle_1", (0, 0, 0.6))


@prop
def coins_large():
    _heap(1.35, 1.0, 110, 2, [(1.3, -0.8, 8), (-1.35, -0.55, 6), (1.0, 1.0, 10)])
    gem((0.2, -0.35, 1.0), "red")
    gem((-0.5, -0.6, 0.7), "blue", 0.1)
    gem((0.6, 0.1, 0.85), "green", 0.1)
    marker("fx_sparkle_1", (0, 0, 1.1))


@prop
def chest():
    # An open treasure chest overflowing with gold.
    box((1.6, 1.0, 0.75), (0, 0, 0.375), "wood", bevel=0.08)
    for x in (-0.8, 0.8):
        box((0.1, 1.06, 0.8), (x, 0, 0.4), "iron", bevel=0.03)
    box((1.66, 0.1, 0.12), (0, -0.5, 0.55), "iron", bevel=0.03)
    box((0.22, 0.08, 0.26), (0, -0.53, 0.5), "brass", bevel=0.03)
    ball(0.72, (0, 0, 0.72), "gold_dark", scale=(1.05, 0.65, 0.5))
    rnd = random.Random(3)
    for i in range(18):
        coin((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.3, 0.3), 0.85 + rnd.random() * 0.2), rnd.uniform(-0.5, 0.5), rnd.random() * 6)
    # Lid swung open behind.
    box((1.62, 0.12, 0.95), (0, 0.6, 1.15), "wood", bevel=0.06, rot=(math.radians(-18), 0, 0))
    box((1.66, 0.14, 0.12), (0, 0.72, 1.55), "iron", bevel=0.03, rot=(math.radians(-18), 0, 0))
    gem((0.25, -0.25, 1.05), "red", 0.12)
    rod((-0.3, -0.1, 0.95), (-0.1, -0.3, 1.25), 0.03, "gold")  # a sceptre poking out
    ball(0.08, (-0.1, -0.3, 1.27), "red", seg=8)
    for i in range(4):
        coin((0.5 + i * 0.13, -0.75, 0), 0, i)
    marker("fx_sparkle_1", (0, 0, 1.1))


def _stanchion(x, y):
    cyl(0.2, 0.06, (x, y, 0), "brass", verts=14)
    cyl(0.05, 1.0, (x, y, 0.05), "brass", verts=10, bevel=0.01)
    ball(0.09, (x, y, 1.08), "brass", seg=10)


@prop
def gold_mountain():
    """Treasury centre piece (2x2 tiles): a vault display of a great gold heap behind
    velvet ropes. The heap itself is "fill_pile" and grows with the stored gold."""
    # Marble dais with a gold trim.
    cyl(3.4, 0.22, (0, 0, 0), "marble", verts=40, bevel=0.05)
    cyl(3.1, 0.16, (0, 0, 0.22), "red_dark", verts=40, bevel=0.04)
    ring(3.25, 0.06, (0, 0, 0.22), "gold", seg=48)
    with anim("fill_pile", (0, 0, 0.38)):
        _heap(2.4, 2.4, 230, 11, [(1.9, -1.4, 7), (-2.1, -1.1, 9), (1.6, 1.6, 6)], base=(0, 0, 0.38), loose=10)
        gem((0.5, -0.9, 2.1), "red", 0.2)
        gem((-0.7, -1.3, 1.6), "blue", 0.17)
        gem((1.1, -0.6, 1.8), "green", 0.16)
        gem((-1.2, 0.4, 1.9), "purple", 0.16)
        # A crown on the summit and a little PROFIT flag.
        cyl(0.42, 0.34, (-0.1, -0.1, 2.55), "gold", verts=16, bevel=0.03, r2=0.48)
        for k in range(6):
            a = k * math.tau / 6
            cyl(0.1, 0.28, (-0.1 + math.cos(a) * 0.42, -0.1 + math.sin(a) * 0.42, 2.85), "gold", verts=6, r2=0.0, bevel=0)
            ball(0.06, (-0.1 + math.cos(a) * 0.45, -0.1 + math.sin(a) * 0.45, 3.15), "red", seg=8)
        rod((0.6, 0.3, 2.0), (0.6, 0.3, 3.9), 0.035, "wood_dark")
        box((0.9, 0.04, 0.55), (1.07, 0.3, 3.6), "red", bevel=0.02)
        text("PROFIT", 0.17, (1.07, 0.27, 3.6), "yellow", depth=0.02)
    # Velvet rope stanchions around the front.
    posts = [(math.cos(a) * 3.0, math.sin(a) * 3.0) for a in [math.radians(d) for d in (200, 240, 270, 300, 340)]]
    for (x, y) in posts:
        _stanchion(x, y)
    for (a, b) in zip(posts, posts[1:]):
        m = ((a[0] + b[0]) / 2 * 0.97, (a[1] + b[1]) / 2 * 0.97)
        tube([(a[0], a[1], 0.98), (m[0], m[1], 0.7), (b[0], b[1], 0.98)], 0.045, "red")
    marker("fx_sparkle_1", (0, 0, 1.6))
    marker("fx_sparkle_2", (1.2, -0.6, 0.9))
    marker("fx_sparkle_3", (-1.0, -0.8, 1.0))
    marker("light_gold_1", (0, -1.5, 3.0))


@prop
def vault():
    """Treasury centre piece (1 tile): a round-door safe, door swung open, gold inside."""
    w, d, h = 2.2, 1.7, 2.3
    box((w + 0.1, d + 0.1, 0.18), (0, 0, 0.09), "iron", bevel=0.04)
    box((w, d, h), (0, 0, 0.18 + h / 2), "green_dark", bevel=0.12)
    # Recess with gold bars stacked inside.
    disc(0.74, 0.1, (0, -d / 2, 1.25), "black", axis="y", verts=32)
    ring(0.78, 0.08, (0, -d / 2 - 0.04, 1.25), "brass", rot=(math.radians(90), 0, 0), seg=32)
    for row, n in enumerate((4, 3, 2)):
        for k in range(n):
            _gold_bar((-0.27 * (n - 1) / 2 + k * 0.27, -d / 2 - 0.12, 0.66 + row * 0.13))
    # The open door, hinged on the left.
    hx, hy = -0.9, -d / 2 - 0.12
    door_c = (hx - 0.05 - 0.15, hy - 0.75, 1.25)
    disc(0.78, 0.28, door_c, "steel", axis="x", verts=32, bevel=0.05)
    disc(0.55, 0.06, (door_c[0] - 0.17, door_c[1], 1.25), "brass", axis="x", verts=24)
    for k in range(4):  # the dial wheel
        a = k * math.pi / 4
        rod((door_c[0] - 0.22, door_c[1] + math.cos(a) * 0.42, 1.25 + math.sin(a) * 0.42),
            (door_c[0] - 0.22, door_c[1] - math.cos(a) * 0.42, 1.25 - math.sin(a) * 0.42), 0.04, "iron")
    disc(0.12, 0.12, (door_c[0] - 0.26, door_c[1], 1.25), "red", axis="x", verts=12)
    for z in (0.9, 1.8):
        box((0.22, 0.3, 0.16), (hx - 0.05, hy - 0.1, z), "iron", bevel=0.03)
    # Name plate, rivets, feet.
    box((1.1, 0.06, 0.3), (0, -d / 2 - 0.02, 2.22), "brass", bevel=0.02)
    text("VAULT", 0.2, (0, -d / 2 - 0.06, 2.22), "black", depth=0.02)
    for x in (-w / 2 + 0.15, w / 2 - 0.15):
        for z in (0.45, 2.25):
            ball(0.06, (x, -d / 2 - 0.02, z), "brass", seg=8)
    # Money bags and stacks spilling out front.
    _money_bag((0.75, -1.3, 0), 0.38, 31)
    for i in range(5):
        coin((0.2 + i * 0.05, -1.45, i * 0.065), 0, i)
    for i in range(3):
        coin((-0.1 - i * 0.3, -1.6 - i * 0.1, 0), 0.2, i)
    marker("fx_sparkle_1", (0, -1.0, 1.5))
    marker("light_gold_1", (0, -1.6, 2.5))


def _gold_bar(loc, rot=0.0):
    x, y, z = loc
    box((0.24, 0.42, 0.12), (x, y, z + 0.06), "gold", bevel=0.025, rot=(0, 0, rot))


def _money_bag(loc, r, seed, label=True):
    x, y, z = loc
    ball(r, (x, y, z + r * 0.9), "burlap", scale=(1, 1, 0.95), seg=14)
    cyl(r * 0.45, r * 0.35, (x, y, z + r * 1.65), "burlap", verts=10, r2=r * 0.3, bevel=0)
    ring(r * 0.33, 0.035, (x, y, z + r * 1.72), "rope", seg=12)
    ball(r * 0.35, (x, y, z + r * 2.05), "burlap", scale=(1.2, 1.2, 0.6), seg=10)
    if label:
        text("$", r * 0.9, (x, y - r * 0.98, z + r * 0.95), "green_dark", depth=0.04)


@prop
def money_bags():
    _money_bag((-0.35, 0.1, 0), 0.5, 1)
    _money_bag((0.42, 0.2, 0), 0.42, 2)
    _money_bag((0.05, -0.45, 0), 0.34, 3)
    rnd = random.Random(9)
    for i in range(7):
        coin((rnd.uniform(-0.7, 0.8), rnd.uniform(-0.9, -0.5), 0), rnd.uniform(0, 0.2), rnd.random() * 6)


@prop
def counting_desk():
    """Treasury wall piece: an accountant's desk with an abacus, a ledger, coin stacks
    and a green banker's lamp."""
    box((2.6, 1.1, 0.14), (0, 0, 1.0), "wood_dark", bevel=0.04)
    box((2.7, 1.15, 0.05), (0, 0, 1.08), "felt", bevel=0.02)
    for x in (-1.05, 1.05):
        box((0.42, 1.0, 0.95), (x, 0, 0.47), "wood", bevel=0.04)
        for z in (0.3, 0.7):
            box((0.32, 0.04, 0.28), (x, -0.51, z), "wood_light", bevel=0.02)
            ball(0.04, (x, -0.54, z), "brass", seg=8)
    # Abacus.
    box((0.95, 0.08, 0.06), (-0.55, 0.15, 1.12), "wood_dark", bevel=0.01)
    for x in (-1.0, -0.1):
        box((0.06, 0.08, 0.6), (x, 0.15, 1.4), "wood_dark", bevel=0.01)
    box((0.95, 0.08, 0.06), (-0.55, 0.15, 1.68), "wood_dark", bevel=0.01)
    rnd = random.Random(12)
    for row in range(4):
        z = 1.24 + row * 0.13
        rod((-0.98, 0.15, z), (-0.12, 0.15, z), 0.012, "steel")
        for k in range(6):
            x = -0.92 + k * 0.1 + (0.25 if k >= 3 + rnd.randint(-1, 1) else 0)
            ball(0.05, (min(x, -0.18), 0.15, z), ["red", "yellow", "blue", "green"][row], scale=(0.7, 1, 1), seg=8)
    # Ledger, open.
    for s in (-1, 1):
        box((0.42, 0.55, 0.05), (0.1 + s * 0.22, -0.15, 1.13), "paper", bevel=0.01, rot=(0, s * -0.08, 0.1))
    box((0.9, 0.6, 0.04), (0.1, -0.15, 1.1), "red_dark", bevel=0.01, rot=(0, 0, 0.1))
    for i in range(5):
        box((0.3, 0.012, 0.012), (0.33, -0.3 + i * 0.07, 1.165), "black", bevel=0, rot=(0, 0, 0.1))
    rod((0.0, -0.35, 1.18), (0.25, -0.1, 1.24), 0.02, "red")  # pencil
    # Coin stacks and a banker's lamp.
    for (x, y, n) in [(0.65, 0.25, 6), (0.85, 0.05, 4), (0.62, -0.05, 3)]:
        for i in range(n):
            coin((x, y, 1.11 + i * 0.065), 0, i)
    cyl(0.16, 0.05, (1.0, 0.3, 1.11), "brass", verts=14)
    rod((1.0, 0.3, 1.15), (1.0, 0.2, 1.6), 0.03, "brass")
    cyl(0.18, 0.18, (1.0, 0.12, 1.55), "green", verts=14, r2=0.1, rot=(math.radians(15), 0, math.radians(90)))
    ball(0.07, (1.0, 0.1, 1.53), "lamp", seg=10)
    # Stool in front.
    cyl(0.32, 0.1, (-0.2, -0.85, 0.7), "red", verts=16)
    for a in (0.3, 2.4, 4.5):
        rod((-0.2 + math.cos(a) * 0.25, -0.85 + math.sin(a) * 0.25, 0), (-0.2 + math.cos(a) * 0.1, -0.85 + math.sin(a) * 0.1, 0.7),
            0.035, "iron")


@prop
def scales():
    """Treasury corner piece: a tall brass balance weighing gold against a soul."""
    cyl(0.45, 0.2, (0, 0, 0), "marble", verts=20, bevel=0.04)
    cyl(0.12, 1.9, (0, 0, 0.2), "brass", verts=12, bevel=0.02, r2=0.07)
    ball(0.12, (0, 0, 2.15), "brass", seg=10)
    with anim("sway_z_7_3200_beam", (0, 0, 2.1)):
        box((1.6, 0.08, 0.08), (0, 0, 2.1), "brass", bevel=0.02)
        for s in (-1, 1):
            x = s * 0.78
            for a in range(3):
                ang = a * math.tau / 3
                rod((x, 0, 2.08), (x + math.cos(ang) * 0.32, math.sin(ang) * 0.32, 1.45), 0.012, "iron", verts=6)
            cyl(0.36, 0.06, (x, 0, 1.4), "brass", verts=18, r2=0.3, bevel=0.01)
        for i in range(4):
            coin((-0.78, 0, 1.46 + i * 0.065), 0, i)
        # The soul: a little ghost blob on the right pan.
        ball(0.18, (0.78, 0, 1.62), "magic", scale=(1, 1, 1.2), seg=12)
        cyl(0.14, 0.18, (0.78, 0, 1.78), "magic", verts=10, r2=0.0, bevel=0)


# === Lair ============================================================================

@prop
def bed():
    """A cosy cot: frame, mattress, pillow, a blanket (tinted per bed), horned headboard."""
    for x in (-1.3, 1.3):
        for y in (-0.6, 0.6):
            box((0.14, 0.14, 0.5), (x, y, 0.25), "wood_dark", bevel=0.03)
    box((2.75, 1.35, 0.18), (0, 0, 0.5), "wood", bevel=0.05)
    box((2.6, 1.2, 0.26), (0, 0, 0.7), "cloth_white", bevel=0.1)
    box((1.85, 1.3, 0.13), (0.38, 0, 0.86), "blanket", bevel=0.06)
    box((0.32, 1.32, 0.2), (-0.5, 0, 0.9), "cloth_white", bevel=0.07)   # folded sheet
    box((0.55, 0.9, 0.26), (-1.0, 0, 0.96), "cloth_white", bevel=0.12)  # pillow
    box((0.16, 1.45, 1.05), (-1.4, 0, 1.0), "wood_dark", bevel=0.06)
    box((0.2, 1.1, 0.22), (-1.4, 0, 1.55), "wood", bevel=0.08)
    for y in (-0.62, 0.62):
        cyl(0.1, 0.36, (-1.4, y, 1.5), "bone", verts=10, bevel=0, r2=0.01, rot=(math.copysign(0.35, y), 0, 0))
    ball(0.13, (-1.4, 0, 1.25), "bone", scale=(0.7, 1, 1))  # skull emblem
    for y in (-0.05, 0.05):
        ball(0.03, (-1.48, y, 1.27), "black", seg=6)
    box((0.2, 0.9, 0.1), (1.42, 0, 0.62), "wood_dark", bevel=0.04)  # foot rail


def _sleeping_bag(loc, angle, color, tag=""):
    """A sleeping bag lying along `angle` (radians, its head end points that way)."""
    x, y, z = loc
    c, s = math.cos(angle), math.sin(angle)
    box((2.1, 0.95, 0.24), (x, y, z + 0.12), color, bevel=0.11, rot=(0, 0, angle))
    box((0.8, 0.98, 0.1), (x - c * 0.35, y - s * 0.35, z + 0.25), color, bevel=0.05, rot=(0, 0, angle))  # flap
    box((0.5, 0.8, 0.2), (x + c * 0.75, y + s * 0.75, z + 0.27), "cloth_white", bevel=0.09, rot=(0, 0, angle))


def _rug_round(r, colors, z=0.0, verts=48):
    for i, col in enumerate(colors):
        rr = r * (1 - i * 0.16)
        cyl(rr, 0.04 + i * 0.008, (0, 0, z), col, verts=verts, bevel=0.015)
    # Fringe tufts.
    n = int(r * 14)
    for k in range(n):
        a = k * math.tau / n
        box((0.14, 0.05, 0.02), (math.cos(a) * (r + 0.05), math.sin(a) * (r + 0.05), z + 0.01), colors[0], bevel=0,
            rot=(0, 0, a))


def _fire_pit(r, tag="a"):
    rnd = random.Random(17)
    n = max(8, int(r * 11))
    for k in range(n):
        a = k * math.tau / n + rnd.uniform(-0.08, 0.08)
        ball(r * 0.22, (math.cos(a) * r, math.sin(a) * r, r * 0.12), rnd.choice(["stone", "stone_dark", "stone_light"]),
             scale=(1.15, 0.95, 0.75), seg=10, rot=(0, 0, a))
    cyl(r * 0.9, 0.08, (0, 0, 0.02), "coal", verts=20)
    ball(r * 0.62, (0, 0, -r * 0.2), "coals", scale=(1, 1, 0.5), seg=14)
    for k in range(4):  # log teepee
        a = k * math.tau / 4 + 0.4
        rod((math.cos(a) * r * 0.75, math.sin(a) * r * 0.75, 0.05), (math.cos(a) * r * 0.12, math.sin(a) * r * 0.12, r * 0.75),
            r * 0.1, "wood_dark", verts=8, bevel=0.01)
    flame((0, 0, 0.1), s=r * 2.3, tag=tag + "1")
    flame((r * 0.28, r * 0.1, 0.06), s=r * 1.4, tag=tag + "2")
    flame((-r * 0.2, -r * 0.22, 0.06), s=r * 1.2, tag=tag + "3")


def _log_seat(loc, angle):
    x, y, z = loc
    c, s = math.cos(angle), math.sin(angle)
    rod((x - c * 0.7, y - s * 0.7, 0.3), (x + c * 0.7, y + s * 0.7, 0.3), 0.3, "wood", verts=12, bevel=0.03)
    for e in (-1, 1):
        disc(0.26, 0.02, (x + e * c * 0.71, y + e * s * 0.71, 0.3), "wood_light", axis="x", verts=12, bevel=0) \
            .rotation_euler[2] = angle


def _lava_lamp(loc, h=1.5):
    x, y, z = loc
    k = h / 1.5
    cyl(0.26 * k, 0.45 * k, (x, y, z), "purple_dark", verts=16, r2=0.13 * k, bevel=0.02)
    cyl(0.15 * k, 0.8 * k, (x, y, z + 0.45 * k), "lava_lamp", verts=16, r2=0.1 * k, bevel=0)
    ball(0.15 * k, (x, y, z + 0.45 * k), "lava_lamp", scale=(1, 1, 0.4), seg=12)
    cyl(0.1 * k, 0.22 * k, (x, y, z + 1.25 * k), "purple_dark", verts=14, r2=0.05 * k, bevel=0.01)


def _beanbag(loc, color):
    x, y, z = loc
    ball(0.7, (x, y, z + 0.36), color, scale=(1, 1, 0.55), seg=18)
    ball(0.55, (x, y + 0.35, z + 0.7), color, scale=(1.15, 0.6, 0.85), seg=16)


def _boombox(loc, angle):
    x, y, z = loc
    box((0.9, 0.32, 0.5), (x, y, z + 0.25), "red_dark", bevel=0.06, rot=(0, 0, angle))
    c, s_ = math.cos(angle), math.sin(angle)
    for e in (-1, 1):
        cx, cy = x + c * e * 0.25 + s_ * 0.17, y + s_ * e * 0.25 - c * 0.17
        disc(0.15, 0.04, (cx, cy, z + 0.24), "black", axis="y", verts=14, bevel=0).rotation_euler[2] = angle
        disc(0.07, 0.05, (cx, cy, z + 0.24), "steel", axis="y", verts=10, bevel=0).rotation_euler[2] = angle
    rod((x - c * 0.35, y - s_ * 0.35, z + 0.5), (x - c * 0.3, y - s_ * 0.3, z + 0.68), 0.025, "steel", verts=6)
    rod((x + c * 0.35, y + s_ * 0.35, z + 0.5), (x + c * 0.3, y + s_ * 0.3, z + 0.68), 0.025, "steel", verts=6)
    rod((x - c * 0.3, y - s_ * 0.3, z + 0.68), (x + c * 0.3, y + s_ * 0.3, z + 0.68), 0.025, "steel", verts=6)


@prop
def lounge():
    """Lair centre piece (2x2 tiles): a campfire on a big rug, log seats, a guitar and four
    sleeping bags (one per tile: sleepers lie on them)."""
    _rug_round(3.3, ["purple", "purple_light", "pink", "purple"])
    _fire_pit(0.85, "a")
    for (dx, dy) in ((0, 1), (1, 0), (-1, 0)):
        _log_seat((dx * 1.95, dy * 1.95, 0), math.atan2(dy, dx) + math.pi / 2)
    colors = ["red", "teal", "orange", "green"]
    for k, (dx, dy) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        a = math.atan2(dy, dx)
        _sleeping_bag((dx * 2.05, dy * 2.05, 0.05), a, colors[k])
    _boombox((1.3, 2.4, 0.0), 0.15)
    _lava_lamp((-2.6, 0.9, 0), 1.3)
    # Marshmallow on a stick over the fire.
    rod((1.4, -0.8, 0.45), (0.45, -0.25, 0.95), 0.025, "wood_light", verts=6)
    ball(0.09, (0.5, -0.28, 0.97), "cream", scale=(1, 1, 1.2), seg=8)
    marker("fx_embers_1", (0, 0, 0.6))
    marker("light_fire_1", (0, 0, 1.6))


@prop
def lounge_small():
    """Lair centre piece (1 tile): a brazier, a beanbag, a lava lamp and a sleeping bag."""
    _rug_round(1.75, ["purple", "pink", "purple_light"])
    for a in (0.5, 2.6, 4.7):
        rod((math.cos(a) * 0.45, 0.25 + math.sin(a) * 0.45, 0), (math.cos(a) * 0.2, 0.25 + math.sin(a) * 0.2, 0.55),
            0.035, "iron", verts=6)
    cyl(0.45, 0.25, (0, 0.25, 0.5), "iron", verts=16, r2=0.55, bevel=0.03)
    ball(0.4, (0, 0.25, 0.68), "coals", scale=(1, 1, 0.3), seg=12)
    flame((0, 0.25, 0.7), s=1.6, tag="a")
    flame((0.15, 0.32, 0.7), s=1.0, tag="b")
    _beanbag((1.0, 0.55, 0), "teal")
    _lava_lamp((-1.1, 0.6, 0), 1.2)
    _sleeping_bag((0, -1.0, 0.05), math.pi, "red")
    marker("fx_embers_1", (0, 0.25, 1.0))
    marker("light_fire_1", (0, 0.0, 1.8))


@prop
def nightstand():
    box((0.7, 0.6, 0.7), (0, 0, 0.35), "wood", bevel=0.05)
    box((0.5, 0.04, 0.22), (0, -0.31, 0.42), "wood_light", bevel=0.02)
    ball(0.035, (0, -0.34, 0.42), "brass", seg=6)
    cyl(0.12, 0.08, (-0.12, 0.05, 0.7), "brass", verts=12)
    rod((-0.12, 0.05, 0.75), (-0.12, 0.05, 1.05), 0.025, "brass")
    cyl(0.24, 0.26, (-0.12, 0.05, 1.0), "lamp", verts=16, r2=0.13, bevel=0)
    # Alarm clock and a book.
    disc(0.11, 0.08, (0.18, -0.08, 0.83), "red", axis="y", verts=14)
    disc(0.085, 0.02, (0.18, -0.13, 0.83), "cream", axis="y", verts=14, bevel=0)
    for x in (0.11, 0.25):
        ball(0.045, (x, -0.08, 0.95), "brass", seg=6)
    box((0.32, 0.24, 0.07), (0.12, 0.1, 0.73), "blue", bevel=0.015, rot=(0, 0, 0.3))


@prop
def lava_lamp():
    _lava_lamp((0, 0, 0), 1.5)


@prop
def bedroll():
    """Lair floor bed: a sleeping bag on a little round rug, with a pillow, a lantern and a
    plush imp."""
    cyl(1.25, 0.04, (0, 0, 0), "purple_light", verts=32, bevel=0.015)
    cyl(1.05, 0.05, (0, 0, 0), "pink", verts=32, bevel=0.015)
    _sleeping_bag((0, 0.0, 0.05), math.pi, "orange")
    # Lantern with a candle.
    cyl(0.16, 0.05, (0.85, 0.6, 0), "iron", verts=8)
    for a in range(4):
        ang = a * math.pi / 2 + math.pi / 4
        rod((0.85 + math.cos(ang) * 0.13, 0.6 + math.sin(ang) * 0.13, 0.05),
            (0.85 + math.cos(ang) * 0.13, 0.6 + math.sin(ang) * 0.13, 0.45), 0.02, "iron", verts=4)
    cyl(0.17, 0.12, (0.85, 0.6, 0.45), "iron", verts=8, r2=0.04)
    ring(0.06, 0.015, (0.85, 0.6, 0.6), "iron", rot=(math.radians(90), 0, 0), seg=8)
    candle((0.85, 0.6, 0.05), 0.18, 0.06, "a")
    # Plush imp.
    ball(0.16, (-0.8, 0.55, 0.16), "red", seg=12)
    ball(0.13, (-0.8, 0.55, 0.38), "red", seg=12)
    for s_ in (-1, 1):
        cyl(0.04, 0.1, (-0.8 + s_ * 0.07, 0.55, 0.48), "black", verts=6, r2=0.0, bevel=0)
        ball(0.025, (-0.8 + s_ * 0.05, 0.43, 0.4), "black", seg=6)


# === Break Room ======================================================================

@prop
def vending():
    w, d, h = 1.5, 1.0, 2.8
    box((w, d, h), (0, 0, h / 2), "red", bevel=0.1)
    box((0.95, 0.06, 1.9), (-0.17, -d / 2 - 0.01, 1.55), "snack_window", bevel=0.03)
    rnd = random.Random(4)
    for row in range(4):
        for col in range(3):
            c = rnd.choice(["orange", "purple", "green", "yellow", "pink", "blue"])
            box((0.24, 0.05, 0.3), (-0.5 + col * 0.33, -d / 2 - 0.05, 0.85 + row * 0.45), c, bevel=0.02)
            box((0.26, 0.04, 0.03), (-0.5 + col * 0.33, -d / 2 - 0.06, 0.67 + row * 0.45), "steel", bevel=0)
    box((0.34, 0.06, 0.9), (0.55, -d / 2 - 0.01, 1.85), "black", bevel=0.03)
    for i in range(3):
        box((0.08, 0.05, 0.08), (0.55, -d / 2 - 0.04, 1.6 + i * 0.22), "led", bevel=0)
    box((0.22, 0.05, 0.12), (0.55, -d / 2 - 0.04, 2.2), "screen", bevel=0.01)
    box((0.1, 0.05, 0.2), (0.55, -d / 2 - 0.04, 1.25), "steel", bevel=0.01)  # coin slot
    box((1.0, 0.08, 0.32), (-0.17, -d / 2 - 0.02, 0.32), "black", bevel=0.03)
    for x in (-0.55, 0.55):
        cyl(0.14, 0.45, (x * 0.9, 0, h - 0.05), "red_dark", verts=10, r2=0.01, bevel=0,
            rot=(0, math.radians(18 if x > 0 else -18), 0))
    box((1.3, 0.1, 0.38), (0, -d / 2 - 0.02, h - 0.3), "red_dark", bevel=0.03)
    text("SNACKS", 0.26, (0, -d / 2 - 0.08, h - 0.3), "yellow")


def _mug(loc, color="cream", r=0.09):
    x, y, z = loc
    cyl(r, r * 2.0, (x, y, z), color, verts=12, bevel=0.01)
    ring(r * 0.55, r * 0.18, (x + r * 1.05, y, z + r), color, rot=(math.radians(90), 0, 0), seg=10)


def _counter(w, d=1.0, h=1.0, top="cream", front="teal"):
    box((w, d, 0.1), (0, 0, h - 0.05), top, bevel=0.03)
    box((w - 0.1, d - 0.1, h - 0.15), (0, 0.02, (h - 0.1) / 2), front, bevel=0.04)
    n = max(1, int(w / 0.7))
    for k in range(n):
        x = -w / 2 + (k + 0.5) * w / n
        box((w / n - 0.12, 0.04, h - 0.35), (x, -d / 2 + 0.06, (h - 0.1) / 2 + 0.02), front, bevel=0.03)
        box((0.18, 0.04, 0.04), (x, -d / 2 + 0.03, h - 0.3), "steel", bevel=0.01)
    box((w - 0.05, 0.05, 0.08), (0, -d / 2 + 0.1, 0.04), "black", bevel=0)  # kick plate


@prop
def coffee_bar():
    """Break Room wall piece: an espresso machine on a counter, mugs, a coffee pot
    on a warmer and a sugar jar. Steam rises from the machine and the pot."""
    _counter(2.6)
    # Espresso machine.
    box((1.1, 0.7, 0.8), (-0.45, 0.08, 1.4), "chrome", bevel=0.08)
    box((1.12, 0.72, 0.14), (-0.45, 0.08, 1.85), "red", bevel=0.05)
    box((0.9, 0.06, 0.22), (-0.45, -0.28, 1.6), "red", bevel=0.03)
    disc(0.12, 0.04, (-0.45, -0.32, 1.6), "cream", axis="y", verts=16)  # pressure gauge
    rod((-0.45, -0.34, 1.6), (-0.39, -0.34, 1.66), 0.01, "black", verts=4)
    for x in (-0.75, -0.15):
        box((0.16, 0.16, 0.12), (x, -0.25, 1.32), "iron", bevel=0.02)
        rod((x, -0.3, 1.32), (x, -0.55, 1.36), 0.025, "black", verts=6)
        _mug((x, -0.25, 1.0), "white", 0.07)
    box((1.0, 0.3, 0.04), (-0.45, -0.22, 1.0), "steel", bevel=0.01)  # drip tray
    for i in range(4):  # cups stacked on top
        _mug((-0.7 + i * 0.17, 0.2, 1.92), ["red", "white", "teal", "yellow"][i], 0.06)
    # Coffee pot on a warmer.
    box((0.5, 0.45, 0.06), (0.45, 0.0, 1.03), "black", bevel=0.02)
    ball(0.06, (0.62, -0.2, 1.06), "led", seg=6)
    cyl(0.17, 0.28, (0.42, 0.0, 1.06), "glass", verts=14, r2=0.12, bevel=0.01)
    cyl(0.16, 0.14, (0.42, 0.0, 1.07), "wood_dark", verts=14, r2=0.15, bevel=0)  # coffee inside
    cyl(0.13, 0.08, (0.42, 0.0, 1.34), "black", verts=14, bevel=0.01)
    # Sugar jar, mugs and a donut box.
    cyl(0.11, 0.24, (0.95, 0.15, 1.0), "glass", verts=12, bevel=0.01)
    cyl(0.12, 0.05, (0.95, 0.15, 1.24), "red", verts=12, bevel=0.01)
    _mug((0.95, -0.25, 1.0), "pink")
    box((0.6, 0.5, 0.14), (0.95, 0.3, 1.47), "pink", bevel=0.02)
    text("COFFEE", 0.16, (0.0, -0.53, 0.7), "cream", depth=0.02)
    marker("fx_steam_1", (-0.45, -0.25, 2.05))
    marker("fx_steam_2", (0.42, 0.0, 1.45))


@prop
def kitchenette():
    """Break Room wall piece: a counter with a microwave (its clock blinks), a toaster,
    a kettle and paper towels."""
    _counter(2.6, top="cream", front="orange")
    # Microwave.
    box((1.0, 0.65, 0.6), (-0.6, 0.1, 1.3), "white", bevel=0.06)
    box((0.62, 0.05, 0.44), (-0.75, -0.24, 1.3), "black", bevel=0.03)
    box((0.5, 0.03, 0.32), (-0.75, -0.26, 1.3), "lamp", bevel=0.01)  # lit inside
    ball(0.12, (-0.75, -0.1, 1.17), "red", scale=(1, 1, 0.4), seg=8)    # a burrito, probably
    box((0.2, 0.05, 0.08), (-0.25, -0.25, 1.48), "led", bevel=0)
    for k in range(6):
        box((0.05, 0.04, 0.04), (-0.3 + (k % 2) * 0.1, -0.25, 1.32 - (k // 2) * 0.08), "iron", bevel=0)
    # Toaster with toast.
    box((0.45, 0.3, 0.32), (0.2, 0.0, 1.16), "chrome", bevel=0.07)
    for x in (0.1, 0.3):
        box((0.06, 0.2, 0.18), (x, 0.0, 1.38), "wood_light", bevel=0.03)
    box((0.04, 0.04, 0.12), (0.45, 0.0, 1.2), "black", bevel=0)
    # Kettle and paper towels.
    cyl(0.17, 0.3, (0.75, 0.15, 1.0), "teal", verts=14, r2=0.12, bevel=0.03)
    rod((0.62, 0.15, 1.12), (0.52, 0.15, 1.28), 0.03, "teal", verts=6)
    ring(0.11, 0.025, (0.75, 0.15, 1.38), "black", rot=(math.radians(90), 0, 0), seg=10)
    disc(0.13, 0.42, (1.1, 0.25, 1.17), "white", axis="z", verts=14, bevel=0.02)
    marker("fx_steam_1", (0.52, 0.15, 1.35))


@prop
def fridge():
    """Break Room wall piece: an office fridge plastered with notes."""
    box((1.3, 1.0, 2.6), (0, 0, 1.3), "white", bevel=0.12)
    box((1.24, 0.04, 0.03), (0, -0.5, 1.75), "stone_light", bevel=0)
    for z in (1.4, 2.1):
        box((0.06, 0.08, 0.5), (0.5, -0.53, z), "steel", bevel=0.02)
    rnd = random.Random(14)
    for (x, z, c) in [(-0.3, 2.2, "yellow"), (0.05, 2.0, "pink"), (-0.2, 1.3, "yellow"), (0.1, 1.0, "blue_light")]:
        box((0.3, 0.02, 0.3), (x, -0.52, z), c, bevel=0, rot=(0, rnd.uniform(-0.2, 0.2), 0))
        ball(0.035, (x, -0.54, z + 0.12), rnd.choice(["red", "green", "blue"]), seg=6)
    box((0.8, 0.02, 0.4), (-0.12, -0.52, 1.62), "paper", bevel=0)
    text("LABEL YOUR", 0.08, (-0.12, -0.535, 1.69), "red", depth=0.01)
    text("FOOD!!", 0.11, (-0.12, -0.535, 1.56), "red", depth=0.01)


@prop
def water_cooler():
    """Break Room corner piece: a water cooler with paper cups."""
    box((0.6, 0.6, 1.1), (0, 0, 0.55), "white", bevel=0.06)
    box((0.3, 0.04, 0.12), (0, -0.31, 0.95), "teal", bevel=0.02)
    for x in (-0.08, 0.08):
        box((0.06, 0.06, 0.06), (x, -0.34, 0.95), "red" if x > 0 else "blue", bevel=0.01)
    box((0.4, 0.04, 0.05), (0, -0.32, 0.6), "steel", bevel=0.01)
    cyl(0.28, 0.8, (0, 0, 1.12), "water", verts=20, bevel=0.06)
    cyl(0.2, 0.12, (0, 0, 1.92), "water", verts=16, r2=0.12, bevel=0.02)
    ring(0.28, 0.025, (0, 0, 1.4), "water", seg=20)
    ring(0.28, 0.025, (0, 0, 1.65), "water", seg=20)
    cyl(0.07, 0.42, (0.36, 0, 0.65), "steel", verts=10, bevel=0.01)  # cup dispenser
    cyl(0.07, 0.1, (0.36, 0, 0.55), "cream", verts=10, r2=0.08, bevel=0)
    with anim("bob_4_1700_bubble", (0, 0, 1.5)):
        ball(0.06, (0.05, -0.2, 1.5), "glass", seg=8)
        ball(0.04, (-0.08, -0.22, 1.35), "glass", seg=8)


@prop
def plant_sad():
    """Break Room corner piece: a sad office plant, wilting, one leaf already fallen."""
    cyl(0.35, 0.5, (0, 0, 0), "terracotta", verts=16, r2=0.45, bevel=0.03)
    cyl(0.48, 0.1, (0, 0, 0.5), "terracotta", verts=16, bevel=0.03)
    cyl(0.42, 0.04, (0, 0, 0.55), "wood_dark", verts=16, bevel=0)
    with anim("sway_x_4_5000_stem", (0, 0, 0.58)):
        tube([(0, 0, 0.58), (0.05, 0.0, 1.1), (0.2, -0.05, 1.45), (0.45, -0.1, 1.4), (0.55, -0.12, 1.15)], 0.03, "plant")
        ball(0.18, (0.55, -0.15, 1.0), "plant", scale=(0.5, 0.25, 1.0), seg=10, rot=(0, 0.3, 0))
        ball(0.16, (0.12, -0.1, 1.05), "plant_dead", scale=(1.0, 0.25, 0.45), seg=10, rot=(0, -0.7, 0))
        ball(0.15, (0.1, 0.1, 1.3), "plant", scale=(0.9, 0.25, 0.45), seg=10, rot=(0, 0.6, 0.6))
    ball(0.15, (0.7, -0.45, 0.02), "plant_dead", scale=(1.0, 0.5, 0.15), seg=10, rot=(0, 0, 0.5))
    box((0.4, 0.02, 0.22), (0, -0.46, 0.3), "paper", bevel=0, rot=(math.radians(8), 0, 0))
    text("Gary", 0.1, (0, -0.48, 0.3), "black", depth=0.01, rot=(math.radians(98), 0, 0))


def _chair(loc, angle, color="red"):
    """An office chair facing `angle` (radians: the direction the sitter looks)."""
    x, y, z = loc
    c, s = math.cos(angle), math.sin(angle)
    cyl(0.32, 0.1, (x, y, 0.6), color, verts=16, bevel=0.03)
    for a in (0.0, 2.1, 4.2):
        rod((x + math.cos(a) * 0.3, y + math.sin(a) * 0.3, 0), (x, y, 0.6), 0.03, "iron", verts=6)
    bx, by = x - c * 0.3, y - s * 0.3
    box((0.1, 0.55, 0.5), (bx, by, 1.0), color, bevel=0.05, rot=(0, -0.15, angle))
    rod((x - c * 0.25, y - s * 0.25, 0.65), (bx, by, 0.8), 0.03, "iron", verts=6)


@prop
def table_cafe():
    """Break Room island: a café table with two chairs, mugs and a donut box."""
    cyl(0.95, 0.12, (0, 0, 1.0), "wood_light", verts=28, bevel=0.04)
    cyl(0.12, 1.0, (0, 0, 0), "iron", verts=12)
    cyl(0.5, 0.06, (0, 0, 0), "iron", verts=16)
    _mug((0.35, -0.25, 1.12), "cream", 0.1)
    _mug((-0.4, 0.15, 1.12), "teal", 0.1)
    box((0.6, 0.45, 0.12), (0.05, 0.25, 1.18), "pink", bevel=0.02, rot=(0, 0, 0.3))
    for (dx, dy) in [(-0.1, 0.2), (0.15, 0.3)]:
        ring(0.08, 0.04, (dx, dy, 1.27), "orange", seg=12)
    box((0.4, 0.3, 0.02), (-0.2, -0.35, 1.13), "paper", bevel=0, rot=(0, 0, -0.4))
    _chair((1.25, 0.0, 0), math.pi, "red")
    _chair((-1.25, 0.0, 0), 0.0, "teal")


@prop
def ping_pong():
    """Break Room centre piece (2x2 tiles): a ping-pong table on a mat, a scoreboard, a
    ball mid-rally and beanbags for the audience."""
    box((6.0, 4.2, 0.04), (0, 0.1, 0.02), "teal_dark", bevel=0.02)
    box((5.8, 4.0, 0.02), (0, 0.1, 0.05), "teal", bevel=0.01)
    L, W, H = 4.4, 2.5, 1.15
    box((L, W, 0.12), (0, 0, H), "blue", bevel=0.04)
    box((L - 0.08, 0.04, 0.005), (0, 0, H + 0.065), "white", bevel=0)
    for x in (-L / 2 + 0.04, L / 2 - 0.04):
        box((0.04, W - 0.04, 0.005), (x, 0, H + 0.065), "white", bevel=0)
    for y in (-W / 2 + 0.04, W / 2 - 0.04):
        box((L - 0.04, 0.04, 0.005), (0, y, H + 0.065), "white", bevel=0)
    for x in (-1.7, 1.7):
        for y in (-0.95, 0.95):
            box((0.12, 0.12, H), (x, y, H / 2), "iron", bevel=0.02)
    box((0.04, W + 0.2, 0.25), (0, 0, H + 0.18), "white", bevel=0.01)  # net
    for y in (-W / 2 - 0.1, W / 2 + 0.1):
        box((0.08, 0.08, 0.32), (0, y, H + 0.18), "black", bevel=0.02)
    # Paddles.
    for (x, y, a, col) in [(-1.6, -0.6, 0.4, "red"), (1.5, 0.5, 2.5, "black")]:
        disc(0.22, 0.04, (x, y, H + 0.1), col, axis="z", verts=16, bevel=0.01)
        rod((x + math.cos(a) * 0.2, y + math.sin(a) * 0.2, H + 0.1), (x + math.cos(a) * 0.45, y + math.sin(a) * 0.45, H + 0.1),
            0.035, "wood_light", verts=6)
    with anim("bob_60_900_ball", (0.8, -0.3, H + 0.6)):
        ball(0.07, (0.8, -0.3, H + 0.6), "white", seg=10)
    # Scoreboard on an easel.
    for x in (-0.4, 0.4):
        rod((2.6 + x, 1.85, 0), (2.6 + x * 0.7, 1.75, 1.9), 0.03, "wood_dark", verts=6)
    box((1.1, 0.08, 0.75), (2.6, 1.7, 1.45), "white", bevel=0.02)
    text("6 : 21", 0.26, (2.6, 1.65, 1.45), "black", depth=0.02)
    _beanbag((-2.4, 1.7, 0.05), "orange")
    _beanbag((-0.9, 2.15, 0.05), "purple")
    marker("light_fun_1", (0, -1.0, 3.2))


@prop
def foosball():
    """Break Room centre piece (1 tile): a foosball table."""
    L, W, H = 2.6, 1.4, 1.0
    for x in (-1.0, 1.0):
        for y in (-0.5, 0.5):
            box((0.14, 0.14, H), (x, y, H / 2), "wood_dark", bevel=0.02)
    box((L, W, 0.35), (0, 0, H + 0.1), "wood", bevel=0.05)
    box((L - 0.2, W - 0.2, 0.05), (0, 0, H + 0.25), "felt", bevel=0)
    box((0.03, W - 0.2, 0.005), (0, 0, H + 0.28), "white", bevel=0)
    for k in range(6):
        x = -1.05 + k * 0.42
        rod((x, -W / 2 - 0.35, H + 0.35), (x, W / 2 + 0.35, H + 0.35), 0.025, "chrome", verts=8)
        disc(0.06, 0.12, (x, -W / 2 - 0.4, H + 0.35), "black", axis="y", verts=10, bevel=0.01)
        col = "red" if k % 2 == 0 else "blue"
        for j in range(2):
            y = -0.3 + j * 0.6
            box((0.08, 0.1, 0.24), (x, y, H + 0.4), col, bevel=0.02)
            ball(0.06, (x, y, H + 0.56), "cream", seg=8)
    ball(0.05, (0.2, 0.1, H + 0.32), "white", seg=8)


# === Library =========================================================================

def _book(loc, size, color, rot=(0, 0, 0)):
    """A closed book lying flat (size = w, d, h), pages showing on three sides."""
    w, d, h = size
    box((w, d, h), loc, color, bevel=0.015, rot=rot)
    o = box((w - 0.04, d - 0.06, h * 0.7), loc, "paper", bevel=0, rot=rot)
    o.location[1] -= 0.035 * math.cos(rot[2])
    o.location[0] += 0.035 * math.sin(rot[2])


def _open_book(loc, w=0.7, color="red", tilt=0.0, glow=False):
    x, y, z = loc
    box((w + 0.06, w * 0.72, 0.04), (x, y, z), color, bevel=0.01, rot=(tilt, 0, 0))
    for s_ in (-1, 1):
        box((w / 2 - 0.02, w * 0.66, 0.06), (x + s_ * w / 4, y, z + 0.04), "magic" if glow else "paper", bevel=0.02,
            rot=(tilt, s_ * -0.12, 0))
    if not glow:
        for i in range(4):
            box((w * 0.35, 0.012, 0.01), (x - w / 4, y - 0.12 + i * 0.07, z + 0.085), "black", bevel=0, rot=(tilt, 0.12, 0))


def _shelf_frame(w, d, h):
    box((w, d, 0.12), (0, 0, 0.06), "wood_dark", bevel=0.03)
    box((w + 0.1, d + 0.06, 0.14), (0, 0, h - 0.07), "wood_dark", bevel=0.04)
    for x in (-w / 2 + 0.06, w / 2 - 0.06):
        box((0.12, d, h), (x, 0, h / 2), "wood_dark", bevel=0.03)
    box((w, 0.06, h), (0, d / 2 - 0.03, h / 2), "wood", bevel=0)


@prop
def bookshelf():
    w, d, h = 2.4, 0.75, 3.0
    _shelf_frame(w, d, h)
    rnd = random.Random(5)
    shelves = [0.12, 1.05, 1.98]
    for i, z in enumerate(shelves):
        if i > 0:
            box((w - 0.2, d - 0.05, 0.08), (0, 0, z), "wood_dark", bevel=0.02)
        x = -w / 2 + 0.2
        while x < w / 2 - 0.3:
            if rnd.random() < 0.12 and i == 1:
                ball(0.24, (x + 0.2, -0.05, z + 0.28), "bone", scale=(1, 0.9, 1.05))  # skull
                ball(0.06, (x + 0.12, -0.25, z + 0.32), "black")
                ball(0.06, (x + 0.28, -0.25, z + 0.32), "black")
                x += 0.5
                continue
            if rnd.random() < 0.08 and i == 2:  # a little stack lying down
                for k in range(3):
                    _book((x + 0.25, -0.05, z + 0.08 + k * 0.1), (0.42, 0.5, 0.09), rnd.choice(BOOK_COLORS), rot=(0, 0, rnd.uniform(-0.1, 0.1)))
                x += 0.55
                continue
            bw = rnd.uniform(0.12, 0.2)
            bh = rnd.uniform(0.55, 0.8)
            tilt = rnd.uniform(-0.12, 0.12) if rnd.random() < 0.25 else 0
            col = rnd.choice(BOOK_COLORS)
            box((bw, d - 0.2, bh), (x + bw / 2, -0.03, z + 0.04 + bh / 2), col, bevel=0.02, rot=(0, tilt, 0))
            box((bw + 0.01, 0.02, 0.04), (x + bw / 2, -0.03 - (d - 0.2) / 2, z + 0.04 + bh * 0.8), "gold", bevel=0,
                rot=(0, tilt, 0))
            x += bw + 0.025
    candle((-0.75, -0.05, h), 0.3, 0.07, "a")
    candle((-0.55, 0.05, h), 0.2, 0.06, "b")
    for i in range(4):  # stack of HR forms on top
        box((0.55, 0.42, 0.05), (0.6, -0.05, h + 0.03 + i * 0.055), "paper", bevel=0.01, rot=(0, 0, i * 0.08))


@prop
def bookshelf_scrolls():
    """A pigeonhole shelf of rolled contracts and binders."""
    w, d, h = 2.4, 0.75, 3.0
    _shelf_frame(w, d, h)
    rnd = random.Random(8)
    cols, rows = 5, 5
    cw, ch = (w - 0.12) / cols, (h - 0.2) / rows
    for r in range(rows):
        z = 0.12 + r * ch
        if r > 0:
            box((w - 0.12, d - 0.05, 0.05), (0, 0, z), "wood_dark", bevel=0.01)
        for c in range(cols):
            x = -w / 2 + 0.06 + (c + 0.5) * cw
            if r < cols - 1:
                box((0.05, d - 0.05, ch), (-w / 2 + 0.06 + (c + 1) * cw, 0, z + ch / 2), "wood_dark", bevel=0) if c < cols - 1 else None
            if r == 0:  # binders on the bottom row
                for k in range(3):
                    box((0.1, d - 0.25, ch - 0.12), (x - 0.12 + k * 0.12, -0.05, z + ch / 2), rnd.choice(["red", "blue", "black"]),
                        bevel=0.015)
                continue
            n = rnd.randint(2, 4)
            for k in range(n):
                sx = x + rnd.uniform(-0.12, 0.12)
                sz = z + 0.1 + (k % 2) * 0.13
                disc(0.07, d - 0.15, (sx, -0.03, sz), "parchment", axis="y", verts=8, bevel=0)
                if rnd.random() < 0.5:
                    disc(0.075, 0.05, (sx, -0.1, sz), "red", axis="y", verts=10, bevel=0)
    box((0.9, 0.06, 0.25), (0, -d / 2 - 0.02, h - 0.12), "brass", bevel=0.02)
    text("CONTRACTS", 0.13, (0, -d / 2 - 0.06, h - 0.12), "black", depth=0.01)


@prop
def reading_desk():
    """Library island: a writing desk with an open tome, a candle, an inkwell and quill,
    a stack of books and a chair."""
    box((2.2, 1.1, 0.12), (0, 0, 1.0), "wood", bevel=0.04)
    for x in (-0.95, 0.95):
        for y in (-0.42, 0.42):
            cyl(0.07, 1.0, (x, y, 0), "wood_dark", verts=8, r2=0.05, bevel=0.01)
    box((2.0, 0.08, 0.2), (0, 0.48, 0.88), "wood_dark", bevel=0.02)
    _open_book((-0.15, -0.05, 1.08), 0.75, "red_dark", tilt=0.1)
    for k in range(4):
        _book((0.75, 0.15, 1.1 + k * 0.11), (0.45, 0.6, 0.1), BOOK_COLORS[k * 2], rot=(0, 0, 0.2 * (k % 2) - 0.1))
    cyl(0.08, 0.12, (-0.75, 0.25, 1.06), "black", verts=10, bevel=0.01)  # inkwell
    rod((-0.75, 0.25, 1.12), (-0.62, 0.38, 1.5), 0.015, "white", verts=6)
    ball(0.06, (-0.64, 0.36, 1.45), "white", scale=(0.4, 0.4, 2.5), seg=8, rot=(0, -0.4, 0.8))
    cyl(0.12, 0.04, (-0.85, -0.25, 1.06), "brass", verts=12)
    candle((-0.85, -0.25, 1.1), 0.3, 0.06, "a")
    for i in range(5):
        box((0.42, 0.32, 0.03), (0.25, -0.35, 1.07 + i * 0.03), "paper", bevel=0, rot=(0, 0, 0.15 * i - 0.2))
    _chair((0.0, -0.95, 0), math.pi / 2, "purple")


@prop
def candelabra():
    """Library corner piece: a tall iron candelabra with five dripping candles."""
    cyl(0.32, 0.08, (0, 0, 0), "iron", verts=16, bevel=0.02)
    for a in (0.3, 2.4, 4.5):
        rod((math.cos(a) * 0.35, math.sin(a) * 0.35, 0), (0, 0, 0.35), 0.035, "iron", verts=6)
    rod((0, 0, 0.05), (0, 0, 1.9), 0.045, "iron", verts=8)
    ball(0.08, (0, 0, 1.0), "iron", seg=8)
    tube([(-0.5, 0, 2.15), (-0.45, 0, 1.85), (0, 0, 1.8), (0.45, 0, 1.85), (0.5, 0, 2.15)], 0.03, "iron")
    tube([(0, -0.38, 2.0), (0, -0.3, 1.82), (0, 0, 1.8), (0, 0.3, 1.82), (0, 0.38, 2.0)], 0.03, "iron")
    for i, (x, y, hh) in enumerate([(-0.5, 0, 0.3), (0.5, 0, 0.25), (0, -0.38, 0.22), (0, 0.38, 0.32), (0, 0, 0.42)]):
        cyl(0.1, 0.05, (x, y, 2.12 if (x or y) else 1.95), "iron", verts=10)
        candle((x, y, 2.16 if (x or y) else 1.99), hh, 0.06, "abcde"[i])
    marker("light_candle_1", (0, -0.4, 2.6))


@prop
def form_stacks():
    """Library clutter: wobbly towers of HR forms with URGENT tabs and a rubber stamp."""
    rnd = random.Random(19)
    for (x, y, n) in [(-0.35, 0.1, 18), (0.3, 0.2, 12), (0.05, -0.35, 7)]:
        for i in range(n):
            box((0.55, 0.42, 0.06), (x + rnd.uniform(-0.04, 0.04), y + rnd.uniform(-0.04, 0.04), 0.03 + i * 0.062),
                "paper" if i % 5 else "parchment", bevel=0.01, rot=(0, 0, rnd.uniform(-0.15, 0.15)))
            if rnd.random() < 0.18:
                box((0.08, 0.02, 0.05), (x + 0.1, y - 0.22, 0.03 + i * 0.062), "red", bevel=0)
    cyl(0.09, 0.12, (0.05, -0.35, 0.47), "red", verts=10, bevel=0.02)
    cyl(0.04, 0.15, (0.05, -0.35, 0.59), "wood_dark", verts=8, bevel=0.01)
    ball(0.07, (0.05, -0.35, 0.78), "wood_dark", seg=8)


@prop
def filing_cabinet():
    box((0.85, 0.8, 1.9), (0, 0, 0.95), "steel", bevel=0.05)
    for i in range(3):
        z = 0.35 + i * 0.6
        box((0.75, 0.05, 0.5), (0, -0.41, z), "iron", bevel=0.03)
        box((0.25, 0.05, 0.06), (0, -0.45, z + 0.12), "brass", bevel=0.01)
        box((0.22, 0.03, 0.12), (0, -0.44, z - 0.06), "paper", bevel=0.005)
    box((0.5, 0.3, 0.3), (0.1, 0.0, 2.05), "paper", bevel=0.02, rot=(0, 0, 0.3))  # in-tray
    box((0.55, 0.06, 0.3), (0.06, -0.3, 2.0), "parchment", bevel=0.01, rot=(0.3, 0, 0.3))


def _floating_book(loc, color, open_=True, yaw=0.0, k=1.0):
    x, y, z = loc
    if open_:
        for s_ in (-1, 1):
            c, s = math.cos(yaw), math.sin(yaw)
            ox, oy = c * s_ * 0.17 * k, s * s_ * 0.17 * k
            box((0.34 * k, 0.46 * k, 0.05 * k), (x + ox, y + oy, z + 0.04 * k), color, bevel=0.015, rot=(0, s_ * -0.35, yaw))
            box((0.3 * k, 0.42 * k, 0.05 * k), (x + ox * 0.95, y + oy * 0.95, z + 0.08 * k), "paper", bevel=0.01,
                rot=(0, s_ * -0.35, yaw))
    else:
        _book((x, y, z), (0.36 * k, 0.48 * k, 0.12 * k), color, rot=(0.3, 0.2, yaw))


@prop
def orrery():
    """Library centre piece (2x2 tiles): a rune-ringed dais with a lectern holding a
    glowing tome, a magic orb with spinning rings above it and books orbiting the room."""
    # Dais: two tiers with a glowing rune ring.
    cyl(3.3, 0.18, (0, 0, 0), "stone", verts=48, bevel=0.04)
    cyl(2.7, 0.18, (0, 0, 0.18), "stone_light", verts=48, bevel=0.04)
    ring(2.95, 0.05, (0, 0, 0.18), "magic", seg=64)
    n = 16
    for k in range(n):
        a = k * math.tau / n
        box((0.34, 0.1, 0.03), (math.cos(a) * 2.45, math.sin(a) * 2.45, 0.37), "magic", bevel=0, rot=(0, 0, a + 0.5 * (k % 3)))
    cyl(1.0, 0.04, (0, 0, 0.36), "blue", verts=32, bevel=0.01)
    # Lectern.
    cyl(0.45, 0.15, (0, 0, 0.36), "wood_dark", verts=8, bevel=0.03)
    cyl(0.16, 1.0, (0, 0, 0.5), "wood", verts=8, bevel=0.02, r2=0.12)
    box((0.95, 0.75, 0.1), (0, -0.05, 1.55), "wood_dark", bevel=0.03, rot=(math.radians(-25), 0, 0))
    _open_book((0, -0.08, 1.63), 0.8, "purple", tilt=math.radians(-25), glow=True)
    # Corner candle stands.
    for (x, y) in ((2.3, -1.2), (-2.3, -1.2), (2.0, 1.6), (-2.0, 1.6)):
        cyl(0.18, 0.06, (x, y, 0.36), "iron", verts=12)
        rod((x, y, 0.36), (x, y, 1.1), 0.035, "iron", verts=6)
        cyl(0.12, 0.05, (x, y, 1.1), "iron", verts=10)
        candle((x, y, 1.15), 0.32, 0.07, f"c{int(x * 10)}{int(y * 10)}")
    # The orb, bobbing, with spinning rings.
    with anim("bob_12_3000_orb", (0, 0, 3.3)):
        ball(0.62, (0, 0, 3.3), "magic", seg=24)
    with anim("spin_y_45_ring1", (0, 0, 3.3)):
        ring(1.05, 0.06, (0, 0, 3.3), "brass", rot=(math.radians(70), 0, 0), seg=40)
        ball(0.13, (1.05, 0, 3.3), "red", seg=10)
    with anim("spin_x_-60_ring2", (0, 0, 3.3)):
        ring(1.3, 0.05, (0, 0, 3.3), "brass", rot=(0, math.radians(70), 0), seg=40)
        ball(0.11, (0, 1.3, 3.3), "teal", seg=10)
    # Books orbiting the orb.
    with anim("spin_y_18_books", (0, 0, 0)):
        rnd = random.Random(23)
        for k in range(7):
            a = k * math.tau / 7
            r = 2.35 + rnd.uniform(-0.15, 0.15)
            _floating_book((math.cos(a) * r, math.sin(a) * r, 2.1 + 0.5 * math.sin(a * 2)), BOOK_COLORS[k], open_=k % 2 == 0,
                           yaw=a + math.pi / 2, k=1.7)
    marker("fx_motes_1", (0, 0, 2.2))
    marker("light_magic_1", (0, -0.5, 3.4))


@prop
def lectern():
    """Library centre piece (1 tile): a lectern with a glowing tome, a book floating
    above it and a small rune circle."""
    cyl(1.55, 0.06, (0, 0, 0), "navy", verts=40, bevel=0.02)
    ring(1.4, 0.035, (0, 0, 0.06), "magic", seg=48)
    for k in range(8):
        a = k * math.tau / 8
        box((0.26, 0.08, 0.03), (math.cos(a) * 1.15, math.sin(a) * 1.15, 0.07), "magic", bevel=0, rot=(0, 0, a))
    cyl(0.4, 0.12, (0, 0.2, 0.06), "wood_dark", verts=8, bevel=0.03)
    cyl(0.14, 1.0, (0, 0.2, 0.18), "wood", verts=8, bevel=0.02, r2=0.1)
    box((0.9, 0.7, 0.1), (0, 0.15, 1.25), "wood_dark", bevel=0.03, rot=(math.radians(-25), 0, 0))
    _open_book((0, 0.12, 1.33), 0.75, "blue", tilt=math.radians(-25), glow=True)
    with anim("bob_15_2600_book", (0, 0.2, 2.2)):
        _floating_book((0, 0.2, 2.2), "red", open_=True, yaw=0.2)
    for (x, y) in ((1.0, 0.7), (-1.0, 0.7)):
        cyl(0.12, 0.05, (x, y, 0.06), "brass", verts=10)
        candle((x, y, 0.1), 0.45, 0.08, f"{'lr'[x > 0]}")
    marker("fx_motes_1", (0, 0.2, 1.8))
    marker("light_magic_1", (0, -0.6, 2.4))


@prop
def globe():
    """Library island: a spinning globe of the Underworld on a brass stand."""
    cyl(0.4, 0.08, (0, 0, 0), "wood_dark", verts=16, bevel=0.03)
    for a in (0.3, 2.4, 4.5):
        rod((math.cos(a) * 0.38, math.sin(a) * 0.38, 0.05), (0, 0, 0.75), 0.04, "wood", verts=6)
    rod((0, 0, 0.7), (0, 0, 1.0), 0.05, "brass", verts=8)
    tilt = math.radians(23)
    ring(0.68, 0.035, (0, 0, 1.6), "brass", rot=(0, tilt + math.pi / 2, 0), seg=32)
    with anim("spin_y_40_globe", (0, 0, 1.6)):
        ball(0.6, (0, 0, 1.6), "blue", seg=20)
        rnd = random.Random(41)
        for k in range(9):  # continents (lava-red) and a pole cap
            a = rnd.random() * math.tau
            el = rnd.uniform(-0.9, 0.9)
            r = 0.6
            x, y, z = math.cos(a) * math.cos(el) * r, math.sin(a) * math.cos(el) * r, math.sin(el) * r
            ball(rnd.uniform(0.17, 0.27), (x * 0.96, y * 0.96, 1.6 + z * 0.96), rnd.choice(["red", "orange", "green"]),
                 scale=(1, 1, 0.3), seg=12, rot=(0, math.pi / 2 - el, a))
        ball(0.2, (0, 0, 2.12), "cream", scale=(1, 1, 0.4), seg=10)


# === Workshop ========================================================================

def gear(center, r, teeth, thick, material="iron", hub="brass"):
    """A gear facing the front (its axle along Blender Y, Godot Z)."""
    x, y, z = center
    disc(r * 0.82, thick, center, material, axis="y", verts=max(16, teeth * 2), bevel=0.02)
    for k in range(teeth):
        a = k * math.tau / teeth
        box((r * 0.32, thick * 0.9, r * 0.24), (x + math.cos(a) * r * 0.86, y, z + math.sin(a) * r * 0.86), material,
            bevel=0.015, rot=(0, -a, 0))
    for k in range(4):  # spokes cut-outs read as dark windows
        a = k * math.pi / 2 + math.pi / 4
        disc(r * 0.17, thick * 1.05, (x + math.cos(a) * r * 0.48, y, z + math.sin(a) * r * 0.48), "black", axis="y",
             verts=10, bevel=0)
    disc(r * 0.2, thick * 1.5, center, hub, axis="y", verts=12, bevel=0.02)


@prop
def workbench():
    """Workshop wall piece: a workbench with a vise and tools, and a pegboard behind it."""
    box((2.7, 1.25, 0.18), (0, 0, 1.05), "wood_light", bevel=0.05)
    for x in (-1.15, 1.15):
        for y in (-0.48, 0.48):
            box((0.16, 0.16, 1.0), (x, y, 0.5), "wood_dark", bevel=0.03)
    box((2.4, 1.0, 0.1), (0, 0, 0.3), "wood", bevel=0.03)
    # Pegboard with tool silhouettes.
    box((2.6, 0.08, 1.4), (0, 0.6, 1.85), "cream", bevel=0.03)
    for x in (-1.3, 1.3):
        box((0.1, 0.12, 1.5), (x, 0.6, 1.85), "wood_dark", bevel=0.02)
    rnd = random.Random(29)
    for i in range(12):
        for j in range(6):
            ball(0.018, (-1.15 + i * 0.21, 0.55, 1.25 + j * 0.22), "stone_dark", seg=4)
    box((0.1, 0.04, 0.55), (-0.9, 0.53, 1.95), "wood", bevel=0.02)       # hammer
    box((0.3, 0.06, 0.12), (-0.9, 0.52, 2.2), "iron", bevel=0.03)
    box((0.08, 0.03, 0.6), (-0.5, 0.53, 1.9), "steel", bevel=0.01, rot=(0, 0.2, 0))  # wrench
    ring(0.08, 0.025, (-0.44, 0.53, 2.2), "steel", rot=(math.radians(90), 0, 0), seg=10)
    box((0.5, 0.03, 0.22), (0.05, 0.53, 2.05), "steel", bevel=0.01)       # saw
    box((0.16, 0.05, 0.2), (-0.25, 0.53, 2.05), "red", bevel=0.03)
    for k, col in enumerate(["red", "yellow", "blue"]):                   # screwdrivers
        box((0.06, 0.05, 0.18), (0.5 + k * 0.15, 0.52, 2.15), col, bevel=0.02)
        box((0.02, 0.03, 0.22), (0.5 + k * 0.15, 0.52, 1.95), "steel", bevel=0)
    disc(0.25, 0.08, (0.95, 0.5, 1.9), "orange", axis="y", verts=16, bevel=0.02)  # tape roll
    # Clamp lamp.
    rod((1.1, 0.45, 1.15), (1.1, 0.3, 2.1), 0.025, "iron")
    cyl(0.2, 0.22, (1.0, 0.15, 2.0), "yellow", verts=12, r2=0.08, rot=(math.radians(150), 0, 0))
    ball(0.08, (1.0, 0.08, 1.95), "lamp", seg=8)
    # Vise.
    box((0.35, 0.4, 0.3), (-1.1, -0.35, 1.28), "blue", bevel=0.04)
    rod((-1.1, -0.55, 1.3), (-1.1, -0.85, 1.3), 0.04, "steel", verts=8)
    rod((-1.25, -0.85, 1.3), (-0.95, -0.85, 1.3), 0.025, "steel", verts=6)
    # Tools lying on top.
    box((0.12, 0.6, 0.08), (0.2, -0.2, 1.18), "wood", bevel=0.02, rot=(0, 0, 0.5))
    box((0.3, 0.12, 0.14), (0.02, -0.45, 1.22), "iron", bevel=0.03, rot=(0, 0, 0.5))
    box((0.7, 0.09, 0.05), (0.8, -0.15, 1.17), "red", bevel=0.02, rot=(0, 0, -0.3))
    gear((-0.45, -0.1, 1.2), 0.22, 8, 0.07, "brass", "iron")
    for (x, y, r) in [(0.65, -0.4, 0.15), (0.45, -0.3, 0.1)]:
        ring(r, 0.04, (x, y, 1.17), "brass")
    box((0.7, 0.7, 0.55), (0.5, 0, 0.62), "wood", bevel=0.04)  # crate underneath


@prop
def gear_machine():
    """Workshop wall piece: the Infernal Contraption. Meshing gears turn (faster while
    someone works the room), a piston pumps, a gauge twitches and the stack puffs smoke."""
    box((2.6, 0.9, 0.3), (0, 0, 0.15), "iron", bevel=0.05)
    for x in (-1.15, 1.15):
        box((0.22, 0.7, 2.6), (x, 0.05, 1.45), "iron", bevel=0.05)
    box((2.52, 0.6, 0.22), (0, 0.1, 2.75), "iron", bevel=0.05)
    box((2.3, 0.08, 2.4), (0, 0.38, 1.5), "red_dark", bevel=0.02)
    for (x, z) in [(-1.15, 0.5), (1.15, 0.5), (-1.15, 2.6), (1.15, 2.6)]:
        ball(0.06, (x, -0.31, z), "brass", seg=8)
    with anim("spin_z_30_big", (-0.35, -0.12, 1.55)):
        gear((-0.35, -0.12, 1.55), 0.72, 14, 0.16, "brass", "iron")
    with anim("spin_z_-48_mid", (0.62, -0.12, 2.15)):
        gear((0.62, -0.12, 2.15), 0.45, 9, 0.16, "steel", "brass")
    with anim("spin_z_-62_small", (0.55, -0.12, 0.92)):
        gear((0.55, -0.12, 0.92), 0.35, 7, 0.16, "copper", "iron")
    # Piston.
    box((0.3, 0.3, 0.2), (-0.85, -0.2, 0.4), "iron", bevel=0.03)
    cyl(0.1, 0.5, (-0.85, -0.2, 0.5), "steel", verts=12)
    with anim("bob_18_700_piston", (-0.85, -0.2, 1.0)):
        cyl(0.13, 0.25, (-0.85, -0.2, 0.9), "brass", verts=12, bevel=0.02)
        rod((-0.85, -0.2, 1.15), (-0.85, -0.2, 1.4), 0.04, "steel", verts=8)
    # Gauge, pipes, chimney.
    disc(0.2, 0.06, (0.85, -0.38, 1.5), "brass", axis="y", verts=18)
    disc(0.16, 0.04, (0.85, -0.42, 1.5), "cream", axis="y", verts=18, bevel=0)
    with anim("sway_z_25_900_needle", (0.85, -0.45, 1.5)):
        box((0.02, 0.02, 0.14), (0.85, -0.45, 1.56), "red", bevel=0)
    tube([(1.1, 0.2, 2.9), (1.1, 0.2, 3.2), (0.7, 0.2, 3.3)], 0.07, "copper")
    cyl(0.2, 0.8, (0.5, 0.2, 2.86), "iron", verts=14, bevel=0.02)
    cyl(0.26, 0.12, (0.5, 0.2, 3.62), "iron", verts=14, bevel=0.02)
    box((0.5, 0.06, 0.35), (-0.6, -0.36, 2.5), "yellow", bevel=0.02)
    text("DANGER", 0.11, (-0.6, -0.4, 2.5), "black", depth=0.01)
    box((0.42, 0.06, 0.25), (0.2, -0.35, 0.5), "coals", bevel=0.02)  # furnace window
    for k in range(3):
        box((0.04, 0.07, 0.27), (0.08 + k * 0.12, -0.38, 0.5), "iron", bevel=0)
    marker("fx_smoke_1", (0.5, 0.2, 3.8))


def _brick_block(w, d, h, z0=0.0, rows=None, seed=1):
    """A chunky brick block, rows of bricks staggered on the front and sides."""
    rnd = random.Random(seed)
    box((w, d, h), (0, 0, z0 + h / 2), "brick_dark", bevel=0.04)
    rows = rows or max(2, int(h / 0.3))
    bh = h / rows
    for r in range(rows):
        z = z0 + (r + 0.5) * bh
        off = 0.25 if r % 2 else 0.0
        n = int(w / 0.5)
        for k in range(n + 1):
            x = -w / 2 + (k + off) * (w / n)
            if x < -w / 2 + 0.05 or x > w / 2 - 0.05:
                continue
            bw = min(w / n - 0.05, (w / 2 - abs(x)) * 2 - 0.02)
            box((bw, 0.06, bh - 0.05), (x, -d / 2 - 0.01, z), rnd.choice(["brick", "brick", "brick_dark", "terracotta"]),
                bevel=0.015)
        n2 = int(d / 0.5)
        for side in (-1, 1):
            for k in range(n2):
                y = -d / 2 + (k + 0.5 + off * 0.5) * (d / n2)
                if abs(y) > d / 2 - 0.1:
                    continue
                box((0.06, d / n2 - 0.05, bh - 0.05), (side * (w / 2 + 0.01), y, z), rnd.choice(["brick", "brick_dark"]),
                    bevel=0.015)


def _forge_core(s=1.0):
    """Brick hearth with glowing coals, a hood and chimney, and bellows on the side."""
    _brick_block(2.2 * s, 1.8 * s, 1.05 * s, seed=3)
    box((2.3 * s, 1.9 * s, 0.12 * s), (0, 0, 1.08 * s), "stone_dark", bevel=0.03)
    box((1.6 * s, 1.2 * s, 0.1 * s), (0, 0, 1.16 * s), "coal", bevel=0.02)
    ball(0.75 * s, (0, 0, 1.1 * s), "coals", scale=(1, 0.75, 0.3), seg=16)
    rnd = random.Random(4)
    for k in range(10):
        ball(0.11 * s, (rnd.uniform(-0.6, 0.6) * s, rnd.uniform(-0.4, 0.4) * s, 1.27 * s), rnd.choice(["coal", "coals"]),
             scale=(1, 1, 0.7), seg=8)
    flame((0, 0, 1.2 * s), s=1.6 * s, tag="f1")
    flame((0.38 * s, 0.1 * s, 1.2 * s), s=1.1 * s, tag="f2")
    flame((-0.35 * s, -0.12 * s, 1.2 * s), s=1.2 * s, tag="f3")
    # A glowing ingot in the coals and tongs.
    box((0.4 * s, 0.14 * s, 0.1 * s), (0.25 * s, -0.35 * s, 1.3 * s), "hot_metal", bevel=0.02, rot=(0, 0, 0.3))
    rod((0.4 * s, -0.4 * s, 1.32 * s), (1.2 * s, -1.0 * s, 1.0 * s), 0.025 * s, "iron", verts=6)
    rod((0.42 * s, -0.36 * s, 1.32 * s), (1.25 * s, -0.95 * s, 1.04 * s), 0.025 * s, "iron", verts=6)
    # Hood on four posts and a chimney.
    for x in (-0.95, 0.95):
        for y in (-0.75, 0.75):
            rod((x * s, y * s, 1.1 * s), (x * 0.85 * s, y * 0.85 * s, 2.35 * s), 0.05 * s, "iron", verts=8)
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=1.45 * s, radius2=0.42 * s, depth=0.9 * s,
                                    location=(0, 0, 2.75 * s), rotation=(0, 0, math.radians(45)))
    o = bpy.context.active_object
    o.scale = (1.0, 0.82, 1.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    _finish(o, "copper", 0.04)
    cyl(0.32 * s, 1.3 * s, (0, 0, 3.15 * s), "iron", verts=14, bevel=0.03)
    cyl(0.4 * s, 0.14 * s, (0, 0, 4.4 * s), "iron", verts=14, bevel=0.03)
    ring(1.05 * s, 0.05 * s, (0, 0, 2.32 * s), "brass", seg=4, rot=(0, 0, math.radians(45)))
    # Bellows on the left side, pumping.
    with anim("sway_z_8_1400_bellows", (-1.45 * s, 0, 0.75 * s)):
        bx = -1.65 * s
        for sz in (-1, 1):
            box((0.9 * s, 0.6 * s, 0.06 * s), (bx - 0.2 * s, 0, 0.75 * s + sz * 0.16 * s), "wood", bevel=0.02,
                rot=(0, sz * 0.12, 0))
        box((0.7 * s, 0.55 * s, 0.3 * s), (bx - 0.15 * s, 0, 0.75 * s), "leather", bevel=0.1)
        rod((bx - 0.6 * s, 0, 0.92 * s), (bx - 1.0 * s, 0, 0.95 * s), 0.04 * s, "wood_dark", verts=6)
    rod((-1.25 * s, 0, 0.75 * s), (-1.05 * s, 0, 0.85 * s), 0.06 * s, "brass", verts=8)
    marker("fx_sparks_1", (0, 0, 1.4 * s))
    marker("fx_smoke_1", (0, 0, 4.6 * s))
    marker("light_forge_1", (0, -1.3 * s, 2.2 * s))


def _anvil(x, y, s=1.0, sparks=None):
    def P(px, py, pz):
        return (x + px * s, y + py * s, pz * s)
    cyl(0.42 * s, 0.4 * s, P(0, 0, 0), "wood", verts=14, bevel=0.03)                 # stump
    disc(0.38 * s, 0.02 * s, P(0, 0, 0.4), "wood_light", axis="z", verts=14, bevel=0)
    box((0.35 * s, 0.3 * s, 0.35 * s), P(0, 0, 0.58), "iron", bevel=0.04)
    box((0.55 * s, 0.4 * s, 0.1 * s), P(0, 0, 0.45), "iron", bevel=0.03)
    box((0.85 * s, 0.4 * s, 0.24 * s), P(0.05, 0, 0.86), "iron", bevel=0.05)
    rod(P(0.47, 0, 0.88), P(0.85, 0, 0.92), 0.17 * s, "iron", verts=12, r2=0.02 * s)
    box((0.3 * s, 0.12 * s, 0.08 * s), P(-0.05, -0.05, 1.02), "hot_metal", bevel=0.02, rot=(0, 0, 0.4))
    box((0.1 * s, 0.5 * s, 0.07 * s), P(-0.3, -0.25, 1.02), "wood", bevel=0.02, rot=(0, 0, 0.8))
    box((0.26 * s, 0.13 * s, 0.13 * s), P(-0.45, -0.4, 1.06), "steel", bevel=0.03, rot=(0, 0, 0.8))
    if sparks:
        marker(sparks, P(0, 0, 1.1))


@prop
def anvil():
    _anvil(0, 0, 1.0, "fx_sparks_1")


def _barrel(loc, h=1.1, r=0.45, top="water"):
    x, y, z = loc
    cyl(r * 0.88, h / 2, (x, y, z), "wood", verts=16, r2=r, bevel=0.02)
    cyl(r, h / 2, (x, y, z + h / 2), "wood", verts=16, r2=r * 0.88, bevel=0.02)
    for hz in (0.12, 0.5, 0.88):
        rr = r * (0.9 + 0.1 * (1 - abs(hz - 0.5) * 2))
        ring(rr + 0.01, 0.03, (x, y, z + h * hz), "iron", seg=20)
    cyl(r * 0.8, 0.02, (x, y, z + h - 0.06), top, verts=16, bevel=0)


@prop
def barrel():
    _barrel((0, 0, 0), top="coal")
    rnd = random.Random(31)
    for k in range(8):
        cyl(0.05, 0.08, (rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), 1.05), "steel", verts=6, bevel=0)
    _barrel((0.75, 0.25, 0), 0.8, 0.33, top="wood_dark")


@prop
def forge():
    """Workshop centre piece (2x2 tiles): the forge on a hazard-striped plate, with an
    anvil, a quench barrel, a coal heap and a rack of freshly forged pitchforks."""
    box((6.4, 6.4, 0.06), (0, 0, 0.03), "black", bevel=0.02)
    for k in range(24):  # hazard stripes along the plate edge
        t = -3.0 + k * 0.26
        for (x, y, rz) in [(t, -3.05, 0), (t, 3.05, 0), (-3.05, t, math.pi / 2), (3.05, t, math.pi / 2)]:
            box((0.13, 0.26, 0.02), (x, y, 0.06), "yellow", bevel=0, rot=(0, 0, rz + 0.6))
    box((5.9, 5.9, 0.03), (0, 0, 0.07), "stone_dark", bevel=0.01)
    _forge_core(1.0)
    _anvil(1.9, -1.6, 1.15, "fx_sparks_2")
    _barrel((-2.1, -1.8, 0.07), 1.0, 0.48)
    rnd = random.Random(37)
    for k in range(22):  # coal heap
        a = rnd.random() * math.tau
        d = math.sqrt(rnd.random()) * 0.8
        ball(0.18, (-2.1 + math.cos(a) * d, 1.9 + math.sin(a) * d, 0.1 + (0.8 - d) * 0.5), "coal", scale=(1, 1, 0.8), seg=8)
    rod((-1.5, 1.4, 0.07), (-2.0, 2.0, 1.3), 0.04, "wood_light", verts=6)  # shovel
    box((0.35, 0.05, 0.4), (-1.45, 1.35, 0.25), "iron", bevel=0.02, rot=(0.6, 0, -0.7))
    # Pitchfork rack.
    for x in (1.4, 2.6):
        box((0.1, 0.1, 1.9), (x, 2.0, 1.0), "wood_dark", bevel=0.02)
    box((1.4, 0.1, 0.1), (2.0, 2.0, 1.7), "wood_dark", bevel=0.02)
    for k in range(3):
        x = 1.6 + k * 0.4
        rod((x, 1.9, 0.07), (x, 1.92, 2.0), 0.03, "wood_light", verts=6)
        for t in (-0.12, 0, 0.12):
            rod((x + t, 1.9, 2.0), (x + t, 1.9, 2.4), 0.022, "steel", verts=6, r2=0.005)
        rod((x - 0.12, 1.9, 2.0), (x + 0.12, 1.9, 2.0), 0.025, "steel", verts=6)


@prop
def forge_small():
    """Workshop centre piece (1 tile): a compact forge."""
    _forge_core(0.78)
    _anvil(1.25, -1.15, 0.85)


@prop
def crates():
    box((1.0, 1.0, 1.0), (-0.3, 0, 0.5), "wood", bevel=0.05)
    box((0.8, 0.8, 0.8), (0.55, 0.1, 0.4), "wood_light", bevel=0.05)
    box((0.7, 0.7, 0.7), (-0.25, 0.05, 1.35), "wood_light", bevel=0.05, rot=(0, 0, 0.3))
    for (x, z, sz) in [(-0.3, 0.5, 1.0), (0.55, 0.4, 0.8)]:
        box((sz * 1.02, 0.06, 0.1), (x, -sz / 2 - 0.01 + (0.1 if x > 0 else 0), z + sz * 0.3), "wood_dark", bevel=0.01)
        box((sz * 1.02, 0.06, 0.1), (x, -sz / 2 - 0.01 + (0.1 if x > 0 else 0), z - sz * 0.3), "wood_dark", bevel=0.01)
    text("SOULS", 0.17, (-0.3, -0.53, 0.5), "red", depth=0.01)
    text("FRAGILE", 0.12, (0.55, -0.33, 0.4), "black", depth=0.01)
    ring(0.25, 0.07, (0.55, -0.32, 0.85), "brass", rot=(math.radians(90), 0, 0))


@prop
def grindstone():
    """Workshop island: a pedal grindstone; the wheel spins (faster in use) and throws sparks."""
    for x in (-0.35, 0.35):
        rod((x, -0.3, 0), (x, 0, 1.0), 0.06, "wood_dark", verts=6)
        rod((x, 0.3, 0), (x, 0, 1.0), 0.06, "wood_dark", verts=6)
    box((0.9, 0.12, 0.1), (0, 0, 0.35), "wood", bevel=0.02)
    rod((-0.5, 0, 1.0), (0.5, 0, 1.0), 0.04, "iron", verts=8)
    with anim("spin_x_120_wheel", (0, 0, 1.0)):
        disc(0.55, 0.2, (0, 0, 1.0), "stone_light", axis="x", verts=24, bevel=0.03)
        disc(0.2, 0.22, (0, 0, 1.0), "stone", axis="x", verts=12, bevel=0.01)
        for k in range(6):
            a = k * math.pi / 3
            box((0.21, 0.06, 0.03), (0, math.cos(a) * 0.38, 1.0 + math.sin(a) * 0.38), "stone", bevel=0, rot=(a, 0, 0))
    box((0.2, 0.25, 0.25), (0.55, 0, 1.0), "iron", bevel=0.03)   # crank housing
    rod((0.62, 0, 1.0), (0.62, -0.25, 0.85), 0.03, "iron", verts=6)
    box((0.4, 0.5, 0.06), (0, -0.55, 0.15), "wood", bevel=0.02, rot=(0.3, 0, 0))  # pedal
    _barrel((0.85, 0.35, 0), 0.6, 0.25)
    marker("fx_sparks_1", (0, -0.5, 1.15))


# === Training Room ===================================================================

def _dummy(x, y, s=1.0, tag="a"):
    """A training dummy in office clothes on a spring; the top half wobbles."""
    def P(px, py, pz):
        return (x + px * s, y + py * s, pz * s)
    cyl(0.5 * s, 0.14 * s, P(0, 0, 0), "rubber", verts=18, bevel=0.03)
    ring(0.45 * s, 0.1 * s, P(0, 0, 0.14), "rubber", seg=18)
    pts = [P(0.12 * math.cos(t * 0.9), 0.12 * math.sin(t * 0.9), 0.15 + t * 0.02) for t in range(0, 20)]
    tube(pts, 0.025 * s, "steel", res=2)
    with anim("sway_x_6_1300_dummy" + tag, P(0, 0, 0.5)):
        cyl(0.07 * s, 0.6 * s, P(0, 0, 0.5), "wood", verts=8)
        # Torso in a shirt and tie, trousers below.
        cyl(0.38 * s, 0.4 * s, P(0, 0, 0.95), "navy", verts=16, r2=0.4 * s, bevel=0.06)
        cyl(0.42 * s, 0.7 * s, P(0, 0, 1.3), "shirt", verts=16, r2=0.36 * s, bevel=0.1)
        box((0.5 * s, 0.1 * s, 0.06 * s), P(0, 0, 1.33), "black", bevel=0.02)  # belt
        box((0.11 * s, 0.05 * s, 0.45 * s), P(0, -0.4, 1.7), "red", bevel=0.03, rot=(math.radians(-8), 0, 0))
        cyl(0.07 * s, 0.1 * s, P(0, -0.37, 1.93), "red", verts=4, r2=0.05 * s, bevel=0)
        box((0.18 * s, 0.03 * s, 0.13 * s), P(0.22, -0.38, 1.75), "white", bevel=0.01, rot=(math.radians(-10), 0, 0))
        box((0.18 * s, 0.031 * s, 0.04 * s), P(0.22, -0.385, 1.79), "blue", bevel=0, rot=(math.radians(-10), 0, 0))
        # Arms stuck out, burlap mitts.
        for sd in (-1, 1):
            rod(P(sd * 0.35, 0, 1.85), P(sd * 0.75, -0.1, 1.55), 0.1 * s, "shirt", verts=10)
            ball(0.13 * s, P(sd * 0.8, -0.12, 1.5), "burlap", seg=10)
        # Burlap head with stitched X eyes and a combover.
        ball(0.34 * s, P(0, 0, 2.3), "burlap", scale=(1, 0.95, 1.05), seg=16)
        for ex in (-0.12, 0.12):
            for a in (0.8, -0.8):
                box((0.12 * s, 0.03 * s, 0.025 * s), P(ex, -0.32, 2.35), "black", bevel=0, rot=(0, a, 0))
        box((0.2 * s, 0.03 * s, 0.025 * s), P(0, -0.33, 2.18), "black", bevel=0, rot=(0, 0.15, 0))
        box((0.42 * s, 0.4 * s, 0.05 * s), P(0.05, 0.02, 2.62), "wood_dark", bevel=0.02, rot=(0, -0.25, 0))
        ring(0.12 * s, 0.03 * s, P(0, -0.25, 1.35), "red", rot=(math.radians(90), 0, 0), seg=12)  # target


@prop
def dummy():
    _dummy(0, 0, 1.0)


@prop
def punching_bag():
    """Training wall piece: a heavy bag ("MONDAYS") hanging from a gallows stand."""
    box((1.2, 1.2, 0.1), (0, 0.3, 0.05), "iron", bevel=0.03)
    box((0.14, 0.14, 3.1), (0, 0.6, 1.6), "iron", bevel=0.03)
    box((0.14, 1.5, 0.14), (0, -0.1, 3.1), "iron", bevel=0.03)
    rod((0, 0.6, 2.6), (0, 0.2, 3.03), 0.04, "iron", verts=6)
    with anim("sway_x_7_1900_bag", (0, -0.7, 3.03)):
        tube([(0, -0.7, 3.03), (0, -0.7, 2.6)], 0.025, "steel")
        cyl(0.4, 1.3, (0, -0.7, 1.25), "red", verts=20, bevel=0.15)
        cyl(0.42, 0.1, (0, -0.7, 2.45), "black", verts=20, bevel=0.03)
        text("MONDAYS", 0.15, (0, -1.11, 1.9), "white", depth=0.02)


@prop
def weight_rack():
    """Training wall piece: dumbbells on a two-tier rack, a barbell, a kettlebell, a towel."""
    for x in (-1.15, 1.15):
        box((0.12, 0.8, 0.1), (x, 0, 0.05), "iron", bevel=0.02)
        rod((x, -0.3, 0.05), (x, -0.05, 1.1), 0.05, "iron", verts=8)
        rod((x, 0.3, 0.05), (x, 0.05, 1.1), 0.05, "iron", verts=8)
    for (z, y) in ((0.45, -0.15), (0.85, 0.05)):
        box((2.4, 0.3, 0.06), (0, y, z), "steel", bevel=0.02, rot=(math.radians(-15), 0, 0))
    cols = ["red", "blue", "yellow", "green", "purple"]
    for tier, (z, y) in enumerate(((0.55, -0.18), (0.95, 0.02))):
        for k in range(4):
            x = -0.85 + k * 0.56
            r = 0.1 + 0.025 * (k + tier * 2)
            for e in (-1, 1):
                disc(r, 0.08, (x + e * 0.15, y, z + r * 0.5), cols[k + tier], axis="x", verts=12, bevel=0.02)
            rod((x - 0.2, y, z + r * 0.5), (x + 0.2, y, z + r * 0.5), 0.025, "chrome", verts=6)
    # Barbell on top hooks.
    for x in (-0.95, 0.95):
        rod((x, 0.0, 1.1), (x, 0.0, 1.6), 0.04, "iron", verts=6)
        box((0.1, 0.15, 0.1), (x, -0.05, 1.6), "iron", bevel=0.02)
    rod((-1.45, -0.05, 1.68), (1.45, -0.05, 1.68), 0.035, "chrome", verts=8)
    for e in (-1, 1):
        disc(0.38, 0.1, (e * 1.2, -0.05, 1.68), "black", axis="x", verts=20, bevel=0.03)
        disc(0.28, 0.08, (e * 1.08, -0.05, 1.68), "red", axis="x", verts=18, bevel=0.03)
    # Kettlebell, towel and a water bottle.
    ball(0.22, (0.6, -0.7, 0.22), "black", seg=14)
    ring(0.12, 0.04, (0.6, -0.7, 0.45), "black", rot=(math.radians(90), 0, 0), seg=12)
    box((0.06, 0.4, 0.6), (-1.18, -0.2, 0.75), "white", bevel=0.03)
    cyl(0.08, 0.3, (-0.6, -0.65, 0), "teal", verts=10, bevel=0.02)
    cyl(0.05, 0.06, (-0.6, -0.65, 0.3), "black", verts=8, bevel=0)


@prop
def boxing_ring():
    """Training centre piece (2x2 tiles): the Performance Review ring."""
    P = 3.1   # half size of the platform
    H = 0.55
    box((2 * P, 2 * P, H), (0, 0, H / 2), "blue", bevel=0.06)
    box((2 * P - 0.1, 2 * P - 0.1, 0.06), (0, 0, H + 0.02), "cream", bevel=0.03)
    cyl(1.2, 0.02, (0, 0, H + 0.05), "red", verts=40, bevel=0)
    cyl(1.0, 0.02, (0, 0, H + 0.06), "cream", verts=40, bevel=0)
    text("REVIEW", 0.42, (0, 0, H + 0.08), "red", rot=(0, 0, 0), depth=0.01)
    text("PERFORMANCE", 0.34, (0, -1.75, H + 0.08), "navy", rot=(0, 0, 0), depth=0.01)
    corners = [(-1, -1, "red"), (1, -1, "blue"), (1, 1, "white"), (-1, 1, "white")]
    posts = []
    for (sx, sy, col) in corners:
        x, y = sx * (P - 0.2), sy * (P - 0.2)
        cyl(0.1, 1.7, (x, y, H), "steel", verts=10, bevel=0.02)
        box((0.32, 0.32, 1.2), (x, y, H + 0.85), col, bevel=0.12)
        posts.append((x, y))
    rope_cols = ["red", "white", "blue"]
    for k, z in enumerate((H + 0.55, H + 0.95, H + 1.35)):
        for i in range(4):
            a, b = posts[i], posts[(i + 1) % 4]
            tube([(a[0], a[1], z), ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2, z - 0.05), (b[0], b[1], z)], 0.045, rope_cols[k])
    # Steps, a stool in the red corner, a bell.
    for k in range(2):
        box((0.8, 0.45, H * (k + 1) / 3), (-P + 0.9, -P - 0.25 - (1 - k) * 0.4, H * (k + 1) / 6), "iron", bevel=0.03)
    cyl(0.25, 0.08, (-P + 0.6, -P + 0.6, H + 0.6), "red", verts=12)
    for a in (0.5, 2.6, 4.7):
        rod((-P + 0.6 + math.cos(a) * 0.22, -P + 0.6 + math.sin(a) * 0.22, H), (-P + 0.6, -P + 0.6, H + 0.6), 0.025, "iron", verts=6)
    disc(0.2, 0.12, (P + 0.05, -P + 0.4, H - 0.15), "brass", axis="y", verts=16)
    marker("light_ring_1", (0, -2.0, 3.4))


@prop
def sparring_mat():
    """Training centre piece (1 tile): a gym mat with a dummy, kettlebells and a jump rope."""
    box((3.3, 3.0, 0.12), (0, 0.1, 0.06), "mat_blue", bevel=0.05)
    for x in (-0.55, 0.55):
        box((0.03, 3.0, 0.005), (x, 0.1, 0.12), "navy", bevel=0)
    _dummy(0, 0.55, 0.95, "m")
    for (x, y, c) in [(1.1, -0.9, "red"), (1.4, -0.6, "black")]:
        ball(0.18, (x, y, 0.3), c, seg=12)
        ring(0.1, 0.035, (x, y, 0.49), c, rot=(math.radians(90), 0, 0), seg=10)
    tube([(-1.3, -1.0, 0.15), (-0.9, -1.2, 0.14), (-0.6, -0.8, 0.14), (-1.0, -0.6, 0.14), (-1.4, -0.75, 0.15)], 0.025, "yellow")



@prop
def pearly_gate():
    # Heaven's service entrance: pearl pillars, a golden arch, open golden gates, clouds
    # and a sign. The doorway glows with holy light.
    rnd = random.Random(11)
    for x in (-1.45, 1.45):
        cyl(0.42, 0.3, (x, 0, 0), "pearl", verts=20, bevel=0.06)
        cyl(0.3, 2.4, (x, 0, 0.3), "pearl", verts=20, bevel=0.05)
        cyl(0.4, 0.25, (x, 0, 2.7), "gold", verts=20, bevel=0.05)
        ball(0.3, (x, 0, 3.15), "pearl")
    n = 11
    for i in range(n + 1):
        a = math.pi * i / n
        ball(0.2, (math.cos(a) * 1.45, 0, math.sin(a) * 1.0 + 2.95), "pearl")
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        ball(0.09, (math.cos(a) * 1.45, -0.12, math.sin(a) * 1.0 + 2.95), "gold")
    box((2.6, 0.06, 2.75), (0, 0.05, 1.42), "holy_glow", bevel=0)
    # Golden gates, swung open towards the viewer.
    for side in (-1, 1):
        hinge_x = side * 1.2
        ang = side * math.radians(55)
        for k in range(5):
            off = 0.12 + k * 0.22
            x = hinge_x - side * off * math.cos(math.radians(55))
            y = -off * math.sin(math.radians(55))
            cyl(0.035, 2.3, (x, y, 0.2), "gold", verts=8, bevel=0)
            ball(0.06, (x, y, 2.55), "gold")
        for z in (0.45, 2.3):
            box((1.05, 0.06, 0.08), (hinge_x - side * 0.56 * math.cos(math.radians(55)), -0.56 * math.sin(math.radians(55)), z),
                "gold", bevel=0.02, rot=(0, 0, ang))
    # Clouds around the base.
    for i in range(14):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(1.0, 1.9)
        ball(rnd.uniform(0.25, 0.45), (math.cos(a) * r, math.sin(a) * r * 0.6 + 0.25, rnd.uniform(0.05, 0.25)),
             "cloth_white", scale=(1.2, 1, 0.7))
    # Sign over the arch.
    box((1.9, 0.08, 0.42), (0, -0.25, 4.15), "sky", bevel=0.03)
    text("COMPLIANCE", 0.2, (0, -0.31, 4.15), "gold")
    for x in (-0.6, 0.6):
        cyl(0.02, 0.3, (x, -0.25, 3.95 + 0.42), "gold", verts=6, bevel=0)


# --- build / export / preview --------------------------------------------------------

# === Rooms part: HR Office, Shredding & Recycling, Conference Room, Server Room ===
# blender -b --factory-startup --python art/blender/props.py -- --only interview_booth,hr_stamp_desk,
#   hr_reception,hr_waiting_bench,shredder_big,compactor,recycling_bins,conveyor,paper_bales,
#   conference_table,meeting_table_round,whiteboard,projector_screen,credenza,flip_chart,
#   server_rack,server_rack_double,cooling_unit,cactus_sad,server_core,ups_box,cable_spool,
#   rack_fire,body_bag,body_bag_hero

PALETTE.update({
    "pink_light": ((1.0, 0.76, 0.86), 0.6, 0.0),
    "plum": ((0.38, 0.15, 0.32), 0.7, 0.0),
    "frost": ((0.78, 0.9, 0.96), 0.2, 0.0),
    "lime": ((0.58, 0.8, 0.26), 0.6, 0.0),
    "cactus": ((0.32, 0.56, 0.3), 0.75, 0.0),
    "rack": ((0.14, 0.14, 0.17), 0.45, 0.0),
    "rack_light": ((0.26, 0.27, 0.32), 0.45, 0.0),
    "cardboard": ((0.74, 0.56, 0.36), 0.9, 0.0),
    "bag": ((0.2, 0.21, 0.24), 0.45, 0.0),
    "beige": ((0.86, 0.82, 0.7), 0.7, 0.0),
    "charcoal": ((0.12, 0.1, 0.1), 0.95, 0.0),
})
EMISSIVE.update({
    "led_cyan": ((0.3, 0.95, 1.0), 3.0),
    "led_green": ((0.35, 1.0, 0.45), 3.0),
})


def wedge(r, a0, a1, center, material, thick=0.04, seg=24):
    """A pie slice in the xz plane (facing -Y), from angle a0 to a1 (radians, 0 = +x, ccw)."""
    import bmesh
    n = max(2, int(seg * (a1 - a0) / (2 * math.pi)) + 1)
    cx, cy, cz = center
    bm = bmesh.new()
    rings = []
    for side in (0, 1):
        y = cy - thick / 2 + side * thick
        vs = [bm.verts.new((cx, y, cz))]
        for k in range(n + 1):
            a = a0 + (a1 - a0) * k / n
            vs.append(bm.verts.new((cx + math.cos(a) * r, y, cz + math.sin(a) * r)))
        rings.append(vs)
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[1])))
    m = len(rings[0])
    for k in range(m):
        a, b = k, (k + 1) % m
        bm.faces.new([rings[0][a], rings[1][a], rings[1][b], rings[0][b]])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new("wedge")
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new("wedge", mesh)
    bpy.context.collection.objects.link(o)
    return _finish(o, material, 0)


def _pie(center, r, slices, thick=0.04):
    """A pie chart facing -Y: slices = [(fraction, colour), ...]."""
    a = math.pi / 2
    for frac, col in slices:
        b = a - frac * 2 * math.pi
        wedge(r, b, a, center, col, thick)
        a = b


def _papers(loc, n, seed, spread=0.25, rot=0.0):
    """A messy stack of paper sheets."""
    rnd = random.Random(seed)
    x, y, z = loc
    for k in range(n):
        box((0.42, 0.3, 0.012), (x + rnd.uniform(-spread, spread) * 0.3, y + rnd.uniform(-spread, spread) * 0.3, z + k * 0.014),
            "paper", bevel=0, rot=(0, 0, rot + rnd.uniform(-0.25, 0.25)))


def _hazard_strip(x0, x1, y, z, w=0.18, n=None):
    """Yellow and black hazard stripes along x."""
    n = n or max(2, int((x1 - x0) / 0.3))
    step = (x1 - x0) / n
    for k in range(n):
        box((step, w, 0.02), (x0 + step * (k + 0.5), y, z), "yellow" if k % 2 == 0 else "black", bevel=0)


# --- HR Office ---------------------------------------------------------------------------

@prop
def interview_booth():
    """HR island: a glass-walled "cubicle of reflection" with a little desk, a chair, a tissue box
    and a REFLECT placard. Frosted glass on three sides, open at the front; a captive lies inside."""
    S = 1.3
    box((2.7, 2.7, 0.04), (0, 0, 0.02), "pink_light", bevel=0.01)
    for x in (-S, S):
        for y in (-S, S):
            box((0.1, 0.1, 2.3), (x, y, 1.15), "steel", bevel=0.02)
    # Back and side walls: a solid plum skirt and frosted glass above, with glints.
    box((2.6, 0.06, 0.85), (0, S, 0.45), "plum", bevel=0.02)
    box((2.6, 0.04, 1.3), (0, S, 1.55), "frost", bevel=0.01)
    for x in (-S, S):
        box((0.06, 2.6, 0.85), (x, 0, 0.45), "plum", bevel=0.02)
        box((0.04, 2.6, 1.3), (x, 0, 1.55), "frost", bevel=0.01)
        for k in range(2):
            box((0.05, 0.08, 0.9), (x - 0.03 * (1 if x > 0 else -1), -0.6 + k * 0.25, 1.6), "white", bevel=0, rot=(0.6, 0, 0))
    for k in range(2):
        box((0.08, 0.05, 0.9), (-0.7 + k * 0.25, S - 0.03, 1.6), "white", bevel=0, rot=(0, -0.6, 0))
    # Top rail with the placard over the open front.
    for y in (-S, S):
        box((2.7, 0.1, 0.1), (0, y, 2.3), "steel", bevel=0.02)
    for x in (-S, S):
        box((0.1, 2.7, 0.1), (x, 0, 2.3), "steel", bevel=0.02)
    box((1.3, 0.06, 0.32), (0, -S - 0.02, 2.05), "plum", bevel=0.02)
    text("REFLECT", 0.2, (0, -S - 0.07, 2.05), "pink_light", depth=0.02)
    # A little desk at the back: lamp, papers, tissues and a pen on a chain.
    box((1.6, 0.6, 0.08), (0, 0.85, 0.95), "wood_light", bevel=0.02)
    for x in (-0.72, 0.72):
        box((0.08, 0.5, 0.92), (x, 0.85, 0.46), "wood_dark", bevel=0.02)
    _papers((-0.3, 0.85, 1.0), 4, 3)
    box((0.3, 0.2, 0.16), (0.45, 0.8, 1.07), "pink", bevel=0.03)          # tissues
    ball(0.07, (0.45, 0.8, 1.17), "white", scale=(1, 1, 1.4), seg=8)
    rod((-0.6, 0.95, 0.99), (-0.6, 0.95, 1.45), 0.02, "iron")
    cyl(0.14, 0.14, (-0.6, 0.88, 1.38), "pink", verts=12, r2=0.06, rot=(math.radians(150), 0, 0))
    ball(0.06, (-0.6, 0.83, 1.36), "lamp", seg=8)
    _chair((0.0, 0.1, 0), math.pi / 2, "plum")
    marker("light_candle_1", (-0.6, 0.8, 1.3))


@prop
def hr_stamp_desk():
    """HR wall piece: the stamp desk. In and out trays, a heart-shaped rubber stamp that never
    stops stamping, an ink pad, a nameplate and a cork board of sticky notes."""
    box((2.6, 1.1, 0.1), (0, 0, 1.0), "wood_dark", bevel=0.04)
    for x in (-1.0, 1.0):
        box((0.55, 1.0, 0.95), (x, 0, 0.48), "plum", bevel=0.04)
        for k in range(3):
            box((0.45, 0.04, 0.22), (x, -0.5, 0.2 + k * 0.28), "pink_light", bevel=0.02)
            box((0.14, 0.04, 0.04), (x, -0.53, 0.26 + k * 0.28), "brass", bevel=0)
    box((1.4, 0.06, 0.7), (0, 0.4, 0.55), "wood", bevel=0.02)
    # Nameplate.
    box((0.7, 0.12, 0.16), (0.35, -0.45, 1.13), "brass", bevel=0.02, rot=(0.3, 0, 0))
    text("HR", 0.12, (0.35, -0.52, 1.15), "black", depth=0.01, rot=(math.radians(73), 0, 0))
    # Trays.
    for k, (x, n) in enumerate([(-0.9, 6), (-0.9, 3)]):
        z = 1.05 + k * 0.22
        box((0.6, 0.45, 0.05), (x, 0.1, z), "iron", bevel=0.01)
        _papers((x, 0.1, z + 0.04), n, 11 + k, 0.1)
    # Ink pad and the stamp, bobbing.
    box((0.4, 0.3, 0.05), (0.1, -0.1, 1.07), "black", bevel=0.01)
    box((0.34, 0.24, 0.02), (0.1, -0.1, 1.1), "pink", bevel=0)
    with anim("bob_12_700_stamp", (0.1, -0.1, 1.5)):
        box((0.36, 0.26, 0.1), (0.1, -0.1, 1.2), "pink", bevel=0.02)
        box((0.3, 0.2, 0.1), (0.1, -0.1, 1.3), "wood", bevel=0.02)
        rod((0.1, -0.1, 1.35), (0.1, -0.1, 1.6), 0.04, "wood_light")
        ball(0.11, (0.1, -0.1, 1.66), "red", seg=12)
    _papers((0.6, -0.1, 1.06), 3, 21, 0.1)
    box((0.3, 0.012, 0.18), (0.62, -0.12, 1.12), "red", bevel=0, rot=(0, 0, 0.1))  # a stamped heart, sort of
    # Cork board with notes.
    box((2.2, 0.06, 0.9), (0, 0.52, 1.9), "cardboard", bevel=0.02)
    box((2.3, 0.08, 0.06), (0, 0.52, 2.37), "wood_dark", bevel=0.01)
    box((2.3, 0.08, 0.06), (0, 0.52, 1.43), "wood_dark", bevel=0.01)
    rnd = random.Random(31)
    for k in range(7):
        x = -0.9 + k * 0.3
        z = 1.65 + rnd.uniform(0, 0.5)
        box((0.22, 0.02, 0.22), (x, 0.48, z), rnd.choice(["yellow", "pink_light", "blue_light", "paper"]), bevel=0,
            rot=(0, rnd.uniform(-0.2, 0.2), 0))
        ball(0.025, (x, 0.46, z + 0.08), "red", seg=6)
    marker("light_candle_1", (-0.6, -0.1, 1.5))


@prop
def hr_waiting_bench():
    """HR low piece: a waiting bench, a PLEASE WAIT sign and a ticket on the floor."""
    box((2.4, 0.7, 0.12), (0, 0, 0.62), "pink", bevel=0.04)
    box((2.4, 0.12, 0.6), (0, 0.3, 0.98), "pink", bevel=0.04)
    for x in (-1.0, 0.0, 1.0):
        box((0.06, 0.6, 0.62), (x, 0, 0.31), "steel", bevel=0.01)
    box((0.5, 0.35, 0.03), (-0.5, -0.05, 0.7), "blue_light", bevel=0, rot=(0, 0, 0.3))  # a magazine
    rod((1.3, -0.1, 0), (1.3, -0.1, 1.5), 0.03, "steel")
    cyl(0.22, 0.04, (1.3, -0.1, 0), "steel", verts=14)
    box((0.62, 0.05, 0.36), (1.3, -0.13, 1.55), "plum", bevel=0.02)
    text("PLEASE", 0.1, (1.3, -0.17, 1.62), "white", depth=0.01)
    text("WAIT", 0.12, (1.3, -0.17, 1.47), "pink_light", depth=0.01)
    box((0.12, 0.2, 0.01), (0.4, -0.55, 0.01), "red", bevel=0, rot=(0, 0, 0.7))  # dropped ticket


@prop
def hr_reception():
    """HR centre piece (2x2 tiles): a curved reception counter with a bell, a take-a-number
    dispenser and a NOW SERVING 666 display, a chair and a desk fan behind it, and two waiting
    chairs with a coffee table in front."""
    R = 1.9
    cy = 0.6
    # Rug.
    cyl(3.2, 0.03, (0, 0, 0), "plum", verts=40, bevel=0.01)
    cyl(2.9, 0.035, (0, 0, 0), "pink_light", verts=40, bevel=0.01)
    # The counter: a half ring of segments facing -Y.
    n = 9
    for k in range(n):
        a = math.pi + math.pi * (k + 0.5) / n
        x, y = math.cos(a) * R, cy + math.sin(a) * R
        rot = (0, 0, a + math.pi / 2)
        box((0.72, 0.5, 1.05), (x, y, 0.52), "pink", bevel=0.04, rot=rot)
        box((0.74, 0.7, 0.08), (x * 1.02, y + (y - cy) * 0.02, 1.08), "cream", bevel=0.03, rot=rot)
        box((0.5, 0.02, 0.5), (x * 1.13, cy + (y - cy) * 1.13, 0.55), "plum", bevel=0.01, rot=rot)
    text("HR", 0.42, (0, cy - R - 0.3, 0.6), "white", depth=0.03)
    # On the counter: bell, ticket dispenser, NOW SERVING sign, a plant.
    cyl(0.12, 0.03, (-0.55, cy - R + 0.05, 1.12), "black", verts=12)
    ball(0.11, (-0.55, cy - R + 0.05, 1.15), "brass", scale=(1, 1, 0.8), seg=12)
    box((0.26, 0.22, 0.3), (0.65, cy - R + 0.05, 1.27), "red", bevel=0.05)
    box((0.08, 0.2, 0.01), (0.65, cy - R - 0.12, 1.2), "paper", bevel=0, rot=(0.5, 0, 0))
    rod((0, cy - 0.2, 1.1), (0, cy - 0.2, 2.2), 0.04, "steel")
    box((1.1, 0.12, 0.42), (0, cy - 0.2, 2.35), "black", bevel=0.04)
    text("NOW SERVING", 0.08, (0, cy - 0.27, 2.47), "white", depth=0.01)
    text("666", 0.17, (0, cy - 0.27, 2.3), "led", depth=0.01)
    cyl(0.18, 0.3, (1.5, cy - 0.6, 1.12), "terracotta", verts=12, r2=0.22)
    for k in range(5):
        a = k * 1.25
        ball(0.12, (1.5 + math.cos(a) * 0.12, cy - 0.6 + math.sin(a) * 0.12, 1.55 + (k % 2) * 0.12), "plant",
             scale=(0.6, 0.6, 1.5), seg=8)
    # Behind the counter: the HR chair, a monitor and a desk fan that spins.
    _chair((0.8, cy + 0.6, 0), -math.pi / 2, "plum")
    box((0.7, 0.08, 0.45), (-0.6, cy - 0.5, 1.45), "black", bevel=0.03, rot=(0, 0, 0.3))
    box((0.6, 0.02, 0.36), (-0.6, cy - 0.55, 1.45), "screen", bevel=0, rot=(0, 0, 0.3))
    rod((-0.6, cy - 0.45, 1.12), (-0.6, cy - 0.45, 1.25), 0.03, "black")
    cyl(0.12, 0.25, (-1.3, cy - 0.7, 1.12), "white", verts=10)
    ring(0.24, 0.02, (-1.3, cy - 0.75, 1.55), "steel", rot=(math.radians(90), 0, 0), seg=18)
    with anim("spin_z_540_fan", (-1.3, cy - 0.78, 1.55)):
        for k in range(3):
            a = k * 2.094
            box((0.18, 0.02, 0.07), (-1.3 + math.cos(a) * 0.11, cy - 0.78, 1.55 + math.sin(a) * 0.11), "pink",
                bevel=0, rot=(0, -a, 0))
        ball(0.04, (-1.3, cy - 0.79, 1.55), "white", seg=8)
    # In front: waiting chairs and a coffee table with magazines.
    for x, a in [(-1.6, math.pi / 2 - 0.4), (1.6, math.pi / 2 + 0.4)]:
        _chair((x, -2.4, 0), a, "pink")
    cyl(0.45, 0.06, (0, -2.5, 0.5), "wood_light", verts=20)
    cyl(0.06, 0.5, (0, -2.5, 0), "iron", verts=8)
    box((0.4, 0.3, 0.02), (-0.1, -2.5, 0.57), "blue_light", bevel=0, rot=(0, 0, 0.4))
    box((0.4, 0.3, 0.02), (0.1, -2.45, 0.59), "yellow", bevel=0, rot=(0, 0, -0.2))
    marker("light_fun_1", (0, 0, 3.0))


# --- Shredding & Recycling --------------------------------------------------------------------

@prop
def shredder_big():
    """Recycling centre piece (2x2 tiles): an industrial shredder fed by a conveyor carrying a
    body bag and paperwork; its rollers spin and confetti spills into a bin. Hazard stripes,
    a control panel with a big red button."""
    box((6.2, 4.6, 0.05), (0, 0.1, 0.025), "stone_dark", bevel=0.02)
    for y in (-2.1, 2.3):
        _hazard_strip(-3.0, 3.0, y, 0.06)
    # The shredder body and its funnel.
    bx, by = 0.9, 0.6
    box((2.4, 2.0, 2.1), (bx, by, 1.05), "lime", bevel=0.1)
    box((2.5, 2.1, 0.2), (bx, by, 0.1), "green_dark", bevel=0.05)
    box((2.0, 0.06, 0.25), (bx, by - 1.02, 1.75), "black", bevel=0.02)
    text("SHRED", 0.2, (bx, by - 1.06, 1.75), "yellow", depth=0.02)
    # An open hopper: four plates leaning out, so the rollers show.
    for (dx, dy, w, rx, ry) in [(0, -1, 2.4, -0.45, 0), (0, 1, 2.4, 0.45, 0), (-1, 0, 2.0, 0, 0.45), (1, 0, 2.0, 0, -0.45)]:
        size = (w + 0.5, 0.08, 0.95) if dx == 0 else (0.08, w + 0.5, 0.95)
        box(size, (bx + dx * 1.3, by + dy * 1.1, 2.5), "lime", bevel=0.03, rot=(rx, ry, 0))
    box((2.3, 1.9, 0.06), (bx, by, 2.12), "black", bevel=0)
    for k, y in enumerate((by - 0.3, by + 0.3)):
        with anim("spin_x_%d_roller%d" % (240 if k == 0 else -240, k), (bx, y, 2.6)):
            disc(0.24, 1.5, (bx, y, 2.6), "steel", axis="x", verts=12)
            for j in range(6):
                a = j * math.pi / 3
                for t in range(5):
                    box((0.06, 0.1, 0.1), (bx - 0.6 + t * 0.3, y + math.cos(a) * 0.26, 2.6 + math.sin(a) * 0.26),
                        "iron", bevel=0, rot=(a, 0, 0))
    # Output chute and the confetti bin.
    box((1.2, 0.5, 0.25), (bx, by - 1.2, 0.85), "green_dark", bevel=0.04, rot=(0.4, 0, 0))
    cyl(0.85, 0.8, (bx, by - 2.2, 0.05), "blue", verts=16, r2=0.95, bevel=0.03)
    rnd = random.Random(41)
    for k in range(18):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0, 0.7)
        box((0.05, 0.3, 0.012), (bx + math.cos(a) * r, by - 2.2 + math.sin(a) * r, 0.86 + rnd.uniform(0, 0.08)), "paper",
            bevel=0, rot=(0, rnd.uniform(-0.4, 0.4), a))
    for k in range(6):
        box((0.05, 0.012, 0.35 + k * 0.03), (bx - 0.4 + k * 0.16, by - 1.35, 0.6), "paper", bevel=0, rot=(0.2, 0, 0))
    marker("fx_confetti_1", (bx, by - 1.4, 0.75))
    # The conveyor from the left, up into the funnel.
    x0, z0, x1, z1 = -2.9, 0.6, -0.4, 2.7
    ang = math.atan2(z1 - z0, x1 - x0)
    L = math.hypot(x1 - x0, z1 - z0)
    mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
    box((L, 1.0, 0.1), (mx, by, mz), "rubber", bevel=0.02, rot=(0, -ang, 0))
    for y in (by - 0.55, by + 0.55):
        box((L, 0.08, 0.22), (mx, y, mz + 0.05), "yellow", bevel=0.02, rot=(0, -ang, 0))
    for t in (0.1, 0.45, 0.8):
        x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
        rod((x, by, 0), (x, by, z - 0.05), 0.07, "iron")
    # Cargo: a body bag and a box of files on the belt.
    t = 0.35
    x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
    ball(0.5, (x, by, z + 0.25), "bag", scale=(1.6, 0.7, 0.45), seg=14, rot=(0, -ang, 0))
    box((0.04, 0.4, 0.02), (x, by - 0.32, z + 0.43), "steel", bevel=0, rot=(0, -ang, 0))
    t = 0.75
    x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
    box((0.55, 0.45, 0.4), (x, by, z + 0.25), "cardboard", bevel=0.03, rot=(0, -ang, 0))
    _papers((x, by, z + 0.47), 3, 44, 0.1)
    # Control panel with a big red button.
    box((0.6, 0.4, 1.2), (2.6, -1.2, 0.6), "steel", bevel=0.04)
    box((0.55, 0.3, 0.1), (2.6, -1.25, 1.25), "black", bevel=0.02, rot=(-0.4, 0, 0))
    cyl(0.1, 0.08, (2.6, -1.3, 1.28), "red", verts=12, rot=(-0.4, 0, 0))
    for k in range(3):
        box((0.06, 0.04, 0.06), (2.45 + k * 0.15, -1.42, 1.0), ["led", "led_green", "led"][k], bevel=0)
    marker("light_fun_1", (0, -1.0, 3.4))


@prop
def shredder_small():
    """Recycling centre piece (1 tile): a heavy-duty shredder with an open hopper and spinning
    rollers, a see-through bin of confetti under it, a SOULS ONLY sign and a warning light."""
    box((2.2, 1.9, 0.08), (0, 0, 0.04), "stone_dark", bevel=0.02)
    _hazard_strip(-1.1, 1.1, -0.9, 0.09, w=0.12)
    for x in (-0.75, 0.75):
        for y in (-0.55, 0.55):
            box((0.12, 0.12, 1.1), (x, y, 0.6), "iron", bevel=0.02)
    box((1.6, 1.25, 0.95), (0, 0, 1.55), "lime", bevel=0.08)
    box((1.4, 0.06, 0.22), (0, -0.64, 1.6), "black", bevel=0.02)
    text("SHRED", 0.15, (0, -0.68, 1.6), "yellow", depth=0.02)
    for (dx, dy, w, rx, ry) in [(0, -1, 1.6, -0.45, 0), (0, 1, 1.6, 0.45, 0), (-1, 0, 1.25, 0, 0.45), (1, 0, 1.25, 0, -0.45)]:
        size = (w + 0.35, 0.07, 0.6) if dx == 0 else (0.07, w + 0.35, 0.6)
        box(size, (dx * 0.86, dy * 0.7, 2.25), "lime", bevel=0.02, rot=(rx, ry, 0))
    box((1.5, 1.15, 0.05), (0, 0, 2.03), "black", bevel=0)
    for k, y in enumerate((-0.2, 0.2)):
        with anim("spin_x_%d_sroller%d" % (260 if k == 0 else -260, k), (0, y, 2.2)):
            disc(0.17, 1.2, (0, y, 2.2), "steel", axis="x", verts=10)
            for j in range(5):
                a = j * 2 * math.pi / 5
                for t in range(4):
                    box((0.05, 0.08, 0.08), (-0.45 + t * 0.3, y + math.cos(a) * 0.18, 2.2 + math.sin(a) * 0.18),
                        "iron", bevel=0, rot=(a, 0, 0))
    # The bin underneath, full of confetti.
    box((1.3, 1.0, 0.06), (0, 0, 0.1), "glass", bevel=0.01)
    for x in (-0.64, 0.64):
        box((0.04, 1.0, 0.85), (x, 0, 0.53), "frost", bevel=0)
    box((1.3, 0.04, 0.85), (0, 0.49, 0.53), "frost", bevel=0)
    box((1.22, 0.92, 0.45), (0, 0.02, 0.35), "paper", bevel=0.05)
    rnd = random.Random(43)
    for k in range(14):
        box((0.04, 0.26, 0.01), (rnd.uniform(-0.5, 0.5), rnd.uniform(-0.35, 0.35), 0.58 + rnd.uniform(0, 0.06)),
            rnd.choice(["paper", "paper", "cream", "pink_light"]), bevel=0, rot=(0, rnd.uniform(-0.3, 0.3), rnd.uniform(0, 3)))
    marker("fx_confetti_1", (0, -0.2, 1.0))
    # SOULS ONLY sign and a warning beacon.
    rod((0.95, 0.5, 0.08), (0.95, 0.5, 2.5), 0.03, "steel")
    box((0.55, 0.05, 0.32), (0.95, 0.46, 2.4), "yellow", bevel=0.02)
    text("SOULS", 0.09, (0.95, 0.43, 2.46), "black", depth=0.01)
    text("ONLY", 0.09, (0.95, 0.43, 2.34), "black", depth=0.01)
    cyl(0.1, 0.06, (-0.65, 0.45, 2.02), "black", verts=10)
    ball(0.09, (-0.65, 0.45, 2.12), "led", seg=10)


@prop
def compactor():
    """Recycling centre piece (1 tile): a trash compactor whose piston keeps crushing paper bales."""
    box((2.0, 1.6, 0.15), (0, 0, 0.075), "stone_dark", bevel=0.02)
    for x in (-0.9, 0.9):
        box((0.2, 1.4, 2.6), (x, 0, 1.3), "steel", bevel=0.04)
    box((2.0, 1.5, 0.3), (0, 0, 2.7), "green_dark", bevel=0.06)
    box((1.6, 0.1, 2.4), (0, 0.65, 1.3), "iron", bevel=0.02)
    _hazard_strip(-0.95, 0.95, -0.72, 2.6, w=0.06)
    with anim("bob_30_1800_piston", (0, 0, 1.9)):
        rod((0, 0, 2.5), (0, 0, 1.9), 0.12, "chrome")
        box((1.5, 1.2, 0.15), (0, 0, 1.75), "yellow", bevel=0.03)
    for k in range(2):
        box((1.4, 1.1, 0.42), (0, 0, 0.36 + k * 0.44), "cardboard", bevel=0.04)
        for x in (-0.4, 0.4):
            box((0.05, 1.12, 0.44), (x, 0, 0.36 + k * 0.44), "black", bevel=0)
    disc(0.16, 0.05, (0.7, -0.78, 2.1), "cream", axis="y", verts=14)
    rod((0.7, -0.81, 2.1), (0.78, -0.81, 2.17), 0.012, "red", verts=4)


@prop
def recycling_bins():
    """Recycling wall piece: three sorting bins (PAPER, BONES, SOULS); the soul bin's lid flaps."""
    for k, (col, label) in enumerate([("green", "PAPER"), ("blue", "BONES"), ("red", "SOULS")]):
        x = -0.85 + k * 0.85
        cyl(0.36, 1.1, (x, 0, 0), col, verts=16, r2=0.4, bevel=0.03)
        box((0.5, 0.03, 0.18), (x, -0.39, 0.8), "white", bevel=0.01)
        text(label, 0.09, (x, -0.41, 0.8), "black", depth=0.01)
        ring(0.11, 0.025, (x, -0.38, 0.5), "white", rot=(math.radians(90), 0, 0), seg=12)
        if k < 2:
            cyl(0.42, 0.08, (x, 0, 1.1), col, verts=16, bevel=0.02)
        else:
            with anim("sway_x_14_2600_lid", (x, 0.38, 1.15)):
                cyl(0.42, 0.08, (x, 0, 1.12), col, verts=16, bevel=0.02, rot=(-0.35, 0, 0))
            ball(0.12, (x - 0.08, -0.05, 1.12), "holy_glow", seg=10)    # a soul peeking out
    ball(0.13, (0.0, -0.05, 1.22), "bone", seg=10)                       # a skull on the bones lid
    box((0.6, 0.4, 0.4), (-0.9, 0.15, 1.35), "cardboard", bevel=0.03)
    _papers((-0.9, 0.15, 1.56), 3, 52, 0.1)


@prop
def conveyor():
    """Recycling wall piece: a conveyor along the wall with spinning rollers, boxes of files and a skull."""
    L = 2.6
    for x in (-1.15, 1.15):
        for y in (-0.35, 0.35):
            box((0.1, 0.1, 0.9), (x, y, 0.45), "iron", bevel=0.02)
    for y in (-0.42, 0.42):
        box((L, 0.06, 0.18), (0, y, 0.95), "yellow", bevel=0.02)
    for k in range(7):
        x = -1.2 + k * 0.4
        with anim("spin_z_-160_r%d" % k, (x, 0, 0.92)):
            disc(0.07, 0.8, (x, 0, 0.92), "chrome", axis="y", verts=10, bevel=0)
    box((L, 0.75, 0.04), (0, 0, 1.0), "rubber", bevel=0)
    box((0.5, 0.45, 0.35), (-0.7, 0, 1.2), "cardboard", bevel=0.03)
    box((0.4, 0.4, 0.3), (0.3, 0, 1.17), "cardboard", bevel=0.03, rot=(0, 0, 0.3))
    _papers((0.9, 0.05, 1.03), 5, 61, 0.15)
    ball(0.15, (0.75, -0.15, 1.12), "bone", seg=10)
    box((0.5, 0.06, 0.6), (1.2, 0.45, 1.6), "yellow", bevel=0.02)
    text("KEEP", 0.1, (1.2, 0.41, 1.72), "black", depth=0.01)
    text("LIMBS IN", 0.08, (1.2, 0.41, 1.55), "black", depth=0.01)


@prop
def paper_bales():
    """Recycling corner and clutter piece: bales of compressed paperwork, strapped."""
    rnd = random.Random(71)
    for (x, y, z, r) in [(-0.35, 0, 0, 0.1), (0.4, 0.05, 0, -0.15), (0.0, 0.05, 0.5, 0.3)]:
        box((0.75, 0.6, 0.48), (x, y, z + 0.24), "cardboard", bevel=0.04, rot=(0, 0, r))
        for k in range(3):
            box((0.77, 0.62, 0.03), (x, y, z + 0.08 + k * 0.16), "paper", bevel=0, rot=(0, 0, r))
        for s in (-0.2, 0.2):
            box((0.05, 0.64, 0.5), (x + s * math.cos(r), y + s * math.sin(r), z + 0.24), "black", bevel=0, rot=(0, 0, r))
    box((0.3, 0.2, 0.012), (0.6, -0.5, 0.01), "paper", bevel=0, rot=(0, 0, rnd.uniform(0, 3)))


# --- Conference Room -------------------------------------------------------------------------

@prop
def conference_table():
    """Conference centre piece (2x2 tiles): a long boardroom table with seven swivel chairs (the
    head one bigger), laptops, mugs, an open donut box, a speakerphone, a projector and a slowly
    turning pie chart of nothing in particular."""
    L, W, H = 5.0, 2.0, 1.05
    box((L, W, 0.12), (0, 0, H), "wood_dark", bevel=0.08)
    box((L - 0.3, W - 0.3, 0.02), (0, 0, H + 0.065), "wood", bevel=0)
    for x in (-1.6, 1.6):
        box((0.5, 1.1, H - 0.06), (x, 0, (H - 0.06) / 2), "wood_dark", bevel=0.04)
    for k in range(3):
        x = -1.6 + k * 1.6
        _chair((x, -1.55, 0), math.pi / 2, "red_dark")
        _chair((x, 1.55, 0), -math.pi / 2, "black")
    _chair((-3.15, 0, 0), 0.0, "red")
    box((0.14, 0.62, 1.0), (-3.5, 0, 1.4), "red", bevel=0.05)                  # the boss's tall back
    # Things on the table.
    for k, (x, y) in enumerate([(-1.6, -0.6), (0.0, 0.6), (1.6, -0.6)]):
        box((0.55, 0.38, 0.03), (x, y, H + 0.08), "iron", bevel=0.01)
        box((0.55, 0.03, 0.36), (x, y + (0.19 if y < 0 else -0.19), H + 0.26), "iron", bevel=0.01,
            rot=(0.25 if y < 0 else -0.25, 0, 0))
        box((0.48, 0.02, 0.3), (x, y + (0.17 if y < 0 else -0.17), H + 0.26), "screen", bevel=0,
            rot=(0.25 if y < 0 else -0.25, 0, 0))
    for (x, y, c) in [(-0.8, -0.65, "white"), (0.8, 0.65, "red"), (0.9, -0.6, "teal"), (-1.0, 0.6, "yellow")]:
        _mug((x, y, H + 0.07), c, 0.08)
    box((0.7, 0.5, 0.06), (0.6, 0.0, H + 0.1), "pink", bevel=0.01)
    box((0.7, 0.05, 0.45), (0.6, 0.25, H + 0.3), "pink", bevel=0.01, rot=(-0.5, 0, 0))
    for (dx, dy, c) in [(-0.18, -0.1, "orange"), (0.05, 0.08, "pink"), (0.22, -0.1, "wood_light")]:
        ring(0.08, 0.04, (0.6 + dx, dy, H + 0.15), c, seg=12)
    cyl(0.25, 0.06, (-0.6, 0.0, H + 0.07), "black", verts=3, bevel=0.02)       # speakerphone
    ball(0.04, (-0.6, 0.0, H + 0.14), "led_green", seg=6)
    # Projector at the far end, and the pie chart.
    box((0.45, 0.4, 0.2), (2.1, 0.0, H + 0.17), "white", bevel=0.05)
    disc(0.1, 0.08, (2.1, -0.24, H + 0.17), "lamp", axis="y", verts=12)
    rod((-0.1, 0, H + 0.07), (-0.1, 0, H + 0.7), 0.025, "steel")
    with anim("spin_y_35_pie", (-0.1, 0, H + 1.05)):
        _pie((-0.1, 0, H + 1.05), 0.35, [(0.78, "red"), (0.14, "yellow"), (0.08, "teal")], thick=0.06)
    _papers((1.2, 0.1, H + 0.07), 4, 81, 0.2)
    marker("light_fun_1", (0, 0, 3.3))


@prop
def meeting_table_round():
    """Conference centre piece (1 tile): a round huddle table, three chairs, a pie-chart printout."""
    cyl(0.95, 0.1, (0, 0, 1.0), "wood_light", verts=28, bevel=0.04)
    cyl(0.12, 1.0, (0, 0, 0), "iron", verts=12)
    cyl(0.5, 0.06, (0, 0, 0), "iron", verts=16)
    for k in range(3):
        a = math.pi / 2 + k * 2.094
        _chair((math.cos(a) * 1.3, math.sin(a) * 1.3, 0), a + math.pi, ["red_dark", "black", "red"][k])
    box((0.42, 0.3, 0.01), (0.2, -0.2, 1.11), "paper", bevel=0, rot=(0, 0, 0.3))
    cyl(0.1, 0.01, (0.2, -0.2, 1.115), "red", verts=12)
    _mug((-0.35, 0.25, 1.1), "white", 0.08)
    box((0.5, 0.4, 0.08), (-0.2, -0.3, 1.14), "pink", bevel=0.01, rot=(0, 0, -0.4))
    ring(0.08, 0.04, (-0.2, -0.3, 1.2), "orange", seg=12)


@prop
def whiteboard():
    """Conference wall piece: a whiteboard of synergy: circles, arrows, a bar chart going up and
    the word SYNERGY underlined three times."""
    box((2.5, 0.08, 1.5), (0, 0.4, 1.75), "white", bevel=0.03)
    for z in (1.0, 2.5):
        box((2.6, 0.1, 0.06), (0, 0.4, z), "steel", bevel=0.01)
    for x in (-1.28, 1.28):
        box((0.06, 0.1, 1.56), (x, 0.4, 1.75), "steel", bevel=0.01)
    for x in (-1.1, 1.1):
        rod((x, 0.45, 0), (x, 0.42, 1.0), 0.04, "steel")
        cyl(0.2, 0.04, (x, 0.45, 0), "black", verts=10)
    box((2.0, 0.2, 0.05), (0, 0.3, 0.98), "steel", bevel=0.01)                 # marker tray
    for k, c in enumerate(["red", "blue", "black", "green"]):
        rod((-0.5 + k * 0.25, 0.28, 1.02), (-0.35 + k * 0.25, 0.28, 1.02), 0.025, c, verts=6)
    # The diagram.
    for (x, z, r, c) in [(-0.75, 2.05, 0.28, "red"), (-0.15, 1.75, 0.22, "blue"), (-0.7, 1.4, 0.2, "green")]:
        ring(r, 0.018, (x, 0.35, z), c, rot=(math.radians(90), 0, 0), seg=20)
    rod((-0.5, 0.35, 1.95), (-0.35, 0.35, 1.82), 0.015, "black", verts=4)
    rod((-0.5, 0.35, 1.48), (-0.33, 0.35, 1.65), 0.015, "black", verts=4)
    for k, h in enumerate([0.15, 0.3, 0.42, 0.62]):
        box((0.12, 0.02, h), (0.35 + k * 0.17, 0.35, 1.3 + h / 2), ["blue", "green", "orange", "red"][k], bevel=0)
    rod((0.3, 0.34, 1.35), (1.0, 0.34, 2.0), 0.015, "red", verts=4)
    text("SYNERGY", 0.17, (0.6, 0.34, 2.25), "red", depth=0.01)
    for k in range(3):
        box((0.85, 0.01, 0.015), (0.6, 0.34, 2.13 - k * 0.04), "red", bevel=0)


@prop
def projector_screen():
    """Conference wall piece: a pull-down screen showing this quarter's pie chart (100% meetings)."""
    box((2.6, 0.2, 0.18), (0, 0.45, 2.75), "white", bevel=0.05)
    box((2.4, 0.03, 1.6), (0, 0.4, 1.9), "cream", bevel=0.01)
    box((2.4, 0.06, 0.05), (0, 0.4, 1.09), "black", bevel=0.01)
    with anim("sway_x_3_4000_pull", (0, 0.4, 1.05)):
        rod((0, 0.4, 1.05), (0, 0.4, 0.8), 0.01, "black", verts=4)
        ball(0.04, (0, 0.4, 0.78), "red", seg=6)
    box((2.1, 0.01, 0.2), (0, 0.38, 2.45), "navy", bevel=0)
    text("Q3 TIME SPENT", 0.11, (0, 0.37, 2.45), "white", depth=0.005)
    _pie((-0.45, 0.37, 1.8), 0.45, [(0.93, "red"), (0.07, "yellow")], thick=0.01)
    box((0.12, 0.01, 0.12), (0.35, 0.37, 1.98), "red", bevel=0)
    text("MEETINGS", 0.08, (0.72, 0.37, 1.98), "black", depth=0.005)
    box((0.12, 0.01, 0.12), (0.35, 0.37, 1.72), "yellow", bevel=0)
    text("WORK", 0.08, (0.62, 0.37, 1.72), "black", depth=0.005)
    # A little side table with the projector.
    box((0.7, 0.5, 0.06), (0.9, -0.2, 0.75), "wood", bevel=0.02)
    for x in (0.62, 1.18):
        box((0.05, 0.4, 0.72), (x, -0.2, 0.36), "iron", bevel=0)
    box((0.4, 0.35, 0.18), (0.9, -0.2, 0.87), "white", bevel=0.04)
    disc(0.08, 0.06, (0.9, -0.4, 0.87), "lamp", axis="y", verts=12)


@prop
def credenza():
    """Conference low piece: a credenza with a coffee urn (steaming), cups and a box of donuts."""
    box((2.5, 0.8, 0.85), (0, 0, 0.43), "wood_dark", bevel=0.04)
    for x in (-0.62, 0.62):
        box((1.15, 0.04, 0.7), (x, -0.41, 0.45), "wood", bevel=0.02)
        box((0.18, 0.04, 0.05), (x + (0.4 if x < 0 else -0.4), -0.44, 0.5), "brass", bevel=0)
    box((2.55, 0.85, 0.06), (0, 0, 0.88), "cream", bevel=0.02)
    cyl(0.25, 0.6, (-0.8, 0.05, 0.91), "chrome", verts=16, bevel=0.03)
    cyl(0.27, 0.06, (-0.8, 0.05, 1.5), "black", verts=16)
    box((0.06, 0.14, 0.06), (-0.8, -0.25, 1.05), "black", bevel=0)
    for k in range(4):
        _mug((-0.25 + k * 0.2, -0.15, 0.91), ["white", "red", "teal", "white"][k], 0.07)
    box((0.7, 0.5, 0.1), (0.7, 0.05, 0.96), "pink", bevel=0.01)
    box((0.7, 0.05, 0.45), (0.7, 0.3, 1.17), "pink", bevel=0.01, rot=(-0.5, 0, 0))
    for (dx, dy, c) in [(-0.2, -0.05, "orange"), (0.0, 0.1, "pink"), (0.2, -0.05, "purple_light")]:
        ring(0.08, 0.04, (0.7 + dx, 0.05 + dy, 1.03), c, seg=12)
    marker("fx_steam_1", (-0.8, 0.05, 1.6))


@prop
def flip_chart():
    """Conference corner piece: a flip chart on an easel, KPIs going down; the top sheet flutters."""
    for (x, y) in [(-0.4, -0.2), (0.4, -0.2), (0.0, 0.4)]:
        rod((x, y, 0), (x * 0.5, y * 0.3 + 0.05, 2.1), 0.03, "wood_dark")
    box((1.0, 0.06, 1.2), (0, 0.0, 1.5), "white", bevel=0.01, rot=(0.12, 0, 0))
    with anim("sway_x_4_2400_page", (0, -0.04, 2.1)):
        box((0.98, 0.02, 0.5), (0, -0.05, 1.85), "paper", bevel=0, rot=(0.12, 0, 0))
    for k in range(4):
        z = 1.75 - k * 0.12
        x = -0.3 + k * 0.2
        rod((x, -0.08, z), (x + 0.2, -0.08 - 0.015, z - 0.12), 0.02, "red", verts=4)
    text("KPIs", 0.12, (0, -0.1, 2.0), "blue", depth=0.005, rot=(math.radians(90 - 7), 0, 0))
    box((1.05, 0.12, 0.05), (0, -0.1, 0.9), "wood_dark", bevel=0.01)


# --- Server Room -------------------------------------------------------------------------------

def _rack(x, y, h=2.6, seed=1, back=False):
    """One server rack at (x, y), front towards -Y (and +Y too when back)."""
    rnd = random.Random(seed)
    box((1.15, 1.05, h), (x, y, h / 2), "rack", bevel=0.05)
    box((1.2, 1.1, 0.1), (x, y, h - 0.02), "rack_light", bevel=0.03)
    for side in ([-1, 1] if back else [-1]):
        fy = y + side * 0.53
        n = int((h - 0.4) / 0.22)
        for k in range(n):
            z = 0.25 + k * 0.22
            box((1.0, 0.03, 0.17), (x, fy, z + 0.08), "rack_light", bevel=0.01)
            for j in range(rnd.randint(2, 4)):
                col = rnd.choice(["led_cyan", "led_cyan", "led_green", "led"])
                box((0.05, 0.03, 0.04), (x - 0.42 + j * 0.09, fy + side * 0.02, z + 0.08), col, bevel=0)
            for j in range(4):
                box((0.12, 0.02, 0.012), (x + 0.12 + j * 0.08, fy + side * 0.018, z + 0.08), "black", bevel=0)
        box((0.04, 0.04, h - 0.2), (x - 0.55, fy, h / 2), "steel", bevel=0)
        box((0.04, 0.04, h - 0.2), (x + 0.55, fy, h / 2), "steel", bevel=0)


@prop
def server_rack():
    """Server wall piece: two racks of blinking LEDs, a cable bundle up to the ceiling and a
    DO NOT UNPLUG sticker."""
    _rack(-0.62, 0, seed=3)
    _rack(0.62, 0, seed=4)
    for k, c in enumerate(["red", "blue", "yellow", "green"]):
        tube([(-0.2 + k * 0.12, 0.3, 2.6), (-0.15 + k * 0.1, 0.45, 2.85), (-0.1 + k * 0.1, 0.5, 3.2)], 0.035, c)
    box((0.5, 0.01, 0.2), (0.62, -0.545, 2.35), "yellow", bevel=0)
    text("DO NOT UNPLUG", 0.045, (0.62, -0.556, 2.35), "black", depth=0.004)
    with anim("sway_y_8_1900_cable", (1.25, -0.3, 2.4)):
        tube([(1.25, -0.3, 2.4), (1.32, -0.35, 1.7), (1.28, -0.42, 1.1)], 0.03, "orange")


@prop
def server_rack_double():
    """Server island: a free-standing rack row (LEDs both sides) under a cable tray, two fans
    spinning on top."""
    _rack(-0.6, 0, h=2.3, seed=5, back=True)
    _rack(0.6, 0, h=2.3, seed=6, back=True)
    for x in (-1.25, 1.25):
        box((0.08, 0.08, 2.9), (x, 0, 1.45), "steel", bevel=0)
    box((2.6, 0.5, 0.08), (0, 0, 2.9), "steel", bevel=0.01)
    for y in (-0.25, 0.25):
        box((2.6, 0.04, 0.14), (0, y, 2.95), "steel", bevel=0)
    for k, c in enumerate(["red", "blue", "yellow"]):
        tube([(-1.2, -0.12 + k * 0.1, 3.0), (0.0, -0.1 + k * 0.08, 3.02), (1.2, -0.12 + k * 0.1, 3.0)], 0.03, c)
    for x in (-0.6, 0.6):
        cyl(0.32, 0.08, (x, 0, 2.3), "rack_light", verts=16)
        with anim("spin_y_400_fan%d" % (0 if x < 0 else 1), (x, 0, 2.42)):
            for k in range(4):
                a = k * math.pi / 2
                box((0.26, 0.08, 0.02), (x + math.cos(a) * 0.14, math.sin(a) * 0.14, 2.42), "steel", bevel=0, rot=(0.3, 0, a))


@prop
def cooling_unit():
    """Server wall piece: a big air conditioner with a spinning fan, a thermometer in the red,
    a ribbon flapping in the draft and a cold mist."""
    box((1.7, 1.0, 2.3), (0, 0, 1.15), "beige", bevel=0.08)
    box((1.4, 0.06, 1.4), (0, -0.5, 1.35), "rack_light", bevel=0.03)
    disc(0.6, 0.05, (0, -0.52, 1.35), "black", axis="y", verts=24)
    with anim("spin_z_-420_fan", (0, -0.56, 1.35)):
        for k in range(5):
            a = k * 2 * math.pi / 5
            box((0.5, 0.03, 0.16), (math.cos(a) * 0.28, -0.56, 1.35 + math.sin(a) * 0.28), "steel", bevel=0.01,
                rot=(0.3, -a, 0))
        disc(0.1, 0.06, (0, -0.58, 1.35), "chrome", axis="y", verts=12)
    for k in range(5):
        box((1.3, 0.04, 0.03), (0, -0.56, 0.8 + k * 0.28), "steel", bevel=0)
    with anim("sway_x_25_700_ribbon", (0.5, -0.6, 1.95)):
        box((0.05, 0.02, 0.5), (0.5, -0.65, 1.72), "red", bevel=0, rot=(0.6, 0, 0))
    box((0.16, 0.06, 0.6), (0.65, -0.5, 0.5), "white", bevel=0.02)
    box((0.05, 0.08, 0.5), (0.65, -0.53, 0.5), "red", bevel=0)
    box((0.12, 0.01, 0.12), (-0.55, -0.53, 0.45), "led_green", bevel=0)
    marker("fx_steam_1", (0, -0.7, 1.0))


@prop
def cactus_sad():
    """Server corner piece: Kevin, a cactus that is somehow dying of thirst in a server room."""
    cyl(0.3, 0.42, (0, 0, 0), "terracotta", verts=14, r2=0.36)
    cyl(0.38, 0.08, (0, 0, 0.42), "terracotta", verts=14)
    cyl(0.33, 0.03, (0, 0, 0.47), "wood_dark", verts=14)
    with anim("sway_x_3_6000_cactus", (0, 0, 0.48)):
        ball(0.2, (0, 0, 0.9), "cactus", scale=(1, 1, 2.2), seg=14)
        ball(0.09, (0.22, 0, 0.95), "cactus", scale=(1, 1, 1.0), seg=10)
        ball(0.08, (0.28, 0, 0.78), "cactus", scale=(0.9, 0.9, 1.6), seg=10, rot=(0, 0.6, 0))
        ball(0.08, (-0.24, 0, 1.05), "plant_dead", scale=(1, 1, 1.4), seg=10, rot=(0, -0.9, 0))
        ball(0.07, (0, -0.05, 1.36), "pink", seg=10)
    box((0.35, 0.02, 0.18), (0, -0.39, 0.25), "yellow", bevel=0, rot=(math.radians(8), 0, 0))
    text("Kevin", 0.08, (0, -0.41, 0.25), "black", depth=0.01, rot=(math.radians(98), 0, 0))


@prop
def server_core():
    """Server centre piece (2x2 tiles): the mainframe. Tape drives with spinning reels, a console
    with three monitors and a sticky-note password, a spinning red beacon, a chair and cable
    spaghetti on the floor."""
    # Raised floor.
    box((6.0, 5.0, 0.08), (0, 0.3, 0.04), "rack_light", bevel=0.02)
    for x in range(-2, 3):
        box((0.03, 5.0, 0.01), (x * 1.2, 0.3, 0.085), "black", bevel=0)
    # Tape drives along the back.
    for k in range(4):
        x = -2.1 + k * 1.4
        box((1.3, 0.9, 2.6), (x, 1.9, 1.3), "beige", bevel=0.06)
        box((1.1, 0.04, 1.1), (x, 1.44, 1.8), "black", bevel=0.02)
        for j, zx in enumerate((-0.27, 0.27)):
            with anim("spin_z_%d_reel%d_%d" % (90 + k * 25 if j == 0 else -(90 + k * 25), k, j), (x + zx, 1.4, 1.95)):
                disc(0.23, 0.04, (x + zx, 1.4, 1.95), "rack", axis="y", verts=16)
                disc(0.08, 0.06, (x + zx, 1.39, 1.95), "chrome", axis="y", verts=10)
                for a in (0.0, 2.094, 4.19):
                    box((0.03, 0.02, 0.32), (x + zx, 1.38, 1.95), "chrome", bevel=0, rot=(0, a, 0))
        for j in range(5):
            box((0.06, 0.03, 0.06), (x - 0.4 + j * 0.2, 1.43, 0.9), ["led", "led_green", "led_cyan", "led", "led_green"][(j + k) % 5],
                bevel=0)
        box((0.9, 0.03, 0.2), (x, 1.44, 0.6), "rack_light", bevel=0)
    # The beacon.
    cyl(0.15, 0.1, (-0.7, 1.9, 2.6), "black", verts=12)
    with anim("spin_y_200_beacon", (-0.7, 1.9, 2.75)):
        cyl(0.13, 0.25, (-0.7, 1.9, 2.7), "led", verts=12)
        box((0.3, 0.04, 0.12), (-0.7, 1.82, 2.82), "chrome", bevel=0)
    # Console desk with three monitors.
    box((3.0, 1.0, 0.1), (0, -0.2, 1.0), "rack_light", bevel=0.04)
    box((3.0, 0.08, 0.9), (0, 0.25, 0.5), "rack", bevel=0.02)
    for k in (-1, 0, 1):
        a = -k * 0.35
        x = k * 0.9
        box((0.8, 0.08, 0.55), (x, 0.0, 1.5), "black", bevel=0.03, rot=(0, 0, a))
        box((0.7, 0.02, 0.45), (x - math.sin(a) * 0.05, -0.05, 1.5), "screen" if k != 0 else "led_cyan", bevel=0, rot=(0, 0, a))
        rod((x, 0.05, 1.05), (x, 0.05, 1.25), 0.03, "black")
    box((0.9, 0.3, 0.04), (0, -0.45, 1.07), "black", bevel=0.01)
    box((0.12, 0.012, 0.12), (1.25, -0.1, 1.5), "yellow", bevel=0, rot=(0, 0, -0.35))      # the password
    _mug((-1.1, -0.45, 1.05), "white", 0.08)
    _chair((0.0, -1.3, 0), math.pi / 2, "black")
    # Cable spaghetti.
    rnd = random.Random(91)
    for k in range(6):
        c = rnd.choice(["red", "blue", "yellow", "green", "orange"])
        pts = [(rnd.uniform(-2.5, 2.5), rnd.uniform(-2.0, -0.8), 0.1) for _ in range(4)]
        pts.append((rnd.uniform(-2.5, 2.5), 1.3, 0.1))
        tube(pts, 0.035, c)
    marker("light_magic_1", (0, -0.6, 2.6))


@prop
def ups_box():
    """Server low piece: battery backup cabinets with a charge display and a cable spool."""
    for k in range(2):
        x = -0.65 + k * 1.0
        box((0.9, 0.8, 1.0), (x, 0, 0.5), "rack", bevel=0.05)
        box((0.5, 0.02, 0.18), (x, -0.41, 0.75), "black", bevel=0)
        for j in range(4):
            box((0.09, 0.02, 0.12), (x - 0.18 + j * 0.12, -0.42, 0.75), "led_green" if j < 3 - k else "led", bevel=0)
        for j in range(3):
            box((0.7, 0.02, 0.03), (x, -0.41, 0.25 + j * 0.1), "rack_light", bevel=0)
    disc(0.4, 0.12, (1.05, -0.05, 0.4), "wood_light", axis="x", verts=16)
    disc(0.4, 0.12, (1.45, -0.05, 0.4), "wood_light", axis="x", verts=16)
    disc(0.28, 0.4, (1.25, -0.05, 0.4), "blue", axis="x", verts=16)


@prop
def cable_spool():
    """Server clutter: a cable drum on its side with a loose end."""
    disc(0.42, 0.1, (-0.25, 0, 0.42), "wood_light", axis="x", verts=16)
    disc(0.42, 0.1, (0.25, 0, 0.42), "wood_light", axis="x", verts=16)
    disc(0.3, 0.42, (0, 0, 0.42), "orange", axis="x", verts=16)
    tube([(0.0, -0.3, 0.42), (0.1, -0.6, 0.05), (0.5, -0.8, 0.04), (0.8, -0.6, 0.04)], 0.035, "orange")


@prop
def rack_fire():
    """A server rack on fire (placed by the game on a burning Server Room tile): flames, a
    charred base, smoke and embers, and a fire light."""
    cyl(1.0, 0.04, (0, 0, 0), "charcoal", verts=18, bevel=0.01)
    for (x, y, s, tag) in [(0, 0, 2.6, "a"), (-0.5, 0.25, 1.6, "b"), (0.5, -0.2, 1.8, "c"), (0.2, 0.5, 1.2, "d")]:
        flame((x, y, 0.4 * s / 2.6 + 0.6), s=s, tag=tag)
    marker("fx_smoke_1", (0, 0, 2.2))
    marker("fx_embers_1", (0, 0, 1.2))
    marker("light_fire_1", (0, 0, 1.6))


@prop
def body_bag():
    """Remains: a zipped body bag with a toe tag in the owner's colour ("faction")."""
    ball(0.5, (0, 0, 0.22), "bag", scale=(2.1, 0.95, 0.5), seg=18)
    ball(0.3, (-0.85, 0, 0.3), "bag", scale=(1.0, 1.25, 0.9), seg=14)            # head end
    box((1.8, 0.04, 0.03), (0.05, -0.05, 0.47), "steel", bevel=0)
    box((0.08, 0.06, 0.06), (0.95, -0.05, 0.45), "chrome", bevel=0.01)
    for x in (1.0, 1.1):
        ball(0.12, (x, 0.18 * (1 if x > 1.05 else -1), 0.2), "bag", scale=(0.8, 0.8, 1.1), seg=10)  # feet
    rod((1.12, 0.0, 0.3), (1.32, -0.08, 0.2), 0.008, "black", verts=4)
    box((0.22, 0.02, 0.14), (1.35, -0.1, 0.16), "faction", bevel=0, rot=(0.3, 0, 0.4))


@prop
def body_bag_hero():
    """Remains of an auditor: a white body bag with a golden zip, little wings poking out and a
    cracked halo lying on top."""
    ball(0.5, (0, 0, 0.22), "cloth_white", scale=(2.1, 0.95, 0.5), seg=18)
    ball(0.3, (-0.85, 0, 0.3), "cloth_white", scale=(1.0, 1.25, 0.9), seg=14)
    box((1.8, 0.04, 0.03), (0.05, -0.05, 0.47), "gold", bevel=0)
    for s in (-1, 1):
        ball(0.22, (-0.2, s * 0.5, 0.35), "white", scale=(1.3, 0.3, 0.8), seg=10, rot=(s * 0.5, 0, 0))
    torus_r, torus_t = 0.24, 0.035
    bpy.ops.mesh.primitive_torus_add(major_radius=torus_r, minor_radius=torus_t, location=(-0.9, 0.05, 0.62),
                                     rotation=(0.3, 0.2, 0), major_segments=20, minor_segments=8)
    halo = bpy.context.active_object
    _finish(halo, "gold", 0)
    box((0.06, 0.12, 0.12), (-0.66, 0.05, 0.66), "cloth_white", bevel=0)          # the crack


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _parts.clear()
    _groups.clear()
    _markers.clear()


# Plain palette colours are baked into vertex colours and share three materials, so a
# prop costs a handful of draw calls instead of one per colour. Emissive and special
# materials (recoloured or animated in the game) stay separate.
KEEP = set(EMISSIVE) | {"blanket", "faction", "gold"}


def _merged_name(name: str) -> str:
    if name in KEEP:
        return name
    _, rough, metal = PALETTE[name]
    return "metal" if metal > 0.2 else ("gloss" if rough < 0.5 else "paint")


def _merged_mat(name: str) -> bpy.types.Material:
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Roughness"].default_value = {"metal": 0.35, "gloss": 0.4, "paint": 0.8}[name]
    bsdf.inputs["Metallic"].default_value = 0.35 if name == "metal" else 0.0
    attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    m.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    _mats[name] = m
    return m


def _bake_colors(o) -> None:
    """Store the object's palette colour in a "Col" attribute and swap to a shared material."""
    src = o.data.materials[0].name
    # Raw sRGB values: the game flags these vertex colours as sRGB (previews look pale).
    col = (*(PALETTE[src][0] if src in PALETTE else EMISSIVE[src][0]), 1.0)
    attr = o.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in attr.data:
        d.color = col
    merged = _merged_name(src)
    if merged != src:
        o.data.materials[0] = _merged_mat(merged)


def _join(objs, name, pivot) -> bpy.types.Object:
    """Apply modifiers, join into one mesh named `name` with its origin at `pivot`."""
    for o in objs:
        if o.type == "MESH" and o.data.materials:
            _bake_colors(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = name
    o.data.name = name
    bpy.context.scene.cursor.location = pivot
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    return o


def build(name: str) -> list:
    """Run a prop function and join its parts. Returns the exported objects."""
    PROPS[name]()
    objs = []
    if _parts:
        objs.append(_join(list(_parts), "body", (0, 0, 0)))
    for (gname, parts, pivot) in _groups:
        if parts:
            objs.append(_join(parts, gname, pivot))
    return objs + _markers


def export(name: str, objs: list) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True,
                              export_vertex_color="ACTIVE")


def preview(name: str, objs: list) -> None:
    for o in objs:  # the exported colours are sRGB; Workbench expects linear
        if o.type == "MESH" and "Col" in o.data.color_attributes:
            for d in o.data.color_attributes["Col"].data:
                d.color = (*_lin(tuple(d.color)[:3]), 1.0)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "VERTEX"
    shading.show_cavity = True
    shading.show_object_outline = True
    shading.show_shadows = True
    scene.render.resolution_x = 640
    scene.render.resolution_y = 640
    scene.render.film_transparent = False
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.color = (0.2, 0.12, 0.11)
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for c in o.bound_box:
            v = o.matrix_world @ Vector(c)
            mins = Vector(map(min, mins, v))
            maxs = Vector(map(max, maxs, v))
    center = (mins + maxs) / 2
    size = max((maxs - mins).length, 1.0)
    bpy.ops.mesh.primitive_plane_add(size=size * 6, location=(0, 0, 0))  # preview-only floor
    floor = bpy.context.active_object
    fm = bpy.data.materials.new("preview_floor")
    fm.diffuse_color = (0.45, 0.3, 0.26, 1.0)
    floor.data.materials.append(fm)
    bpy.ops.object.camera_add(location=center + Vector((size * 0.55, -size * 1.3, size * 0.85)))
    cam = bpy.context.active_object
    direction = center - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50
    scene.camera = cam
    os.makedirs(PREVIEW, exist_ok=True)
    scene.render.filepath = os.path.join(PREVIEW, name + ".png")
    bpy.ops.render.render(write_still=True)


def main() -> None:
    names = [n for n in PROPS if not ONLY or n in ONLY]
    for n in names:
        reset()
        objs = build(n)
        export(n, objs)
        if DO_PREVIEW:
            preview(n, objs)
        tris = sum(len(o.data.loop_triangles) if o.type == "MESH" and not o.data.calc_loop_triangles() else 0
                   for o in objs)
        print("PROP", n, len(objs), "objects", tris, "tris")


main()
