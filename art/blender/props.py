"""Hell, Inc. room props, modelled procedurally in Blender.

  blender -b --factory-startup --python art/blender/props.py -- [--only NAME,...] [--preview]

Exports one glTF binary per prop to game/assets/models/<name>.glb and, with --preview,
renders art/work/props/<name>.png plus a contact sheet art/work/props/sheet.png.

Conventions (1 Blender unit = 1 game unit; a tile is 4x4, walls are 3 high, an imp is
about 2.6 tall):
  - the prop stands on z = 0, centred on the origin
  - its FRONT faces -Y in Blender, which is +Z in Godot (where users stand)
  - material names matter: "faction" is recoloured per owner, "glow" / "portal_glow" are
    emissive, "snack_window" dims when a vending machine is sold out.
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
    "gold": ((1.0, 0.76, 0.16), 0.3, 0.35),
    "gold_dark": ((0.78, 0.48, 0.05), 0.4, 0.35),
    "wood": ((0.55, 0.32, 0.16), 0.75, 0.0),
    "wood_dark": ((0.34, 0.19, 0.1), 0.8, 0.0),
    "wood_light": ((0.78, 0.55, 0.32), 0.7, 0.0),
    "iron": ((0.3, 0.3, 0.36), 0.5, 0.3),
    "steel": ((0.66, 0.68, 0.74), 0.4, 0.35),
    "brass": ((0.88, 0.66, 0.28), 0.35, 0.35),
    "red": ((0.82, 0.12, 0.1), 0.45, 0.0),
    "red_dark": ((0.5, 0.06, 0.06), 0.5, 0.0),
    "purple": ((0.42, 0.18, 0.62), 0.8, 0.0),
    "purple_light": ((0.65, 0.42, 0.85), 0.8, 0.0),
    "cloth_white": ((0.95, 0.92, 0.86), 0.9, 0.0),
    "teal": ((0.12, 0.62, 0.58), 0.55, 0.0),
    "cream": ((0.96, 0.9, 0.76), 0.7, 0.0),
    "black": ((0.06, 0.05, 0.06), 0.6, 0.0),
    "stone": ((0.42, 0.36, 0.38), 0.9, 0.0),
    "stone_dark": ((0.26, 0.22, 0.25), 0.9, 0.0),
    "paper": ((0.97, 0.95, 0.88), 0.9, 0.0),
    "bone": ((0.93, 0.88, 0.76), 0.6, 0.0),
    "green": ((0.22, 0.6, 0.3), 0.6, 0.0),
    "blue": ((0.18, 0.32, 0.72), 0.6, 0.0),
    "orange": ((1.0, 0.45, 0.08), 0.6, 0.0),
    "pink": ((1.0, 0.45, 0.65), 0.6, 0.0),
    "yellow": ((1.0, 0.82, 0.12), 0.6, 0.0),
    "faction": ((0.0, 1.0, 1.0), 0.4, 0.0),
    "pearl": ((0.86, 0.85, 0.9), 0.25, 0.0),
    "sky": ((0.56, 0.83, 1.0), 0.6, 0.0),
    "burlap": ((0.8, 0.66, 0.44), 0.95, 0.0),
    "leather": ((0.55, 0.3, 0.16), 0.55, 0.0),
}
EMISSIVE = {
    "glow": ((1.0, 0.45, 0.08), 6.0),
    "portal_glow": ((0.7, 0.3, 1.0), 5.0),
    "snack_window": ((0.75, 0.92, 1.0), 1.6),
    "lamp": ((1.0, 0.8, 0.45), 4.0),
    "screen": ((0.35, 0.95, 0.6), 2.0),
    "holy_glow": ((0.55, 0.8, 1.0), 0.9),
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

_parts: list = []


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
    """Cylinder (or cone/frustum with r2) standing on loc."""
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts,
                                            location=(loc[0], loc[1], loc[2] + h / 2), rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=h, vertices=verts,
                                        location=(loc[0], loc[1], loc[2] + h / 2), rotation=rot)
    return _finish(bpy.context.active_object, material, bevel)


def ball(r, loc, material, scale=(1, 1, 1), seg=16):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, 0)


def ring(r, thick, loc, material, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=loc, rotation=rot,
                                     major_segments=24, minor_segments=10)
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
    o = cyl(r, 0.06, loc, "gold", verts=16, bevel=0.015, rot=(tilt, 0, spin))
    return o


# --- props -------------------------------------------------------------------------

PROPS = {}


def prop(fn):
    PROPS[fn.__name__] = fn
    return fn


def _heap(radius: float, height: float, coins: int, seed: int, stacks: list) -> None:
    """A heap built from coins: a low gold mound fully shingled with tilted coins."""
    rnd = random.Random(seed)
    mr, mh = radius * 0.92, height * 0.92          # mound ellipsoid radii
    cz = height * 0.9 - mh                         # centre below ground, top at 0.9 * height
    ball(mr, (0, 0, cz), "gold", scale=(1, 1, mh / mr))

    def surface(d: float) -> float:
        return cz + mh * math.sqrt(max(0.0, 1 - (d / mr) ** 2))

    for i in range(coins):
        a = rnd.random() * math.tau
        d = math.sqrt(rnd.random()) * mr * 0.97
        z = max(0.0, surface(d))
        # Tilt each coin to follow the slope of the mound.
        slope = math.atan2(mh * (d / mr), mr * math.sqrt(max(0.05, 1 - (d / mr) ** 2))) if d > 0 else 0
        tilt = slope + rnd.uniform(-0.2, 0.2)
        cyl(0.2, 0.06, (math.cos(a) * d, math.sin(a) * d, z - 0.03), "gold", verts=14, bevel=0.015,
            rot=(-tilt * math.sin(a), tilt * math.cos(a), rnd.random() * 6))
    for (x, y, n) in stacks:
        for i in range(n):
            cyl(0.2, 0.065, (x + rnd.uniform(-0.02, 0.02), y + rnd.uniform(-0.02, 0.02), i * 0.07), "gold",
                verts=14, bevel=0.015)
    for i in range(6):  # loose coins around the base
        a = rnd.random() * math.tau
        d = radius + rnd.uniform(0.05, 0.35)
        cyl(0.2, 0.06, (math.cos(a) * d, math.sin(a) * d, 0), "gold", verts=14, bevel=0.015)


@prop
def coins_small():
    _heap(0.8, 0.55, 45, 1, [(0.85, -0.5, 5)])


@prop
def coins_large():
    _heap(1.35, 1.0, 120, 2, [(1.3, -0.8, 8), (-1.35, -0.55, 6), (1.0, 1.0, 10)])
    ball(0.13, (0.2, -0.35, 1.0), "red", scale=(1, 1, 0.8))  # a ruby on top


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
    ball(0.12, (0.25, -0.25, 1.05), "red", scale=(1, 1, 0.8))  # a ruby


@prop
def bed():
    # A cosy cot: frame, mattress, pillow, purple blanket, horned headboard.
    for x in (-1.3, 1.3):
        for y in (-0.6, 0.6):
            box((0.14, 0.14, 0.5), (x, y, 0.25), "wood_dark", bevel=0.03)
    box((2.75, 1.35, 0.18), (0, 0, 0.5), "wood", bevel=0.05)
    box((2.6, 1.2, 0.26), (0, 0, 0.7), "cloth_white", bevel=0.1)
    box((1.8, 1.28, 0.12), (0.35, 0, 0.86), "purple", bevel=0.05)
    box((0.3, 1.3, 0.2), (-0.55, 0, 0.9), "purple_light", bevel=0.06)
    box((0.55, 0.9, 0.24), (-1.0, 0, 0.95), "cloth_white", bevel=0.11)
    box((0.16, 1.4, 1.0), (-1.38, 0, 1.0), "wood_dark", bevel=0.06)
    for y in (-0.55, 0.55):
        cyl(0.09, 0.32, (-1.38, y, 1.48), "bone", verts=10, bevel=0, r2=0.01)


@prop
def nightstand():
    box((0.7, 0.6, 0.7), (0, 0, 0.35), "wood", bevel=0.05)
    box((0.5, 0.04, 0.22), (0, -0.31, 0.42), "wood_light", bevel=0.02)
    cyl(0.12, 0.45, (0, 0, 0.7), "brass", verts=12)
    cyl(0.3, 0.32, (0, 0, 1.1), "lamp", verts=16, r2=0.16, bevel=0)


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
    box((0.34, 0.06, 0.9), (0.55, -d / 2 - 0.01, 1.85), "black", bevel=0.03)
    for i in range(3):
        box((0.08, 0.05, 0.08), (0.55, -d / 2 - 0.04, 1.6 + i * 0.22), "screen", bevel=0)
    box((1.0, 0.08, 0.32), (-0.17, -d / 2 - 0.02, 0.32), "black", bevel=0.03)
    for x in (-0.55, 0.55):
        cyl(0.14, 0.45, (x * 0.9, 0, h - 0.05), "red_dark", verts=10, r2=0.01, bevel=0,
            rot=(0, math.radians(18 if x > 0 else -18), 0))
    text("SNACKS", 0.26, (-0.17, -d / 2 - 0.04, h - 0.32), "yellow")


@prop
def table_round():
    cyl(0.95, 0.12, (0, 0, 1.0), "wood_light", verts=24, bevel=0.04)
    cyl(0.12, 1.0, (0, 0, 0), "iron", verts=12)
    cyl(0.5, 0.06, (0, 0, 0), "iron", verts=16)
    cyl(0.16, 0.22, (0.3, -0.2, 1.12), "cream", verts=12, r2=0.13)  # coffee mug
    cyl(0.12, 0.06, (0.3, -0.2, 1.33), "wood_dark", verts=12)
    box((0.45, 0.32, 0.05), (-0.3, 0.2, 1.15), "paper", bevel=0.01, rot=(0, 0, 0.4))
    for a in (0.4, 0.4 + math.pi):
        x, y = math.cos(a) * 1.25, math.sin(a) * 1.25
        cyl(0.38, 0.1, (x, y, 0.6), "red", verts=16)
        cyl(0.07, 0.6, (x, y, 0), "iron", verts=8)


@prop
def coffee_machine():
    box((1.6, 0.9, 1.0), (0, 0, 0.5), "wood_dark", bevel=0.05)  # counter
    box((0.8, 0.6, 0.95), (-0.25, 0.05, 1.47), "steel", bevel=0.08)
    box((0.5, 0.05, 0.3), (-0.25, -0.26, 1.6), "screen", bevel=0.02)
    cyl(0.12, 0.2, (-0.25, -0.15, 1.0), "cream", verts=12)
    cyl(0.25, 0.55, (0.5, 0.05, 1.0), "teal", verts=16, bevel=0.04)  # water cooler jug
    ball(0.25, (0.5, 0.05, 1.55), "snack_window", scale=(1, 1, 0.8))


@prop
def bookshelf():
    w, d, h = 2.4, 0.75, 3.0
    box((w, d, 0.12), (0, 0, 0.06), "wood_dark", bevel=0.03)
    box((w, d, 0.12), (0, 0, h - 0.06), "wood_dark", bevel=0.03)
    for x in (-w / 2 + 0.06, w / 2 - 0.06):
        box((0.12, d, h), (x, 0, h / 2), "wood_dark", bevel=0.03)
    box((w, 0.06, h), (0, d / 2 - 0.03, h / 2), "wood", bevel=0)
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
            bw = rnd.uniform(0.12, 0.2)
            bh = rnd.uniform(0.55, 0.8)
            tilt = rnd.uniform(-0.12, 0.12) if rnd.random() < 0.25 else 0
            box((bw, d - 0.2, bh), (x + bw / 2, -0.03, z + 0.04 + bh / 2), rnd.choice(BOOK_COLORS), bevel=0.02,
                rot=(0, tilt, 0))
            x += bw + 0.025
    for i in range(4):  # stack of HR forms on top
        box((0.55, 0.42, 0.05), (0.6, -0.05, h + 0.03 + i * 0.055), "paper", bevel=0.01, rot=(0, 0, i * 0.08))


@prop
def desk():
    box((2.2, 1.1, 0.12), (0, 0, 1.0), "wood", bevel=0.04)
    for x in (-0.95, 0.95):
        box((0.3, 1.0, 1.0), (x, 0, 0.5), "wood_dark", bevel=0.04)
    for i in range(6):
        box((0.5, 0.38, 0.05), (-0.5, 0.1, 1.09 + i * 0.05), "paper", bevel=0.01, rot=(0, 0, i * 0.1 - 0.2))
    cyl(0.18, 0.06, (0.6, 0.25, 1.06), "brass", verts=12)
    cyl(0.04, 0.55, (0.6, 0.25, 1.06), "brass", verts=8)
    cyl(0.28, 0.25, (0.6, 0.12, 1.55), "green", verts=14, r2=0.1, rot=(math.radians(20), 0, 0))
    ball(0.1, (0.6, 0.08, 1.5), "lamp")
    cyl(0.05, 0.4, (0.1, -0.2, 1.06), "red", verts=8, rot=(0, math.radians(80), 0.3))  # quill-ish pen
    box((0.55, 0.05, 0.35), (0, -0.56, 0.7), "brass", bevel=0.02)
    text("HR", 0.2, (0, -0.59, 0.7), "black")


@prop
def filing_cabinet():
    box((0.85, 0.8, 1.9), (0, 0, 0.95), "steel", bevel=0.05)
    for i in range(3):
        z = 0.35 + i * 0.6
        box((0.75, 0.05, 0.5), (0, -0.41, z), "iron", bevel=0.03)
        box((0.25, 0.05, 0.06), (0, -0.45, z + 0.12), "brass", bevel=0.01)
        box((0.22, 0.03, 0.12), (0, -0.44, z - 0.06), "paper", bevel=0.005)


@prop
def workbench():
    box((2.7, 1.25, 0.18), (0, 0, 1.05), "wood_light", bevel=0.05)
    for x in (-1.15, 1.15):
        for y in (-0.48, 0.48):
            box((0.16, 0.16, 1.0), (x, y, 0.5), "wood_dark", bevel=0.03)
    box((2.4, 1.0, 0.1), (0, 0, 0.3), "wood", bevel=0.03)
    # Vise on the left end.
    box((0.35, 0.4, 0.3), (-1.1, -0.35, 1.28), "iron", bevel=0.04)
    cyl(0.04, 0.4, (-1.1, -0.58, 1.3), "steel", verts=8, rot=(math.radians(90), 0, 0))
    # Hammer and wrench lying on top.
    box((0.12, 0.6, 0.08), (0.2, -0.2, 1.18), "wood", bevel=0.02, rot=(0, 0, 0.5))
    box((0.3, 0.12, 0.14), (0.02, -0.45, 1.22), "iron", bevel=0.03, rot=(0, 0, 0.5))
    box((0.7, 0.09, 0.05), (0.8, 0.15, 1.17), "red", bevel=0.02, rot=(0, 0, -0.3))
    for i, (x, y, r) in enumerate([(0.75, -0.35, 0.22), (1.05, -0.2, 0.15)]):
        ring(r, 0.05, (x, y, 1.17), "brass")
    # Crate underneath.
    box((0.7, 0.7, 0.55), (0.5, 0, 0.62), "wood", bevel=0.04)


@prop
def anvil():
    box((0.8, 0.6, 0.35), (0, 0, 0.175), "stone_dark", bevel=0.05)  # stump base
    box((0.35, 0.3, 0.45), (0, 0, 0.55), "iron", bevel=0.04)
    box((1.0, 0.42, 0.25), (0.05, 0, 0.88), "iron", bevel=0.05)
    cyl(0.2, 0.55, (0.8, 0, 0.88), "iron", verts=14, r2=0.02, bevel=0, rot=(0, math.radians(90), 0))
    box((0.12, 0.5, 0.08), (-0.1, -0.15, 1.05), "wood", bevel=0.02, rot=(0, 0, 0.6))
    box((0.28, 0.14, 0.14), (-0.28, -0.34, 1.07), "steel", bevel=0.03, rot=(0, 0, 0.6))


@prop
def crates():
    box((1.0, 1.0, 1.0), (-0.3, 0, 0.5), "wood", bevel=0.05)
    box((0.8, 0.8, 0.8), (0.55, 0.1, 0.4), "wood_light", bevel=0.05)
    box((0.7, 0.7, 0.7), (-0.25, 0.05, 1.35), "wood_light", bevel=0.05, rot=(0, 0, 0.3))
    for (x, z, s) in [(-0.3, 0.5, 1.0), (0.55, 0.4, 0.8)]:
        box((s * 1.02, 0.06, 0.1), (x, -s / 2 - 0.01 + (0.1 if x > 0 else 0), z), "wood_dark", bevel=0.01)
    ring(0.25, 0.07, (0.55, -0.32, 0.85), "brass", rot=(math.radians(90), 0, 0))


@prop
def heart():
    # The Branch Furnace: a chunky cast-iron furnace with a glowing grate.
    cyl(1.2, 0.35, (0, 0, 0), "stone_dark", verts=24, bevel=0.06)
    cyl(1.0, 2.0, (0, 0, 0.35), "iron", verts=24, bevel=0.08, r2=0.85)
    ball(0.9, (0, 0, 2.35), "iron", scale=(1, 1, 0.6))
    for i in range(5):
        box((0.08, 0.1, 0.8), (-0.32 + i * 0.16, -0.92, 1.05), "iron", bevel=0.02)
    box((0.85, 0.08, 0.9), (0, -0.86, 1.05), "glow", bevel=0.04)
    cyl(0.22, 1.2, (0.45, 0.25, 2.4), "iron", verts=14, bevel=0.04)
    cyl(0.3, 0.15, (0.45, 0.25, 3.55), "iron", verts=14, bevel=0.04)
    for x in (-0.55, 0.55):
        cyl(0.18, 0.7, (x, -0.1, 2.6), "bone", verts=12, r2=0.02, bevel=0,
            rot=(0, math.radians(-25 if x < 0 else 25), 0))
    # Corporate logo plaque: recoloured per faction in the game.
    cyl(0.38, 0.08, (0, -0.82, 1.95), "brass", verts=24, rot=(math.radians(90), 0, 0))
    cyl(0.28, 0.06, (0, -0.88, 1.95), "faction", verts=24, rot=(math.radians(90), 0, 0))
    for a in range(6):
        ang = a * math.tau / 6
        ball(0.06, (math.cos(ang) * 0.95, -0.25 + math.sin(ang) * 0.0, 0.5 + a * 0.3), "brass")


@prop
def portal():
    # A stone archway full of swirling purple energy, with a NOW HIRING sign.
    rnd = random.Random(7)
    n = 9
    for i in range(n + 1):
        a = math.pi * i / n
        x, z = math.cos(a) * 1.6, math.sin(a) * 1.6 + 1.6
        box((0.55, 0.7, 0.55), (x, 0, z), rnd.choice(["stone", "stone_dark"]), bevel=0.07,
            rot=(0, -a + math.pi / 2, 0))
    for x in (-1.6, 1.6):
        for k in range(3):
            box((0.6, 0.72, 0.55), (x, 0, 0.3 + k * 0.55), rnd.choice(["stone", "stone_dark"]), bevel=0.07)
    bpy.ops.mesh.primitive_circle_add(vertices=32, radius=1.35, location=(0, 0, 1.6), rotation=(math.radians(90), 0, 0),
                                      fill_type="TRIFAN")
    o = bpy.context.active_object
    o.scale = (1, 1, 1)
    _finish(o, "portal_glow", 0)
    box((2.7, 0.05, 1.6), (0, 0, 0.8), "portal_glow", bevel=0)
    # Hiring sign hanging from the keystone.
    box((1.4, 0.08, 0.45), (0, -0.4, 2.55), "wood", bevel=0.03)
    text("NOW HIRING", 0.17, (0, -0.45, 2.55), "yellow")
    for x in (-0.5, 0.5):
        cyl(0.015, 0.35, (x, -0.4, 2.77), "iron", verts=6, bevel=0)
    box((1.6, 1.2, 0.08), (0, 0, 0.04), "stone_dark", bevel=0.03)


@prop
def training_dummy():
    # A burlap practice dummy dressed up as a hero: halo, tie and a target on the chest.
    cyl(0.55, 0.18, (0, 0, 0), "wood_dark", verts=16, bevel=0.04)
    cyl(0.09, 1.9, (0, 0, 0.18), "wood", verts=10, bevel=0.02)
    cyl(0.42, 1.0, (0, 0, 0.75), "burlap", verts=16, bevel=0.08, r2=0.36)
    ball(0.36, (0, 0, 2.08), "burlap")
    box((1.5, 0.14, 0.14), (0, 0, 1.55), "wood", bevel=0.03)
    for x in (-0.78, 0.78):
        ball(0.15, (x, 0, 1.55), "burlap")
    ring(0.3, 0.05, (0, 0, 2.62), "gold")
    box((0.12, 0.05, 0.5), (0, -0.39, 1.35), "sky", bevel=0.02)
    for r, m in ((0.28, "red"), (0.19, "cloth_white"), (0.1, "red")):
        cyl(r, 0.03, (0, -0.38 - (0.3 - r) * 0.05, 1.05), m, verts=20, bevel=0, rot=(math.radians(90), 0, 0))
    # Painted-on cross eyes.
    for x in (-0.12, 0.12):
        box((0.12, 0.03, 0.03), (x, -0.34, 2.15), "black", bevel=0, rot=(0, math.radians(45), 0))
        box((0.12, 0.03, 0.03), (x, -0.34, 2.15), "black", bevel=0, rot=(0, math.radians(-45), 0))


@prop
def punching_bag():
    # An iron frame with a heavy red bag on a chain.
    box((1.2, 1.0, 0.12), (0, 0, 0.06), "iron", bevel=0.03)
    box((0.14, 0.14, 2.9), (-0.5, 0.35, 1.5), "iron", bevel=0.03)
    box((0.9, 0.14, 0.14), (-0.1, 0.35, 2.9), "iron", bevel=0.03)
    for k in range(2):
        ring(0.06, 0.02, (0.2, 0.35, 2.78 - k * 0.1), "steel", rot=(0, math.radians(90 * (k % 2)), 0))
    # A fat, slightly tapered leather bag with red bands, hanging from straps.
    cyl(0.44, 1.5, (0.2, 0.35, 0.8), "leather", verts=20, bevel=0.14, r2=0.4)
    for z in (0.9, 2.1):
        cyl(0.455 if z < 1.5 else 0.415, 0.12, (0.2, 0.35, z), "red", verts=20, bevel=0.03)
    for a in range(3):
        ang = a * math.tau / 3
        box((0.05, 0.05, 0.42), (0.2 + math.cos(ang) * 0.16, 0.35 + math.sin(ang) * 0.16, 2.45), "black", bevel=0,
            rot=(math.sin(ang) * 0.5, -math.cos(ang) * 0.5, 0))
    # A pair of boxing gloves on the floor.
    for x in (-0.25, 0.1):
        ball(0.17, (x, -0.3, 0.27), "red", scale=(1, 1.2, 0.9))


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

def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _parts.clear()


def export(name: str) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in _parts:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True)


def preview(name: str) -> None:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "MATERIAL"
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
    for o in _parts:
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
    bpy.ops.object.camera_add(location=center + Vector((size * 0.85, -size * 1.25, size * 0.75)))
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
        PROPS[n]()
        export(n)
        if DO_PREVIEW:
            preview(n)
        print("PROP", n, len(_parts), "parts")


main()
