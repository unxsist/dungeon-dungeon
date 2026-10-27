"""Hell, Inc.'s headquarters for the career map (src/campaign/tower_view.gd), modelled
procedurally. In Hell, promotion means going down: HQ is a drab office block on a city street,
and the lift under it goes down through the earth, one basement level per mission, to the core.

  blender -b --factory-startup --python art/blender/tower.py -- [--only NAME,...] [--preview]

Exports game/assets/models/tower_*.glb and, with --preview, renders art/work/tower/<name>.png.

The map is a cross-section of the ground: every level is a room dug into the rock, open at the
front like a doll's house. One model per level theme (tower_floor_<theme>: limbo, sloth,
gluttony, lust, heresy, envy, wrath, lava, greed, pride, fraud, furnace, and office as the
fallback); the game hangs one per campaign mission under tower_surface (the street and the
building) and ends the stack with tower_core (the Executive Suite on the head of the Chairman of
the Board, rising out of the molten core). It gets hotter all the way down.
tower_strata is the cut face of the ground around them (bands of rock, the shaft, the dressing),
tower_car the elevator car, tower_tape the "under excavation" dressing of a locked level,
tower_plaque the grade plaque of a completed one, tower_skyline the city on the horizon.

Same conventions as props.py / landmarks.py (1 unit = 1 game unit, the imp is 2.6 tall, FRONT
faces -Y = +Z in Godot), with this level frame:
  - the room's floor is z = 0, its ceiling z = ROOM_H; the rock slab under it is z in [-SLAB, 0]
    and the next level down stands at z = -FLOOR_H (level_z() places them under the street);
  - the room spans x in [-ROOM_W, ROOM_W] and y in [0 (its open front), ROOM_D]; the ground is
    cut at y = -FACE, so each room sits FACE deep in the rock;
  - the elevator shaft is the column x in [SHAFT_X0, SHAFT_X1] on the left (no slabs: the car
    rides through it), its car centred on x = CAR_X.
Plain colours are baked into vertex colours on three shared materials (paint, gloss, metal), as
in props.py, so a whole level is one mesh with a handful of surfaces. Prop GLBs from
game/assets/models/ are imported and baked into the levels where they fit (`put()`).
Parts created inside `with group(name, pivot):` become separate nodes the game moves (the car's
Gate, Needle and Mercury, the Wheel, the furnace's Fan, the lava Fall) or lights apart (the
strata's bands); empties `light_<kind>_<n>` mark lamps, `fx_steam_<n>` steam and `sign_1` the
street sign. Emissive "seam" (pulsing cracks) and "magma" (flowing lava) get the game's
tower_heat shader.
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
SLAB = 1.5             # the rock between two levels (its face carries the level's nameplate)
FLOOR_H = ROOM_H + SLAB
WALL = 0.6
SHAFT_X1 = -ROOM_W - 0.6
SHAFT_X0 = SHAFT_X1 - 5.4
CAR_X = (SHAFT_X0 + SHAFT_X1) / 2
LEFT = SHAFT_X0 - 0.8  # the old tower's outer faces (the band labels still use RIGHT)
RIGHT = ROOM_W + 0.8
BACK = ROOM_D + WALL
MID_X = (LEFT + RIGHT) / 2
# The cutaway: the ground is cut at y = -FACE (in front of the rooms, which keep y = 0 as their
# open front), so every level sits FACE deep in the rock. Levels go down from the street (z = 0):
# B1's ceiling is TOPSOIL under it, the core (the Executive Suite) CORE_GAP below B12's slab.
FACE = 1.6
TOPSOIL = 4.0
CORE_GAP = 3.0
COUNT = 12             # Campaign.count(): the strata are laid out for twelve levels
EARTH_W = 140.0        # the cross-section's half width
BOTTOM = -125.0        # ...and how deep it goes
# The theme layouts are written for a 20 x 8 design room (DW, DD): positions (not sizes) map
# onto the real room, so furniture keeps its size (see _p() and _a()).
DW = 10.0
DD = 8.0


def level_z(n: int) -> float:
    """The floor of level n (B1..B12; COUNT + 1 is the core; 0 the street)."""
    if n <= 0:
        return 0.0
    z = -(TOPSOIL + ROOM_H) - (min(n, COUNT) - 1) * FLOOR_H
    if n > COUNT:
        z -= FLOOR_H + CORE_GAP
    return z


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
    "ice": ((0.66, 0.86, 0.97), 0.3, 0.0),
    "soot": ((0.1, 0.075, 0.07), 0.9, 0.0),
    "char": ((0.2, 0.13, 0.11), 0.9, 0.0),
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
    "furnace_wall": ((0.3, 0.14, 0.1), 0.9, 0.0),
    "furnace_low": ((0.13, 0.07, 0.06), 0.9, 0.0),
    "furnace_floor": ((0.12, 0.08, 0.07), 0.95, 0.0),
    "office_wall": ((0.9, 0.82, 0.66), 0.85, 0.0),
    "office_low": ((0.55, 0.32, 0.2), 0.8, 0.0),
    "office_floor": ((0.5, 0.18, 0.16), 0.95, 0.0),
    "exec_wall": ((0.36, 0.08, 0.08), 0.6, 0.0),
    "exec_low": ((0.2, 0.06, 0.05), 0.5, 0.0),
    "exec_floor": ((0.1, 0.07, 0.08), 0.3, 0.0),
    "lobby_wall": ((0.62, 0.22, 0.16), 0.7, 0.0),
    # the descent: the street, the building, the rock (chunks match the strata in tower_strata)
    "strata": ((1.0, 1.0, 1.0), 0.95, 0.0),
    "strata_dark": ((0.5, 0.5, 0.55), 0.95, 0.0),
    "concrete": ((0.5, 0.5, 0.5), 0.9, 0.0),
    "concrete_light": ((0.64, 0.63, 0.6), 0.9, 0.0),
    "concrete_dark": ((0.34, 0.34, 0.36), 0.9, 0.0),
    "asphalt": ((0.13, 0.13, 0.15), 0.95, 0.0),
    "paving": ((0.46, 0.46, 0.48), 0.9, 0.0),
    "glass_dark": ((0.09, 0.11, 0.17), 0.3, 0.0),
    "timber": ((0.52, 0.35, 0.2), 0.85, 0.0),
    "timber_dark": ((0.32, 0.21, 0.13), 0.85, 0.0),
    "root": ((0.33, 0.23, 0.15), 0.9, 0.0),
    "leaf_night": ((0.13, 0.24, 0.15), 0.9, 0.0),
    "bone": ((0.88, 0.84, 0.72), 0.7, 0.0),
    "soil_rock": ((0.3, 0.21, 0.15), 0.95, 0.0),
    "clay_rock": ((0.5, 0.37, 0.25), 0.95, 0.0),
    "grey_rock": ((0.44, 0.43, 0.47), 0.95, 0.0),
    "grey_rock_dark": ((0.32, 0.31, 0.35), 0.95, 0.0),
    "ochre_rock": ((0.66, 0.47, 0.25), 0.95, 0.0),
    "rust_rock": ((0.56, 0.27, 0.16), 0.95, 0.0),
    "red_rock": ((0.5, 0.15, 0.11), 0.95, 0.0),
    "lava_rock": ((0.2, 0.11, 0.1), 0.95, 0.0),
    "basalt_rock": ((0.12, 0.08, 0.08), 0.9, 0.0),
    "obsidian": ((0.07, 0.05, 0.06), 0.25, 0.0),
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
    "window_cool": ((0.7, 0.84, 1.0), 0.5),
    "streetlamp": ((1.0, 0.72, 0.38), 5.0),
    "eye": ((1.0, 0.08, 0.03), 1.1),
    # The heat (TowerView gives these their own shaders: seams pulse, magma flows).
    "seam": ((1.0, 0.38, 0.08), 3.0),
    "magma": ((1.0, 0.45, 0.08), 3.0),
    "molten": ((1.0, 0.86, 0.5), 4.0),
    "eye_hot": ((1.0, 0.75, 0.3), 6.0),
}
# Kept as their own materials in the game (animated, recoloured or see-through).
KEEP = set(EMISSIVE) | {"gold", "sheet", "strata"}
# Colours that share another's material (their colour stays in the vertex colours): the strata
# shader multiplies its bands by them.
SHARE = {"strata_dark": "strata"}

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
    if name in SHARE:
        return SHARE[name]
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
    smooth = smooth and not material.startswith("strata")    # the cut face: flat, its shader reads the normal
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
    # The slab under the room and the room's floor finish. (The rock around the room, its cut
    # face and the shaft's walls are tower_strata's; the shell is only what's dug out.)
    slab(SHAFT_X1, ROOM_W, 0.02, BACK, -SLAB, 0, "concrete_dark", bevel=0.0)
    slab(-ROOM_W, ROOM_W, 0.02, ROOM_D, -0.06, 0.02, floor, bevel=0.0)
    # Back wall: wallpaper, a wainscot and a rail.
    slab(SHAFT_X1, ROOM_W, ROOM_D, BACK, 0, ROOM_H, "concrete_dark", bevel=0.0)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.04, ROOM_D, 0.0, ROOM_H, wall, bevel=0.0)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.1, ROOM_D, 0.0, 1.6, low, bevel=0.0)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.16, ROOM_D, 1.6, 1.72, "wood_dark", bevel=0.02)
    slab(-ROOM_W, ROOM_W, ROOM_D - 0.14, ROOM_D, ROOM_H - 0.22, ROOM_H, "cream", bevel=0.0)   # cornice
    # Right wall.
    slab(ROOM_W - 0.04, ROOM_W, 0.3, ROOM_D, 0.0, ROOM_H, wall, bevel=0.0)
    slab(ROOM_W - 0.1, ROOM_W, 0.3, ROOM_D, 0.0, 1.6, low, bevel=0.0)
    slab(ROOM_W - 0.16, ROOM_W, 0.3, ROOM_D, 1.6, 1.72, "wood_dark", bevel=0.02)
    # Left wall between the room and the shaft, with the landing doorway.
    x0, x1 = SHAFT_X1, -ROOM_W
    slab(x0, x1, 0, 1.0, 0, ROOM_H, "concrete_dark", bevel=0.03)
    slab(x0, x1, 3.8, BACK, 0, ROOM_H, "concrete_dark", bevel=0.03)
    slab(x0, x1, 1.0, 3.8, 4.4, ROOM_H, "concrete_dark", bevel=0.03)
    slab(x1, x1 + 0.04, 3.8, ROOM_D, 0.0, ROOM_H, wall, bevel=0.0)
    slab(x1, x1 + 0.1, 3.8, ROOM_D, 0.0, 1.6, low, bevel=0.0)
    for y in (1.0, 3.8):                       # the doorway's brass jambs
        slab(x1 - 0.05, x1 + 0.12, y - 0.1, y + 0.1, 0, 4.5, "brass", bevel=0.02)
    slab(x1 - 0.05, x1 + 0.12, 0.9, 3.9, 4.4, 4.6, "brass", bevel=0.02)
    shaft()
    nameplate()
    # Lamps.
    if lamps == "pendant":
        for x in (-4.2, 4.2):
            pendant(x, ROOM_D * 0.5, shade)
    elif lamps == "panel":
        for x in (-4.8, 0.0, 4.8):
            panel_light(x, ROOM_D * 0.5, w=2.2)
    marker("light_%s_1" % light, (-3.8, 3.2, ROOM_H - 1.2))
    marker("light_%s_2" % light, (3.8, 3.2, ROOM_H - 1.2))


def shaft() -> None:
    """One level's landing in the shaft (the shaft's rock, rails and ties are tower_strata's): a
    brass sill, a steel crossbeam at the back and a caged lamp."""
    slab(SHAFT_X0, SHAFT_X1, -0.02, 0.25, -0.35, 0.0, "brass", bevel=0.02)
    slab(SHAFT_X0, SHAFT_X1, -0.02, 0.6, -0.9, -0.35, "iron_dark", bevel=0.02)
    slab(SHAFT_X0, SHAFT_X1, ROOM_D - 0.1, ROOM_D + 0.2, -0.7, -0.3, "iron_dark", bevel=0.02)


def nameplate() -> None:
    """The level's nameplates on the cut face under the room: a long enamel plate for the region
    (the game writes it) and a small one for the level number at the shaft's corner."""
    y = -FACE
    z = -SLAB / 2
    for (x0, x1) in ((-6.4, 5.4), (-9.25, -7.15)):
        slab(x0 - 0.1, x1 + 0.1, y - 0.1, y + 0.05, z - 0.42, z + 0.42, "brass", bevel=0.04)
        slab(x0, x1, y - 0.14, y - 0.06, z - 0.33, z + 0.33, "black", bevel=0.02)
        for x in (x0 + 0.18, x1 - 0.18):
            ball(0.06, (x, y - 0.14, z), "brass", seg=8)


