"""Build the knockable street cone, assets/props/traffic_cone.glb.

    blender --background --python tools/blender/make_cone.py -- out.glb

A 0.7 m low-poly cone on a clipped-corner rubber base, origin at the bottom
centre, three flat materials and no textures. Use full paths if Blender is a
Flatpak.
"""
import math
import sys

import bmesh
import bpy

SIDES = 16
HEIGHT = 0.70
ORANGE, BAND, RUBBER = 0, 1, 2
COLOURS = [("cone_orange", "E8590C", 0.65), ("cone_band", "E9E4D6", 0.35), ("cone_rubber", "1A1A1C", 0.85)]


def linear(hex_colour):
    values = [int(hex_colour[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values] + [1.0]


def material(name, hex_colour, roughness):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Base Color"].default_value = linear(hex_colour)
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def octagon(half, clip):
    h, c = half, clip
    return [(h, -h + c), (h, h - c), (h - c, h), (-h + c, h), (-h, h - c), (-h, -h + c), (-h + c, -h), (h - c, -h)]


def circle(radius):
    step = 2 * math.pi / SIDES
    return [(radius * math.cos(step * i), radius * math.sin(step * i)) for i in range(SIDES)]


def body_radius(z):
    return 0.128 + (0.034 - 0.128) * (z - 0.085) / (0.69 - 0.085)


out = sys.argv[sys.argv.index("--") + 1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bm = bmesh.new()


def ring(points, z):
    return [bm.verts.new((x, y, z)) for x, y in points]


def bridge(lower, upper, index):
    count = len(lower)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((lower[i], lower[j], upper[j], upper[i])).material_index = index


# Rubber base.
base = [ring(octagon(h, c), z) for h, c, z in
        [(0.185, 0.045, 0.0), (0.19, 0.047, 0.012), (0.19, 0.047, 0.038), (0.175, 0.042, 0.052)]]
bm.faces.new(list(reversed(base[0]))).material_index = RUBBER
for lower, upper in zip(base, base[1:]):
    bridge(lower, upper, RUBBER)
bm.faces.new(base[-1]).material_index = RUBBER

# Body: collar, two reflective bands and a hollow-looking tip.
profile = [(0.052, 0.148)] + [(z, body_radius(z)) for z in (0.085, 0.29, 0.40, 0.47, 0.545, 0.69)]
profile += [(HEIGHT, 0.029), (HEIGHT, 0.022), (0.66, 0.020)]
colours = [ORANGE, ORANGE, BAND, ORANGE, BAND, ORANGE, ORANGE, ORANGE, RUBBER]
rings = [ring(circle(radius), z) for z, radius in profile]
for lower, upper, index in zip(rings, rings[1:], colours):
    bridge(lower, upper, index)
bm.faces.new(rings[-1]).material_index = RUBBER

bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
mesh = bpy.data.meshes.new("TrafficCone")
bm.to_mesh(mesh)
bm.free()
for colour in COLOURS:
    mesh.materials.append(material(*colour))
cone = bpy.data.objects.new("TrafficCone", mesh)
bpy.context.scene.collection.objects.link(cone)
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_yup=True)
mesh.calc_loop_triangles()
print(f"{out}: {len(mesh.loop_triangles)} tris")
