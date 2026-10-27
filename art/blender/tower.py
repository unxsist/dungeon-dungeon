"""Hell, Inc.'s headquarters tower for the career map (src/campaign/tower_view.gd), modelled
procedurally.

  blender -b --factory-startup --python art/blender/tower.py -- [--only NAME,...] [--preview]

Exports game/assets/models/tower_*.glb and, with --preview, renders art/work/tower/<name>.png.

The tower is a cutaway: every floor is open at the front like a doll's house. One model per
floor theme (tower_floor_<theme>: limbo, sloth, gluttony, lust, heresy, envy, wrath, lava, greed,
pride, fraud, frozen, and office as the fallback); the game stacks one per campaign mission on
tower_lobby and caps the stack with tower_penthouse (the Executive Suite and the crown).
tower_car is the elevator car, tower_tape the "under renovation" dressing of a locked floor,
tower_plaque the grade plaque of a completed one, tower_skyline the distant silhouettes.

Same conventions as props.py / landmarks.py (1 unit = 1 game unit, the imp is 2.6 tall, FRONT
faces -Y = +Z in Godot), with this floor frame:
  - the room's floor is z = 0, its ceiling z = ROOM_H; the floor slab under it is z in [-SLAB, 0]
    and the next floor stands at z = FLOOR_H;
  - the room spans x in [-ROOM_W, ROOM_W] and y in [0 (the cut, facing the camera), ROOM_D];
  - the elevator shaft is the column x in [SHAFT_X0, SHAFT_X1] on the left (no slabs: the car
    rides through it), its car centred on x = CAR_X.
Plain colours are baked into vertex colours on three shared materials (paint, gloss, metal), as
in props.py, so a whole floor is one mesh with a handful of surfaces. Prop GLBs from
game/assets/models/ are imported and baked into the floors where they fit (`put()`).
Parts created inside `with group(name, pivot):` become separate nodes the game moves (the car's
Gate and Needle, flames); empties `light_<kind>_<n>` mark the floor's lamps.
"""
import math
import os
import random
import sys
from contextlib import contextmanager

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "assets", "models")
PREVIEW = os.path.join(ROOT, "art", "work", "tower")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
if "--only" in argv:
    ONLY = set(argv[argv.index("--only") + 1].split(","))
DO_PREVIEW = "--preview" in argv

# --- the frame (keep in step with TowerView) ---------------------------------------------

ROOM_W = 8.5           # half width of a room
ROOM_D = 7.0           # depth of a room
ROOM_H = 5.2           # floor to ceiling
SLAB = 0.9             # the floor slab (its front face is the floor's name band)
FLOOR_H = ROOM_H + SLAB
WALL = 0.6
SHAFT_X1 = -ROOM_W - 0.6
SHAFT_X0 = SHAFT_X1 - 5.4
CAR_X = (SHAFT_X0 + SHAFT_X1) / 2
LEFT = SHAFT_X0 - 0.8  # the tower's outer faces
RIGHT = ROOM_W + 0.8
BACK = ROOM_D + WALL
MID_X = (LEFT + RIGHT) / 2
# The theme layouts are written for a 20 x 8 design room (DW, DD): positions (not sizes) map
# onto the real room, so furniture keeps its size (see _p() and _a()).
DW = 10.0
DD = 8.0

# --- palette (sRGB as picked by eye; baked raw into vertex colours) -----------------------

PALETTE = {
    # structure
    "basalt": ((0.16, 0.11, 0.12), 0.85, 0.0),
    "basalt_light": ((0.27, 0.19, 0.19), 0.85, 0.0),
    "basalt_red": ((0.36, 0.13, 0.12), 0.8, 0.0),
    "shaft_brick": ((0.3, 0.15, 0.13), 0.9, 0.0),
    "brass": ((0.88, 0.66, 0.28), 0.35, 0.35),
    "gold": ((1.0, 0.76, 0.16), 0.3, 0.35),
    "iron": ((0.3, 0.3, 0.36), 0.5, 0.3),
    "iron_dark": ((0.17, 0.15, 0.2), 0.55, 0.25),
    "steel": ((0.66, 0.68, 0.74), 0.4, 0.35),
    "chrome": ((0.82, 0.84, 0.9), 0.25, 0.4),
    "rock": ((0.22, 0.14, 0.14), 0.95, 0.0),
    "rock_dark": ((0.13, 0.08, 0.09), 0.95, 0.0),
    # furniture
    "wood": ((0.55, 0.32, 0.16), 0.75, 0.0),
    "wood_dark": ((0.34, 0.19, 0.1), 0.8, 0.0),
    "wood_light": ((0.78, 0.55, 0.32), 0.7, 0.0),
    "mahogany": ((0.42, 0.13, 0.08), 0.45, 0.0),
    "red": ((0.82, 0.12, 0.1), 0.45, 0.0),
    "red_dark": ((0.5, 0.06, 0.06), 0.5, 0.0),
    "cream": ((0.96, 0.9, 0.76), 0.7, 0.0),
    "white": ((0.94, 0.94, 0.92), 0.5, 0.0),
    "paper": ((0.97, 0.95, 0.88), 0.9, 0.0),
    "black": ((0.06, 0.05, 0.06), 0.6, 0.0),
    "beige": ((0.86, 0.82, 0.7), 0.7, 0.0),
    "grey": ((0.55, 0.55, 0.58), 0.8, 0.0),
    "grey_light": ((0.72, 0.72, 0.74), 0.8, 0.0),
    "grey_dark": ((0.33, 0.33, 0.37), 0.8, 0.0),
    "fabric_grey": ((0.5, 0.52, 0.6), 0.95, 0.0),
    "teal": ((0.12, 0.62, 0.58), 0.55, 0.0),
    "blue": ((0.18, 0.32, 0.72), 0.6, 0.0),
    "navy": ((0.1, 0.14, 0.32), 0.7, 0.0),
    "green": ((0.22, 0.6, 0.3), 0.6, 0.0),
    "green_dark": ((0.1, 0.36, 0.2), 0.6, 0.0),
    "lime": ((0.58, 0.8, 0.26), 0.6, 0.0),
    "yellow": ((1.0, 0.82, 0.12), 0.6, 0.0),
    "orange": ((1.0, 0.45, 0.08), 0.6, 0.0),
    "mustard": ((0.86, 0.62, 0.16), 0.7, 0.0),
    "pink": ((1.0, 0.45, 0.65), 0.6, 0.0),
    "pink_light": ((1.0, 0.76, 0.86), 0.6, 0.0),
    "rose": ((0.78, 0.2, 0.36), 0.6, 0.0),
    "velvet": ((0.55, 0.05, 0.14), 0.9, 0.0),
    "purple": ((0.42, 0.18, 0.62), 0.8, 0.0),
    "purple_dark": ((0.24, 0.1, 0.38), 0.85, 0.0),
    "plum": ((0.38, 0.15, 0.32), 0.7, 0.0),
    "mauve": ((0.56, 0.38, 0.55), 0.95, 0.0),
    "stone": ((0.42, 0.36, 0.38), 0.9, 0.0),
    "stone_light": ((0.62, 0.56, 0.56), 0.85, 0.0),
    "stone_dark": ((0.26, 0.22, 0.25), 0.9, 0.0),
    "marble": ((0.88, 0.84, 0.82), 0.35, 0.0),
    "leather": ((0.6, 0.22, 0.12), 0.6, 0.0),
    "leather_red": ((0.62, 0.08, 0.07), 0.4, 0.0),
    "cardboard": ((0.74, 0.56, 0.36), 0.9, 0.0),
    "plant": ((0.44, 0.58, 0.18), 0.7, 0.0),
    "terracotta": ((0.8, 0.4, 0.22), 0.85, 0.0),
    "snow": ((0.95, 0.97, 1.0), 0.6, 0.0),
    "ice": ((0.66, 0.86, 0.97), 0.3, 0.0),
    "ice_deep": ((0.42, 0.66, 0.86), 0.3, 0.0),
    "mirror": ((0.78, 0.88, 0.95), 0.2, 0.0),
    "hazard": ((1.0, 0.78, 0.1), 0.6, 0.0),
    "sheet": ((0.85, 0.88, 0.9), 0.4, 0.0),
    "faction": ((0.82, 0.12, 0.1), 0.45, 0.0),
    # walls and floors per theme
    "limbo_wall": ((0.7, 0.69, 0.74), 0.9, 0.0),
    "limbo_low": ((0.52, 0.51, 0.57), 0.9, 0.0),
    "limbo_floor": ((0.6, 0.57, 0.52), 0.95, 0.0),
    "sloth_wall": ((0.46, 0.27, 0.45), 0.9, 0.0),
    "sloth_low": ((0.32, 0.17, 0.33), 0.9, 0.0),
    "sloth_floor": ((0.6, 0.42, 0.55), 0.95, 0.0),
    "glut_wall": ((0.98, 0.86, 0.56), 0.8, 0.0),
    "glut_low": ((0.8, 0.22, 0.14), 0.8, 0.0),
    "glut_floor": ((0.93, 0.9, 0.82), 0.6, 0.0),
    "lust_wall": ((0.8, 0.3, 0.45), 0.85, 0.0),
    "lust_low": ((0.52, 0.09, 0.2), 0.85, 0.0),
    "lust_floor": ((0.6, 0.06, 0.14), 0.95, 0.0),
    "heresy_wall": ((0.47, 0.41, 0.4), 0.95, 0.0),
    "heresy_low": ((0.32, 0.27, 0.27), 0.95, 0.0),
    "heresy_floor": ((0.36, 0.31, 0.3), 0.95, 0.0),
    "envy_wall": ((0.5, 0.66, 0.38), 0.85, 0.0),
    "envy_low": ((0.24, 0.42, 0.24), 0.85, 0.0),
    "envy_floor": ((0.2, 0.33, 0.22), 0.95, 0.0),
    "wrath_wall": ((0.55, 0.16, 0.12), 0.9, 0.0),
    "wrath_low": ((0.3, 0.08, 0.07), 0.9, 0.0),
    "wrath_floor": ((0.16, 0.13, 0.14), 0.95, 0.0),
    "lava_wall": ((0.3, 0.2, 0.19), 0.95, 0.0),
    "lava_low": ((0.2, 0.13, 0.13), 0.95, 0.0),
    "lava_floor": ((0.24, 0.17, 0.16), 0.95, 0.0),
    "greed_wall": ((0.14, 0.3, 0.22), 0.7, 0.0),
    "greed_low": ((0.42, 0.13, 0.08), 0.45, 0.0),
    "greed_floor": ((0.9, 0.86, 0.8), 0.35, 0.0),
    "pride_wall": ((0.4, 0.2, 0.55), 0.8, 0.0),
    "pride_low": ((0.25, 0.1, 0.36), 0.8, 0.0),
    "pride_floor": ((0.86, 0.82, 0.8), 0.35, 0.0),
    "fraud_wall": ((0.34, 0.42, 0.44), 0.9, 0.0),
    "fraud_low": ((0.2, 0.26, 0.28), 0.9, 0.0),
    "fraud_floor": ((0.3, 0.3, 0.3), 0.95, 0.0),
    "frozen_wall": ((0.66, 0.82, 0.93), 0.6, 0.0),
    "frozen_low": ((0.44, 0.62, 0.8), 0.6, 0.0),
    "frozen_floor": ((0.86, 0.93, 0.98), 0.5, 0.0),
    "office_wall": ((0.9, 0.82, 0.66), 0.85, 0.0),
    "office_low": ((0.55, 0.32, 0.2), 0.8, 0.0),
    "office_floor": ((0.5, 0.18, 0.16), 0.95, 0.0),
    "exec_wall": ((0.36, 0.08, 0.08), 0.6, 0.0),
    "exec_low": ((0.2, 0.06, 0.05), 0.5, 0.0),
    "exec_floor": ((0.1, 0.07, 0.08), 0.3, 0.0),
    "lobby_wall": ((0.62, 0.22, 0.16), 0.7, 0.0),
}
EMISSIVE = {
    "lamp": ((1.0, 0.8, 0.45), 4.0),
    "window": ((1.0, 0.58, 0.24), 0.45),
    "screen": ((0.35, 0.95, 0.6), 2.0),
    "screen_blue": ((0.45, 0.65, 1.0), 2.0),
    "led": ((1.0, 0.25, 0.2), 3.0),
    "led_green": ((0.35, 1.0, 0.45), 3.0),
    "led_cyan": ((0.3, 0.95, 1.0), 3.0),
    "coals": ((1.0, 0.36, 0.06), 5.0),
    "hot_metal": ((1.0, 0.5, 0.12), 4.0),
    "magic": ((0.45, 0.7, 1.0), 4.0),
    "lava_lamp": ((1.0, 0.35, 0.5), 2.5),
    "neon_pink": ((1.0, 0.35, 0.65), 4.0),
    "beacon": ((1.0, 0.18, 0.08), 6.0),
    "flame": ((1.0, 0.62, 0.18), 6.0),
    "snack_window": ((0.75, 0.92, 1.0), 1.6),
    "holy_glow": ((0.55, 0.8, 1.0), 0.9),
}
# Kept as their own materials in the game (animated, recoloured or see-through).
KEEP = set(EMISSIVE) | {"gold", "sheet"}