# --- floors -------------------------------------------------------------------------------

FLOORS = {}


PIECES = {"surface", "strata", "core", "car", "tape", "plaque", "skyline"}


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
def furnace():
    """The Burn Rate: the furnace room, the hottest office in the company. The floor glows
    through its cracks, filing cabinets melt into puddles, the water cooler boils, a desk has
    gone red-hot (hot desking), the wall thermometer has burst and a fan turns bravely at it,
    doing nothing (`Fan`: the game spins it). The thermostat is at maximum, with a sticky note."""
    shell("furnace", light="dim", lamps="none")
    # The floor: charred, cracked, glowing through, with a hole of magma at the front.
    rnd = random.Random(12)
    for (x, y, steps) in ((-7.5, 1.0, 6), (-2.0, 0.6, 7), (3.5, 1.4, 6), (7.0, 0.8, 5), (0.5, 4.2, 5)):
        q = (x, y)
        for k in range(steps):
            n = (q[0] + rnd.uniform(-1.3, 1.3), q[1] + rnd.uniform(0.5, 1.1))
            if n[1] > DD - 0.4:
                break
            rod((q[0], q[1], 0.03), (n[0], n[1], 0.03), 0.07, "seam", verts=6)
            q = n
    ball(1.1, (-4.6, 1.5, -0.02), "magma", scale=(1.5, 0.7, 0.08), seg=16)
    for k in range(7):
        a = k * math.tau / 7 + rnd.uniform(-0.2, 0.2)
        ball(0.32, (-4.6 + math.cos(a) * 1.75, 1.5 + math.sin(a) * 0.85, 0.02), "char", scale=(1.3, 1.0, 0.3), seg=8)
    # Glowing seams down the back wall: the heat coming through.
    for (x, z) in ((-1.4, 5.0), (6.2, 4.8), (-9.0, 4.4)):
        q = (x, z)
        for k in range(4):
            n = (q[0] + rnd.uniform(-0.5, 0.5), q[1] - rnd.uniform(0.6, 1.0))
            rod((q[0], DD - 0.12, q[1]), (n[0], DD - 0.12, n[1]), 0.05, "seam", verts=6)
            q = n
    # Three filing cabinets melting into puddles (sagging tops, drips, a glowing puddle each).
    for k, x in enumerate((-8.6, -7.1, -5.7)):
        h = (1.7, 1.25, 0.8)[k]
        lean = (0.0, -0.08, 0.14)[k]
        box((0.9, 0.8, h), (x, 7.0, h / 2), "grey", bevel=0.08, rot=(0, lean, 0))
        ball(0.55, (x + lean * h * 0.5, 7.0, h - 0.02), "grey", scale=(0.95, 0.85, 0.45), seg=14)
        for j in range(2):
            box((0.36, 0.06, 0.08), (x + lean * h * (0.3 + 0.3 * j), 6.58, h * (0.32 + 0.33 * j)), "chrome", bevel=0.01,
                rot=(0, lean, 0))
        for j in range(3):
            dx = -0.3 + j * 0.3
            ln = 0.25 + 0.3 * ((j + k) % 3)
            rod((x + dx, 6.56, h - 0.15), (x + dx, 6.56, h - 0.15 - ln), 0.06, "grey", verts=6, r2=0.04)
        ball(0.75, (x + 0.1, 6.5, 0.0), "grey", scale=(1.25, 0.8, 0.08), seg=14)
        ball(0.4, (x + 0.1, 6.4, 0.03), "hot_metal", scale=(1.3, 0.8, 0.06), seg=10)
    # The water cooler, boiling: bubbles in the bottle and a little steam.
    put("water_cooler", (-3.4, 7.1, 0))
    for (dx, z, r) in ((-0.1, 1.85, 0.08), (0.12, 2.05, 0.06), (0.0, 2.25, 0.1), (-0.14, 2.45, 0.05)):
        ball(r, (-3.4 + dx, 6.75, z), "white", seg=8)
    marker("fx_steam_1", (-3.4, 7.1, 2.9))
    # Hot desking: a desk gone red-hot, its monitor drooping over the edge, the chair a puddle.
    slab(-0.6, 2.8, 5.6, 6.8, 1.0, 1.12, "hot_metal", bevel=0.02)
    for x in (-0.45, 2.65):
        slab(x - 0.07, x + 0.07, 5.7, 6.7, 0.0, 1.0, "iron_dark", bevel=0.02)
    box((0.95, 0.1, 0.62), (1.0, 6.25, 1.5), "grey_dark", bevel=0.06, rot=(math.radians(-18), 0.25, 0))
    box((0.8, 0.04, 0.48), (1.0, 6.18, 1.5), "screen", bevel=0.0, rot=(math.radians(-18), 0.25, 0))
    rod((1.3, 5.75, 1.15), (1.32, 5.62, 0.6), 0.05, "grey_dark", verts=6, r2=0.03)
    ball(0.6, (1.2, 4.7, 0.0), "black", scale=(1.2, 0.9, 0.14), seg=12)
    rod((1.2, 4.9, 0.05), (1.4, 5.1, 0.7), 0.04, "iron", verts=6)
    # The wall thermometer, burst at the top, and the fan turning bravely at it.
    tx = 5.0
    slab(tx - 0.3, tx + 0.3, DD - 0.12, DD - 0.04, 1.4, 4.6, "cream", bevel=0.05)
    cyl(0.1, 2.9, (tx, DD - 0.18, 1.6), "red", verts=10, bevel=0.0)
    ball(0.3, (tx, DD - 0.18, 1.6), "red", seg=12)
    ball(0.38, (tx, DD - 0.22, 4.75), "red", scale=(1.3, 0.6, 0.9), seg=12)
    for (dx, ln) in ((-0.25, 0.7), (0.2, 1.1), (0.05, 0.4)):
        rod((tx + dx, DD - 0.22, 4.6), (tx + dx, DD - 0.22, 4.6 - ln), 0.05, "red", verts=6, r2=0.03)
    for k in range(6):
        slab(tx + 0.12, tx + 0.26, DD - 0.13, DD - 0.11, 1.9 + k * 0.45, 1.94 + k * 0.45, "black", bevel=0.0)
    fx, fy = 3.2, 4.4
    cyl(0.4, 0.08, (fx, fy, 0), "iron_dark", verts=14, bevel=0.0)
    rod((fx, fy, 0.05), (fx, fy, 2.4), 0.05, "chrome")
    box((0.32, 0.4, 0.3), (fx, fy + 0.2, 2.5), "grey_light", bevel=0.06)
    hx, hy = _a(fx, fy - 0.05)
    with group("Fan", (hx, hy, 2.55)), _raw():
        ring(0.62, 0.025, (hx, hy, 2.55), "chrome", rot=(math.radians(90), 0, 0), seg=20)
        ball(0.11, (hx, hy - 0.04, 2.55), "grey_light", seg=8)
        for k in range(3):
            a = k * math.tau / 3
            box((0.5, 0.03, 0.2), (hx + math.cos(a) * 0.3, hy, 2.55 + math.sin(a) * 0.3), "teal", bevel=0.02,
                rot=(0.35, -a, 0))
    ring(0.62, 0.025, (fx, fy - 0.12, 2.55), "chrome", rot=(math.radians(90), 0, 0), seg=20)
    # The thermostat at maximum, with a sticky note on it.
    slab(7.4, 8.2, DD - 0.12, DD - 0.04, 2.6, 3.4, "beige", bevel=0.04)
    cyl(0.25, 0.08, (7.8, DD - 0.12, 3.0), "red", verts=14, bevel=0.0, rot=(math.radians(90), 0, 0))
    slab(7.75, 7.85, DD - 0.22, DD - 0.18, 3.0, 3.24, "black", bevel=0.0)
    box((0.5, 0.03, 0.5), (8.45, DD - 0.16, 3.25), "yellow", bevel=0.0, rot=(0, 0.2, 0))
    # A dead plant, and papers that have curled up in the heat.
    cyl(0.32, 0.6, (8.9, 3.0, 0), "terracotta", verts=14, r2=0.24)
    for k in range(4):
        rod((8.9, 3.0, 0.55), (8.9 + math.cos(k * 1.6) * 0.45, 3.0 + math.sin(k * 1.6) * 0.3, 1.2 + 0.15 * k), 0.035, "char",
            verts=5)
    papers(6.6, 2.0, n=6, seed=9, spread=1.0)
    # A single caged work light in place of the ceiling panels (they melted).
    rod((-1.0, 3.6, ROOM_H), (-1.0, 3.6, ROOM_H - 0.9), 0.03, "black")
    ball(0.22, (-1.0, 3.6, ROOM_H - 1.05), "lamp", seg=10)
    ring(0.25, 0.025, (-1.0, 3.6, ROOM_H - 1.05), "iron_dark", seg=10)
    ring(0.25, 0.025, (-1.0, 3.6, ROOM_H - 1.05), "iron_dark", rot=(math.radians(90), 0, 0), seg=10)
    marker("light_lava_3", (-4.6, 1.8, 0.7))


