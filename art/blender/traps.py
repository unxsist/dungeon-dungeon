"""Hell, Inc. traps, doors and spell props, modelled procedurally in Blender.

  blender -b --factory-startup --python art/blender/traps.py -- [--only NAME,...] [--preview]

Exports game/assets/models/<name>.glb and, with --preview, renders art/work/traps/<name>_a/b.png
(two angles) plus a contact sheet art/work/traps/sheet.png.

Same conventions as props.py and landmarks.py: 1 unit = 1 game unit, a tile is 4x4, walls are
3 high, an imp is about 2.6 tall; the model stands on z = 0 centred on the origin and its
FRONT faces -Y (= +Z in Godot). Doors span X (the width of a 1-tile corridor) and fill it
from wall to wall. Material "faction" is recoloured per owner, "alarm_lamp" is emissive and
flashed by the game.

Animated parts are separate nodes moved in code (src/view/traps_view.gd): parts made inside
`with group("Name", pivot):` are joined into ONE mesh object named "Name" with its origin at
the pivot. Door leaves hinge at their outer edge (LeafL / LeafR), the vault wheel spins
(Wheel), shredder blades spin and pop up (BladeA / BladeB), the red tape roll turns (Roll) and
its strip unrolls (Tape, scaled along Y), the alarm bell swings (Bell), the rally flag waves
(Flag).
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
PREVIEW = os.path.join(ROOT, "art", "work", "traps")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
if "--only" in argv:
    ONLY = set(argv[argv.index("--only") + 1].split(","))
DO_PREVIEW = "--preview" in argv

# --- palette (sRGB, converted to linear) -------------------------------------------------

PALETTE = {
    "gold": ((1.0, 0.76, 0.16), 0.3, 0.35),
    "gold_dark": ((0.78, 0.48, 0.05), 0.4, 0.35),
    "brass": ((0.9, 0.66, 0.24), 0.35, 0.35),
    "iron": ((0.32, 0.31, 0.37), 0.5, 0.3),
    "iron_dark": ((0.17, 0.15, 0.2), 0.55, 0.25),
    "steel": ((0.7, 0.72, 0.78), 0.35, 0.35),
    "wood": ((0.6, 0.35, 0.17), 0.75, 0.0),
    "wood_light": ((0.76, 0.5, 0.27), 0.7, 0.0),
    "wood_dark": ((0.36, 0.2, 0.1), 0.8, 0.0),
    "red": ((0.86, 0.14, 0.11), 0.45, 0.0),
    "red_dark": ((0.52, 0.07, 0.07), 0.5, 0.0),
    "tape": ((0.92, 0.12, 0.14), 0.3, 0.0),
    "cream": ((0.98, 0.92, 0.78), 0.7, 0.0),
    "paper": ((0.98, 0.96, 0.9), 0.9, 0.0),
    "black": ((0.07, 0.06, 0.07), 0.6, 0.0),
    "stone": ((0.5, 0.42, 0.44), 0.9, 0.0),
    "stone_dark": ((0.3, 0.25, 0.28), 0.9, 0.0),
    "hazard": ((1.0, 0.78, 0.12), 0.6, 0.0),
    "burlap": ((0.8, 0.66, 0.44), 0.95, 0.0),
    "bone": ((0.95, 0.89, 0.76), 0.6, 0.0),
    "faction": ((0.0, 1.0, 1.0), 0.45, 0.0),
}
EMISSIVE = {
    "alarm_lamp": ((1.0, 0.22, 0.12), 3.0),
    "glow": ((1.0, 0.45, 0.08), 4.0),
}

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
    else:
        col, rough, metal = PALETTE[name]
        col = _lin(col)
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
    m.diffuse_color = (*col, 1.0)
    _mats[name] = m
    return m


# --- groups ----------------------------------------------------------------------------

_groups: dict = {}       # name -> {"pivot": Vector, "objs": [...]}
_group = ["Body"]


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


# --- primitives --------------------------------------------------------------------------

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
    _groups.setdefault(_group[0], {"pivot": Vector((0, 0, 0)), "objs": []})["objs"].append(obj)
    return obj


def box(size, loc, material, bevel=0.06, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, bevel)


def cyl(r, h, loc, material, verts=20, bevel=0.04, r2=None, rot=(0, 0, 0)):
    """Cylinder (or frustum with r2) standing on loc (before rotation)."""
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, vertices=verts)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=h, vertices=verts)
    o = bpy.context.active_object
    o.data.transform(Matrix.Translation((0, 0, h / 2)))
    o.rotation_euler = rot
    o.location = loc
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return _finish(o, material, bevel)


def xcyl(r, h, center, material, verts=24, bevel=0.03, r2=None):
    """A cylinder lying along X, centred on `center`."""
    return cyl(r, h, (center[0] - h / 2, center[1], center[2]), material, verts, bevel, r2, rot=(0, math.radians(90), 0))


def ycyl(r, h, center, material, verts=24, bevel=0.03):
    """A cylinder lying along Y (pointing at the viewer), centred on `center`."""
    return cyl(r, h, (center[0], center[1] + h / 2, center[2]), material, verts, bevel, rot=(math.radians(90), 0, 0))


def ball(r, loc, material, scale=(1, 1, 1), seg=18):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, 0)


def ring(r, thick, loc, material, rot=(0, 0, 0), seg=32, minor_seg=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=loc, rotation=rot,
                                     major_segments=seg, minor_segments=minor_seg)
    return _finish(bpy.context.active_object, material, 0)


def text(body, size, loc, material, rot=(math.radians(90), 0, 0), depth=0.03):
    bpy.ops.object.text_add(location=loc, rotation=rot)
    t = bpy.context.active_object
    t.data.body = body
    t.data.size = size
    t.data.extrude = depth
    t.data.align_x = "CENTER"
    t.data.align_y = "CENTER"
    t.data.space_character = 1.05
    bpy.ops.object.convert(target="MESH")
    return _finish(bpy.context.active_object, material, 0)


def tube(points, radii, material, verts=14, cap=True):
    """A tapered tube through `points` (horns, pipes, ribbons)."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    rings = []
    up_ref = Vector((0, 0, 1))
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        ref = up_ref if abs(t.dot(up_ref)) < 0.95 else Vector((1, 0, 0))
        a = t.cross(ref).normalized()
        b = t.cross(a).normalized()
        ringv = []
        for k in range(verts):
            ang = k * math.tau / verts
            ringv.append(bm.verts.new(p + (a * math.cos(ang) + b * math.sin(ang)) * radii[i]))
        rings.append(ringv)
    for i in range(len(rings) - 1):
        for k in range(verts):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % verts], rings[i + 1][(k + 1) % verts], rings[i + 1][k]))
    if cap:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("tube")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("tube", me)
    bpy.context.collection.objects.link(o)
    return _finish(o, material, 0)