_mats: dict = {}


def _lin(c: tuple) -> tuple:
    return tuple(((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c)


def _srgb(c: tuple) -> tuple:
    return tuple(1.055 * v ** (1 / 2.4) - 0.055 if v > 0.0031308 else v * 12.92 for v in c)


def _claim(name: str) -> None:
    """Free a material name taken by an imported prop, so ours exports under the exact name
    the game keys on ("paint", "lamp", ...), not "paint.001"."""
    old = bpy.data.materials.get(name)
    if old is not None:
        old.name = name + "_imported"


def mat(name: str) -> bpy.types.Material:
    """A palette material (before baking: Workbench previews and the emissive ones)."""
    if name in _mats:
        return _mats[name]
    _claim(name)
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


def _merged_name(name: str) -> str:
    if name in KEEP:
        return name
    _, rough, metal = PALETTE[name]
    return "metal" if metal > 0.2 else ("gloss" if rough < 0.5 else "paint")


def _merged_mat(name: str) -> bpy.types.Material:
    key = "@" + name
    if key in _mats:
        return _mats[key]
    if name in KEEP:
        return mat(name)
    _claim(name)
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Roughness"].default_value = {"metal": 0.35, "gloss": 0.4, "paint": 0.8}[name]
    bsdf.inputs["Metallic"].default_value = 0.35 if name == "metal" else 0.0
    attr = m.node_tree.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    m.node_tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    _mats[key] = m
    return m


# --- groups and markers -------------------------------------------------------------------

_groups: dict = {}       # name -> {"pivot": Vector, "objs": [...]}
_group = ["body"]
_markers: list = []


@contextmanager
def group(name: str, pivot=(0, 0, 0)):
    """Parts created inside become one mesh node `name` with its origin at `pivot`."""
    _groups.setdefault(name, {"pivot": Vector(pivot), "objs": []})
    prev = _group[0]
    _group[0] = name
    try:
        yield
    finally:
        _group[0] = prev


def marker(name: str, loc) -> None:
    bpy.ops.object.empty_add(type="PLAIN_AXES", radius=0.3, location=_p(loc))
    e = bpy.context.active_object
    e.name = name
    _markers.append(e)


def _add(obj) -> None:
    _groups.setdefault(_group[0], {"pivot": Vector((0, 0, 0)), "objs": []})["objs"].append(obj)


_XF = [None]             # (sx, sy) while laying out a theme, else None


def _p(loc):
    """A position in layout space -> the model."""
    if _XF[0] is None:
        return tuple(loc)
    return (loc[0] * _XF[0][0], loc[1] * _XF[0][1], *tuple(loc)[2:])


def _a(x, y):
    """A helper's anchor in layout space -> the model."""
    q = _p((x, y))
    return q[0], q[1]


@contextmanager
def _raw():
    """Model coordinates inside (helpers build around their anchor; the shell)."""
    prev = _XF[0]
    _XF[0] = None
    try:
        yield
    finally:
        _XF[0] = prev


# --- primitives ---------------------------------------------------------------------------

def _finish(obj, material: str, bevel: float, segments: int = 2, smooth: bool = True):
    obj.data.materials.append(mat(material))
    if bevel > 0:
        mod = obj.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    if smooth:
        obj.modifiers.new("smooth", "WEIGHTED_NORMAL").keep_sharp = False
    _add(obj)
    return obj


def box(size, loc, material, bevel=0.06, rot=(0, 0, 0)):
    loc = _p(loc)
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, bevel)


def slab(x0, x1, y0, y1, z0, z1, material, bevel=0.04):
    """A box between two corners."""
    if _XF[0] is not None:
        x0, y0 = _a(x0, y0)
        x1, y1 = _a(x1, y1)
    return box((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), material, bevel)


def cyl(r, h, loc, material, verts=20, bevel=0.04, r2=None, rot=(0, 0, 0)):
    """Cylinder (or frustum with r2) standing on loc (unrotated)."""
    loc = _p(loc)
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts,
                                            location=(loc[0], loc[1], loc[2] + h / 2), rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=h, vertices=verts,
                                        location=(loc[0], loc[1], loc[2] + h / 2), rotation=rot)
    return _finish(bpy.context.active_object, material, bevel)


def rod(p0, p1, r, material, verts=10, r2=None):
    a, b = Vector(_p(p0)), Vector(_p(p1))
    d = b - a
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=d.length, vertices=verts, location=(a + b) / 2)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=d.length, vertices=verts, location=(a + b) / 2)
    o = bpy.context.active_object
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
    return _finish(o, material, 0)


def ball(r, loc, material, scale=(1, 1, 1), seg=16, rot=(0, 0, 0)):
    loc = _p(loc)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2, rotation=rot)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, 0)


def ring(r, thick, loc, material, rot=(0, 0, 0), seg=24):
    loc = _p(loc)
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=loc, rotation=rot,
                                     major_segments=seg, minor_segments=8)
    return _finish(bpy.context.active_object, material, 0)


def prism(points, z0, z1, material, bevel=0.03):
    """A vertical prism over a polygon in the xy plane (counter-clockwise points)."""
    return _extrude([Vector(_p((x, y, z0))) for x, y in points], Vector((0, 0, z1 - z0)), material, bevel)


def plate(points, y, thick, material, bevel=0.03):
    """A flat shape in the xz plane (facing -Y) at depth y, `thick` deep (silhouettes, signs)."""
    return _extrude([Vector(_p((x, y, z))) for x, z in points], Vector((0, thick, 0)), material, bevel)


def _extrude(base: list, d: Vector, material: str, bevel: float):
    bm = bmesh.new()
    bottom = [bm.verts.new(p) for p in base]
    top = [bm.verts.new(p + d) for p in base]
    bm.faces.new(bottom)
    bm.faces.new(list(reversed(top)))
    n = len(base)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bottom[i], bottom[j], top[j], top[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("prism")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("prism", me)
    bpy.context.collection.objects.link(o)
    return _finish(o, material, bevel, smooth=False)


def flame(loc, s=1.0, tag="a"):
    """A flame, its own node so the game gives it the flicker shader."""
    loc = _p(loc)
    with group("flame_" + tag, loc), _raw():
        x, y, z = loc
        ball(0.16 * s, (x, y, z + 0.14 * s), "flame")
        cyl(0.155 * s, 0.42 * s, (x, y, z + 0.14 * s), "flame", verts=12, r2=0.0, bevel=0)


# --- imported props -----------------------------------------------------------------------

_SPECIAL = {"blanket": "purple", "faction": "faction", "lacquer": "black", "velvet": "velvet",
            "velvet_dark": "red_dark", "flame_core": "lamp", "lamp_bulb": "lamp", "bulb_a": "lamp",
            "bulb_b": "lamp", "alarm_lamp": "led", "ember": "coals", "lava_blob": "lava_lamp",
            "soulfire": "magic", "soulfire_core": "magic", "soul_glow": "magic", "portal_vortex": "magic",
            "portal_rune": "magic", "portal_crystal": "magic", "crystal_cyan": "led_cyan",
            "crystal_pink": "neon_pink", "crystal_violet": "magic", "heart_core": "coals", "heart_rune": "hot_metal",
            "glow": "coals", "flame_outer": "lamp", "flame_inner": "lamp", "flame": "lamp"}


def put(name: str, loc, rot: float = 0.0, s: float = 1.0) -> None:
    """Import game/assets/models/<name>.glb at loc (rotated rot degrees about z, scaled s) and
    bake it into the current group. Its vertex colours stay; per-colour materials (the
    landmark/deco scripts) are baked into vertex colours too; flames become steady lamps."""
    loc = _p(loc)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(OUT, name + ".glb"))
    new = [o for o in bpy.data.objects if o not in before]
    xf = Matrix.Translation(Vector(loc)) @ Matrix.Rotation(math.radians(rot), 4, "Z") @ Matrix.Scale(s, 4)
    for o in new:
        if o.type != "MESH":
            continue
        o.data = o.data.copy()
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = xf @ mw
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
            continue
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        _normalize_import(o)
        _add(o)


def _base_name(m) -> str:
    return m.name.split(".")[0] if m else "paint"


def _normalize_import(o) -> None:
    """Give an imported mesh a "Col" FLOAT_COLOR attribute (raw sRGB) and this script's materials."""
    me = o.data
    src = me.color_attributes.get("Color")
    # (read before adding an attribute: that invalidates references to the others)
    src_cols = [tuple(d.color) for d in src.data] if src else []
    if src:
        me.color_attributes.remove(src)
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    names = [_base_name(m) for m in me.materials]
    colours = []
    targets = []
    for m, n in zip(me.materials, names):
        n = _SPECIAL.get(n, n)
        if n in ("paint", "gloss", "metal"):
            colours.append(None)
            targets.append(n)
            continue
        if n in KEEP:
            c = EMISSIVE[n][0] if n in EMISSIVE else PALETTE[n][0]
            colours.append(c)
            targets.append(n)
            continue
        if n in PALETTE:
            c, rough, metal = PALETTE[n]
        else:
            bsdf = m.node_tree.nodes.get("Principled BSDF") if m and m.use_nodes else None
            lin = tuple(bsdf.inputs["Base Color"].default_value)[:3] if bsdf else (0.5, 0.5, 0.5)
            c = _srgb(lin)
            rough = bsdf.inputs["Roughness"].default_value if bsdf else 0.8
            metal = bsdf.inputs["Metallic"].default_value if bsdf else 0.0
        colours.append(c)
        targets.append("metal" if metal > 0.2 else ("gloss" if rough < 0.5 else "paint"))
    for poly in me.polygons:
        mi = poly.material_index if poly.material_index < len(colours) else 0
        c = colours[mi] if colours else None
        for li in poly.loop_indices:
            if c is None:
                v = src_cols[li] if src_cols else (0.8, 0.8, 0.8, 1.0)
                col.data[li].color = (v[0], v[1], v[2], 1.0)
            else:
                col.data[li].color = (*c, 1.0)
    me.color_attributes.active_color = me.color_attributes["Col"]
    if not targets:
        me.materials.append(_merged_mat("paint"))
        return
    for i, t in enumerate(targets):
        me.materials[i] = _merged_mat(t)


# --- shared furniture ---------------------------------------------------------------------

def desk(x, y, rot=0.0, top="wood", legs="iron_dark", w=2.4, d=1.1, monitor="screen"):
    """An office desk with a monitor and a chair behind it (facing the front)."""
    x, y = _a(x, y)
    with _raw():
        _desk(x, y, rot, top, legs, w, d, monitor)


def _desk(x, y, rot, top, legs, w, d, monitor):
    m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z")

    def at(px, py, pz):
        return tuple(m @ Vector((px, py, pz)))
    r = (0, 0, math.radians(rot))
    box((w, d, 0.12), at(0, 0, 1.05), top, bevel=0.04, rot=r)
    for sx in (-1, 1):
        box((0.12, d - 0.1, 1.0), at(sx * (w / 2 - 0.12), 0, 0.5), legs, bevel=0.02, rot=r)
    box((w - 0.3, 0.08, 0.6), at(0, d / 2 - 0.1, 0.7), legs, bevel=0.02, rot=r)
    if monitor:
        box((0.9, 0.12, 0.62), at(0.2, 0.25, 1.62), "grey_dark", bevel=0.04, rot=r)
        box((0.78, 0.04, 0.5), at(0.2, 0.18, 1.62), monitor, bevel=0.01, rot=r)
        box((0.12, 0.12, 0.25), at(0.2, 0.3, 1.2), "grey_dark", bevel=0.02, rot=r)
    box((0.3, 0.22, 0.3), at(-0.8, -0.1, 1.26), "white", bevel=0.03, rot=r)     # a mug-ish in-tray
    chair(at(0.1, 0.95, 0), rot + 180)