# --- the surface, the strata, the core ----------------------------------------------------

def _windows(x0, x1, z0, z1, y, cols, rows, material="window", w=0.5, h=0.9):
    for i in range(cols):
        for j in range(rows):
            x = x0 + (x1 - x0) * (i + 0.5) / cols
            z = z0 + (z1 - z0) * (j + 0.5) / rows
            box((w, 0.08, h), (x, y, z), material, bevel=0.0)


# The street building: a drab three-storey office over the shaft, with the lift's motor room on
# the roof. Its front is at y = 0 (the rooms' front line), the pavement runs out to the cut.
BX0 = SHAFT_X0 - 2.6
BX1 = 1.8
BD = 11.0
GF = 5.6               # the ground floor
STOREY = 3.5
ROOF = GF + 2 * STOREY
LOBBY = (SHAFT_X0 - 0.3, SHAFT_X1 + 0.3, 6.0)   # the lift lobby behind its window: x0, x1, depth


@floor
def surface():
    """Street level, seen from outside: the pavement (cut at the front), a grey 1970s office
    block with ribbon windows (a few still lit), a lit lift lobby behind a tall window (the car
    waits there), a revolving door under a canopy and a modest sign board (the game writes
    HELL, INC. on it at the `sign_1` marker), the motor room on the roof with the winding wheel
    (Wheel) behind its window, a TV aerial with a red light. On the pavement: a street lamp, a
    tree, a bin and a fire hydrant. Unremarkable on purpose."""
    # The pavement and its bed (their cut faces top the cross-section), asphalt far behind.
    slab(-EARTH_W, EARTH_W, -FACE - 0.08, 16.0, -0.22, 0.0, "paving", bevel=0.0)
    slab(-EARTH_W, EARTH_W, -FACE - 0.07, 16.0, -0.5, -0.22, "concrete_dark", bevel=0.0)
    slab(-EARTH_W, EARTH_W, 16.0, 90.0, -0.5, -0.02, "asphalt", bevel=0.0)
    for k in range(-26, 22):                                                   # paving joints
        x = k * 1.6 + 0.3
        slab(x - 0.03, x + 0.03, -FACE - 0.02, 0.0 if BX0 < x < BX1 else 4.0, 0.0, 0.006, "concrete_dark", bevel=0.0)
    slab(-EARTH_W, EARTH_W, -FACE - 0.08, -FACE + 0.12, 0.0, 0.03, "concrete_light", bevel=0.0)  # the edge
    # The block: solid around the lift lobby (x0..x1, 0..depth, under GF), which is open.
    lx0, lx1, ld = LOBBY
    slab(BX0, lx0, 0.3, BD, 0.0, ROOF, "concrete", bevel=0.05)
    slab(lx1, BX1, 0.3, BD, 0.0, ROOF, "concrete", bevel=0.05)
    slab(lx0, lx1, 0.3, BD, GF, ROOF, "concrete", bevel=0.0)
    slab(lx0, lx1, ld, BD, 0.0, GF, "concrete", bevel=0.0)
    # Inside the lobby: cream walls, a terrazzo floor, a ceiling light, a call button panel.
    slab(lx0, lx1, ld - 0.06, ld, 0.0, GF, "cream", bevel=0.0)
    slab(lx0, lx0 + 0.06, 0.3, ld, 0.0, GF, "cream", bevel=0.0)
    slab(lx1 - 0.06, lx1, 0.3, ld, 0.0, GF, "cream", bevel=0.0)
    slab(lx0, lx1, 0.0, ld, 0.0, 0.03, "beige", bevel=0.0)
    slab(lx0, lx1, 0.3, ld, GF - 0.04, GF, "grey_light", bevel=0.0)
    box((2.2, 0.6, 0.06), (CAR_X, 4.6, GF - 0.07), "lamp", bevel=0.0)
    box((0.3, 0.06, 0.5), (lx1 - 0.6, 0.6, 1.6), "brass", bevel=0.01)
    ball(0.06, (lx1 - 0.6, 0.56, 1.72), "led", seg=8)
    # The facade: concrete with ribbon windows over a glassy ground floor.
    y = 0.0
    slab(BX0, BX1, y, 0.3, GF - 0.6, GF + 1.0, "concrete_light", bevel=0.04)   # first spandrel
    for k in range(2):
        z0 = GF + k * STOREY
        slab(BX0, BX1, y, 0.3, z0 + STOREY - 0.35, z0 + STOREY + (0.55 if k == 0 else 0.4), "concrete_light", bevel=0.04)
        n = 10
        lit = ({1: "window", 4: "window_cool", 7: "window"}, {3: "window", 8: "window_cool"})[k]
        for i in range(n):
            x0 = BX0 + 0.5 + i * (BX1 - BX0 - 1.0) / n
            x1 = x0 + (BX1 - BX0 - 1.0) / n - 0.22
            slab(x0, x1, y - 0.02, 0.3, z0 + 1.0, z0 + STOREY - 0.35, lit.get(i, "glass_dark"), bevel=0.0)
            slab(x1, x1 + 0.22, y - 0.06, 0.3, z0 + 1.0, z0 + STOREY - 0.35, "concrete_dark", bevel=0.02)
            if lit.get(i) == "window_cool" and k == 0:
                # Someone working late: a head and a monitor against the glow.
                ball(0.24, ((x0 + x1) / 2 - 0.25, y - 0.05, z0 + 1.6), "black", scale=(1, 0.3, 1.15), seg=10)
                slab((x0 + x1) / 2 - 0.4, (x0 + x1) / 2 - 0.1, y - 0.06, y - 0.02, z0 + 1.0, z0 + 1.42, "black", bevel=0.0)
                slab((x0 + x1) / 2 + 0.05, (x0 + x1) / 2 + 0.55, y - 0.06, y - 0.02, z0 + 1.15, z0 + 1.5, "black", bevel=0.0)
        slab(BX0, BX0 + 0.5, y - 0.06, 0.3, z0 + 1.0, z0 + STOREY - 0.35, "concrete_dark", bevel=0.02)
    # The roof: a parapet with a coping.
    slab(BX0, BX1, -0.05, BD, ROOF, ROOF + 0.55, "concrete", bevel=0.04)
    slab(BX0 - 0.1, BX1 + 0.1, -0.12, BD + 0.1, ROOF + 0.55, ROOF + 0.7, "concrete_light", bevel=0.03)
    # Ground floor: the lift window, a pier, the entrance, a lit reception window, a service door.
    gx0, gx1 = SHAFT_X0, SHAFT_X1
    slab(BX0, gx0, y, 0.3, 0.0, GF - 0.6, "concrete", bevel=0.03)
    slab(gx0, gx1, y, 0.3, 5.1, GF - 0.6, "concrete", bevel=0.0)
    for x in (gx0, gx1):
        slab(x - 0.12, x + 0.12, y - 0.08, 0.3, 0.0, 5.1, "steel", bevel=0.02)
    slab(gx0 - 0.12, gx1 + 0.12, y - 0.08, 0.3, 5.0, 5.18, "steel", bevel=0.02)
    slab(gx1, -7.2, y, 0.3, 0.0, GF - 0.6, "concrete", bevel=0.03)
    slab(-1.8, BX1, y, 0.3, 0.0, 0.6, "concrete", bevel=0.03)
    slab(-1.8, BX1, y, 0.3, 4.4, GF - 0.6, "concrete", bevel=0.03)
    slab(-1.6, BX1 - 0.2, y + 0.02, 0.3, 0.6, 4.4, "window", bevel=0.0)          # reception, lit
    for x in (-0.2, 1.0):
        slab(x - 0.07, x + 0.07, y - 0.06, 0.3, 0.6, 4.4, "steel", bevel=0.01)
    slab(-1.0, 0.3, y - 0.04, y, 1.4, 2.1, "black", bevel=0.0)                   # a receptionist's head and desk
    ball(0.26, (-0.45, y - 0.05, 2.45), "black", scale=(1, 0.3, 1.15), seg=10)
    slab(BX0 + 0.5, BX0 + 1.9, y - 0.05, y, 0.0, 2.6, "iron_dark", bevel=0.02)    # service door
    box((0.5, 0.04, 0.12), (BX0 + 1.2, y - 0.08, 2.75), "cream", bevel=0.0)
    # The entrance: a revolving door under a canopy, the sign board over it.
    ex = -4.5
    slab(-7.2, -1.8, y, 0.3, 4.2, GF - 0.6, "concrete", bevel=0.0)
    slab(-7.2, -1.8, y + 0.04, 0.3, 0.0, 4.2, "window", bevel=0.0)
    cyl(1.66, 0.18, (ex, -0.2, 3.5), "steel", verts=24, bevel=0.02)
    cyl(1.66, 0.08, (ex, -0.2, 0.0), "steel", verts=24, bevel=0.0)
    for a in (20, 110):
        box((3.1, 0.07, 3.3), (ex, -0.2, 1.75), "steel", bevel=0.0, rot=(0, 0, math.radians(a)))
        box((2.9, 0.04, 3.1), (ex, -0.2, 1.75), "glass_dark", bevel=0.0, rot=(0, 0, math.radians(a)))
    for a in (200, 250, 290, 340):
        rod((ex + math.cos(math.radians(a)) * 1.62, -0.2 + math.sin(math.radians(a)) * 1.62, 0.0),
            (ex + math.cos(math.radians(a)) * 1.62, -0.2 + math.sin(math.radians(a)) * 1.62, 3.5), 0.05, "steel")
    rod((ex, -0.2, 0.0), (ex, -0.2, 3.5), 0.09, "steel")
    slab(-7.6, -1.4, -1.3, 0.3, 3.9, 4.2, "concrete_light", bevel=0.04)          # canopy
    slab(-6.9, -2.1, -0.16, 0.0, 4.35, 5.05, "black", bevel=0.03)                 # the sign board
    slab(-7.0, -2.0, -0.12, 0.02, 4.28, 5.12, "steel", bevel=0.02)
    marker("sign_1", (ex, -0.2, 4.7))
    # The motor room on the roof, over the shaft: open at the front so the wheel shows.
    mx0, mx1 = SHAFT_X0 - 0.4, SHAFT_X1 + 0.4
    mz = ROOF + 0.55
    slab(mx0, mx1, 3.4, 6.5, mz, mz + 4.0, "concrete", bevel=0.04)
    for x in (mx0, mx1 - 0.4):
        slab(x, x + 0.4, 0.4, 3.4, mz, mz + 4.0, "concrete", bevel=0.04)
    slab(mx0, mx1, 0.4, 3.4, mz + 3.3, mz + 4.0, "concrete", bevel=0.04)
    slab(mx0 - 0.1, mx1 + 0.1, 0.3, 6.6, mz + 4.0, mz + 4.15, "concrete_light", bevel=0.03)
    slab(mx0 + 0.4, mx1 - 0.4, 3.3, 3.4, mz, mz + 3.3, "grey_dark", bevel=0.0)
    box((1.6, 1.2, 0.9), (CAR_X + 1.2, 2.6, mz + 0.45), "green_dark", bevel=0.08)  # the motor
    cyl(0.25, 1.1, (CAR_X + 0.4, 2.6, mz + 0.9), "iron", verts=12, rot=(0, math.radians(90), 0))
    box((0.5, 0.06, 0.7), (mx1 - 1.0, 3.25, mz + 1.6), "hazard", bevel=0.0)        # DANGER sign
    wz = mz + 2.0
    with group("Wheel", (CAR_X, 1.6, wz)):
        ring(1.1, 0.12, (CAR_X, 1.6, wz), "brass", rot=(math.radians(90), 0, 0), seg=24)
        for k in range(4):
            a = k * math.pi / 4
            rod((CAR_X + math.cos(a) * 1.1, 1.6, wz + math.sin(a) * 1.1),
                (CAR_X - math.cos(a) * 1.1, 1.6, wz - math.sin(a) * 1.1), 0.06, "brass")
        cyl(0.25, 0.4, (CAR_X, 1.4, wz), "iron_dark", verts=12, rot=(math.radians(90), 0, 0))
    rod((CAR_X, 1.6, wz), (CAR_X, 3.3, wz), 0.12, "iron")
    marker("light_dim_1", (CAR_X, 1.2, mz + 3.0))
    # Rooftop clutter: an air-conditioning box and a TV aerial with a red light.
    slab(-4.6, -1.6, 4.0, 7.0, ROOF + 0.55, ROOF + 1.9, "grey_light", bevel=0.06)
    cyl(0.9, 0.05, (-3.1, 3.98, ROOF + 1.2), "grey_dark", verts=16, rot=(math.radians(90), 0, 0))
    rod((0.4, 5.0, ROOF + 0.55), (0.4, 5.0, ROOF + 5.6), 0.06, "iron_dark")
    for k, w in enumerate((1.6, 1.2, 0.8)):
        rod((0.4 - w / 2, 5.0, ROOF + 4.2 + k * 0.5), (0.4 + w / 2, 5.0, ROOF + 4.2 + k * 0.5), 0.035, "iron_dark")
    ball(0.12, (0.4, 5.0, ROOF + 5.7), "led", seg=8)
    # The pavement: a street lamp, a tree in its grate, a bin, a fire hydrant.
    lx = 5.6
    cyl(0.26, 0.6, (lx, -0.8, 0.0), "iron_dark", verts=12, r2=0.16)
    rod((lx, -0.8, 0.5), (lx, -0.8, 6.9), 0.1, "iron_dark")
    rod((lx, -0.8, 6.9), (lx - 1.3, -0.8, 7.2), 0.07, "iron_dark")
    cyl(0.5, 0.35, (lx - 1.5, -0.8, 6.85), "iron_dark", verts=14, r2=0.2)
    cyl(0.36, 0.08, (lx - 1.5, -0.8, 6.8), "streetlamp", verts=14)
    marker("light_street_1", (lx - 1.5, -1.0, 6.0))
    tx = 13.2
    slab(tx - 0.8, tx + 0.8, -1.4, 0.2, 0.0, 0.03, "iron_dark", bevel=0.0)
    cyl(0.24, 3.2, (tx, -0.6, 0.0), "root", verts=10, r2=0.16)
    rod((tx, -0.6, 2.4), (tx + 0.9, -0.6, 3.4), 0.1, "root")
    rod((tx, -0.6, 2.7), (tx - 0.8, -0.6, 3.6), 0.09, "root")
    for (dx, dz, r) in ((0.0, 4.4, 1.5), (-1.1, 3.8, 1.1), (1.2, 3.9, 1.15), (0.3, 5.3, 1.0)):
        ball(r, (tx + dx, -0.6, dz), "leaf_night", scale=(1, 0.85, 0.85), seg=12)
    cyl(0.36, 1.0, (8.4, -0.8, 0.0), "grey_dark", verts=14, r2=0.32)
    cyl(0.4, 0.1, (8.4, -0.8, 1.0), "grey", verts=14)
    hx = BX0 - 2.4
    cyl(0.24, 0.75, (hx, -0.8, 0.0), "red", verts=12)
    ball(0.24, (hx, -0.8, 0.75), "red", seg=10)
    cyl(0.32, 0.1, (hx, -0.8, 0.5), "red_dark", verts=12)
    for s in (-1, 1):
        rod((hx, -0.8, 0.45), (hx + s * 0.38, -0.8, 0.45), 0.09, "red")
    marker("light_warm_1", (CAR_X, 2.2, 4.2))
    marker("light_warm_2", (ex, -0.3, 3.0))


