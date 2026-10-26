"""Hell, Inc. landmarks (Dungeon Heart, portals, heart-room dressing), modelled procedurally.

  blender -b --factory-startup --python art/blender/landmarks.py -- [--only NAME,...] [--preview]

Exports game/assets/models/<name>.glb and, with --preview, renders art/work/landmarks/<name>.png
(two angles) plus a contact sheet.

Same conventions as props.py (1 unit = 1 game unit, a tile is 4x4, walls are 3 high, the
model stands on z = 0 centred on the origin, its FRONT faces -Y = +Z in Godot). Material names
matter: "faction" is recoloured per owner, "heart_core" / "portal_vortex" are replaced by
shaders (landmark_*.gdshader), "portal_rune" / "portal_crystal" take the portal's colour.

Animated parts are separate nodes that the game moves in code (src/view/props.gd): every part
is created inside a `group(name, pivot)` block, and each group is joined into ONE mesh object
named after the group, with its origin at the pivot. Empties mark particle emitters.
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
PREVIEW = os.path.join(ROOT, "art", "work", "landmarks")

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
if "--only" in argv:
    ONLY = set(argv[argv.index("--only") + 1].split(","))
DO_PREVIEW = "--preview" in argv

# --- palette (sRGB, converted to linear) -------------------------------------------------

PALETTE = {
    "gold": ((1.0, 0.76, 0.16), 0.3, 0.35),
    "gold_dark": ((0.78, 0.48, 0.05), 0.4, 0.35),
    "brass": ((0.88, 0.66, 0.28), 0.35, 0.35),
    "iron": ((0.3, 0.29, 0.35), 0.5, 0.3),
    "iron_dark": ((0.17, 0.15, 0.2), 0.55, 0.25),
    "stone": ((0.5, 0.4, 0.42), 0.9, 0.0),
    "stone_light": ((0.66, 0.55, 0.54), 0.9, 0.0),
    "stone_dark": ((0.3, 0.24, 0.27), 0.9, 0.0),
    "obsidian": ((0.17, 0.12, 0.22), 0.35, 0.0),
    "obsidian_light": ((0.3, 0.22, 0.38), 0.4, 0.0),
    "bone": ((0.95, 0.89, 0.76), 0.6, 0.0),
    "wood": ((0.55, 0.32, 0.16), 0.75, 0.0),
    "wood_dark": ((0.34, 0.19, 0.1), 0.8, 0.0),
    "red": ((0.85, 0.13, 0.1), 0.45, 0.0),
    "red_dark": ((0.5, 0.06, 0.07), 0.5, 0.0),
    "cream": ((0.98, 0.92, 0.78), 0.7, 0.0),
    "black": ((0.06, 0.05, 0.06), 0.6, 0.0),
    "faction": ((0.0, 1.0, 1.0), 0.45, 0.0),
}
EMISSIVE = {
    "glow": ((1.0, 0.45, 0.08), 6.0),
    "heart_core": ((1.0, 0.32, 0.08), 6.0),
    "heart_rune": ((1.0, 0.6, 0.15), 5.0),
    "flame_outer": ((1.0, 0.42, 0.06), 2.2),
    "flame_inner": ((1.0, 0.8, 0.3), 2.6),
    "coals": ((1.0, 0.25, 0.04), 1.5),
    "portal_vortex": ((0.7, 0.3, 1.0), 5.0),
    "portal_rune": ((0.75, 0.4, 1.0), 5.0),
    "portal_crystal": ((0.75, 0.45, 1.0), 3.0),
    "bulb_a": ((1.0, 0.85, 0.45), 5.0),
    "bulb_b": ((1.0, 0.85, 0.45), 5.0),
}

_mats: dict = {}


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


# --- groups ----------------------------------------------------------------------------

_groups: dict = {}       # name -> {"pivot": Vector, "objs": [...]}
_group = ["Body"]
_empties: list = []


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
    """An empty: the game attaches particles or lights here."""
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=loc)
    e = bpy.context.active_object
    e.name = name
    _empties.append(e)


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


def ball(r, loc, material, scale=(1, 1, 1), seg=18, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2, rotation=rot)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(o, material, 0)


def gem(r, loc, material, scale=(1, 1, 1), rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_ico_sphere_add(radius=r, subdivisions=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return _finish(o, material, 0, smooth=False)


def ring(r, thick, loc, material, rot=(0, 0, 0), seg=32, minor_seg=10):
    bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=thick, location=loc, rotation=rot,
                                     major_segments=seg, minor_segments=minor_seg)
    return _finish(bpy.context.active_object, material, 0)


def text(body, size, loc, material, rot=(math.radians(90), 0, 0), depth=0.03, font_bold=True):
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
    """A tapered tube through `points` (horns, pipes, curved ribs)."""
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


def wrap(obj, r):
    """Bend a flat front-facing object (e.g. text at y = -r) around the vertical axis."""
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for v in obj.data.vertices:
        a = v.co.x / r
        d = -v.co.y
        v.co.x = math.sin(a) * d
        v.co.y = -math.cos(a) * d
    return obj


def arc(center, r, a0, a1, n, plane="XZ"):
    pts = []
    for i in range(n + 1):
        a = a0 + (a1 - a0) * i / n
        if plane == "XZ":
            pts.append((center[0] + math.cos(a) * r, center[1], center[2] + math.sin(a) * r))
        else:
            pts.append((center[0] + math.cos(a) * r, center[1] + math.sin(a) * r, center[2]))
    return pts


def horn(base, out, length, r0, curl=0.7, segs=10, material="bone"):
    """A chunky curved horn: out along `out` (x,y) and up, curling inward at the tip."""
    o = Vector(out).normalized()
    pts, radii = [], []
    for i in range(segs + 1):
        t = i / segs
        ang = t * math.pi * curl
        d = math.sin(ang) * length * 0.55
        up = (1 - math.cos(ang)) * length * 0.25 + t * length * 0.55
        pts.append(Vector(base) + Vector((o.x, o.y, 0)) * d + Vector((0, 0, up)))
        radii.append(r0 * (1 - t) ** 0.8 + 0.035)
    return tube(pts, radii, material)


def heart_shape(center, width, depth, material, tilt=0.0, n=64, m=14):
    """A puffy 3D love-heart: the classic heart curve in the XZ plane, inflated along Y."""
    sc = width / 32.0
    c = Vector((0, 0, -2.0 * sc))
    bm = bmesh.new()
    rows = []
    for j in range(1, m):
        lat = -math.pi / 2 + math.pi * j / m
        f = math.cos(lat) ** 0.55
        row = []
        for i in range(n):
            t = math.tau * i / n
            x = 16 * math.sin(t) ** 3 * sc
            z = (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) * sc
            q = c + (Vector((x, 0, z)) - c) * f + Vector((0, depth / 2 * math.sin(lat), 0))
            row.append(bm.verts.new(q))
        rows.append(row)
    front = bm.verts.new(c + Vector((0, -depth / 2, 0)))
    back = bm.verts.new(c + Vector((0, depth / 2, 0)))
    for j in range(len(rows) - 1):
        for i in range(n):
            k = (i + 1) % n
            bm.faces.new((rows[j][i], rows[j][k], rows[j + 1][k], rows[j + 1][i]))
    for i in range(n):
        k = (i + 1) % n
        bm.faces.new((front, rows[0][k], rows[0][i]))
        bm.faces.new((back, rows[-1][i], rows[-1][k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(tilt, 3, "X"))
    bmesh.ops.translate(bm, verts=bm.verts, vec=Vector(center))
    me = bpy.data.meshes.new("heart")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("heart", me)
    bpy.context.collection.objects.link(o)
    return _finish(o, material, 0)


def flame(base, height, r, lean):
    """A cartoon flame tongue: a teardrop that leans and curls at the tip."""
    pts, radii = [], []
    n = 9
    for i in range(n + 1):
        t = i / n
        bulge = math.sin(min(1.0, t * 1.6 + 0.12) * math.pi / 2) * (1 - t) ** 0.9
        pts.append((base[0] + lean * t * t * height * 0.5, base[1], base[2] + t * height))
        radii.append(max(0.015, r * bulge))
    return tube(pts, radii, "flame_outer", verts=14)


def rock(r, loc, material, seed, squash=(1, 1, 1)):
    rnd = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(radius=r, subdivisions=1, location=loc)
    o = bpy.context.active_object
    for v in o.data.vertices:
        v.co *= rnd.uniform(0.75, 1.15)
    o.scale = squash
    o.rotation_euler = (rnd.random() * 3, rnd.random() * 3, rnd.random() * 3)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return _finish(o, material, 0, smooth=False)


# --- landmarks ---------------------------------------------------------------------------

LANDMARKS = {}


def landmark(fn):
    LANDMARKS[fn.__name__] = fn
    return fn


CORE_Z = 4.45


@landmark
def heart():
    """The Branch Furnace: a clawed cast-iron furnace holding a beating, horned ember heart in
    a gold prong setting, orbited by a rune ring and a padlocked chain."""
    # Stepped octagonal dais.
    cyl(2.95, 0.26, (0, 0, 0), "stone_dark", verts=8, bevel=0.07, rot=(0, 0, math.pi / 8))
    cyl(2.5, 0.26, (0, 0, 0.26), "stone", verts=8, bevel=0.07, rot=(0, 0, math.pi / 8))
    for k in range(8):
        a = math.pi / 8 + k * math.tau / 8
        ball(0.12, (math.cos(a) * 2.78, math.sin(a) * 2.78, 0.27), "brass", seg=12)
    # Clawed feet.
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        c, s = math.cos(a), math.sin(a)
        ball(0.5, (c * 1.6, s * 1.6, 0.72), "iron", scale=(1.2, 1.2, 0.75))
        for j in (-1, 0, 1):
            b = a + j * 0.32
            tube([(math.cos(b) * 1.95, math.sin(b) * 1.95, 0.7), (math.cos(b) * 2.3, math.sin(b) * 2.3, 0.62),
                  (math.cos(b) * 2.45, math.sin(b) * 2.45, 0.53)], [0.13, 0.09, 0.03], "bone", verts=10)
    # Furnace drum.
    cyl(1.72, 2.08, (0, 0, 0.52), "iron", verts=28, bevel=0.08, r2=1.55)
    ring(1.74, 0.09, (0, 0, 0.62), "brass")
    ring(1.57, 0.09, (0, 0, 2.55), "brass")
    for k in range(16):
        a = k * math.tau / 16
        ball(0.07, (math.cos(a) * 1.6, math.sin(a) * 1.6, 2.33), "brass", seg=10)
    # Fire mouths: a big one in front, smaller ones left/right/back.
    for k, (w, h) in enumerate([(1.2, 0.95), (0.75, 0.7), (0.9, 0.7), (0.75, 0.7)]):
        a = -math.pi / 2 + k * math.pi / 2
        c, s = math.cos(a), math.sin(a)
        rot = (0, 0, a + math.pi / 2)
        z = 1.42
        box((w + 0.24, 0.2, h + 0.24), (c * 1.56, s * 1.56, z), "brass", bevel=0.06, rot=rot)
        box((w, 0.2, h), (c * 1.63, s * 1.63, z), "glow", bevel=0.03, rot=rot)
        nb = 4 if k == 0 else 3
        for b in range(nb):
            off = (b - (nb - 1) / 2) * w / nb
            px, py = c * 1.74 + -s * off, s * 1.74 + c * off
            cyl(0.045, h + 0.1, (px, py, z - (h + 0.1) / 2), "iron_dark", verts=8, bevel=0)
    # Collar cup holding the heart, banded in the owner's colour, with the logo medallion in
    # front, tilted up towards the camera.
    cyl(1.4, 0.68, (0, 0, 2.58), "iron", verts=28, bevel=0.06, r2=1.62)
    ring(1.63, 0.1, (0, 0, 3.26), "gold")
    ball(1.5, (0, 0, 3.22), "coals", scale=(1, 1, 0.12))
    cyl(1.52, 0.4, (0, 0, 2.72), "faction", verts=28, bevel=0.03, r2=1.63)
    tilt = math.radians(90 - 35)
    cyl(0.64, 0.16, (0, -1.48, 2.9), "gold", verts=28, bevel=0.04, rot=(tilt, 0, 0))
    cyl(0.54, 0.1, (0, -1.56, 2.94), "black", verts=28, bevel=0.02, rot=(tilt, 0, 0))
    cyl(0.46, 0.1, (0, -1.6, 2.97), "faction", verts=28, bevel=0.02, rot=(tilt, 0, 0))
    text("H", 0.8, (0, -1.7, 3.03), "gold", rot=(tilt, 0, 0), depth=0.05)
    for side in (-1, 1):
        horn((side * 0.4, -1.4, 3.43), (side, -0.4), 0.55, 0.1, curl=0.6)
    # Gold prongs hold the heart like a gem in a ring setting.
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        c, s = math.cos(a), math.sin(a)
        pts = [(c * r, s * r, z) for r, z in ((1.45, 3.2), (1.7, 3.75), (1.68, 4.4), (1.4, 5.0))]
        tube(pts, [0.12, 0.11, 0.09, 0.07], "gold", verts=12)
        ball(0.13, pts[-1], "gold", seg=12)
    # Exhaust vents at the back of the drum (embers and, when hurt, smoke).
    for side in (-1, 1):
        a = math.pi / 2 + side * 0.65
        c, s = math.cos(a), math.sin(a)
        tube([(c * 1.42, s * 1.42, 1.95), (c * 1.85, s * 1.85, 2.1), (c * 1.98, s * 1.98, 2.5),
              (c * 1.98, s * 1.98, 2.8)], [0.17, 0.17, 0.17, 0.17], "iron", verts=14)
        cyl(0.24, 0.16, (c * 1.98, s * 1.98, 2.72), "brass", verts=14, bevel=0.03)
        marker("Ember" + ("L" if side < 0 else "R"), (c * 1.98, s * 1.98, 2.95))
    # The beating heart itself, with little devil horns.
    with group("Core", (0, 0, CORE_Z)):
        w = 3.2
        heart_shape((0, 0, CORE_Z + 2 * w / 32), w, 1.7, "heart_core", tilt=-0.22)
        for side in (-1, 1):
            horn((side * 0.85, 0.2, CORE_Z + 1.1), (side, 0.1), 1.5, 0.25, curl=0.8)
    # Rune ring (spun by the game).
    with group("RingA", (0, 0, CORE_Z)):
        ring(2.2, 0.12, (0, 0, CORE_Z), "brass", seg=48)
        ring(2.2, 0.05, (0, 0, CORE_Z + 0.13), "gold_dark", seg=48, minor_seg=6)
        for k in range(12):
            a = k * math.tau / 12
            c, s = math.cos(a), math.sin(a)
            box((0.12, 0.34, 0.34), (c * 2.33, s * 2.33, CORE_Z), "gold", bevel=0.04, rot=(0, 0, a))
            box((0.08, 0.2, 0.2), (c * 2.4, s * 2.4, CORE_Z), "heart_rune", bevel=0.02, rot=(0, 0, a))
    # Padlocked chain ring.
    with group("RingB", (0, 0, CORE_Z)):
        n = 44
        for k in range(n):
            a = k * math.tau / n
            c, s = math.cos(a), math.sin(a)
            rot = (0, 0, a + math.pi / 2) if k % 2 == 0 else (math.pi / 2, 0, a + math.pi / 2)
            ring(0.2, 0.055, (c * 2.9, s * 2.9, CORE_Z), "iron_dark", rot=rot, seg=12, minor_seg=6)
        for k in range(4):
            a = k * math.pi / 2 + math.pi / 4
            c, s = math.cos(a), math.sin(a)
            ring(0.14, 0.04, (c * 2.9, s * 2.9, CORE_Z - 0.2), "brass", rot=(math.pi / 2, 0, a + math.pi / 2), seg=12)
            box((0.38, 0.18, 0.32), (c * 2.9, s * 2.9, CORE_Z - 0.42), "gold", bevel=0.05, rot=(0, 0, a + math.pi / 2))
            box((0.06, 0.2, 0.1), (c * 2.9, s * 2.9, CORE_Z - 0.45), "black", bevel=0.01, rot=(0, 0, a + math.pi / 2))
    marker("CoreFx", (0, 0, CORE_Z))


@landmark
def landmark_brazier():
    """Heart-room corner pillar: a stone column with a fire bowl and the owner's banner."""
    box((1.25, 1.25, 0.32), (0, 0, 0.16), "stone_dark", bevel=0.07)
    box((1.05, 1.05, 0.22), (0, 0, 0.42), "stone", bevel=0.06)
    box((0.82, 0.82, 2.25), (0, 0, 1.63), "stone_light", bevel=0.08)
    for z in (0.95, 2.35):
        box((0.9, 0.9, 0.12), (0, 0, z), "brass", bevel=0.03)
    box((1.12, 1.12, 0.26), (0, 0, 2.86), "stone", bevel=0.07)
    # Fire bowl with little horns.
    cyl(0.28, 0.2, (0, 0, 2.98), "iron", verts=16, bevel=0.03)
    cyl(0.38, 0.5, (0, 0, 3.15), "brass", verts=20, bevel=0.04, r2=0.72)
    ring(0.72, 0.07, (0, 0, 3.65), "gold")
    ball(0.62, (0, 0, 3.58), "iron_dark", scale=(1, 1, 0.22))
    rnd = random.Random(2)
    for k in range(11):
        a = k * 2.4
        d = 0.18 + (k % 3) * 0.16
        rock(rnd.uniform(0.12, 0.17), (math.cos(a) * d, math.sin(a) * d, 3.68), "coals" if k % 3 else "iron_dark", seed=k)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        horn((math.cos(a) * 0.62, math.sin(a) * 0.62, 3.55), (math.cos(a), math.sin(a)), 0.55, 0.08, curl=0.5)
    with group("Flame", (0, 0, 3.6)):
        flame((0, 0, 3.55), 1.65, 0.5, 0.0)
        flame((0.3, 0.05, 3.6), 0.95, 0.27, 0.35)
        flame((-0.28, -0.1, 3.6), 1.1, 0.3, -0.3)
        flame((0.05, 0.3, 3.6), 0.85, 0.25, 0.2)
    marker("FlameFx", (0, 0, 4.2))
    # Banner on the front face, hanging from a brass rod (swayed by the game).
    with group("Banner", (0, -0.55, 2.62)):
        cyl(0.05, 1.15, (-0.575, -0.55, 2.62), "brass", verts=10, bevel=0, rot=(0, math.pi / 2, 0))
        for x in (-0.6, 0.6):
            ball(0.09, (x, -0.55, 2.62), "gold", seg=10)
        bm = bmesh.new()
        w, top, bot, notch = 0.42, 2.55, 0.85, 0.3
        outline = [(-w, top), (w, top), (w, bot), (0, bot + notch), (-w, bot)]
        front = [bm.verts.new((x, -0.58, z)) for x, z in outline]
        back = [bm.verts.new((x, -0.52, z)) for x, z in outline]
        bm.faces.new(front)
        bm.faces.new(list(reversed(back)))
        for i in range(len(outline)):
            j = (i + 1) % len(outline)
            bm.faces.new((front[i], back[i], back[j], front[j]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new("banner")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("banner", me)
        bpy.context.collection.objects.link(o)
        _finish(o, "faction", 0.015, smooth=False)
        box((0.9, 0.1, 0.1), (0, -0.55, 2.48), "gold", bevel=0.02)
        for y, r in ((-0.6, math.radians(90)), (-0.5, math.radians(-90))):
            ring(0.25, 0.035, (0, y, 1.85), "gold", rot=(r, 0, 0), seg=24, minor_seg=6)
            text("H", 0.42, (0, y - (0.01 if y < -0.55 else -0.01), 1.85), "gold",
                 rot=(math.radians(90), 0, 0 if y < -0.55 else math.pi), depth=0.02)


@landmark
def portal():
    """The recruitment gate: an obsidian ring with glowing runes around a swirling vortex,
    floating debris, crystal clusters and a NOW HIRING marquee."""
    rnd = random.Random(11)
    C, R = 2.5, 1.9
    # Round dais with a ring of rune dashes.
    cyl(2.95, 0.1, (0, 0, 0), "stone_dark", verts=32, bevel=0.04)
    for k in range(24):
        a = (k + 0.5) * math.tau / 24
        box((0.7, 0.05, 0.06), (math.cos(a) * 2.5, math.sin(a) * 2.5, 0.1), "stone", bevel=0.02, rot=(0, 0, a + math.pi / 2))
    cyl(2.1, 0.14, (0, 0, 0.08), "stone", verts=28, bevel=0.05)
    cyl(1.75, 0.08, (0, 0, 0.18), "obsidian_light", verts=28, bevel=0.03)
    for k in range(14):
        a = k * math.tau / 14
        box((0.08, 0.3, 0.04), (math.cos(a) * 1.92, math.sin(a) * 1.92, 0.22), "portal_rune", bevel=0.01,
            rot=(0, 0, a))
    # The ring of obsidian blocks.
    n = 16
    for k in range(n):
        a = -math.pi / 2 + k * math.tau / n
        c, s = math.cos(a), math.sin(a)
        x, z = c * R, C + s * R
        m = "obsidian" if k % 2 == 0 else "obsidian_light"
        box((0.72, 0.78, 0.7), (x, 0, z), m, bevel=0.08, rot=(0, -a, 0))
        if k == 0:
            continue
        # A glowing glyph on each block's front face.
        g = rnd.randrange(4)
        fx, fz = c * (R + 0.04), C + s * (R + 0.04)
        rot = (0, -a, 0)
        tx, tz = -s, c  # along the ring
        if g == 0:
            box((0.1, 0.06, 0.36), (fx, -0.4, fz), "portal_rune", bevel=0.01, rot=rot)
            box((0.32, 0.06, 0.08), (fx, -0.4, fz), "portal_rune", bevel=0.01, rot=rot)
        elif g == 1:
            ring(0.13, 0.035, (fx, -0.4, fz), "portal_rune", rot=(math.pi / 2, 0, 0), seg=16, minor_seg=6)
            box((0.06, 0.06, 0.06), (fx, -0.42, fz), "portal_rune", bevel=0.01)
        elif g == 2:
            for d in (-0.1, 0.1):
                box((0.07, 0.06, 0.34), (fx + tx * d, -0.4, fz + tz * d), "portal_rune", bevel=0.01, rot=rot)
        else:
            box((0.36, 0.06, 0.07), (fx, -0.4, fz), "portal_rune", bevel=0.01, rot=(0, -a + 0.8, 0))
            box((0.36, 0.06, 0.07), (fx, -0.4, fz), "portal_rune", bevel=0.01, rot=(0, -a - 0.8, 0))
    # Gold lining on both faces, inner and outer edge.
    for y in (-0.4, 0.4):
        ring(R - 0.38, 0.06, (0, y, C), "gold", rot=(math.pi / 2, 0, 0), seg=48, minor_seg=8)
        ring(R + 0.38, 0.06, (0, y, C), "gold", rot=(math.pi / 2, 0, 0), seg=48, minor_seg=8)
    # Keystone with a horned eye gem.
    box((1.0, 0.95, 0.9), (0, 0, C + R + 0.05), "obsidian", bevel=0.1)
    cyl(0.34, 0.12, (0, -0.47, C + R + 0.05), "gold", verts=20, bevel=0.03, rot=(math.pi / 2, 0, 0))
    gem(0.25, (0, -0.58, C + R + 0.05), "portal_crystal", scale=(1, 0.6, 1.25))
    for side in (-1, 1):
        horn((side * 0.38, 0, C + R + 0.42), (side, 0), 0.9, 0.16, curl=0.65)
    # Buttress feet.
    for side in (-1, 1):
        box((0.95, 1.05, 0.75), (side * 1.85, 0, 0.6), "stone_dark", bevel=0.09)
        box((1.1, 1.2, 0.18), (side * 1.85, 0, 0.32), "stone", bevel=0.05)
    # Crystal clusters at the feet.
    for side in (-1, 1):
        for j in range(4):
            h = rnd.uniform(0.55, 1.1)
            x = side * (2.45 + rnd.uniform(-0.15, 0.25))
            y = rnd.uniform(-0.55, 0.45)
            lean = rnd.uniform(0.15, 0.45) * side
            cyl(rnd.uniform(0.12, 0.2), h, (x, y, 0.0), "portal_crystal", verts=6, bevel=0,
                r2=0.02, rot=(rnd.uniform(-0.25, 0.25), lean, rnd.random()))
    # Marquee sign on top: NOW HIRING with chasing bulbs.
    top = C + R + 0.55
    for x in (-0.75, 0.75):
        cyl(0.07, 0.65, (x, 0.05, top - 0.15), "brass", verts=10, bevel=0)
    sign_tilt = math.radians(14)
    sz = top + 0.85
    sign_rot = (sign_tilt, 0, 0)

    def on_sign(x, dz, dy):
        # Rotate a point on the sign plane around the sign's horizontal axis.
        y0, z0 = dy, dz
        return (x, 0.05 + y0 * math.cos(sign_tilt) - z0 * math.sin(sign_tilt),
                sz + y0 * math.sin(sign_tilt) + z0 * math.cos(sign_tilt))

    box((3.1, 0.2, 0.95), on_sign(0, 0, 0), "red", bevel=0.07, rot=sign_rot)
    box((2.75, 0.06, 0.62), on_sign(0, 0, -0.1), "cream", bevel=0.03, rot=sign_rot)
    text("NOW HIRING", 0.42, on_sign(0, -0.02, -0.14), "red_dark", rot=(math.radians(90) + sign_tilt, 0, 0), depth=0.04)
    for side in (-1, 1):
        horn((side * 1.45, 0.05, sz + 0.3), (side, 0), 0.6, 0.12, curl=0.6)
    bulbs = []
    for i in range(13):
        x = -1.38 + i * 2.76 / 12
        bulbs += [(x, 0.4), (x, -0.4)]
    for z in (-0.13, 0.13):
        bulbs += [(-1.45, z), (1.45, z)]
    for i, (x, z) in enumerate(bulbs):
        ball(0.065, on_sign(x, z, -0.12), "bulb_a" if i % 4 < 2 else "bulb_b", seg=10)
    # "APPLY WITHIN" sandwich board by the dais.
    for s in (-1, 1):
        box((0.85, 0.06, 1.0), (2.15, -1.55 + s * 0.17, 0.5), "wood", bevel=0.03, rot=(s * 0.18, 0, 0.35))
    box((0.7, 0.04, 0.82), (2.12, -1.74, 0.52), "black", bevel=0.01, rot=(-0.18, 0, 0.35))
    text("APPLY\nWITHIN", 0.17, (2.11, -1.77, 0.56), "cream", rot=(math.radians(90) - 0.18, 0, 0.35), depth=0.01)
    # The vortex surface (shaded by landmark_vortex.gdshader).
    with group("Vortex", (0, 0, C)):
        bpy.ops.mesh.primitive_circle_add(vertices=48, radius=R - 0.32, location=(0, 0, C),
                                          rotation=(math.pi / 2, 0, 0), fill_type="TRIFAN")
        _finish(bpy.context.active_object, "portal_vortex", 0, smooth=False)
    # Floating debris (orbited by the game).
    for i in range(7):
        a = math.radians(-60 + i * 50 + rnd.uniform(-10, 10))
        d = rnd.uniform(2.4, 3.1)
        loc = (math.cos(a) * d, math.sin(a) * d * 0.8 + 0.3, rnd.uniform(1.0, 4.2))
        with group("Debris%d" % i, loc):
            rock(rnd.uniform(0.2, 0.36), loc, "obsidian" if i % 2 else "stone", seed=i, squash=(1, 0.85, 0.8))
            if i % 3 == 0:
                gem(0.09, (loc[0], loc[1] - 0.22, loc[2] + 0.05), "portal_crystal")
    marker("VortexFx", (0, 0, C))


# --- build / export / preview --------------------------------------------------------------

def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    _groups.clear()
    _empties.clear()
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
    for o in objs + _empties:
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
    scene.render.resolution_x = 800
    scene.render.resolution_y = 800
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
    for tag, off in (("a", Vector((0.0, -1.25, 0.95))), ("b", Vector((0.95, -0.95, 0.5)))):
        bpy.ops.object.camera_add(location=center + off * size)
        cam = bpy.context.active_object
        cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = 50
        scene.camera = cam
        scene.render.filepath = os.path.join(PREVIEW, "%s_%s.png" % (name, tag))
        bpy.ops.render.render(write_still=True)


def main() -> None:
    names = [n for n in LANDMARKS if not ONLY or n in ONLY]
    for n in names:
        reset()
        LANDMARKS[n]()
        objs = _join_groups()
        export(n, objs)
        if DO_PREVIEW:
            preview(n, objs)
        print("LANDMARK", n, ", ".join("%s(%d)" % (k, len(g["objs"])) for k, g in _groups.items()))


main()