def chair(loc, rot=0.0, color="black", tall=False):
    """An office chair facing -Y rotated by rot."""
    loc = _p(loc)
    with _raw():
        _chair(loc, rot, color, tall)


def _chair(loc, rot, color, tall):
    m = Matrix.Translation(loc) @ Matrix.Rotation(math.radians(rot), 4, "Z")

    def at(px, py, pz):
        return tuple(m @ Vector((px, py, pz)))
    r = (0, 0, math.radians(rot))
    cyl(0.32, 0.08, at(0, 0, 0.0), "iron_dark", verts=10, bevel=0.0)
    rod(at(0, 0, 0.05), at(0, 0, 0.6), 0.05, "iron")
    box((0.75, 0.7, 0.16), at(0, 0, 0.66), color, bevel=0.06, rot=r)
    box((0.7, 0.14, 1.3 if tall else 0.8), at(0, 0.33, 1.2 if tall else 1.08), color, bevel=0.06, rot=r)


def cabinet(x, y, rot=0.0, color="grey", h=1.9):
    x, y = _a(x, y)
    with _raw():
        _cabinet(x, y, rot, color, h)


def _cabinet(x, y, rot, color, h):
    r = (0, 0, math.radians(rot))
    m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    box((0.9, 0.8, h), tuple(m @ Vector((0, 0, h / 2))), color, bevel=0.04, rot=r)
    for i in range(3):
        z = h * (0.2 + 0.3 * i)
        box((0.36, 0.06, 0.08), tuple(m @ Vector((0, -0.42, z))), "chrome", bevel=0.01, rot=r)


def plant(x, y, s=1.0, pot="terracotta", leaf="plant"):
    x, y = _a(x, y)
    with _raw():
        _plant(x, y, s, pot, leaf)


def _plant(x, y, s, pot, leaf):
    cyl(0.32 * s, 0.6 * s, (x, y, 0), pot, verts=14, r2=0.24 * s)
    for i in range(6):
        a = i * math.tau / 6
        ball(0.28 * s, (x + math.cos(a) * 0.22 * s, y + math.sin(a) * 0.22 * s, (0.9 + 0.15 * (i % 2)) * s),
             leaf, scale=(1, 1, 1.4), seg=10)
    ball(0.3 * s, (x, y, 1.25 * s), leaf, scale=(1, 1, 1.3), seg=10)


def frame(x, z, w, h, color, border="gold", y=DD - 0.02):
    """A framed picture on the back wall (front at y - 0.1)."""
    x, y = _a(x, y)
    with _raw():
        _frame(x, z, w, h, color, border, y)


def _frame(x, z, w, h, color, border, y):
    box((w + 0.24, 0.1, h + 0.24), (x, y - 0.05, z), border, bevel=0.03)
    box((w, 0.06, h), (x, y - 0.1, z), color, bevel=0.0)


def poster(x, z, w, h, color, stripe="red", y=DD - 0.02):
    x, y = _a(x, y)
    with _raw():
        _poster(x, z, w, h, color, stripe, y)


def _poster(x, z, w, h, color, stripe, y):
    box((w, 0.04, h), (x, y - 0.02, z), color, bevel=0.0)
    box((w * 0.7, 0.04, h * 0.12), (x, y - 0.04, z + h * 0.22), stripe, bevel=0.0)
    box((w * 0.5, 0.04, h * 0.08), (x, y - 0.04, z - h * 0.1), stripe, bevel=0.0)


def rug(x0, x1, y0, y1, color, border=None):
    slab(x0, x1, y0, y1, 0.0, 0.05, color, bevel=0.02)
    if border:
        for (a0, a1, b0, b1) in ((x0, x1, y0, y0 + 0.2), (x0, x1, y1 - 0.2, y1), (x0, x0 + 0.2, y0, y1), (x1 - 0.2, x1, y0, y1)):
            slab(a0, a1, b0, b1, 0.0, 0.07, border, bevel=0.0)


def pendant(x, y, shade="brass", h=0.9):
    rod((x, y, ROOM_H), (x, y, ROOM_H - h), 0.03, "black")
    cyl(0.55, 0.45, (x, y, ROOM_H - h - 0.4), shade, verts=16, r2=0.18, bevel=0.02)
    ball(0.2, (x, y, ROOM_H - h - 0.42), "lamp", seg=10)


def panel_light(x, y, w=2.6, d=0.8):
    box((w, d, 0.08), (x, y, ROOM_H - 0.05), "lamp", bevel=0.0)
    box((w + 0.16, d + 0.16, 0.06), (x, y, ROOM_H - 0.01), "grey_light", bevel=0.0)


def stanchion(x, y, top="brass"):
    x, y = _a(x, y)
    with _raw():
        _stanchion(x, y, top)


def _stanchion(x, y, top):
    cyl(0.25, 0.08, (x, y, 0), top, verts=12, bevel=0.0)
    rod((x, y, 0.05), (x, y, 1.15), 0.06, top)
    ball(0.1, (x, y, 1.2), top, seg=10)


def rope(p0, p1, color="velvet", sag=0.25):
    a, b = Vector(p0), Vector(p1)
    mid = (a + b) / 2 - Vector((0, 0, sag))
    rod(a, mid, 0.045, color, verts=8)
    rod(mid, b, 0.045, color, verts=8)


def sofa(x, y, w=3.4, color="mauve", rot=0.0, cushion=None):
    x, y = _a(x, y)
    with _raw():
        _sofa(x, y, w, color, rot, cushion)


def _sofa(x, y, w, color, rot, cushion):
    m = Matrix.Translation((x, y, 0)) @ Matrix.Rotation(math.radians(rot), 4, "Z")
    r = (0, 0, math.radians(rot))

    def at(px, py, pz):
        return tuple(m @ Vector((px, py, pz)))
    box((w, 1.3, 0.5), at(0, 0, 0.4), color, bevel=0.15, rot=r)
    box((w, 0.4, 1.1), at(0, 0.5, 0.85), color, bevel=0.18, rot=r)
    for s in (-1, 1):
        box((0.4, 1.3, 0.85), at(s * (w / 2 - 0.1), 0, 0.6), color, bevel=0.16, rot=r)
    for i in range(2):
        box((w / 2 - 0.35, 1.0, 0.25), at((i - 0.5) * (w / 2 - 0.25), -0.1, 0.75), cushion or color, bevel=0.1, rot=r)


def crate(x, y, z=0.0, s=1.0, rot=0.0):
    x, y = _a(x, y)
    with _raw():
        _crate(x, y, z, s, rot)


def _crate(x, y, z, s, rot):
    box((1.0 * s, 1.0 * s, 0.8 * s), (x, y, z + 0.4 * s), "cardboard", bevel=0.03, rot=(0, 0, math.radians(rot)))
    box((1.02 * s, 0.2 * s, 0.82 * s), (x, y, z + 0.4 * s), "cream", bevel=0.0, rot=(0, 0, math.radians(rot)))


def papers(x, y, n=6, seed=1, spread=1.2, z=0.0):
    rnd = random.Random(seed)
    for i in range(n):
        box((0.42, 0.56, 0.02), (x + rnd.uniform(-spread, spread), y + rnd.uniform(-spread * 0.6, spread * 0.6), z + 0.02 + i * 0.004),
            "paper", bevel=0.0, rot=(0, 0, rnd.uniform(-1, 1)))


# --- the floor shell ----------------------------------------------------------------------

def shell(theme: str, lamps: str = "pendant", light: str = "warm", shade: str = "brass") -> None:
    """Slab, walls, the shaft column and the lamps of a floor; walls and floor in the theme's colours."""
    with _raw():
        _shell(theme, lamps, light, shade)


def _shell(theme, lamps, light, shade):
    wall, low, floor = theme + "_wall", theme + "_low", theme + "_floor"
    # The slab under the room (its front face is the name band) and the room's floor finish.
    slab(SHAFT_X1, RIGHT, 0, BACK, -SLAB, 0, "basalt", bevel=0.03)
    slab(-ROOM_W, ROOM_W, 0.02, ROOM_D, -0.06, 0.02, floor, bevel=0.0)
    for z in (-0.09, -SLAB + 0.09):     # brass trim along the band
        slab(SHAFT_X1, RIGHT, -0.06, 0.02, z - 0.05, z + 0.05, "brass", bevel=0.01)
    # Back wall: wallpaper, a wainscot and a rail.
    slab(SHAFT_X1, RIGHT, ROOM_D, BACK, 0, ROOM_H, "basalt", bevel=0.0)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.04, ROOM_D, 0.0, ROOM_H, wall, bevel=0.0)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.1, ROOM_D, 0.0, 1.6, low, bevel=0.0)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.16, ROOM_D, 1.6, 1.72, "wood_dark", bevel=0.02)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.14, ROOM_D, ROOM_H - 0.22, ROOM_H, "cream", bevel=0.0)   # cornice
    # Right wall (the outer face shows a little in perspective).
    slab(ROOM_W, RIGHT, 0, BACK, 0, ROOM_H, "basalt", bevel=0.03)
    slab(ROOM_W - 0.04, ROOM_W, 0.3, ROOM_D, 0.0, ROOM_H, wall, bevel=0.0)
    slab(ROOM_W - 0.1, ROOM_W, 0.3, ROOM_D, 0.0, 1.6, low, bevel=0.0)
    slab(ROOM_W - 0.16, ROOM_W, 0.3, ROOM_D, 1.6, 1.72, "wood_dark", bevel=0.02)
    for y in (0.35, ROOM_D * 0.5, BACK - 0.35):   # pilasters on the outside
        slab(RIGHT, RIGHT + 0.35, y - 0.35, y + 0.35, -SLAB, ROOM_H, "basalt_light", bevel=0.05)
    # Left wall between the room and the shaft, with the landing doorway.
    x0, x1 = SHAFT_X1, -ROOM_W
    slab(x0, x1, 0, 1.0, 0, ROOM_H, "basalt", bevel=0.03)
    slab(x0, x1, 3.8, BACK, 0, ROOM_H, "basalt", bevel=0.03)
    slab(x0, x1, 1.0, 3.8, 4.4, ROOM_H, "basalt", bevel=0.03)
    slab(x1, x1 + 0.04, 3.8, ROOM_D, 0.0, ROOM_H, wall, bevel=0.0)
    slab(x1, x1 + 0.1, 3.8, ROOM_D, 0.0, 1.6, low, bevel=0.0)
    for y in (1.0, 3.8):                       # the doorway's brass jambs
        slab(x1 - 0.05, x1 + 0.12, y - 0.1, y + 0.1, 0, 4.5, "brass", bevel=0.02)
    slab(x1 - 0.05, x1 + 0.12, 0.9, 3.9, 4.4, 4.6, "brass", bevel=0.02)
    shaft()
    # Lamps.
    if lamps == "pendant":
        for x in (-4.2, 4.2):
            pendant(x, ROOM_D * 0.5, shade)
    elif lamps == "panel":
        for x in (-4.8, 0.0, 4.8):
            panel_light(x, ROOM_D * 0.5, w=2.2)
    marker("light_%s_1" % light, (-3.8, 3.2, ROOM_H - 1.2))
    marker("light_%s_2" % light, (3.8, 3.2, ROOM_H - 1.2))