# --- the strata ----

# The bands of rock, top down: [name, top z, chunk colour]. It gets hotter all the way down: cool
# grey under the street, warm ochre, rust, red, glowing basalt, orange magma and the white-hot
# molten core. The strata shader (game/shaders/tower_strata.gdshader) draws the same bands on the
# cut face (keep in step).
BANDS = [
    ("soil", 0.0, "soil_rock"),
    ("clay", -2.6, "clay_rock"),
    ("grey", -6.0, "grey_rock"),
    ("ochre", -17.6, "ochre_rock"),
    ("rust", -31.0, "rust_rock"),
    ("red", -44.4, "red_rock"),
    ("basalt", -57.8, "basalt_rock"),
    ("magma", -71.2, "lava_rock"),
    ("molten", -86.0, "obsidian"),
]


def band_rock(z: float) -> str:
    rock = BANDS[0][2]
    for _, top, c in BANDS:
        if z <= top:
            rock = c
    return rock


def _group_of(z: float) -> str:
    """The node a row of rock goes in (each lights only what's near it)."""
    if z > level_z(3) - SLAB - 0.01:
        return "Upper"
    if z > level_z(7) - SLAB - 0.01:
        return "Warm"
    if z > level_z(11) - SLAB - 0.01:
        return "Lava"
    return "Molten"


