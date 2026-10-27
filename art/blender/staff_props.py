"""STAFF part props, built with the helpers and conventions of traps.py.

  blender -b --factory-startup --python art/blender/staff_props.py -- [--only NAME,...] [--preview]

  coffin   Legal Counsel's bed: a lacquered coffin with a red velvet lining, the lid slid half
           off towards the feet (CreatureLayer puts it under a sleeping vampire). Faces -Y, long axis X.
"""
import os
import sys

_here = os.path.dirname(os.path.abspath(__file__))
_path = os.path.join(_here, "traps.py")
# Reuse traps.py's palette, helpers and export, without building its models.
exec(compile(open(_path).read().rsplit("\nmain()", 1)[0], _path, "exec"))

PALETTE.update({
    "lacquer": ((0.16, 0.07, 0.09), 0.25, 0.1),
    "velvet": ((0.62, 0.05, 0.1), 0.95, 0.0),
    "velvet_dark": ((0.38, 0.02, 0.06), 0.95, 0.0),
})
PREVIEW = os.path.join(ROOT, "art", "work", "staff_props")
MODELS.clear()

# The coffin outline (x along the body, y across): narrow at the feet, widest at the shoulders.
_OUTLINE = [(-1.15, -0.32), (0.55, -0.55), (1.15, -0.4), (1.15, 0.4), (0.55, 0.55), (-1.15, 0.32)]


def _prism(points, z0, z1, material, scale=1.0, inset=0.0):
    """Extrude a 2D outline (scaled about its centre) from z0 to z1."""
    bm = bmesh.new()
    bottom = [bm.verts.new(Vector((x * scale, y * scale, z0))) for x, y in points]
    top = [bm.verts.new(Vector((x * scale, y * scale, z1))) for x, y in points]
    bm.faces.new(list(reversed(bottom)))
    bm.faces.new(top)
    n = len(points)
    for k in range(n):
        a, b = k, (k + 1) % n
        bm.faces.new([bottom[a], bottom[b], top[b], top[a]])
    me = bpy.data.meshes.new("prism")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("prism", me)
    bpy.context.collection.objects.link(obj)
    return _finish(obj, material, 0.04)


@model
def coffin():
    """Lacquered coffin with gold handles and a red velvet lining; the lid is slid half off."""
    for x in (-0.85, 0.85):
        for y in (-0.3, 0.3):
            ball(0.09, (x, y, 0.06), "gold", scale=(1, 1, 0.7))
    _prism(_OUTLINE, 0.08, 0.72, "lacquer")
    _prism(_OUTLINE, 0.5, 0.74, "velvet", scale=0.86)
    # A little velvet pillow at the head end.
    ball(0.22, (0.82, 0, 0.72), "velvet_dark", scale=(0.8, 1.4, 0.45))
    for x in (-0.4, 0.4):
        for sy in (-1, 1):
            box((0.32, 0.06, 0.08), (x, sy * 0.5, 0.42), "gold", bevel=0.02)
    # The lid, slid half off towards the feet and askew, a gold name plate on it.
    with group("Lid", (0, 0, 0.74)):
        lid = _prism(_OUTLINE, 0.74, 0.86, "lacquer")
        lid.rotation_euler = (0, 0, math.radians(14))
        lid.location = (-0.95, 0.22, 0.0)
        box((0.6, 0.18, 0.04), (-1.05, 0.08, 0.88), "gold", bevel=0.015, rot=(0, 0, math.radians(14)))

main()