def shaft(z0=-SLAB, z1=ROOM_H) -> None:
    """One floor's piece of the elevator shaft: the outer wall, the back wall, guide rails and a
    crossbeam at the landing."""
    slab(LEFT, SHAFT_X0, 0, BACK, z0, z1, "basalt", bevel=0.03)
    slab(LEFT - 0.35, LEFT, 0.0, 0.7, z0, z1, "basalt_light", bevel=0.05)
    slab(LEFT - 0.35, LEFT, BACK - 0.7, BACK, z0, z1, "basalt_light", bevel=0.05)
    slab(SHAFT_X0, SHAFT_X1, ROOM_D + 0.2, BACK, z0, z1, "shaft_brick", bevel=0.0)
    for x in (SHAFT_X0 + 0.25, SHAFT_X1 - 0.25):
        slab(x - 0.12, x + 0.12, 2.0, 2.3, z0, z1, "iron", bevel=0.0)
        slab(x - 0.06, x + 0.06, 2.3, ROOM_D + 0.2, z0 + 0.1, z0 + 0.3, "iron_dark", bevel=0.0)
    slab(SHAFT_X0, SHAFT_X1, ROOM_D - 0.1, ROOM_D + 0.2, -0.7, -0.3, "iron_dark", bevel=0.02)
    # Under the band: the shaft has no slab, only the sill of the landing.
    slab(SHAFT_X0, SHAFT_X1, -0.02, 0.25, -0.35, 0.0, "brass", bevel=0.02)


# --- floors -------------------------------------------------------------------------------

FLOORS = {}


PIECES = {"lobby", "penthouse", "car", "tape", "plaque", "skyline"}


def floor(fn):
    """Register a model: tower_floor_<theme> for floors, tower_<name> for the other pieces."""
    FLOORS[("tower_" if fn.__name__ in PIECES else "tower_floor_") + fn.__name__] = fn
    return fn


@floor
def office():
    """The fallback: a plain open-plan office."""
    shell("office")
    rug(-8.5, 8.5, 1.0, 6.8, "red_dark", border="mustard")
    desk(-5.5, 5.4)
    desk(-1.0, 5.4, monitor="screen_blue")
    put("filing_cabinet", (4.2, 7.3, 0))
    put("filing_cabinet", (5.1, 7.3, 0))
    put("whiteboard", (7.8, 6.9, 0), rot=-20)
    put("water_cooler", (-9.2, 7.2, 0))
    put("plant_sad", (9.0, 2.0, 0))
    poster(-3.2, 3.6, 1.2, 1.6, "cream")
    frame(1.5, 3.8, 1.6, 1.1, "teal")


@floor
def limbo():
    """Limbo Business Park: a grey open-plan office in eternal wait. Cubicles, a ticket
    dispenser, a queue that goes nowhere and a NOW SERVING display stuck on 000."""
    shell("limbo", lamps="panel", light="cold")
    for i, x in enumerate((-7.6, -3.6)):
        # A cubicle: fabric partitions on three sides, a desk inside.
        slab(x - 1.8, x + 1.8, 7.0, 7.2, 0, 2.2, "fabric_grey", bevel=0.05)
        for s in (-1, 1):
            slab(x + s * 1.8 - 0.1, x + s * 1.8 + 0.1, 4.0, 7.2, 0, 2.2, "fabric_grey", bevel=0.05)
            slab(x + s * 1.8 - 0.12, x + s * 1.8 + 0.12, 4.0, 7.2, 2.2, 2.3, "chrome", bevel=0.02)
        slab(x - 1.8, x + 1.8, 6.95, 7.25, 2.2, 2.3, "chrome", bevel=0.02)
        desk(x, 6.2, top="beige", legs="grey", monitor="screen_blue" if i == 0 else "screen")
    put("water_cooler", (0.6, 7.2, 0))
    put("plant_sad", (-0.9, 7.1, 0), s=0.85)
    # The queue: brass posts and red ropes zig-zagging to a counter that's closed.
    posts = [(2.6, 1.4), (6.6, 1.4), (2.6, 2.8), (6.6, 2.8), (2.6, 4.2), (6.6, 4.2)]
    for p in posts:
        stanchion(*p)
    for a, b in ((0, 1), (3, 2), (4, 5)):
        rope((posts[a][0], posts[a][1], 1.1), (posts[b][0], posts[b][1], 1.1), "red")
    slab(5.4, 9.6, 6.6, 7.9, 0, 1.3, "beige", bevel=0.05)          # the counter
    slab(5.3, 9.7, 6.5, 8.0, 1.3, 1.42, "grey_dark", bevel=0.03)
    box((1.4, 0.06, 0.5), (7.5, 6.48, 0.9), "cream", bevel=0.0)    # "CLOSED"
    # NOW SERVING display.
    slab(5.6, 9.4, DD - 0.3, DD - 0.02, 3.4, 4.6, "black", bevel=0.05)
    for i in range(3):
        slab(6.0 + i * 1.1, 6.9 + i * 1.1, DD - 0.34, DD - 0.3, 3.6, 4.3, "beacon", bevel=0.0)
    # Take-a-number dispenser on a post.
    rod((1.4, 0.9, 0), (1.4, 0.9, 1.3), 0.06, "grey_dark")
    box((0.5, 0.36, 0.5), (1.4, 0.9, 1.5), "red", bevel=0.06)
    box((0.3, 0.04, 0.12), (1.4, 0.7, 1.45), "paper", bevel=0.0)
    poster(-9.0, 3.6, 1.1, 1.5, "white", stripe="grey_dark")
    frame(0.2, 4.2, 1.4, 0.9, "limbo_low", border="grey_dark")


@floor
def sloth():
    """The Sloth Suburbs: a lounge nobody leaves. A sagging sofa in front of the TV, beanbags,
    a hammock, pizza boxes and a snoozed alarm clock."""
    shell("sloth", light="dim", shade="purple")
    rug(-7.0, 2.0, 2.0, 7.0, "purple_dark", border="mauve")
    sofa(-3.0, 6.6, w=4.4, color="mauve", cushion="pink_light")
    slab(-4.4, -1.6, 3.8, 5.0, 0, 0.55, "wood", bevel=0.05)          # coffee table
    for i in range(3):                                                 # pizza boxes
        box((0.9, 0.9, 0.12), (-3.6 + i * 0.15, 4.3, 0.62 + i * 0.13), "cardboard", bevel=0.01, rot=(0, 0, 0.2 * i))
    box((0.5, 0.4, 0.2), (-2.0, 4.4, 0.65), "red", bevel=0.03)           # a soda
    # The TV on a low stand, angled at the sofa.
    m = Matrix.Translation((3.0, 2.6, 0)) @ Matrix.Rotation(math.radians(205), 4, "Z")
    box((2.2, 0.9, 0.7), tuple(m @ Vector((0, 0, 0.35))), "wood_dark", bevel=0.05, rot=(0, 0, math.radians(205)))
    box((1.9, 1.1, 1.4), tuple(m @ Vector((0, 0, 1.4))), "grey_dark", bevel=0.12, rot=(0, 0, math.radians(205)))
    box((1.5, 0.1, 1.05), tuple(m @ Vector((0, -0.56, 1.42))), "screen_blue", bevel=0.02, rot=(0, 0, math.radians(205)))
    rod(tuple(m @ Vector((-0.3, 0.2, 2.1))), tuple(m @ Vector((-0.7, 0.4, 2.8))), 0.03, "steel")
    rod(tuple(m @ Vector((0.3, 0.2, 2.1))), tuple(m @ Vector((0.7, 0.4, 2.8))), 0.03, "steel")
    # Beanbags.
    ball(0.9, (5.8, 5.4, 0.5), "orange", scale=(1.0, 1.0, 0.6), seg=16)
    ball(0.8, (7.6, 4.0, 0.45), "teal", scale=(1.0, 1.0, 0.6), seg=16)
    # A hammock between two posts on the left.
    for x in (-9.3, -5.6):
        rod((x, 1.8, 0), (x, 1.8, 2.6), 0.1, "wood_dark")
    ball(1.0, (-7.45, 1.8, 1.3), "orange", scale=(1.75, 0.55, 0.3), seg=16)
    rod((-9.3, 1.8, 2.3), (-8.6, 1.8, 1.45), 0.03, "cream")
    rod((-5.6, 1.8, 2.3), (-6.3, 1.8, 1.45), 0.03, "cream")
    # Side table with a lava lamp, a floor lamp, the alarm clock.
    slab(7.6, 8.8, 6.9, 7.8, 0, 0.9, "wood", bevel=0.04)
    put("lava_lamp", (8.2, 7.35, 0.9), s=0.8)
    rod((-8.8, 6.8, 0), (-8.8, 6.8, 3.0), 0.05, "brass")
    cyl(0.5, 0.6, (-8.8, 6.8, 2.8), "cream", verts=14, r2=0.3)
    ball(0.25, (1.4, 1.1, 0.25), "red", seg=12)
    for s in (-1, 1):
        ball(0.09, (1.4 + s * 0.16, 1.1, 0.5), "brass", seg=8)
    frame(4.6, 3.9, 2.0, 1.2, "sloth_low", border="wood_dark")


@floor
def gluttony():
    """The Gluttony Food Court: two stalls with striped awnings (a burger joint and a donut
    stand), a vending machine and café tables."""
    shell("glut", light="warm", shade="red")
    for i, (cx, a, b, sign) in enumerate(((-6.0, "red", "white", "burger"), (0.6, "yellow", "red", "donut"))):
        slab(cx - 2.6, cx + 2.6, 6.2, 7.6, 0, 1.3, "white", bevel=0.05)        # counter
        slab(cx - 2.7, cx + 2.7, 6.1, 7.7, 1.3, 1.42, a, bevel=0.03)
        for k in range(8):                                                       # awning stripes
            x = cx - 2.8 + 0.7 * k + 0.35
            box((0.7, 1.7, 0.12), (x, 6.4, 3.5), a if k % 2 == 0 else b, bevel=0.0, rot=(math.radians(-25), 0, 0))
        for s in (-1, 1):
            rod((cx + s * 2.6, 6.2, 1.4), (cx + s * 2.6, 6.2, 3.3), 0.06, "chrome")
        if sign == "burger":
            z = 4.3
            cyl(0.9, 0.35, (cx, 7.3, z), "mustard", verts=20, bevel=0.1)
            cyl(0.95, 0.12, (cx, 7.3, z + 0.35), "green", verts=20, bevel=0.02)
            cyl(0.92, 0.25, (cx, 7.3, z + 0.47), "wood_dark", verts=20, bevel=0.06)
            cyl(0.95, 0.06, (cx, 7.3, z + 0.72), "yellow", verts=4, bevel=0.0)
            ball(0.9, (cx, 7.3, z + 0.8), "mustard", scale=(1, 1, 0.6), seg=18)
        else:
            ring(0.7, 0.32, (cx, 7.4, 4.9), "pink", rot=(math.radians(90), 0, 0), seg=24)
            ring(0.7, 0.3, (cx, 7.33, 4.9), "wood_light", rot=(math.radians(90), 0, 0), seg=24)
        for k in range(3):                                                       # food on the counter
            box((0.5, 0.4, 0.18), (cx - 1.2 + k * 1.2, 6.6, 1.52), "cardboard" if k != 1 else a, bevel=0.03)
    put("vending", (5.6, 7.1, 0), rot=0, s=0.95)
    put("table_cafe", (-4.0, 2.6, 0))
    put("table_cafe", (2.6, 2.4, 0), rot=12)
    # A tray stack and a bin.
    for k in range(5):
        box((1.0, 0.7, 0.06), (8.2, 6.6, 0.9 + k * 0.07), "red" if k % 2 else "teal", bevel=0.01)
    slab(7.6, 8.8, 6.2, 7.0, 0, 0.88, "chrome", bevel=0.04)
    cyl(0.4, 1.0, (8.6, 2.0, 0), "grey_dark", verts=14)
    # Checkerboard strip by the counters.
    for k in range(20):
        slab(-10 + k, -9 + k, 5.0, 5.8, 0.02, 0.05, "red" if k % 2 else "white", bevel=0.0)