def chunk(x, z, r, material=None, seed=1, sx=1.3, sz=0.8, out=0.32):
    """A rough rock jutting out of the cut face (an irregular beveled slab)."""
    rnd = random.Random(seed)
    pts = []
    n = 7
    for k in range(n):
        a = k * math.tau / n + rnd.uniform(-0.25, 0.25)
        q = r * rnd.uniform(0.78, 1.12)
        pts.append((x + math.cos(a) * q * sx, z + math.sin(a) * q * sz))
    plate(list(reversed(pts)), -FACE - out, out + 0.2, material or band_rock(z), bevel=min(0.12, r * 0.12))


def crack(x, z, steps, seed, down=True, r=0.05):
    """A glowing seam on the cut face (material "seam": the game pulses it)."""
    rnd = random.Random(seed)
    q = (x, z)
    for k in range(steps):
        n = (q[0] + rnd.uniform(-0.9, 0.9), q[1] + (-1 if down else 1) * rnd.uniform(0.35, 0.8))
        rod((q[0], -FACE - 0.03, q[1]), (n[0], -FACE - 0.03, n[1]), r * (1.0 - 0.5 * k / steps), "seam", verts=6)
        if rnd.random() < 0.3:
            m = (n[0] + rnd.uniform(-0.8, 0.8), n[1] - rnd.uniform(0.2, 0.5))
            rod((n[0], -FACE - 0.03, n[1]), (m[0], -FACE - 0.03, m[1]), r * 0.5, "seam", verts=6)
        q = n


def pipe_end(x, z, r, rim, inner="black"):
    """A pipe or cable cut across: a rim and a dark bore, flush with the face."""
    ring(r, min(0.16, r * 0.22), (x, -FACE - 0.04, z), rim, rot=(math.radians(90), 0, 0), seg=20)
    cyl(r, 0.1, (x, -FACE + 0.02, z), inner, verts=20, bevel=0.0, rot=(math.radians(90), 0, 0))


def level_frame(n: int) -> None:
    """The lining of level n's opening, by depth: mine timbers near the top, then a concrete
    bunker frame, riveted iron in the basalt, and red-hot iron at the bottom (B12)."""
    z0 = level_z(n)
    z1 = z0 + ROOM_H
    y = -FACE
    w = ROOM_W
    if n <= 3:
        for s in (-1, 1):
            slab(s * w - 0.38, s * w + 0.18, y - 0.36, y + 0.3, z0, z1 - 0.2, "timber", bevel=0.07)
            rod((s * (w - 0.05), y - 0.2, z1 - 1.5), (s * (w - 1.3), y - 0.2, z1 - 0.25), 0.13, "timber_dark", verts=8)
        slab(-w - 0.7, w + 0.7, y - 0.42, y + 0.3, z1 - 0.38, z1 + 0.22, "timber", bevel=0.08)
        for x in (-w * 0.5, w * 0.5):
            rod((x, y - 0.3, z1 - 0.38), (x, y - 0.3, z1 - 0.8), 0.02, "black", verts=6)
            ball(0.13, (x, y - 0.3, z1 - 0.88), "lamp", seg=10)
    elif n <= 7:
        for s in (-1, 1):
            slab(s * w - 0.5, s * w + 0.14, y - 0.32, y + 0.25, z0 - 0.05, z1, "concrete", bevel=0.12)
            slab(s * w - 0.42, s * w + 0.06, y - 0.36, y - 0.3, z0 + 0.4, z0 + 1.6, "hazard", bevel=0.0)
            for k in range(3):
                slab(s * w - 0.42, s * w + 0.06, y - 0.37, y - 0.3, z0 + 0.55 + k * 0.4, z0 + 0.72 + k * 0.4, "black",
                     bevel=0.0)
        slab(-w - 0.5, w + 0.5, y - 0.36, y + 0.25, z1 - 0.3, z1 + 0.5, "concrete", bevel=0.12)
        slab(-w - 0.4, w + 0.4, y - 0.4, y - 0.34, z1 + 0.32, z1 + 0.4, "concrete_dark", bevel=0.0)
        rod((-w - 0.3, y - 0.42, z1 + 0.3), (w + 0.3, y - 0.42, z1 + 0.3), 0.06, "iron_dark", verts=8)
        for x in (-5.2, 5.2):
            rod((x, y - 0.42, z1 + 0.3), (x, y - 0.42, z1 - 0.38), 0.035, "iron_dark", verts=6)
            ball(0.11, (x, y - 0.42, z1 - 0.5), "lamp", seg=10)
            ring(0.13, 0.022, (x, y - 0.42, z1 - 0.5), "iron_dark", seg=10)
            ring(0.13, 0.022, (x, y - 0.42, z1 - 0.5), "iron_dark", rot=(math.radians(90), 0, 0), seg=10)
    elif n <= 11:
        for s in (-1, 1):
            x = s * w - s * 0.08
            slab(x - 0.34, x + 0.34, y - 0.34, y - 0.2, z0, z1, "iron_dark", bevel=0.03)
            slab(x - 0.09, x + 0.09, y - 0.2, y + 0.3, z0, z1, "iron_dark", bevel=0.0)
            for k in range(8):
                ball(0.06, (x + 0.2 * s * -1, y - 0.36, z0 + 0.35 + k * 0.65), "iron", seg=8)
                ball(0.06, (x - 0.2 * s * -1, y - 0.36, z0 + 0.35 + k * 0.65), "iron", seg=8)
        slab(-w - 0.45, w + 0.45, y - 0.36, y - 0.22, z1 - 0.3, z1 + 0.45, "iron_dark", bevel=0.03)
        slab(-w - 0.45, w + 0.45, y - 0.22, y + 0.3, z1 - 0.3, z1 - 0.15, "iron_dark", bevel=0.0)
        for k in range(14):
            ball(0.06, (-w + 0.2 + k * (2 * w - 0.4) / 13, y - 0.38, z1 + 0.25), "iron", seg=8)
        box((1.6, 0.06, 0.32), (w - 1.6, y - 0.38, z1 + 0.07), "hazard", bevel=0.0)
    else:
        # Heavy iron gone red-hot: glowing along its inner edges, rivets like coals, and a sagging
        # strip of caution tape.
        for s in (-1, 1):
            slab(s * w - 0.32, s * w + 0.32, y - 0.34, y + 0.28, z0, z1, "iron_dark", bevel=0.04)
            e = s * (w - 0.32)
            slab(min(e, e - s * 0.1), max(e, e - s * 0.1), y - 0.37, y - 0.3, z0, z1 - 0.3, "hot_metal", bevel=0.0)
            for k in range(7):
                ball(0.07, (s * w, y - 0.38, z0 + 0.4 + k * 0.68), "coals", seg=8)
        slab(-w - 0.45, w + 0.45, y - 0.38, y + 0.28, z1 - 0.32, z1 + 0.42, "iron_dark", bevel=0.04)
        slab(-w + 0.32, w - 0.32, y - 0.41, y - 0.34, z1 - 0.32, z1 - 0.22, "hot_metal", bevel=0.0)
        for k in range(14):
            ball(0.07, (-w + 0.2 + k * (2 * w - 0.4) / 13, y - 0.42, z1 + 0.22), "coals", seg=8)
        for k in range(6):
            box((0.6, 0.05, 0.26), (-w + 1.2 + k * 0.62, y - 0.43, z1 - 0.62 - 0.12 * math.sin(k * 0.6)),
                "hazard" if k % 2 == 0 else "black", bevel=0.0, rot=(0, 0.1 * (k - 2.5), 0))


def _cavity(x0, x1, z0, z1, depth, rim, seed):
    """Dress the mouth of a hole in the face with rough rocks."""
    rnd = random.Random(seed)
    k = 0
    for x in [x0 + (x1 - x0) * (i + 0.5) / 6 for i in range(6)]:
        chunk(x + rnd.uniform(-0.6, 0.6), z1 + rnd.uniform(-0.1, 0.25), rnd.uniform(0.55, 0.85), rim, seed=seed + k)
        k += 1
    for z in (z0 + 0.8, (z0 + z1) / 2 + 0.4):
        chunk(x0 + rnd.uniform(-0.1, 0.2), z, rnd.uniform(0.5, 0.7), rim, seed=seed + k, sx=0.8, sz=1.2)
        chunk(x1 + rnd.uniform(-0.2, 0.1), z, rnd.uniform(0.5, 0.7), rim, seed=seed + k + 1, sx=0.8, sz=1.2)
        k += 2


# The lava fall: a cleft in the rock right beside the shaft (x FALL_X0..FALL_X1), lava pouring
# from a crack at B8 down into the molten core.
FALL_X0 = SHAFT_X0 - 1.5
FALL_X1 = SHAFT_X0 - 0.2
FALL_TOP = -52.6
FALL_BOTTOM = -90.0
FALL_D = 1.9           # how deep the cleft goes into the face