def ribbon(points, width, thick, material, up=(0, 0, 1)):
    """A flat strip through `points`, `width` wide across `up` x tangent (red tape)."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    upv = Vector(up)
    rows = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        side = t.cross(upv).normalized() * width / 2
        n = side.cross(t).normalized() * thick / 2
        rows.append([bm.verts.new(p - side - n), bm.verts.new(p + side - n),
                     bm.verts.new(p + side + n), bm.verts.new(p - side + n)])
    for i in range(len(rows) - 1):
        for k in range(4):
            bm.faces.new((rows[i][k], rows[i][(k + 1) % 4], rows[i + 1][(k + 1) % 4], rows[i + 1][k]))
    bm.faces.new(list(reversed(rows[0])))
    bm.faces.new(rows[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("ribbon")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("ribbon", me)
    bpy.context.collection.objects.link(o)
    return _finish(o, material, 0)


def horn(base, out, length, r0, curl=0.7, segs=10, material="bone"):
    """A chunky curved horn: out along `out` (x,y) and up, curling inward at the tip."""
    o = Vector(out).normalized()
    pts, radii = [], []
    for i in range(segs + 1):
        t = i / segs
        ang = t * math.pi * curl
        d = math.sin(ang) * length * 0.55
        upz = (1 - math.cos(ang)) * length * 0.25 + t * length * 0.55
        pts.append(Vector(base) + Vector((o.x, o.y, 0)) * d + Vector((0, 0, upz)))
        radii.append(r0 * (1 - t) ** 0.8 + 0.02)
    return tube(pts, radii, material)


def saw_blade(center, r, thick, material="steel", teeth=14):
    """A circular saw lying along X: a disc, a hub and chunky triangular teeth."""
    xcyl(r * 0.86, thick, center, material, verts=32, bevel=0.015)
    xcyl(r * 0.3, thick * 1.8, center, "iron_dark", verts=16, bevel=0.015)
    for k in range(teeth):
        a = k * math.tau / teeth
        y = math.cos(a) * r * 0.86
        z = math.sin(a) * r * 0.86
        box((thick * 0.9, r * 0.22, r * 0.22), (center[0], center[1] + y, center[2] + z), material, bevel=0.01,
            rot=(a + math.radians(45), 0, 0))


def devil_knocker(loc, material="gold"):
    """A small devil face with a ring knocker, facing -Y."""
    x, y, z = loc
    ball(0.17, (x, y, z), material, scale=(1, 0.55, 0.95))
    for sx in (-1, 1):
        horn((x + sx * 0.1, y, z + 0.1), (sx, 0), 0.22, 0.05, material=material)
        ball(0.035, (x + sx * 0.06, y - 0.08, z + 0.03), "black")
    ring(0.13, 0.03, (x, y - 0.05, z - 0.2), material, rot=(math.radians(90), 0, 0), seg=20, minor_seg=8)


# --- models --------------------------------------------------------------------------------

MODELS = {}


def model(fn):
    MODELS[fn.__name__] = fn
    return fn


DOOR_W = 3.4        # opening between the posts
POST_X = 1.86       # posts sit against the corridor walls
DOOR_H = 2.75


def _door_frame(post_mat: str, beam_mat: str) -> None:
    for sx in (-1, 1):
        box((0.34, 0.5, 3.1), (sx * POST_X, 0, 1.55), post_mat, bevel=0.06)
        box((0.44, 0.6, 0.18), (sx * POST_X, 0, 0.09), "stone_dark", bevel=0.05)
    box((2 * POST_X + 0.4, 0.56, 0.36), (0, 0, 3.0), beam_mat, bevel=0.07)
    # The keeper's colours on a little plaque over the door.
    box((0.95, 0.1, 0.34), (0, -0.31, 3.0), "faction", bevel=0.04)
    for sx in (-1, 1):
        horn((sx * 0.32, -0.3, 3.15), (sx, 0), 0.32, 0.06, material="bone")


@model
def door_wood():
    """Double doors of warm planks with iron straps and devil knockers."""
    _door_frame("wood_dark", "wood_dark")
    leaf = DOOR_W / 2 - 0.04
    for side, name in ((-1, "LeafL"), (1, "LeafR")):
        hinge = side * DOOR_W / 2
        with group(name, (hinge, 0, 0)):
            mid = hinge - side * leaf / 2
            n = 3
            pw = leaf / n
            for k in range(n):
                x = hinge - side * (pw / 2 + k * pw)
                h = DOOR_H - (0.08 if k % 2 else 0.0)
                box((pw - 0.04, 0.2, h), (x, 0, h / 2 + 0.04), "wood" if k % 2 == 0 else "wood_light", bevel=0.035)
            for z in (0.55, DOOR_H - 0.55):
                for face in (-1, 1):
                    box((leaf * 0.98, 0.06, 0.16), (mid, face * 0.12, z), "iron", bevel=0.02)
                    ball(0.06, (hinge - side * 0.12, face * 0.16, z), "iron_dark")
                    for k in range(3):
                        ball(0.035, (hinge - side * (0.4 + k * 0.45), face * 0.16, z), "iron_dark")
            box((leaf * 0.9, 0.06, 0.14), (mid, 0.12, 1.5), "iron", bevel=0.02, rot=(0, side * 0.75, 0))
            devil_knocker((hinge - side * (leaf - 0.32), -0.2, 1.45))


@model
def door_reinforced():
    """A vault-style double door: riveted iron plates, a red stripe and a gold wheel."""
    _door_frame("iron", "iron_dark")
    leaf = DOOR_W / 2 - 0.04
    for side, name in ((-1, "LeafL"), (1, "LeafR")):
        hinge = side * DOOR_W / 2
        with group(name, (hinge, 0, 0)):
            mid = hinge - side * leaf / 2
            box((leaf, 0.26, DOOR_H), (mid, 0, DOOR_H / 2 + 0.04), "iron", bevel=0.05)
            for face in (-1, 1):
                box((leaf * 0.84, 0.06, DOOR_H * 0.84), (mid, face * 0.14, DOOR_H / 2 + 0.04), "steel", bevel=0.03)
            box((leaf + 0.01, 0.42, 0.4), (mid, 0, 1.45), "red", bevel=0.05)
            for z in (0.3, 0.9, 1.8, 2.45):
                for k in range(3):
                    for face in (-1, 1):
                        ball(0.055, (hinge - side * (0.25 + k * 0.6), face * 0.18, z), "iron_dark")
            for z in (0.5, DOOR_H - 0.45):
                cyl(0.09, 0.42, (hinge - side * 0.02, -0.08, z - 0.21), "steel", verts=12, bevel=0.02)
    # The wheel sits on the seam, on the right leaf (the game parents it to LeafR).
    with group("Wheel", (0, -0.24, 1.45)):
        ycyl(0.16, 0.12, (0, -0.24, 1.45), "gold_dark", verts=16)
        ring(0.42, 0.055, (0, -0.28, 1.45), "gold", rot=(math.radians(90), 0, 0), seg=28)
        for k in range(4):
            a = k * math.pi / 4
            box((0.86, 0.06, 0.07), (0, -0.28, 1.45), "gold", bevel=0.015, rot=(0, a, 0))
            for s in (-1, 1):
                ball(0.07, (s * math.cos(a) * 0.5, -0.29, 1.45 + s * math.sin(a) * 0.5), "gold")


@model
def trap_red_tape():
    """A desk tape dispenser set into a floor plate; the tape strip unrolls towards -Y."""
    box((2.4, 2.4, 0.12), (0, 0, 0.06), "stone_dark", bevel=0.05)
    box((2.2, 2.2, 0.04), (0, 0, 0.13), "iron", bevel=0.02)
    for k in range(6):
        for sy in (-1, 1):
            box((0.22, 0.22, 0.03), (-0.95 + k * 0.38, sy * 0.95, 0.16), "hazard", bevel=0.0)
    # Dispenser body: a chunky red shoe with a serrated lip at the front.
    box((1.3, 1.1, 0.42), (0, 0.55, 0.36), "red", bevel=0.14)
    box((1.36, 0.5, 0.22), (0, 0.2, 0.62), "red_dark", bevel=0.08)
    for k in range(8):
        box((0.08, 0.08, 0.1), (-0.5 + k * 0.143, -0.02, 0.5), "steel", bevel=0.0, rot=(math.radians(45), 0, 0))
    with group("Roll", (0, 0.6, 0.95)):
        xcyl(0.42, 0.62, (0, 0.6, 0.95), "tape", verts=28, bevel=0.02)
        xcyl(0.2, 0.66, (0, 0.6, 0.95), "cream", verts=20, bevel=0.01)
        xcyl(0.08, 0.7, (0, 0.6, 0.95), "iron_dark", verts=12, bevel=0.0)
    with group("Tape", (0, 0.0, 0.2)):
        pts = [(0, 0.05, 0.5), (0, -0.15, 0.3)] + [(0.12 * math.sin(k * 1.3), -0.3 - k * 0.12, 0.2) for k in range(9)]
        ribbon(pts, 0.55, 0.035, "tape")


@model
def trap_shredder():
    """A floor-mounted office shredder: a riveted housing with a slot; two saw rollers pop up."""
    box((2.6, 2.2, 0.38), (0, 0, 0.19), "red_dark", bevel=0.08)
    box((2.4, 2.0, 0.08), (0, 0, 0.4), "iron", bevel=0.03)
    box((1.9, 0.9, 0.1), (0, 0, 0.42), "black", bevel=0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            ball(0.07, (sx * 1.1, sy * 0.88, 0.44), "steel")
    for k in range(6):
        box((0.3, 0.1, 0.06), (-1.05 + k * 0.42, -1.07, 0.24), "hazard", bevel=0.0, rot=(0, math.radians(30), 0))
    # Paper strips caught in the slot.
    rnd = random.Random(5)
    for k in range(6):
        x = -0.75 + k * 0.3
        ribbon([(x, -0.2, 0.42), (x + rnd.uniform(-0.1, 0.1), -0.55, 0.47), (x + rnd.uniform(-0.2, 0.2), -0.9, 0.44)],
               0.13, 0.02, "paper")
    for name, y in (("BladeA", -0.2), ("BladeB", 0.2)):
        with group(name, (0, y, 0.35)):
            for x in (-0.6, 0.0, 0.6):
                saw_blade((x, y, 0.35), 0.36, 0.12)
            xcyl(0.07, 1.7, (0, y, 0.35), "iron_dark", verts=12, bevel=0.0)


@model
def trap_alarm():
    """A fire-alarm style bell on a red post, with a flashing lamp on top."""
    box((1.3, 1.3, 0.16), (0, 0.2, 0.08), "stone_dark", bevel=0.05)
    cyl(0.2, 2.3, (0, 0.3, 0.12), "red", verts=16, bevel=0.03)
    cyl(0.3, 0.16, (0, 0.3, 0.12), "red_dark", verts=16, bevel=0.03)
    box((0.22, 0.95, 0.2), (0, -0.1, 2.3), "red_dark", bevel=0.05)
    with group("Lamp", (0, 0.3, 2.5)):
        cyl(0.24, 0.1, (0, 0.3, 2.42), "iron_dark", verts=16, bevel=0.02)
        ball(0.22, (0, 0.3, 2.56), "alarm_lamp", scale=(1, 1, 0.9))
    with group("Bell", (0, -0.45, 2.2)):
        cyl(0.05, 0.25, (0, -0.45, 1.98), "iron_dark", verts=8, bevel=0.0)
        cyl(0.44, 0.56, (0, -0.45, 1.42), "brass", verts=28, bevel=0.06, r2=0.24)
        ball(0.25, (0, -0.45, 1.97), "brass", scale=(1, 1, 0.55))
        ring(0.44, 0.06, (0, -0.45, 1.42), "gold_dark", seg=28)
        ball(0.1, (0, -0.45, 1.22), "iron_dark")
    # A little sign: IN CASE OF AUDIT.
    box((0.62, 0.05, 0.3), (0, 0.06, 0.95), "cream", bevel=0.02)
    text("AUDIT", 0.13, (0, 0.03, 0.95), "red_dark")


@model
def trap_crate():
    """A Workshop crate: what imps carry to a blueprint."""
    box((1.0, 1.0, 0.9), (0, 0, 0.45), "wood_light", bevel=0.05)
    for z in (0.1, 0.8):
        box((1.04, 1.04, 0.12), (0, 0, z), "wood_dark", bevel=0.03)
    for sx in (-1, 1):
        box((0.12, 1.04, 0.9), (sx * 0.47, 0, 0.45), "wood_dark", bevel=0.03)
    # A gear stencil on the front.
    ycyl(0.2, 0.04, (0, -0.51, 0.45), "gold", verts=16, bevel=0.01)
    for k in range(6):
        a = k * math.pi / 3
        box((0.1, 0.04, 0.1), (math.cos(a) * 0.22, -0.52, 0.45 + math.sin(a) * 0.22), "gold", bevel=0.0, rot=(0, -a, 0))
    ycyl(0.07, 0.06, (0, -0.53, 0.45), "wood_dark", verts=10, bevel=0.0)


@model
def rally_flag():
    """Call a Meeting: a keeper-coloured banner on a pole stuck in a sandbag, with a sign."""
    ball(0.45, (0, 0, 0.18), "burlap", scale=(1.3, 1.1, 0.5))
    ball(0.35, (0.35, 0.25, 0.4), "burlap", scale=(1.1, 1.0, 0.5))
    cyl(0.07, 3.6, (0, 0, 0.2), "black", verts=10, bevel=0.0)
    ball(0.13, (0, 0, 3.85), "gold")
    with group("Flag", (0, 0, 3.6)):
        n = 7
        pts = []
        for k in range(n + 1):
            t = k / n
            pts.append((0.08 + t * 1.5, -0.03 * math.sin(t * math.pi * 1.5), 3.25 - 0.12 * t))
        ribbon(pts, 0.9, 0.05, "faction", up=(0, 1, 0))
        ball(0.2, (0.8, -0.07, 3.22), "gold", scale=(1, 0.45, 0.9))
        for sx in (-1, 1):
            horn((0.8 + sx * 0.12, -0.08, 3.32), (sx, 0), 0.4, 0.07, curl=0.55, material="gold")
    # MEETING IN PROGRESS sign on the pole.
    box((0.95, 0.06, 0.42), (0, -0.1, 1.6), "cream", bevel=0.03)
    text("MEETING", 0.15, (0, -0.14, 1.66), "red_dark")
    text("in progress", 0.09, (0, -0.14, 1.5), "black")


# --- build / export / preview --------------------------------------------------------------

def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _groups.clear()
    _group[0] = "Body"


def _join_groups() -> list:
    objs = []
    for name, g in _groups.items():
        parts = g["objs"]
        if not parts:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for o in parts:
            o.select_set(True)
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.convert(target="MESH")  # apply bevels / normals before joining
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            o.select_set(False)
        for o in parts:
            o.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        o = bpy.context.active_object
        o.name = name
        o.data.name = name
        bpy.context.scene.cursor.location = g["pivot"]
        bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
        objs.append(o)
    return objs


def export(name: str, objs: list) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True)


def preview(name: str, objs: list) -> None:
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
    world = bpy.data.worlds.new("w")
    scene.world = world
    world.color = (0.2, 0.12, 0.11)
    mins = Vector((1e9, 1e9, 1e9))
    maxs = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            v = o.matrix_world @ Vector(c)
            mins = Vector(map(min, mins, v))
            maxs = Vector(map(max, maxs, v))
    center = (mins + maxs) / 2
    size = max((maxs - mins).length, 1.0)
    bpy.ops.mesh.primitive_plane_add(size=size * 6, location=(0, 0, 0))
    floor = bpy.context.active_object
    fm = bpy.data.materials.new("preview_floor")
    fm.diffuse_color = (0.45, 0.3, 0.26, 1.0)
    floor.data.materials.append(fm)
    os.makedirs(PREVIEW, exist_ok=True)
    for tag, off in (("a", Vector((0.0, -1.25, 0.8))), ("b", Vector((0.95, -0.95, 0.5)))):
        bpy.ops.object.camera_add(location=center + off * size)
        cam = bpy.context.active_object
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 50
        scene.camera = cam
        scene.render.filepath = os.path.join(PREVIEW, "%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)


def main() -> None:
    names = [n for n in MODELS if not ONLY or n in ONLY]
    for n in names:
        reset()
        MODELS[n]()
        objs = _join_groups()
        export(n, objs)
        if DO_PREVIEW:
            preview(n, objs)
        print("MODEL", n, ", ".join("%s(%d)" % (k, len(g["objs"])) for k, g in _groups.items()))


main()