@floor
def lust():
    """Lust Lane: a recruiting lounge for poached talent. A heart-shaped love seat, velvet
    ropes, an HR booth and a neon heart."""
    shell("lust", light="pink", shade="rose")
    rug(-6.0, 6.0, 1.2, 7.0, "red_dark", border="gold")
    # The heart-shaped love seat (two halves around a cleft).
    for s in (-1, 1):
        ball(1.25, (-0.9 * s + 0.0, 6.7, 1.2), "velvet", scale=(1.05, 0.5, 1.0), seg=20)
    slab(-2.4, 2.4, 5.7, 6.9, 0, 0.65, "velvet", bevel=0.25)
    box((3.6, 0.9, 0.25), (0, 5.9, 0.75), "pink", bevel=0.12)
    # Neon heart over it (a tube outline of the heart curve).
    pts = []
    for i in range(33):
        t = math.tau * i / 32
        pts.append((16 * math.sin(t) ** 3 * 0.065, DD - 0.25,
                    4.4 + (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * 0.065))
    for a, b in zip(pts, pts[1:]):
        rod(a, b, 0.08, "neon_pink", verts=8)
    # Velvet ropes leading in.
    posts = [(-3.4, 1.2), (-3.4, 3.4), (3.4, 1.2), (3.4, 3.4)]
    for p in posts:
        stanchion(*p, top="gold")
    rope((-3.4, 1.2, 1.1), (-3.4, 3.4, 1.1))
    rope((3.4, 1.2, 1.1), (3.4, 3.4, 1.1))
    put("interview_booth", (-7.2, 5.8, 0), rot=0, s=0.9)
    # A cocktail table with roses.
    cyl(0.6, 0.06, (6.4, 4.6, 1.1), "brass", verts=18)
    rod((6.4, 4.6, 0), (6.4, 4.6, 1.1), 0.06, "brass")
    cyl(0.18, 0.4, (6.4, 4.6, 1.16), "pink_light", verts=10)
    for k in range(3):
        ball(0.13, (6.3 + k * 0.1, 4.6, 1.65 + (k % 2) * 0.1), "red", seg=8)
    sofa(7.4, 7.0, w=3.0, color="rose", cushion="pink_light")
    frame(-4.6, 4.0, 1.2, 1.5, "pink_light")
    frame(4.6, 4.0, 1.2, 1.5, "pink_light")


@floor
def heresy():
    """Heresy Heights: Compliance's archive, where non-conforming files burn forever in open
    stone filing tombs. Candles, rule posters and a lectern with the Policy."""
    shell("heresy", light="fire", lamps="none")
    for i, x in enumerate((-7.0, -2.6, 1.8)):
        # An open stone tomb with its lid leaning against it, flames inside.
        slab(x - 1.3, x + 1.3, 5.6, 7.4, 0, 1.1, "stone_dark", bevel=0.06)
        slab(x - 1.36, x + 1.36, 5.54, 7.46, 0.95, 1.15, "stone", bevel=0.04)
        slab(x - 1.1, x + 1.1, 5.8, 7.2, 1.0, 1.17, "coals", bevel=0.0)
        box((0.25, 1.9, 2.4), (x + 1.75, 6.5, 1.1), "stone", bevel=0.06, rot=(0, math.radians(-16), 0))
        flame((x - 0.45, 6.5, 1.1), s=2.4, tag="t%da" % i)
        flame((x + 0.5, 6.3, 1.1), s=1.8, tag="t%db" % i)
        for k in range(3):                                                    # files curling up
            box((0.5, 0.06, 0.6), (x - 0.6 + k * 0.55, 6.9, 1.3), "paper", bevel=0.0, rot=(0.2, 0, 0.3 * k))
    # The lectern with the Policy.
    slab(6.2, 7.6, 3.6, 4.6, 0, 1.4, "wood_dark", bevel=0.06)
    box((1.6, 1.2, 0.12), (6.9, 4.0, 1.55), "wood_dark", bevel=0.03, rot=(math.radians(18), 0, 0))
    box((1.2, 0.9, 0.08), (6.9, 4.0, 1.66), "paper", bevel=0.0, rot=(math.radians(18), 0, 0))
    box((0.1, 0.9, 0.1), (6.9, 4.0, 1.7), "red", bevel=0.0, rot=(math.radians(18), 0, 0))
    put("candelabra", (8.6, 6.8, 0), s=0.9)
    put("candelabra", (-9.0, 2.0, 0), s=0.9)
    put("form_stacks", (5.6, 7.0, 0))
    # Posters: MANDATORY, a crossed-out flame.
    poster(-4.8, 3.8, 1.2, 1.6, "paper", stripe="red")
    poster(4.4, 3.8, 1.2, 1.6, "paper", stripe="black")
    # Chains hanging from the ceiling.
    for x in (-5.0, 0.0, 5.0):
        rod((x, 4.0, ROOM_H), (x, 4.0, ROOM_H - 1.4), 0.04, "iron_dark")
        cyl(0.5, 0.25, (x, 4.0, ROOM_H - 1.6), "iron_dark", verts=12)
        flame((x, 4.0, ROOM_H - 1.38), s=0.6, tag="c%d" % int(x + 5))


@floor
def envy():
    """Envy: a cramped green bullpen staring at a glass corner office. An Employee of the
    Month wall (never you), a periscope over a partition."""
    shell("envy", light="green", shade="green_dark")
    # The corner office: brass-framed glass walls (frames only) with a big desk inside.
    for y in (2.4, 4.4, 6.4):
        rod((3.4, y, 0), (3.4, y, 4.6), 0.07, "brass")
    rod((3.4, 2.4, 4.6), (3.4, DD, 4.6), 0.07, "brass")
    rod((3.4, 2.4, 0.9), (3.4, DD, 0.9), 0.05, "brass")
    rod((3.4, 2.4, 4.6), (DW, 2.4, 4.6), 0.07, "brass")
    rod((3.4, 2.4, 0), (3.4, 2.4, 4.6), 0.07, "brass")
    rug(3.6, 9.8, 2.6, 7.8, "green_dark", border="gold")
    slab(5.0, 8.6, 5.4, 6.6, 0, 1.15, "mahogany", bevel=0.06)
    slab(4.9, 8.7, 5.3, 6.7, 1.15, 1.25, "mahogany", bevel=0.03)
    chair((6.8, 7.3, 0), 0, color="leather", tall=True)
    box((1.2, 0.2, 0.3), (6.8, 5.3, 1.45), "gold", bevel=0.03)              # the nameplate
    put("globe", (9.0, 7.0, 0), s=0.8)
    plant(4.2, 7.2, s=1.1)
    # The bullpen: two tiny desks, a partition and a periscope peeking over it.
    desk(-7.0, 5.4, top="beige", legs="grey", w=1.8)
    desk(-2.6, 5.4, top="beige", legs="grey", w=1.8)
    slab(-9.6, -0.2, 3.0, 3.2, 0, 1.2, "fabric_grey", bevel=0.05)
    slab(-9.62, -0.18, 2.98, 3.22, 1.2, 1.28, "chrome", bevel=0.02)
    rod((0.6, 3.6, 0.0), (0.6, 3.6, 2.9), 0.09, "grey_dark")                 # the periscope
    box((0.25, 0.7, 0.3), (0.6, 3.4, 3.0), "grey_dark", bevel=0.04)
    box((0.22, 0.04, 0.2), (0.6, 3.04, 3.0), "mirror", bevel=0.0)
    # Employee of the Month: four frames, one gold.
    for k in range(4):
        frame(-8.2 + k * 2.2, 3.9, 1.1, 1.3, "cream" if k else "yellow", border="gold" if k == 0 else "wood_dark")
    cyl(0.25, 0.1, (-8.2, DD - 0.3, 2.8), "gold", verts=10)                # trophy shelf
    slab(-9.3, -7.1, DD - 0.5, DD - 0.1, 2.75, 2.85, "wood_dark", bevel=0.02)
    cyl(0.18, 0.5, (-8.2, DD - 0.3, 2.85), "gold", verts=10, r2=0.3)


@floor
def wrath():
    """Wrath: the Anger Management suite. A sparring mat and punching bags, a smashed printer,
    a dented cabinet on its side and a circle of chairs for feelings."""
    shell("wrath", light="red", lamps="panel")
    put("sparring_mat", (-6.0, 4.6, 0))
    put("punching_bag", (-1.4, 6.6, 0), s=0.95)
    put("punching_bag", (-9.0, 7.0, 0), s=0.9, rot=15)
    # The smashed printer, papers everywhere.
    box((1.5, 1.2, 0.9), (2.6, 6.6, 0.45), "grey_light", bevel=0.08, rot=(0.1, 0.12, 0.3))
    box((1.1, 0.06, 0.6), (2.5, 6.0, 1.0), "grey_dark", bevel=0.0, rot=(0.6, 0.0, 0.3))
    papers(2.6, 5.2, n=9, seed=4, spread=1.4)
    # A filing cabinet knocked over.
    box((1.9, 0.9, 0.8), (5.6, 7.2, 0.4), "grey", bevel=0.05, rot=(0, 0, 0.1))
    # Anger management: chairs in a circle around a tissue box.
    for k in range(5):
        a = k * math.tau / 5 + 0.3
        chair((6.6 + math.cos(a) * 1.9, 3.4 + math.sin(a) * 1.5, 0), math.degrees(a) + 90, color="red_dark")
    box((0.4, 0.3, 0.25), (6.6, 3.4, 0.13), "white", bevel=0.04)
    poster(4.8, 4.0, 1.4, 1.1, "cream", stripe="red")


@floor
def lava():
    """The Lava Quarter: the mining office. A lava channel crosses the floor under a plank
    bridge; a gem seam glows in the wall; a mine cart full of gold on rails."""
    shell("lava", light="lava", lamps="none")
    # The lava channel (front to back) and its stone banks.
    slab(-2.4, 0.6, 0.02, DD, -0.04, 0.06, "coals", bevel=0.0)
    for x in (-2.6, 0.8):
        slab(x - 0.2, x + 0.2, 0.0, DD, 0.0, 0.35, "rock", bevel=0.08)
    for k in range(6):                                                    # the plank bridge
        slab(-3.0, 1.2, 3.2 + k * 0.32, 3.48 + k * 0.32, 0.55, 0.68, "wood", bevel=0.02)
    for y in (3.15, 5.15):
        for x in (-3.0, 1.2):
            rod((x, y, 0), (x, y, 1.6), 0.07, "wood_dark")
    rod((-3.0, 3.15, 1.4), (1.2, 3.15, 1.2), 0.04, "cream")
    rod((-3.0, 5.15, 1.4), (1.2, 5.15, 1.2), 0.04, "cream")
    # Raw rock breaking through the wallpaper, with glowing seams.
    rnd = random.Random(8)
    for (x, z, r) in ((-5.0, 3.2, 1.5), (-8.6, 1.4, 1.1), (6.2, 3.6, 1.3), (8.8, 1.2, 0.9), (-1.0, 4.4, 0.8)):
        pts = []
        for k in range(7):
            a = k * math.tau / 7 + rnd.uniform(-0.25, 0.25)
            q = r * rnd.uniform(0.75, 1.15)
            pts.append((x + math.cos(a) * q * 1.3, z + math.sin(a) * q * 0.8))
        plate(list(reversed(pts)), DD - 0.35, 0.3, "rock" if r > 1.0 else "rock_dark", bevel=0.05)
    for (x, z) in ((-3.2, 4.6), (3.6, 4.8), (-7.0, 3.2)):                     # glowing cracks running down
        q = (x, z)
        for k in range(4):
            n = (q[0] + rnd.uniform(-0.45, 0.45), q[1] - rnd.uniform(0.5, 0.8))
            rod((q[0], DD - 0.12, q[1]), (n[0], DD - 0.12, n[1]), 0.045, "coals")
            q = n
    put("deco_poi_gem", (-7.0, 6.8, 0))
    put("deco_poi_gem", (-8.8, 5.4, 0), rot=50, s=0.7)
    # Rails and the mine cart.
    for y in (5.8, 6.6):
        slab(2.0, 9.8, y - 0.05, y + 0.05, 0.05, 0.2, "iron", bevel=0.0)
    for k in range(9):
        slab(2.2 + k * 0.9, 2.5 + k * 0.9, 5.5, 6.9, 0.0, 0.08, "wood_dark", bevel=0.0)
    slab(5.0, 7.4, 5.5, 6.9, 0.4, 1.5, "iron", bevel=0.08)
    for x in (5.4, 7.0):
        for y in (5.5, 6.9):
            cyl(0.3, 0.12, (x, y, 0.3), "iron_dark", verts=12, rot=(math.radians(90), 0, 0))
    put("coins_small", (6.2, 6.2, 1.0), s=0.6)
    # Pipes and a valve wheel.
    rod((3.0, DD - 0.3, 0), (3.0, DD - 0.3, ROOM_H), 0.18, "iron")
    rod((3.0, DD - 0.3, 4.8), (9.8, DD - 0.3, 4.8), 0.16, "iron")
    ring(0.4, 0.06, (3.0, DD - 0.6, 2.6), "red", rot=(math.radians(90), 0, 0), seg=16)
    for k in range(8):                                                    # hazard stripes on the sill
        box((0.5, 0.12, 0.3), (2.4 + k * 1.0, 1.0, 0.15), "hazard" if k % 2 == 0 else "black", bevel=0.0)
    marker("light_lava_3", (-1.0, 2.5, 0.8))


@floor
def greed():
    """Greed Street: the vault floor. Mahogany panels, a vault door, a mountain of gold, a
    counting desk and a stock ticker that only goes up."""
    shell("greed", light="warm", shade="gold")
    for k in range(10):                                                       # marble checker
        for j in range(4):
            if (k + j) % 2 == 0:
                slab(-10 + k * 2, -8 + k * 2, j * 2, j * 2 + 2, 0.02, 0.04, "black", bevel=0.0)
    put("vault", (-7.6, 6.6, 0), rot=0, s=1.0)
    put("gold_mountain", (-2.2, 5.6, 0), s=0.55)
    put("money_bags", (0.6, 3.2, 0))
    put("counting_desk", (5.6, 6.3, 0))
    put("coins_small", (8.4, 3.0, 0), s=0.8)
    # The stock ticker: a long black band with green bars and an arrow up.
    slab(-6.0, 9.4, DD - 0.3, DD - 0.04, 4.3, 5.1, "black", bevel=0.04)
    for k in range(14):
        slab(-5.6 + k * 0.95, -5.1 + k * 0.95, DD - 0.34, DD - 0.3, 4.45, 4.45 + 0.12 + 0.04 * k, "led_green", bevel=0.0)
    for s in (-1, 1):
        stanchion(3.2 + s * 1.6, 1.6, top="gold")
    rope((1.6, 1.6, 1.1), (4.8, 1.6, 1.1), "velvet")


@floor
def pride():
    """Pride: the awards hall. A stage with a podium under spotlights, a gilded self-portrait,
    mirrors on stands and trophies on plinths along a red carpet."""
    shell("pride", light="warm", lamps="none")
    slab(-1.0, 1.4, 0.02, DD, 0.02, 0.06, "red", bevel=0.0)              # red carpet
    slab(-4.6, 5.0, 5.8, DD, 0, 0.7, "wood_dark", bevel=0.06)              # the stage
    slab(-4.7, 5.1, 5.7, DD, 0.7, 0.8, "gold", bevel=0.03)
    slab(-0.3, 0.9, 6.3, 7.0, 0.8, 2.0, "mahogany", bevel=0.05)                # the podium
    box((1.4, 0.8, 0.1), (0.3, 6.6, 2.05), "gold", bevel=0.02)
    rod((0.3, 6.3, 2.05), (0.3, 6.0, 2.5), 0.03, "black")
    ball(0.08, (0.3, 6.0, 2.55), "grey_dark", seg=8)
    frame(0.3, 4.3, 2.4, 2.2, "red_dark", border="gold")                       # the self-portrait
    ball(0.45, (0.3, DD - 0.25, 4.6), "orange", scale=(1, 0.3, 1.2), seg=12)
    box((1.4, 0.06, 0.8), (0.3, DD - 0.18, 3.7), "black", bevel=0.0)
    # Spotlights on stands at the stage corners.
    for x in (-3.8, 4.4):
        rod((x, 6.0, 0.8), (x, 6.0, 3.6), 0.06, "iron_dark")
        box((0.5, 0.8, 0.5), (x, 5.8, 3.8), "iron_dark", bevel=0.05, rot=(math.radians(-30), 0, 0))
        cyl(0.2, 0.06, (x, 5.4, 3.6), "lamp", verts=12, rot=(math.radians(90 + 30), 0, 0))
    # Mirrors on stands.
    for x in (-8.0, 8.4):
        slab(x - 0.6, x + 0.6, 5.4, 5.6, 0.2, 3.0, "gold", bevel=0.06)
        slab(x - 0.48, x + 0.48, 5.35, 5.4, 0.35, 2.85, "mirror", bevel=0.0)
        slab(x - 0.7, x + 0.7, 5.2, 5.8, 0.0, 0.2, "gold", bevel=0.04)
    # Trophies on plinths.
    for x in (-5.8, 6.4):
        slab(x - 0.5, x + 0.5, 2.0, 3.0, 0, 1.2, "marble", bevel=0.04)
        cyl(0.25, 0.2, (x, 2.5, 1.2), "gold", verts=12)
        cyl(0.1, 0.4, (x, 2.5, 1.4), "gold", verts=10)
        cyl(0.2, 0.5, (x, 2.5, 1.8), "gold", verts=14, r2=0.42)
    for x in (-1.6, 2.0):
        stanchion(x, 1.0, top="gold")
    for k, x in enumerate((-8.8, -6.6, 6.8, 9.0)):
        frame(x, 3.9, 1.0, 1.3, "purple_dark" if k % 2 else "cream")
    marker("light_spot_3", (0.3, 4.0, 3.6))


@floor
def fraud():
    """Fraud: the Creative Accounting department. A shredder at full tilt, paper bales, a
    two-faced mask on the wall and a cardboard front office propped up from behind."""
    shell("fraud", light="cold", lamps="panel")
    put("shredder_small", (-7.2, 6.6, 0))
    put("paper_bales", (-4.4, 7.2, 0))
    put("paper_bales", (-4.0, 6.0, 0), rot=30, s=0.8)
    papers(-6.0, 4.0, n=12, seed=7, spread=1.8)
    # The cardboard front office: a painted flat with a door and a window, struts behind it.
    slab(0.0, 6.0, 4.6, 4.75, 0, 3.6, "cardboard", bevel=0.0)
    slab(0.6, 2.2, 4.55, 4.6, 0, 2.6, "wood", bevel=0.0)                      # painted door
    slab(3.0, 5.4, 4.55, 4.6, 1.4, 2.8, "ice", bevel=0.0)                     # painted window
    slab(3.0, 5.4, 4.54, 4.55, 2.05, 2.15, "white", bevel=0.0)
    slab(4.15, 4.25, 4.54, 4.55, 1.4, 2.8, "white", bevel=0.0)
    box((2.6, 0.04, 0.4), (3.0, 4.54, 3.2), "white", bevel=0.0)              # "LEGIT CO."
    for x in (0.5, 5.5):
        rod((x, 4.8, 3.2), (x, 6.6, 0.0), 0.06, "wood_light")
    # A desk with two nameplates, a briefcase of cash.
    desk(-1.8, 2.2, top="wood_dark", legs="black", monitor=None)
    box((0.6, 0.12, 0.2), (-2.4, 1.75, 1.2), "gold", bevel=0.02)
    box((0.6, 0.12, 0.2), (-1.4, 1.75, 1.2), "brass", bevel=0.02)
    slab(7.0, 8.6, 1.8, 2.6, 0, 0.5, "black", bevel=0.05)
    box((1.5, 0.75, 0.3), (7.8, 2.5, 0.75), "black", bevel=0.05, rot=(math.radians(-60), 0, 0))
    slab(7.2, 8.4, 2.0, 2.4, 0.5, 0.62, "green", bevel=0.0)
    # The two-faced mask: one smiling half, one frowning half.
    ball(0.8, (-1.2, DD - 0.2, 4.4), "white", scale=(1, 0.3, 1.2), seg=16)
    ball(0.8, (0.6, DD - 0.2, 4.4), "grey_dark", scale=(1, 0.3, 1.2), seg=16)
    put("filing_cabinet", (9.0, 7.2, 0))
    crate(8.6, 5.0)
    crate(8.6, 5.0, z=0.8, s=0.8, rot=12)


@floor
def frozen():
    """The Frozen Accounts: the cold storage. Filing cabinets frozen in ice, icicles, snow
    drifts, a frozen water cooler and a space heater nobody plugged in."""
    shell("frozen", light="cold", lamps="panel")
    for k, x in enumerate((-8.2, -6.4, -4.6)):
        put("filing_cabinet", (x, 6.9, 0))
        slab(x - 0.7, x + 0.7, 6.15, 7.65, 0, 2.6 + 0.15 * k, "ice", bevel=0.15)
    put("water_cooler", (-1.6, 7.1, 0))
    slab(-2.2, -1.0, 6.5, 7.7, 0, 2.3, "ice", bevel=0.2)
    desk(2.4, 5.6, top="ice_deep", legs="steel", monitor="screen_blue")
    for k in range(4):                                                        # papers frozen mid-air
        box((0.4, 0.04, 0.5), (1.4 + k * 0.6, 6.0, 2.4 + 0.3 * (k % 2)), "paper", bevel=0.0, rot=(0.3, 0.2 * k, 0.4 * k))
    # Snow drifts in the corners and along the back.
    for (x, y, r, sz) in ((-9.0, 2.0, 1.4, 0.5), (8.8, 7.0, 1.6, 0.6), (5.6, 7.4, 1.1, 0.4), (-5.0, 3.0, 0.9, 0.3)):
        ball(r, (x, y, 0), "snow", scale=(1.4, 1.0, sz), seg=16)
    # Icicles along the ceiling front edge and the cornice.
    rnd = random.Random(3)
    for k in range(26):
        x = -9.6 + k * 0.76
        h = rnd.uniform(0.3, 0.9)
        cyl(0.12, h, (x, DD - 0.3, ROOM_H - h), "ice", verts=6, r2=0.0, bevel=0.0, rot=(math.pi, 0, 0))
    # The space heater, unplugged.
    slab(6.6, 7.8, 2.8, 3.4, 0, 1.2, "iron", bevel=0.06)
    for k in range(4):
        slab(6.75 + k * 0.28, 6.85 + k * 0.28, 2.75, 2.8, 0.2, 1.0, "iron_dark", bevel=0.0)
    rod((7.8, 3.1, 0.3), (8.6, 2.0, 0.02), 0.03, "black")
    plant(9.0, 4.4, s=0.9, leaf="ice_deep")


# --- the lobby, the penthouse, the crown ----------------------------------------------------

def _windows(x0, x1, z0, z1, y, cols, rows, material="window", w=0.5, h=0.9):
    for i in range(cols):
        for j in range(rows):
            x = x0 + (x1 - x0) * (i + 0.5) / cols
            z = z0 + (z1 - z0) * (j + 0.5) / rows
            box((w, 0.08, h), (x, y, z), material, bevel=0.0)


@floor
def lobby():
    """The ground floor seen from outside (not cut away): a wide basalt podium with a brass
    revolving door under a marquee, braziers and steps, all on a rock outcrop over the lava.
    The game puts the HELL, INC. sign on the marquee."""
    wide0, wide1 = LEFT - 3.0, RIGHT + 3.0
    top = ROOM_H - 0.05                       # just under floor 1's name band
    slab(wide0, wide1, -0.6, BACK + 1.0, -SLAB - 0.4, top - 0.6, "basalt", bevel=0.05)
    slab(wide0 - 0.4, wide1 + 0.4, -1.0, BACK + 1.4, top - 0.6, top - 0.12, "basalt_light", bevel=0.06)
    slab(wide0 - 0.45, wide1 + 0.45, -1.05, BACK + 1.45, top - 0.12, top, "brass", bevel=0.02)
    for x in range(int(wide0) + 1, int(wide1), 3):                           # pilasters
        slab(x - 0.3, x + 0.3, -0.95, -0.6, -SLAB - 0.4, top - 0.6, "basalt_light", bevel=0.05)
    # Windows: warm and lit (the lobby never closes).
    cx = MID_X
    _windows(wide0 + 1.0, cx - 5.0, 1.2, 4.6, -0.62, 3, 2, w=1.2, h=1.3)
    _windows(cx + 5.0, wide1 - 1.0, 1.2, 4.6, -0.62, 3, 2, w=1.2, h=1.3)
    # The entrance: an arch, a brass revolving door, the marquee.
    slab(cx - 3.4, cx + 3.4, -0.8, -0.6, 0, 4.0, "basalt_red", bevel=0.04)
    slab(cx - 2.6, cx + 2.6, -0.82, -0.6, 0, 3.6, "window", bevel=0.0)
    cyl(1.9, 3.6, (cx, -1.0, 0.05), "brass", verts=24, bevel=0.03)
    cyl(1.75, 3.5, (cx, -1.0, 0.1), "window", verts=24, bevel=0.0)
    for a in (0, 90):
        box((3.4, 0.08, 3.3), (cx, -1.0, 1.8), "brass", bevel=0.0, rot=(0, 0, math.radians(a + 30)))
    cyl(2.0, 0.25, (cx, -1.0, 3.6), "brass", verts=24, bevel=0.03)
    slab(cx - 4.2, cx + 4.2, -3.4, -0.6, 4.0, 4.9, "red_dark", bevel=0.08)    # the marquee
    slab(cx - 4.3, cx + 4.3, -3.5, -0.6, 3.9, 4.02, "brass", bevel=0.02)
    slab(cx - 4.3, cx + 4.3, -3.5, -0.6, 4.9, 5.02, "brass", bevel=0.02)
    for k in range(14):                                                       # marquee bulbs
        ball(0.09, (cx - 3.9 + k * 0.6, -3.52, 3.96), "lamp", seg=8)
    for s in (-1, 1):
        rod((cx + s * 4.0, -3.3, 0), (cx + s * 4.0, -3.3, 3.9), 0.08, "brass")
    # Steps and a red carpet down to the plaza.
    for k in range(3):
        slab(cx - 5.0 - k * 0.6, cx + 5.0 + k * 0.6, -1.2 - k * 0.7, -0.6 - k * 0.7, -0.35 * (k + 1), -0.35 * k, "basalt_light", bevel=0.03)
    slab(cx - 1.2, cx + 1.2, -3.4, -0.6, 0.0, 0.03, "red", bevel=0.0)
    # Braziers flanking the steps.
    for s, tag in ((-1, "l"), (1, "r")):
        x = cx + s * 6.0
        cyl(0.4, 1.4, (x, -1.8, -0.7), "iron_dark", verts=12, r2=0.25)
        cyl(0.7, 0.4, (x, -1.8, 0.7), "iron_dark", verts=14, r2=0.85)
        slab(x - 0.5, x + 0.5, -2.3, -1.3, 1.0, 1.08, "coals", bevel=0.0)
        flame((x, -1.8, 1.0), s=2.2, tag="lobby_" + tag)
    # The plaza and the rock outcrop it stands on: faceted strata, smaller towards the front,
    # with a few glowing seams near the lava.
    slab(wide0 - 4.0, wide1 + 4.0, -6.5, BACK + 2.0, -2.4, -1.4, "basalt_light", bevel=0.08)
    rnd = random.Random(11)
    x0, x1 = wide0 - 4.0, wide1 + 4.0
    for (y, thick, material, inset, k_depth, top) in ((-6.4, 9.0, "rock", 0.0, 1.0, -2.4),
                                                      (-6.8, 0.5, "rock_dark", 2.5, 0.8, -3.3),
                                                      (-7.2, 0.5, "basalt_red", 6.0, 0.55, -4.6)):
        a0, a1 = x0 + inset, x1 - inset
        n = 9
        outline = [(a0, top)]
        for k in range(1, n):
            x = a0 + (a1 - a0) * k / n + rnd.uniform(-0.8, 0.8)
            depth = (7.0 + 6.0 * math.sin(k / n * math.pi)) * k_depth + rnd.uniform(-1.2, 1.2)
            outline.append((x, top - depth))
        outline.append((a1, top))
        plate(list(reversed(outline)), y, thick, material, bevel=0.0)
    for (x, z) in ((MID_X - 7.0, -9.5), (MID_X + 5.5, -10.5), (MID_X - 1.0, -12.5)):
        pts = [(x, z)]
        for k in range(4):
            pts.append((pts[-1][0] + rnd.uniform(0.6, 1.2) * (1 if k % 2 else -1) * 0.8 + 0.7, pts[-1][1] - rnd.uniform(0.6, 1.0)))
        for p0, p1 in zip(pts, pts[1:]):
            rod((p0[0], -7.25, p0[1]), (p1[0], -7.25, p1[1]), 0.07, "coals")
    shaft(z0=-SLAB, z1=ROOM_H)
    marker("light_warm_1", (cx, -3.0, 3.0))


@floor
def penthouse():
    """The Executive Suite (the CEO's penthouse) and the crown of the tower above it: stepped
    art-deco setbacks with gold fins, two horns and a spire with a red beacon. The shaft ends in
    a winding room with the elevator's pulley wheel."""
    shell("exec", lamps="none", light="warm")
    # Panoramic windows on the back wall: the red sky beyond.
    for k in range(5):
        x = -8.0 + k * 4.0
        slab(x - 1.6, x + 1.6, DD - 0.08, DD - 0.02, 1.8, 4.6, "window", bevel=0.0)
        slab(x - 1.75, x + 1.75, DD - 0.14, DD - 0.04, 1.65, 1.8, "gold", bevel=0.02)
        slab(x - 1.75, x + 1.75, DD - 0.14, DD - 0.04, 4.6, 4.75, "gold", bevel=0.02)
        for s in (-1, 1):
            slab(x + s * 1.7 - 0.08, x + s * 1.7 + 0.08, DD - 0.14, DD - 0.04, 1.8, 4.6, "gold", bevel=0.01)
    rug(-6.5, 6.5, 1.0, 7.4, "red_dark", border="gold")
    # The CEO's desk and throne.
    slab(-3.0, 3.0, 4.4, 5.8, 0, 1.25, "mahogany", bevel=0.08)
    slab(-3.1, 3.1, 4.3, 5.9, 1.25, 1.38, "gold", bevel=0.03)
    box((0.8, 0.5, 0.06), (-1.4, 5.0, 1.42), "paper", bevel=0.0)
    cyl(0.12, 0.2, (1.6, 5.0, 1.38), "black", verts=10)                       # a pen holder
    slab(-1.0, 1.0, 6.4, 7.2, 0, 0.9, "leather_red", bevel=0.12)             # the throne
    slab(-1.1, 1.1, 6.95, 7.45, 0, 3.6, "leather_red", bevel=0.18)
    for s in (-1, 1):
        rod((s * 0.9, 7.2, 3.4), (s * 1.5, 7.0, 4.4), 0.14, "cream", r2=0.02)  # horns on the backrest
    slab(-1.2, 1.2, 6.3, 7.5, 0.9, 1.0, "gold", bevel=0.03)
    put("globe", (6.0, 6.4, 0))
    # A bar cart and two club chairs.
    slab(-8.6, -6.6, 6.4, 7.4, 0.9, 1.0, "gold", bevel=0.02)
    slab(-8.6, -6.6, 6.4, 7.4, 0.2, 0.3, "gold", bevel=0.02)
    for k in range(4):
        cyl(0.13, 0.5, (-8.3 + k * 0.45, 6.9, 1.0), ["green_dark", "red_dark", "wood_light", "green"][k], verts=10)
    sofa(-5.6, 2.6, w=1.8, color="leather_red", rot=30)
    sofa(5.8, 2.6, w=1.8, color="leather_red", rot=-30)
    # Art-deco wall lamps.
    for x in (-9.2, 9.2):
        cyl(0.25, 0.9, (x, DD - 0.3, 3.6), "gold", verts=4, r2=0.45, bevel=0.0)
        ball(0.2, (x, DD - 0.3, 4.2), "lamp", seg=8)
    with _raw():
        _crown()


def _crown():
    top = ROOM_H
    slab(SHAFT_X1, RIGHT, 0, BACK, top, top + 1.0, "basalt", bevel=0.04)       # the roof slab
    slab(SHAFT_X1, RIGHT, -0.06, 0.02, top + 0.85, top + 0.95, "brass", bevel=0.01)
    slab(LEFT, SHAFT_X1, 0, BACK, top, top + 1.0, "basalt", bevel=0.04)
    steps = [(LEFT + 1.0, RIGHT - 1.0, 4.0), (LEFT + 3.2, RIGHT - 3.2, 3.6), (LEFT + 5.6, RIGHT - 5.6, 3.2)]
    z = top + 1.0
    for i, (a, b, h) in enumerate(steps):
        slab(a, b, 0.6 + i * 0.6, BACK - 0.6 - i * 0.6, z, z + h, "basalt", bevel=0.06)
        slab(a - 0.1, b + 0.1, 0.5 + i * 0.6, BACK - 0.5 - i * 0.6, z + h - 0.15, z + h, "brass", bevel=0.02)
        # Gold fins and lit window slits on the front of each setback.
        n = int((b - a) / 1.6)
        for k in range(n):
            x = a + (b - a) * (k + 0.5) / n
            slab(x - 0.12, x + 0.12, 0.4 + i * 0.6, 0.62 + i * 0.6, z + 0.2, z + h - 0.3, "gold", bevel=0.02)
            if k < n - 1:
                xm = a + (b - a) * (k + 1) / n
                slab(xm - 0.18, xm + 0.18, 0.55 + i * 0.6, 0.62 + i * 0.6, z + 0.6, z + h - 0.7, "window", bevel=0.0)
        z += h
    # The shaft's winding room in the first setback, with the pulley wheel.
    with group("Wheel", (CAR_X, 1.2, top + 2.6)):
        ring(1.1, 0.12, (CAR_X, 1.2, top + 2.6), "brass", rot=(math.radians(90), 0, 0), seg=24)
        for k in range(4):
            a = k * math.pi / 4
            rod((CAR_X + math.cos(a) * 1.1, 1.2, top + 2.6 + math.sin(a) * 1.1),
                (CAR_X - math.cos(a) * 1.1, 1.2, top + 2.6 - math.sin(a) * 1.1), 0.06, "brass")
        cyl(0.25, 0.4, (CAR_X, 1.0, top + 2.6), "iron_dark", verts=12, rot=(math.radians(90), 0, 0))
    # Horns on the shoulders of the crown and the spire.
    cx = (LEFT + RIGHT) / 2
    for s in (-1, 1):
        base = Vector((cx + s * ((RIGHT - LEFT) / 2 - 3.2), BACK / 2, top + 4.6))
        pts = []
        for k in range(11):
            t = k / 10
            pts.append(base + Vector((s * (math.sin(t * 2.0) * 3.4 - t * t * 1.2), 0, t * 7.0)))
        for k in range(10):
            rod(pts[k], pts[k + 1], 1.05 * (1 - k / 10) + 0.08, "cream", r2=1.05 * (1 - (k + 1) / 10) + 0.08, verts=14)
            ball(1.05 * (1 - (k + 1) / 10) + 0.08, tuple(pts[k + 1]), "cream", seg=12)
    sz = z
    cyl(1.6, 1.2, (cx, BACK / 2, sz), "basalt", verts=8, r2=1.2)
    cyl(1.25, 0.2, (cx, BACK / 2, sz + 1.2), "gold", verts=8)
    cyl(1.0, 7.5, (cx, BACK / 2, sz + 1.4), "basalt", verts=8, r2=0.12, bevel=0.02)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        rod((cx + math.cos(a) * 0.9, BACK / 2 + math.sin(a) * 0.9, sz + 1.4),
            (cx + math.cos(a) * 0.15, BACK / 2 + math.sin(a) * 0.15, sz + 7.0), 0.1, "gold")
    ball(0.45, (cx, BACK / 2, sz + 9.2), "beacon", seg=12)
    marker("light_beacon_9", (cx, BACK / 2 - 1.0, sz + 9.2))


# --- the car, the dressing, the plaque, the skyline ----------------------------------------

@floor
def car():
    """The elevator car: an open-front brass cage with a wood-panelled back, a dome with a dial
    floor indicator (Needle) and a folding scissor gate across the front (Gate, pivot at its
    left edge; the game folds it by scaling x). Origin: the car floor's centre."""
    w, d, h = 4.2, 3.2, 3.7
    slab(-w / 2, w / 2, 0.3, 0.3 + d, -0.3, 0.0, "wood_dark", bevel=0.03)
    slab(-w / 2 + 0.2, w / 2 - 0.2, 0.5, 0.3 + d - 0.2, 0.0, 0.03, "red_dark", bevel=0.0)
    slab(-w / 2, w / 2, 0.3 + d - 0.2, 0.3 + d, 0, h, "mahogany", bevel=0.03)          # back panel
    slab(-w / 2 + 0.3, w / 2 - 0.3, 0.3 + d - 0.24, 0.3 + d - 0.2, 1.0, 1.1, "brass", bevel=0.0)
    for s in (-1, 1):                                                                  # side frames
        x = s * (w / 2 - 0.08)
        for y in (0.38, 0.3 + d - 0.1):
            slab(x - 0.09, x + 0.09, y - 0.09, y + 0.09, 0, h, "brass", bevel=0.02)
        for k in range(5):
            y = 0.5 + k * (d - 0.4) / 4
            rod((x, y, 0), (x, y, h), 0.035, "brass")
        rod((x, 0.38, 1.0), (x, 0.3 + d, 1.0), 0.05, "brass")
    slab(-w / 2 - 0.1, w / 2 + 0.1, 0.2, 0.4 + d, h, h + 0.3, "mahogany", bevel=0.05)   # roof
    slab(-w / 2 - 0.15, w / 2 + 0.15, 0.15, 0.45 + d, h + 0.3, h + 0.4, "brass", bevel=0.02)
    cyl(1.1, 0.7, (0, 0.3 + d / 2, h + 0.4), "brass", verts=16, r2=0.35)
    ring(0.2, 0.05, (0, 0.3 + d / 2, h + 1.25), "iron_dark", rot=(math.radians(90), 0, 0), seg=12)
    # The dial: a half disc over the opening.
    dial = [(math.cos(a) * 0.95, h + 0.42 + math.sin(a) * 0.95) for a in [math.pi * k / 16 for k in range(17)]]
    plate(dial, 0.12, 0.12, "cream", bevel=0.0)
    plate([(math.cos(a) * 1.08, h + 0.36 + math.sin(a) * 1.08) for a in [math.pi * k / 16 for k in range(17)]],
          0.16, 0.12, "brass", bevel=0.0)
    with group("Needle", (0, 0.08, h + 0.42)):
        box((0.08, 0.04, 0.8), (0, 0.08, h + 0.42 + 0.4), "red_dark", bevel=0.0)
        cyl(0.1, 0.06, (0, 0.04, h + 0.42), "brass", verts=10, rot=(math.radians(90), 0, 0))
    ball(0.1, (0, 0.06, h + 0.42), "brass", seg=8)
    # The scissor gate: an accordion of crossed bars, folded by scaling x about its left edge.
    with group("Gate", (-w / 2 + 0.15, 0.25, 0)):
        n = 8
        span = w - 0.3
        for k in range(n):
            x0 = -w / 2 + 0.15 + span * k / n
            x1 = -w / 2 + 0.15 + span * (k + 1) / n
            rod((x0, 0.25, 0.1), (x0, 0.25, h - 0.1), 0.04, "brass", verts=6)
            rod((x0, 0.25, 0.3), (x1, 0.25, h - 0.3), 0.03, "brass", verts=6)
            rod((x0, 0.25, h - 0.3), (x1, 0.25, 0.3), 0.03, "brass", verts=6)
        rod((w / 2 - 0.15, 0.25, 0.1), (w / 2 - 0.15, 0.25, h - 0.1), 0.06, "brass", verts=6)
        rod((-w / 2 + 0.15, 0.25, h - 0.1), (w / 2 - 0.15, 0.25, h - 0.1), 0.04, "brass", verts=6)
        rod((-w / 2 + 0.15, 0.25, 0.1), (w / 2 - 0.15, 0.25, 0.1), 0.04, "brass", verts=6)
    # A lamp in the roof.
    cyl(0.35, 0.15, (0, 0.3 + d / 2, h - 0.15), "lamp", verts=12)
    marker("light_car_1", (0, 1.4, h - 0.6))


@floor
def tape():
    """Dressing for a locked floor, "under renovation": dust sheets hanging in the cut, hazard
    tape across it, a sawhorse barricade with a sign (the game writes on it) and a ladder."""
    e = ROOM_W - 0.2
    # Two strips of hazard tape in a shallow X across the cut, pinned to the walls.
    for (p0, p1) in (((-e, 0.0, 3.3), (e, 0.0, 1.9)), ((-e, 0.0, 1.7), (e, 0.0, 3.1))):
        a, b = Vector(p0), Vector(p1)
        d = b - a
        steps = 14
        for k in range(steps):
            c = a + d * ((k + 0.5) / steps)
            ang = -math.atan2(d.z, d.x)
            box((d.length / steps + 0.01, 0.04, 0.22), tuple(c), "hazard" if k % 2 == 0 else "black", bevel=0.0,
                rot=(0, ang, 0))
    # A dust sheet hanging over the far end.
    pts = [(e - 4.2, ROOM_H - 0.05), (e, ROOM_H - 0.05), (e, 0.5), (e - 1.4, 0.25), (e - 2.9, 0.55), (e - 4.2, 0.35)]
    plate(pts, 0.6, 0.04, "sheet", bevel=0.0)
    rod((e - 4.3, 0.55, ROOM_H - 0.1), (e + 0.1, 0.55, ROOM_H - 0.1), 0.05, "iron_dark")
    # The sawhorse barricade with its sign board, front and centre.
    for s in (-1, 1):
        rod((s * 1.6, -0.4, 0), (s * 1.6, 0.0, 1.2), 0.07, "wood_light")
        rod((s * 1.6, 0.4, 0), (s * 1.6, 0.0, 1.2), 0.07, "wood_light")
    slab(-2.0, 2.0, -0.12, 0.12, 0.9, 1.25, "hazard", bevel=0.02)
    for k in range(6):
        box((0.3, 0.26, 0.36), (-1.75 + k * 0.7, 0.0, 1.07), "black", bevel=0.0, rot=(0, 0.7, 0))
    slab(-1.8, 1.8, -0.1, 0.0, 1.35, 2.35, "cream", bevel=0.03)
    slab(-1.9, 1.9, -0.04, 0.06, 1.28, 2.42, "red_dark", bevel=0.03)
    # A step ladder and a paint bucket.
    rod((-6.6, 2.0, 0), (-6.0, 2.0, 3.0), 0.06, "wood_light")
    rod((-5.4, 2.0, 0), (-6.0, 2.0, 3.0), 0.06, "wood_light")
    for k in range(4):
        z = 0.6 + k * 0.6
        rod((-6.6 + z / 5, 2.0, z), (-5.4 - z / 5, 2.0, z), 0.04, "wood_light")
    cyl(0.32, 0.5, (-4.6, 1.2, 0), "white", verts=12)
    cyl(0.3, 0.04, (-4.6, 1.2, 0.5), "red", verts=12)


@floor
def plaque():
    """A brass grade plaque for the name band of a completed floor (the game writes the grade
    and the stars on it). Origin at its centre, front facing -Y."""
    slab(-1.3, 1.3, -0.08, 0.06, -0.38, 0.38, "brass", bevel=0.05)
    slab(-1.18, 1.18, -0.1, -0.06, -0.3, 0.3, "black", bevel=0.0)
    for x in (-1.18, 1.18):
        for z in (-0.28, 0.28):
            ball(0.05, (x, -0.1, z), "gold", seg=8)


@floor
def skyline():
    """Distant silhouettes for the backdrop, in three flat groups the game colours by depth:
    Far (jagged mountains), Mid (rival towers and a smokestack), Near (rock spires)."""
    rnd = random.Random(21)
    with group("Far", (0, 0, 0)):
        pts = [(-160.0, -10.0)]
        x = -160.0
        while x < 160.0:
            x += rnd.uniform(6.0, 14.0)
            pts.append((x, rnd.uniform(12.0, 34.0) if rnd.random() > 0.3 else rnd.uniform(4.0, 12.0)))
        pts.append((160.0, -10.0))
        plate(list(reversed(pts)), 0.0, 1.0, "rock_dark", bevel=0.0)
    with group("Mid", (0, 0, 0)):
        x = -110.0
        while x < 110.0:
            w = rnd.uniform(5.0, 10.0)
            h = rnd.uniform(14.0, 42.0)
            if abs(x + w / 2) > 26.0:
                plate([(x, -10.0), (x + w, -10.0), (x + w, h), (x + w * 0.5 + rnd.uniform(-1, 1), h + rnd.uniform(3.0, 10.0)), (x, h)][::-1],
                      0.0, 1.0, "rock_dark", bevel=0.0)
                if rnd.random() > 0.5:                                     # a horned top
                    for s in (0.15, 0.85):
                        plate([(x + w * s - 0.6, h - 0.5), (x + w * s + 0.6, h - 0.5), (x + w * s + (1.6 if s > 0.5 else -1.6), h + 3.5)][::-1],
                              0.0, 1.0, "rock_dark", bevel=0.0)
            x += w + rnd.uniform(2.0, 8.0)
    with group("Windows", (0, 0, 0)):
        rnd2 = random.Random(5)
        for k in range(70):
            x = rnd2.uniform(-110.0, 110.0)
            if abs(x) < 28.0:
                continue
            box((0.8, 0.2, 1.2), (x, -0.2, rnd2.uniform(-4.0, 30.0)), "window", bevel=0.0)
    with group("Near", (0, 0, 0)):
        for (x, w, h) in ((-70.0, 8.0, 40.0), (-52.0, 5.0, 26.0), (58.0, 7.0, 34.0), (76.0, 10.0, 48.0)):
            pts = [(x - w, -10.0), (x + w, -10.0)]
            for k in range(1, 6):
                t = k / 6
                pts.append((x + w * (1 - t) + rnd.uniform(-1, 1), h * t))
            pts.append((x + rnd.uniform(-1, 1), h))
            for k in range(5, 0, -1):
                t = k / 6
                pts.append((x - w * (1 - t) + rnd.uniform(-1, 1), h * t))
            plate(list(reversed(pts)), 0.0, 1.0, "rock_dark", bevel=0.0)


# --- build / export / preview -------------------------------------------------------------

def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _groups.clear()
    _markers.clear()
    _group[0] = "body"


def _bake(o) -> None:
    """Store a primitive's palette colour in "Col" and swap to a shared material."""
    if "Col" in o.data.color_attributes:
        return
    src = o.data.materials[0].name.split(".")[0]
    col = (*(PALETTE[src][0] if src in PALETTE else EMISSIVE[src][0]), 1.0)
    attr = o.data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
    for d in attr.data:
        d.color = col
    o.data.color_attributes.active_color = attr
    o.data.materials[0] = _merged_mat(_merged_name(src))


def _join_groups() -> list:
    objs = []
    for name, g in _groups.items():
        parts = g["objs"]
        if not parts:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            bpy.context.view_layer.objects.active = o
            o.select_set(True)
        bpy.ops.object.convert(target="MESH")       # apply bevels / normals
        for o in parts:
            _bake(o)
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active
        o.name = name
        o.data.name = name
        bpy.context.scene.cursor.location = g["pivot"]
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        objs.append(o)
    return objs


def export(name: str, objs: list) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs + _markers:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True,
                              export_vertex_color="ACTIVE")


def preview(name: str, objs: list) -> None:
    for o in objs:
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
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.color = (0.2, 0.08, 0.07)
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
    bpy.ops.object.camera_add(location=center + Vector((size * 0.12, -size * 1.25, size * 0.25)))
    cam = bpy.context.active_object
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = 50
    scene.camera = cam
    os.makedirs(PREVIEW, exist_ok=True)
    scene.render.filepath = os.path.join(PREVIEW, name + ".png")
    bpy.ops.render.render(write_still=True)


def main() -> None:
    names = [n for n in FLOORS if not ONLY or n in ONLY or n.replace("tower_floor_", "").replace("tower_", "") in ONLY]
    for n in names:
        reset()
        theme = n.startswith("tower_floor_") or n == "tower_penthouse"
        _XF[0] = (ROOM_W / DW, ROOM_D / DD) if theme else None
        FLOORS[n]()
        _XF[0] = None
        objs = _join_groups()
        export(n, objs)
        if DO_PREVIEW:
            preview(n, objs)
        tris = 0
        for o in objs:
            o.data.calc_loop_triangles()
            tris += len(o.data.loop_triangles)
        print("TOWER", n, len(objs), "objects", tris, "tris")


main()