@floor
def strata():
    """The ground under the street, cut open: the face of every band of rock from the paving
    down past the core, with holes for the shaft and the levels (laid out for COUNT levels, see
    level_z()). The face uses the "strata" material (the game draws the bands with
    tower_strata.gdshader; vertex colours darken parts like the shaft's back wall). It gets
    hotter all the way down. Dressed by depth: pipes and cables cut across, a tree's roots and a
    sewer under the street; a buried filing cabinet and an ammonite in the grey rock; a
    fossilised employee and the first warm seams in the ochre and rust; glowing seams, magma
    pockets and the lava fall beside the shaft (`Fall`, in its cleft) in the basalt; crusts of
    obsidian floating on the molten core. Each level's opening is lined for its depth
    (level_frame). Nodes by depth (Upper, Warm, Lava, Molten) so lamps only reach their part."""
    core = COUNT + 1
    rows = [("top", level_z(1) + ROOM_H, -0.2)]
    for n in range(1, COUNT + 1):
        rows.append((n, level_z(n) - SLAB, level_z(n) + ROOM_H))
    rows.append(("gap", level_z(core) + ROOM_H, level_z(COUNT) - SLAB))
    rows.append((core, level_z(core) - SLAB, level_z(core) + ROOM_H))
    rows.append(("bottom", BOTTOM, level_z(core) - SLAB))
    back = BACK + 2.0
    for key, z0, z1 in rows:
        with group(_group_of((z0 + z1) / 2)):
            # Left of the shaft, with the lava fall's cleft cut out where it passes.
            f0, f1 = max(z0, FALL_BOTTOM), min(z1, FALL_TOP)
            if f0 < f1:
                slab(-EARTH_W, FALL_X0, -FACE, back, z0, z1, "strata", bevel=0.0)
                slab(FALL_X1, SHAFT_X0, -FACE, back, z0, z1, "strata", bevel=0.0)
                if f0 > z0:
                    slab(FALL_X0, FALL_X1, -FACE, back, z0, f0, "strata", bevel=0.0)
                if f1 < z1:
                    slab(FALL_X0, FALL_X1, -FACE, back, f1, z1, "strata", bevel=0.0)
                slab(FALL_X0, FALL_X1, -FACE + FALL_D, back, f0, f1, "strata_dark", bevel=0.0)
            else:
                slab(-EARTH_W, SHAFT_X0, -FACE, back, z0, z1, "strata", bevel=0.0)
            slab(ROOM_W, EARTH_W, -FACE, back, z0, z1, "strata", bevel=0.0)
            if isinstance(key, int):
                lz = level_z(key)
                slab(SHAFT_X1 - 0.02, -ROOM_W + 0.02, -FACE, 0.0, lz, z1, "strata", bevel=0.0)
                slab(SHAFT_X1 - 0.02, ROOM_W, -FACE, 0.02, z0, lz, "strata", bevel=0.0)
            else:
                slab(SHAFT_X1 - 0.02, ROOM_W, -FACE, back, z0, z1, "strata", bevel=0.0)
            if key == "bottom":
                slab(SHAFT_X0, SHAFT_X1, -FACE, back, z0, z1, "strata", bevel=0.0)
                continue
            # The shaft: its back wall, two guide rails and a tie at every slab, steel edges.
            slab(SHAFT_X0, SHAFT_X1, ROOM_D + 0.2, back, z0, z1, "strata_dark", bevel=0.0)
            for x in (SHAFT_X0 + 0.5, SHAFT_X1 - 0.5):
                slab(x - 0.12, x + 0.12, ROOM_D - 0.1, ROOM_D + 0.2, z0, z1, "iron", bevel=0.0)
            slab(SHAFT_X0, SHAFT_X1, ROOM_D, ROOM_D + 0.2, z0 + 0.4, z0 + 0.6, "iron_dark", bevel=0.0)
            for x in (SHAFT_X0, SHAFT_X1):
                slab(x - 0.16, x + 0.16, -FACE - 0.1, -FACE + 0.25, z0, z1, "iron_dark", bevel=0.0)
            if isinstance(key, int) and key <= COUNT:
                level_frame(key)
    # The lava fall (its own node: the game flows it), from a glowing crack at B8 into the core.
    with group("Fall"):
        fx = (FALL_X0 + FALL_X1) / 2
        fw = FALL_X1 - FALL_X0
        slab(FALL_X0 + 0.12, FALL_X1 - 0.12, -FACE + FALL_D - 0.7, -FACE + FALL_D, FALL_BOTTOM, FALL_TOP - 0.3,
             "magma", bevel=0.0)
        # The spout: a lip of lava curling out of the crack at the top.
        ball(fw * 0.5, (fx, -FACE + FALL_D - 0.6, FALL_TOP - 0.5), "magma", scale=(1.0, 0.7, 0.45), seg=12)
    with group("Lava"):
        for (x, z, r, seed) in ((fx, FALL_TOP + 0.3, 0.75, 71), (fx - 0.9, FALL_TOP - 0.6, 0.6, 72),
                                (fx + 0.6, FALL_TOP + 0.5, 0.5, 73)):
            chunk(x, z, r, "basalt_rock", seed=seed)
        crack(fx - 0.3, FALL_TOP + 3.2, 4, 74, r=0.06)
        for k in range(9):                                      # dark lips along the cleft's edges
            z = FALL_TOP - 2.0 - k * 3.6
            for side, x in ((0, FALL_X0 - 0.05), (1, FALL_X1 + 0.05)):
                chunk(x, z + (0.9 if side else 0.0), 0.32, "basalt_rock" if z > -71.2 else "lava_rock", seed=80 + k * 2 + side,
                      sx=0.7, sz=1.5, out=0.22)
        # Magma pockets on the right, rimmed with dark rock.
        for (x, z, r, seed) in ((22.0, level_z(10) + 2.4, 1.7, 3), (33.0, level_z(11) + 4.8, 1.1, 5), (17.0, level_z(9) + 0.5, 0.9, 9),
                                (-24.0, level_z(10) + 4.0, 1.3, 11)):
            ball(r, (x, -FACE + 0.05, z), "magma", scale=(1.3, 0.35, 0.8), seg=16)
            rnd = random.Random(seed)
            for k in range(7):
                a = k * math.tau / 7 + rnd.uniform(-0.2, 0.2)
                chunk(x + math.cos(a) * r * 1.45, z + math.sin(a) * r * 0.95, r * 0.42, "basalt_rock", seed=seed * 10 + k)
        for (x, z, steps, seed) in ((-26.0, level_z(8) + 4.0, 7, 41), (14.5, level_z(9) + 5.0, 6, 42),
                                    (-38.0, level_z(10) + 3.0, 8, 43), (28.0, level_z(11) + 1.0, 5, 44),
                                    (-22.0, level_z(11) + 5.5, 6, 45), (13.0, level_z(10) + 1.5, 6, 46),
                                    (-19.5, level_z(9) + 2.5, 5, 47), (36.0, level_z(9) + 3.0, 6, 48)):
            crack(x, z, steps, seed, r=0.055)
        for (x, z, r, seed) in ((-18.0, level_z(8) + 1.2, 0.9, 51), (12.0, level_z(10) + 4.6, 0.8, 52),
                                (-30.0, level_z(11) + 0.8, 1.1, 53)):
            chunk(x, z, r, seed=seed)
    # Warm: a few seams, a fossilised employee (tie and briefcase), rocks.
    with group("Warm"):
        for (x, z, steps, seed) in ((19.0, level_z(5) + 4.0, 4, 21), (-24.0, level_z(6) + 1.4, 5, 22),
                                    (-36.0, level_z(7) + 4.5, 6, 23), (24.0, level_z(7) + 2.0, 5, 24)):
            crack(x, z, steps, seed, r=0.05)
        sx, sz = 24.0, level_z(4) + 2.2
        y = -FACE - 0.1
        ball(0.38, (sx - 2.0, y, sz + 0.1), "bone", scale=(1.0, 0.5, 0.9), seg=12)
        ball(0.09, (sx - 2.12, y - 0.16, sz + 0.14), "black", seg=6)
        rod((sx - 1.6, y, sz), (sx + 0.4, y, sz - 0.05), 0.07, "bone", verts=6)
        for k in range(5):
            x = sx - 1.3 + k * 0.32
            ring(0.28, 0.035, (x, y, sz - 0.05), "bone", rot=(0, math.radians(90), 0), seg=10)
        box((0.5, 0.16, 0.36), (sx + 0.55, y, sz - 0.05), "bone", bevel=0.05)
        rod((sx + 0.75, y, sz - 0.1), (sx + 1.9, y, sz + 0.3), 0.07, "bone", verts=6)
        rod((sx + 1.9, y, sz + 0.3), (sx + 2.8, y, sz - 0.2), 0.06, "bone", verts=6)
        rod((sx + 0.75, y, sz - 0.2), (sx + 1.8, y, sz - 0.55), 0.07, "bone", verts=6)
        rod((sx + 1.8, y, sz - 0.55), (sx + 2.9, y, sz - 0.6), 0.06, "bone", verts=6)
        rod((sx - 1.2, y, sz + 0.05), (sx - 0.6, y, sz + 0.75), 0.06, "bone", verts=6)
        rod((sx - 0.6, y, sz + 0.75), (sx - 0.2, y, sz + 1.3), 0.05, "bone", verts=6)
        box((0.16, 0.08, 0.7), (sx - 1.55, y - 0.12, sz - 0.3), "red", bevel=0.02, rot=(0, math.radians(-20), 0))
        box((1.0, 0.3, 0.7), (sx - 0.1, y, sz + 1.6), "leather", bevel=0.06, rot=(0, math.radians(14), 0))
        box((0.4, 0.08, 0.12), (sx - 0.1, y - 0.14, sz + 2.0), "brass", bevel=0.02, rot=(0, math.radians(14), 0))
        for (x, z, r, seed) in ((-17.5, level_z(4) + 3.2, 0.8, 61), (13.0, level_z(5) + 0.8, 0.9, 62),
                                (-28.0, level_z(5) + 3.6, 1.1, 63), (31.0, level_z(6) + 4.4, 1.0, 64),
                                (-19.0, level_z(7) + 0.6, 0.85, 65), (16.0, level_z(7) + 4.2, 0.7, 66)):
            chunk(x, z, r, seed=seed)
    # Upper: utilities and roots under the street, a sewer, a buried filing cabinet, an ammonite.
    with group("Upper"):
        pipe_end(-27.0, -2.4, 1.05, "concrete_light")
        ball(0.55, (-27.0, -FACE - 0.03, -3.25), "green_dark", scale=(1.3, 0.2, 0.3), seg=10)
        pipe_end(BX0 - 2.4, -1.75, 0.38, "blue")
        rod((BX0 - 2.4, -FACE - 0.06, -0.5), (BX0 - 2.4, -FACE - 0.06, -1.4), 0.09, "blue", verts=8)
        for (x, z, r, rim) in ((20.0, -1.2, 0.18, "orange"), (21.6, -1.55, 0.44, "blue"), (23.4, -1.25, 0.3, "yellow"),
                               (25.0, -1.05, 0.17, "red"), (25.45, -1.05, 0.17, "red"), (25.22, -1.42, 0.17, "red")):
            pipe_end(x, z, r, rim)
        rnd = random.Random(12)
        tx = 13.2
        for (ex, ez) in ((-1.8, -2.4), (-0.6, -3.3), (0.7, -3.0), (1.9, -2.1), (0.1, -2.0)):
            p0 = (tx, -FACE - 0.05, -0.3)
            mid = (tx + ex * 0.5 + rnd.uniform(-0.3, 0.3), -FACE - 0.05, -0.3 + ez * 0.5)
            p1 = (tx + ex, -FACE - 0.05, -0.3 + ez)
            rod(p0, mid, 0.13, "root", verts=6, r2=0.08)
            rod(mid, p1, 0.08, "root", verts=6, r2=0.02)
            rod(mid, (mid[0] + rnd.uniform(-0.7, 0.7), -FACE - 0.05, mid[2] - rnd.uniform(0.4, 0.8)), 0.04, "root", verts=6)
        # The filing cabinet, tipped over in the grey rock, drawers to the front.
        fx, fz = 26.0, level_z(2) + 2.6
        a = math.radians(-24)
        rot = (0, a, 0)
        box((1.1, 0.9, 2.0), (fx, -FACE + 0.12, fz), "grey", bevel=0.05, rot=rot)
        for k in range(3):
            dz = (k - 1) * 0.62
            box((0.95, 0.05, 0.52), (fx - math.sin(a) * dz, -FACE - 0.36, fz + math.cos(a) * dz), "grey_light", bevel=0.02, rot=rot)
            box((0.36, 0.06, 0.08), (fx - math.sin(a) * (dz + 0.12), -FACE - 0.4, fz + math.cos(a) * (dz + 0.12)), "chrome", bevel=0.01, rot=rot)
        # The ammonite: a spiral of ribs.
        ax, az = -29.0, level_z(3) + 2.4
        pts = []
        for k in range(40):
            t = k / 39 * math.tau * 2.2
            r = 0.12 + 0.17 * t
            pts.append((ax + math.cos(t) * r, -FACE - 0.06, az + math.sin(t) * r))
        for p0, p1 in zip(pts, pts[1:]):
            rod(p0, p1, 0.07, "stone_light", verts=6)
        for k in range(8, 40, 2):
            t = k / 39 * math.tau * 2.2
            r = 0.12 + 0.17 * t
            rod((ax + math.cos(t) * r, -FACE - 0.06, az + math.sin(t) * r),
                (ax + math.cos(t) * (r - 0.3), -FACE - 0.06, az + math.sin(t) * (r - 0.3)), 0.035, "stone_light", verts=5)
        for (x, z, r, seed) in ((-18.0, level_z(1) + 1.0, 0.9, 81), (14.5, level_z(2) + 4.2, 0.8, 82),
                                (-35.0, level_z(2) + 2.0, 1.2, 83), (36.0, level_z(3) + 1.5, 1.0, 84),
                                (-20.0, level_z(3) + 4.6, 0.7, 85)):
            chunk(x, z, r, seed=seed)
    # Molten: hot seams in the magma, and crusts of obsidian drifting on the molten core.
    with group("Molten"):
        for (x, z, steps, seed) in ((-25.0, level_z(12) + 4.5, 6, 101), (19.0, level_z(12) + 2.5, 5, 102),
                                    (32.0, level_z(11) - 0.5, 6, 103), (-36.0, level_z(12) + 1.0, 7, 104)):
            crack(x, z, steps, seed, r=0.065)
        for (x, z, r, seed) in ((-18.5, level_z(12) + 4.0, 0.9, 95), (14.0, level_z(12) + 0.6, 0.8, 96)):
            chunk(x, z, r, seed=seed)
        for (x, z, r, seed) in ((-31.0, level_z(core) - 1.0, 1.6, 111), (27.0, level_z(core) + 2.5, 1.3, 112),
                                (-21.0, level_z(core) - 6.5, 1.0, 113), (35.0, level_z(core) - 7.0, 1.8, 114)):
            chunk(x, z, r, "obsidian", seed=seed, sx=1.9, sz=0.45, out=0.2)


@floor
def core():
    """The core, under the last level: the Executive Suite (the CEO's office: a throne with
    horns, a globe, a bar cart, windows onto the molten core) set on the head of the Chairman of
    the Board, who rises out of the magma: his horns climb on both sides of the suite and his
    eyes burn under its floor. A gilt frame lines the opening."""
    shell("exec", lamps="none", light="warm")
    # Floor-to-ceiling windows on the back wall: the molten core beyond.
    for k in range(5):
        x = -8.0 + k * 4.0
        slab(x - 1.6, x + 1.6, DD - 0.08, DD - 0.02, 1.0, 4.7, "molten", bevel=0.0)
        slab(x - 1.75, x + 1.75, DD - 0.14, DD - 0.04, 0.85, 1.0, "gold", bevel=0.02)
        slab(x - 1.75, x + 1.75, DD - 0.14, DD - 0.04, 4.7, 4.85, "gold", bevel=0.02)
        for s in (-1, 1):
            slab(x + s * 1.7 - 0.08, x + s * 1.7 + 0.08, DD - 0.14, DD - 0.04, 1.0, 4.7, "gold", bevel=0.01)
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
        _chairman()


def _chairman():
    y = -FACE
    w = ROOM_W
    # The gilt frame of the opening.
    for s in (-1, 1):
        slab(s * w - 0.42, s * w + 0.16, y - 0.34, y + 0.25, 0.0, ROOM_H, "gold", bevel=0.06)
        cyl(0.36, 0.5, (s * (w - 0.13), y - 0.1, ROOM_H - 0.05), "gold", verts=8, r2=0.2)
    slab(-w - 0.6, w + 0.6, y - 0.4, y + 0.25, ROOM_H - 0.3, ROOM_H + 0.45, "gold", bevel=0.06)
    slab(-2.4, 2.4, y - 0.46, y - 0.38, ROOM_H - 0.18, ROOM_H + 0.33, "red_dark", bevel=0.03)
    hc = -2.5
    # His head, a dark crust of rock risen out of the white-hot core, the suite on his crown: the
    # temples rise beside the shaft and the suite, then cheekbones, a long jaw and a clean chin
    # (a smooth curve through a few points, so the outline doesn't step).
    key = [(0.0, -1.6), (11.6, -1.6), (12.9, -1.0), (14.1, 0.7), (15.3, -0.4), (16.0, -2.6), (15.7, -4.9),
           (14.6, -7.0), (12.7, -8.8), (10.2, -10.3), (7.4, -11.4), (4.6, -12.1), (2.2, -12.45), (0.0, -12.55)]
    half = [(x, _hz(z)) for x, z in _smooth(key, 5)]
    head = [(hc + x, z) for x, z in half] + [(hc - x, z) for x, z in reversed(half[1:-1])]
    plate(list(reversed(head)), y - 0.03, 0.05, "obsidian", bevel=0.0)
    # Glowing cracks in the crust.
    rnd = random.Random(17)
    for (x, z, steps, seed) in ((-11.5, -5.6, 4, 121), (11.0, -5.0, 4, 122), (-6.4, -9.4, 3, 123), (6.8, -9.8, 3, 124),
                                (-13.2, -1.2, 3, 125), (12.4, -1.0, 3, 126)):
        rnd = random.Random(seed)
        q = (hc + x, _hz(z))
        for k in range(steps):
            n = (q[0] + rnd.uniform(-0.7, 0.7), q[1] - rnd.uniform(0.4, 0.8))
            rod((q[0], y - 0.06, q[1]), (n[0], y - 0.06, n[1]), 0.07 * (1.0 - 0.4 * k / steps), "seam", verts=6)
            q = n
    # Heavy brows and a long, unimpressed mouth, glowing from inside.
    mouth = [(hc + x, _hz(-9.1 - 0.025 * x * x)) for x in (-5.0, -3.3, -1.6, 0.0, 1.6, 3.3, 5.0)]
    for (x0, z0), (x1, z1) in zip(mouth, mouth[1:]):
        rod((x0, y - 0.07, z0), (x1, y - 0.07, z1), 0.13, "magma", verts=8)
    # His eyes, under the suite's floor: two white-hot slits, frowning, under brows of crust.
    for s in (-1, 1):
        box((2.9, 0.12, 0.5), (hc + s * 3.7, y - 0.07, _hz(-4.7)), "eye_hot", bevel=0.06, rot=(0, s * math.radians(13), 0))
        box((3.6, 0.3, 0.6), (hc + s * 3.6, y - 0.2, _hz(-3.75)), "basalt_rock", bevel=0.1, rot=(0, s * math.radians(19), 0))
    # The horns: black, ringed with glowing bands, curving up and in on both sides of the suite.
    for s in (-1, 1):
        base = Vector((hc + s * 14.6, y - 0.4, -0.6))
        pts = []
        for k in range(13):
            t = k / 12
            pts.append(base + Vector((s * (math.sin(t * 2.2) * 2.4 - t * t * 3.4), -t * 0.5, t * 10.5)))
        for k in range(12):
            r0 = 1.3 * (1 - k / 12) + 0.08
            r1 = 1.3 * (1 - (k + 1) / 12) + 0.08
            rod(pts[k], pts[k + 1], r0, "basalt_rock", r2=r1, verts=14)
            ball(r1, tuple(pts[k + 1]), "basalt_rock", seg=12)
            if k % 2 == 0 and k < 10:
                ring(r0 * 1.02, 0.08, tuple((pts[k] + pts[k + 1]) / 2), "hot_metal",
                     rot=(0, s * -0.25 * (1 - k / 12), 0), seg=16)
    marker("light_molten_1", (-2.5, -1.0, 2.5))
    marker("light_molten_2", (hc, y - 1.6, -4.0))


def _hz(z: float) -> float:
    """The Chairman's face is a little shorter than drawn, so his chin clears the bottom of the view."""
    return -1.6 + (z + 1.6) * 0.86


def _smooth(pts: list, steps: int) -> list:
    """A Catmull-Rom curve through pts (2D), `steps` segments per span, ends included."""
    out = []
    for i in range(len(pts) - 1):
        p0 = pts[max(i - 1, 0)]
        p1, p2 = pts[i], pts[i + 1]
        p3 = pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * (2 * p1[j] + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                    + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    out.append(pts[-1])
    return out


# --- the car, the dressing, the plaque, the skyline ----------------------------------------

@floor
def car():
    """The elevator car: an open-front brass cage with a wood-panelled back, a dome with a dial
    thermometer (Needle), a temperature readout hanging under the floor (`readout_1`) and a folding scissor gate across the front (Gate, pivot at its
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
    # The dial, a half disc over the opening, is a thermometer: its needle swings from cool to the
    # red as the car goes down (the game sets it from the temperature).
    dial = [(math.cos(a) * 0.95, h + 0.42 + math.sin(a) * 0.95) for a in [math.pi * k / 16 for k in range(17)]]
    plate(dial, 0.12, 0.12, "cream", bevel=0.0)
    zones = ("teal", "teal", "lime", "yellow", "yellow", "orange", "orange", "red", "red", "red_dark")
    for k, zc in enumerate(zones):
        a0 = math.radians(170 - 160 * k / len(zones))
        a1 = math.radians(170 - 160 * (k + 1) / len(zones))
        arc = [(math.cos(a0) * 0.62, h + 0.42 + math.sin(a0) * 0.62), (math.cos(a1) * 0.62, h + 0.42 + math.sin(a1) * 0.62),
               (math.cos(a1) * 0.88, h + 0.42 + math.sin(a1) * 0.88), (math.cos(a0) * 0.88, h + 0.42 + math.sin(a0) * 0.88)]
        plate(arc, 0.1, 0.03, zc, bevel=0.0)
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
    # The readout under the floor, on two short chains: the game writes the temperature on it
    # (at `readout_1`).
    # (It hangs in front of the landings it passes.)
    for x in (-0.9, 0.9):
        rod((x, 0.3, -0.3), (x, -0.3, -0.55), 0.035, "brass", verts=6)
    slab(-1.3, 1.3, -0.4, -0.26, -1.2, -0.5, "brass", bevel=0.04)
    slab(-1.2, 1.2, -0.44, -0.4, -1.12, -0.58, "black", bevel=0.0)
    marker("readout_1", (0.0, -0.46, -0.85))


@floor
def tape():
    """Dressing for a locked level, "under excavation": dust sheets hanging in the cut, hazard
    tape across it, a sawhorse barricade with a sign (the game writes on it), a ladder with a
    hard hat on it, and a pile of rubble with a pickaxe."""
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
    # A hard hat on the ladder, a pile of rubble and a pickaxe left in it.
    ball(0.38, (-6.0, 2.0, 3.12), "yellow", scale=(1.0, 1.0, 0.75), seg=14)
    cyl(0.5, 0.05, (-6.0, 2.0, 3.08), "yellow", verts=16, bevel=0.0)
    rnd = random.Random(4)
    for k in range(9):
        x = 4.6 + rnd.uniform(-1.4, 1.4)
        y = 1.3 + rnd.uniform(-0.6, 0.6)
        r = rnd.uniform(0.3, 0.6) * (1.0 - abs(x - 4.6) / 3.0)
        ball(r + 0.15, (x, y, r * 0.5), "stone" if k % 3 else "stone_dark", scale=(1.2, 1.0, 0.75), seg=7)
    rod((4.0, 1.2, 0.5), (5.4, 1.0, 2.1), 0.06, "wood_light")
    rod((4.9, 1.0, 2.25), (5.95, 1.05, 1.75), 0.07, "iron_dark", r2=0.02)
    rod((4.9, 1.0, 2.25), (4.95, 0.95, 1.45), 0.07, "iron_dark", r2=0.02)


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
    """The city on the horizon behind the street, in flat groups the game colours by depth:
    Far (low hills), Mid (plain office blocks, water tanks, an aerial or two, a crane) and
    Windows (a scatter of lit ones). Nothing hellish about it: that's all underneath."""
    rnd = random.Random(21)
    with group("Far", (0, 0, 0)):
        pts = [(-170.0, -10.0)]
        x = -170.0
        while x < 170.0:
            x += rnd.uniform(14.0, 26.0)
            pts.append((x, rnd.uniform(4.0, 11.0)))
        pts.append((170.0, -10.0))
        plate(list(reversed(pts)), 0.0, 1.0, "rock_dark", bevel=0.0)
    tops = []
    with group("Mid", (0, 0, 0)):
        x = -120.0
        while x < 120.0:
            w = rnd.uniform(6.0, 13.0)
            h = rnd.uniform(6.0, 22.0) if abs(x) > 18.0 else rnd.uniform(3.0, 8.0)
            plate([(x, -10.0), (x + w, -10.0), (x + w, h), (x, h)][::-1], 0.0, 1.0, "rock_dark", bevel=0.0)
            r = rnd.random()
            if r < 0.25:                                                    # a water tank on legs
                tx = x + w * rnd.uniform(0.25, 0.75)
                plate([(tx - 0.9, h), (tx + 0.9, h), (tx + 0.9, h + 1.2), (tx + 1.2, h + 1.2), (tx + 1.2, h + 3.4),
                       (tx, h + 4.2), (tx - 1.2, h + 3.4), (tx - 1.2, h + 1.2), (tx - 0.9, h + 1.2)][::-1],
                      0.0, 1.0, "rock_dark", bevel=0.0)
            elif r < 0.45:                                                  # an aerial
                ax = x + w * rnd.uniform(0.2, 0.8)
                plate([(ax - 0.15, h), (ax + 0.15, h), (ax + 0.05, h + 6.0), (ax - 0.05, h + 6.0)][::-1], 0.0, 1.0,
                      "rock_dark", bevel=0.0)
                tops.append((ax, h + 6.1))
            elif r < 0.6:                                                   # a stepped top
                plate([(x + w * 0.2, h), (x + w * 0.8, h), (x + w * 0.8, h + 2.5), (x + w * 0.2, h + 2.5)][::-1],
                      0.0, 1.0, "rock_dark", bevel=0.0)
            x += w + rnd.uniform(0.5, 4.0)
        # A tower crane over a building site on the right.
        cx = 64.0
        plate([(cx - 0.6, -10.0), (cx + 0.6, -10.0), (cx + 0.6, 34.0), (cx - 0.6, 34.0)][::-1], 0.0, 1.0, "rock_dark", bevel=0.0)
        plate([(cx - 8.0, 33.0), (cx + 22.0, 33.0), (cx + 22.0, 34.2), (cx - 8.0, 34.2)][::-1], 0.0, 1.0, "rock_dark", bevel=0.0)
        plate([(cx - 8.0, 30.6), (cx - 4.0, 30.6), (cx - 4.0, 33.0), (cx - 8.0, 33.0)][::-1], 0.0, 1.0, "rock_dark", bevel=0.0)
        plate([(cx + 16.0, 26.0), (cx + 16.3, 26.0), (cx + 16.3, 33.0), (cx + 16.0, 33.0)][::-1], 0.0, 1.0, "rock_dark", bevel=0.0)
    with group("Windows", (0, 0, 0)):
        rnd2 = random.Random(5)
        for k in range(90):
            x = rnd2.uniform(-115.0, 115.0)
            if abs(x) < 22.0:
                continue
            box((0.9, 0.2, 0.8), (x, -0.2, rnd2.uniform(-6.0, 18.0)), "window", bevel=0.0)
        for (x, z) in tops:
            box((0.5, 0.2, 0.5), (x, -0.25, z), "beacon", bevel=0.0)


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
        theme = n.startswith("tower_floor_") or n == "tower_core"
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
