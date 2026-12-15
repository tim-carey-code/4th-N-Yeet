"""Build placeholder gear on the shared skeleton from base_player.glb (issue #126).

    blender --background --python tools/blender/make_gear.py -- \
        base_player.glb out_dir

Writes base_player_gear.glb (Gear_Jersey, Gear_Cleats, Gear_Helmet; with --body=titan, the
bulky body of #793, only a fitted sleeveless Gear_Jersey) and one
1024 px colour mask per piece (R primary, G secondary, B trim) for
jersey_mask.gdshader. The jersey and cleats are shells of the body surface, so
they keep its skin weights; the helmet follows the Head bone only. Heights are
in metres on the 1.83 m body. Use full paths if Blender is a Flatpak.
"""
import math
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

SIZE = 1024
JERSEY_TRIS, CLEAT_TRIS = 2200, 900
JERSEY_OFFSET, CLEAT_OFFSET = 0.017, 0.008
TITAN_JERSEY_OFFSET = 0.022
WAIST, COLLAR, SLEEVE_END = 0.99, 1.545, 0.40  # z, z, |x| of the T-pose arm
ANKLE = 0.125

args = sys.argv[sys.argv.index("--") + 1:]
TITAN = "--body=titan" in args
source, out = [a for a in args if not a.startswith("--")]
# The big, bulky body (#793): sleeveless tank with armholes cut round the T-pose arm.
if TITAN:
    WAIST, COLLAR = 0.925, 1.60
    ARM_Z, ARM_R, SIDE = 1.45, 0.135, 0.31  # arm axis height, armhole radius, half width
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
rig.animation_data_clear()
for action in list(bpy.data.actions):
    bpy.data.actions.remove(action)
for bone in rig.pose.bones:
    bone.matrix_basis.identity()
meshes = {o.name: o for o in bpy.data.objects if o.type == "MESH" and o.parent}
body = meshes["BodyMesh"]


def select(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def shell(name, keep, offset, tris, cuts, refine=None):
    """Copy the body faces that pass keep(), thin them out and push them outward."""
    obj = body.copy()
    obj.data = body.data.copy()
    obj.name = obj.data.name = name
    bpy.context.scene.collection.objects.link(obj)
    obj.data.materials.clear()
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    for point, normal in cuts:  # straight openings instead of ragged triangle edges
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:],
                               plane_co=point, plane_no=normal, dist=1e-5)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    if refine:  # cut the openings from a finer mesh so their edges run clean
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if not refine(f.calc_center_median())],
                         context="FACES")
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=False)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if not keep(f.calc_center_median())],
                     context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    select(obj)
    bpy.ops.mesh.customdata_custom_splitnormals_clear()
    count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    mod = obj.modifiers.new("thin", "DECIMATE")
    mod.ratio = min(1.0, tris / count)
    while obj.modifiers[0] != mod:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.normal_update()
    normals = [v.normal.copy() for v in bm.verts]
    for v, n in zip(bm.verts, normals):
        v.co += n * offset
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def unwrap(obj):
    while obj.data.uv_layers:
        obj.data.uv_layers.remove(obj.data.uv_layers[0])
    obj.data.uv_layers.new(name="UVMap")
    select(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")


def paint(obj, region, filename):
    """Rasterise the mask in UV space; region(points) returns 0, 1 or 2 per point."""
    mesh = obj.data
    mesh.calc_loop_triangles()
    uv = mesh.uv_layers.active.data
    image = np.zeros((SIZE, SIZE, 4), np.float32)
    filled = np.zeros((SIZE, SIZE), bool)
    for tri in mesh.loop_triangles:
        t = np.array([uv[i].uv[:] for i in tri.loops]) * SIZE
        p = np.array([mesh.vertices[i].co[:] for i in tri.vertices])
        lo = np.maximum(np.floor(t.min(0)).astype(int) - 2, 0)
        hi = np.minimum(np.ceil(t.max(0)).astype(int) + 3, SIZE)
        a, b = t[1] - t[0], t[2] - t[0]
        area = a[0] * b[1] - a[1] * b[0]
        if abs(area) < 1e-9 or (hi <= lo).any():
            continue
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
        d = np.stack([xs - t[0, 0], ys - t[0, 1]], -1)
        w1 = (d[..., 0] * b[1] - d[..., 1] * b[0]) / area
        w2 = (a[0] * d[..., 1] - a[1] * d[..., 0]) / area
        w = np.stack([1 - w1 - w2, w1, w2], -1)
        inside = (w > -0.02).all(-1)
        near = (w > -0.6).all(-1)  # bleed past the island edge
        rows, cols = ys.astype(int), xs.astype(int)
        use = inside | (near & ~filled[rows, cols])
        points = np.clip(w, 0, 1) @ p
        ids = region(points[use])
        image[rows[use], cols[use]] = np.eye(4)[ids] * (1, 1, 1, 0) + (0, 0, 0, 1)
        filled[rows[inside], cols[inside]] = True
    image[..., 3] = 1
    target = bpy.data.images.new(filename, SIZE, SIZE, alpha=True)
    target.pixels.foreach_set(image.ravel())
    target.filepath_raw = f"{out}/{filename}"
    target.file_format = "PNG"
    target.save()


def neck_z(x, front):
    """Neckline height at |x| (the V is cut by the front and back lines)."""
    # a little above the body tank's own collar (front 1.42, back 1.46 at the middle), so
    # the cloth under it never peeks out
    return np.where(front, 1.445, 1.49) + 1.0 * x


def titan_keep(c):
    x, z = abs(c.x), c.z
    if not (WAIST < z < COLLAR) or x > SIDE:
        return False
    if x > 0.19 and abs(z - ARM_Z) < ARM_R:
        return False  # armhole
    if x > 0.25 and z > ARM_Z:
        return False
    return z < neck_z(x, c.y < 0)


def titan_region(p):
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    ids = np.zeros(len(p), int)
    ids[(z > 1.52) & (x > 0.10)] = 1  # shoulder yokes
    ids[(x > 0.17) & (np.abs(z - ARM_Z) < ARM_R + 0.03)] = 2  # armhole binding
    ids[z > neck_z(x, y < 0) - 0.035] = 2  # collar
    ids[z < WAIST + 0.03] = 2  # hem
    return ids


def jersey_region(p):
    if TITAN:
        return titan_region(p)
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    ids = np.zeros(len(p), int)  # primary: body
    ids[(z > 1.43 + 0.10 * np.clip(x - 0.05, 0, 0.2)) & (x < 0.29)] = 1  # shoulder yokes
    ids[(x > SLEEVE_END - 0.075) & (x <= SLEEVE_END - 0.045)] = 1  # sleeve stripes
    ids[(x > SLEEVE_END - 0.045) & (x <= SLEEVE_END - 0.025)] = 2
    ids[(x < 0.13) & (z > COLLAR - 0.025)] = 2  # collar
    ids[x > SLEEVE_END - 0.012] = 2  # cuffs
    ids[z < WAIST + 0.025] = 2  # hem
    return ids


def cleat_region(p):
    z = p[:, 2]
    ids = np.zeros(len(p), int)
    ids[z < 0.035] = 2  # sole plate
    ids[(z > 0.055) & (z < 0.075)] = 1  # side stripe
    return ids


def solid(name, mesh_builder, bone):
    """A new mesh skinned rigidly to one bone."""
    bm = bmesh.new()
    mesh_builder(bm)
    data = bpy.data.meshes.new(name)
    bm.to_mesh(data)
    bm.free()
    obj = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = rig
    obj.modifiers.new("Armature", "ARMATURE").object = rig
    obj.vertex_groups.new(name=bone).add(range(len(data.vertices)), 1.0, "REPLACE")
    return obj


def tube(bm, path, radius, sides=6):
    rings = []
    for i, p in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = along.orthogonal().normalized() if not rings else \
            (side - along * side.dot(along)).normalized()
        up = along.cross(side)
        rings.append([bm.verts.new(p + (side * math.cos(a) + up * math.sin(a)) * radius)
                      for a in (k * math.tau / sides for k in range(sides))])
    for a, b in zip(rings, rings[1:]):
        for k in range(sides):
            bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
    for ring in (rings[0][::-1], rings[-1]):
        bm.faces.new(ring)


# Jersey: torso and upper arms of the body, short sleeves.
if TITAN:
    JERSEY_TRIS = 4500
    jersey = shell("Gear_Jersey", titan_keep, TITAN_JERSEY_OFFSET, JERSEY_TRIS,
                   [((0, 0, WAIST), (0, 0, 1)), ((0, 0, COLLAR), (0, 0, 1))],
                   refine=lambda c: 0.9 < c.z < 1.65 and abs(c.x) < 0.34)
else:
    jersey = shell("Gear_Jersey",
                   lambda c: WAIST < c.z < COLLAR and abs(c.x) < SLEEVE_END,
                   JERSEY_OFFSET, JERSEY_TRIS,
                   [((0, 0, WAIST), (0, 0, 1)), ((0, 0, COLLAR), (0, 0, 1)),
                    ((SLEEVE_END, 0, 0), (1, 0, 0)), ((-SLEEVE_END, 0, 0), (1, 0, 0))])
unwrap(jersey)
paint(jersey, jersey_region, "gear_jersey_mask.png")

def finish():
    for obj in list(bpy.data.objects):
        if obj != rig and not obj.name.startswith("Gear_"):
            bpy.data.objects.remove(obj)
    total = 0
    for obj in bpy.data.objects:
        if obj.type == "MESH":
            count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
            total += count
            print(f"{obj.name}: {count} tris")
    print(f"total {total} tris")
    bpy.ops.export_scene.gltf(filepath=f"{out}/base_player_gear.glb", export_format="GLB",
                              export_animations=False, export_materials="NONE")


if TITAN:
    # The bulky body wears its shoes in the texture and nobody wears a helmet: jersey only.
    finish()
    raise SystemExit(0)

# Cleats: a shell of the shoes plus studs under each.
cleats = shell("Gear_Cleats", lambda c: c.z < ANKLE, CLEAT_OFFSET, CLEAT_TRIS,
               [((0, 0, ANKLE), (0, 0, 1))])
unwrap(cleats)
paint(cleats, cleat_region, "gear_cleats_mask.png")
studs = []
for side, sign in (("Left", 1), ("Right", -1)):
    sole = [v.co for v in cleats.data.vertices if v.co.x * sign > 0 and v.co.z < 0.03]
    lo = Vector((min(c.x for c in sole), min(c.y for c in sole), min(c.z for c in sole)))
    hi = Vector((max(c.x for c in sole), max(c.y for c in sole), 0))
    # Front studs follow the toes, back studs the heel.
    for bone, rows in ((side + "Toes", (0.2,)), (side + "Foot", (0.4, 0.82))):
        def build(bm, rows=rows):
            for fy in rows:
                for fx in (0.28, 0.72):
                    at = Vector((lo.x + (hi.x - lo.x) * fx, lo.y + (hi.y - lo.y) * fy, lo.z))
                    tube(bm, [at + Vector((0, 0, 0.006)), at - Vector((0, 0, 0.012))], 0.008, 5)
        studs.append(solid(f"stud_{bone}", build, bone))
for stud in studs:
    stud.data.uv_layers.new(name="UVMap")
    for loop in stud.data.uv_layers[0].data:
        loop.uv = (0, 0)  # the corner texel, painted as trim below
mask = bpy.data.images.load(f"{out}/gear_cleats_mask.png")
pixels = np.array(mask.pixels[:], np.float32).reshape(SIZE, SIZE, 4)
pixels[:4, :4] = (0, 0, 1, 1)
mask.pixels.foreach_set(pixels.ravel())
mask.save()
select(cleats)
for stud in studs:
    stud.select_set(True)
bpy.ops.object.join()

# Helmet: an ellipsoid shell round the head and hair, face opening, wire face mask.
points = [meshes[n].matrix_world @ v.co for n in ("HeadMesh", "HairMesh")
          for v in meshes[n].data.vertices]
points = [p for p in points if p.z > 1.62]
lo = Vector([min(p[i] for p in points) for i in range(3)])
top = Vector([max(p[i] for p in points) for i in range(3)])
centre = Vector((0, (lo.y + top.y) / 2, (1.62 + top.z) / 2))
radius = Vector(((top.x - lo.x) / 2, (top.y - lo.y) / 2, (top.z - 1.62) / 2))
# Grow until every head vertex above the jaw is inside, then add padding.
grow = max(Vector([(p[i] - centre[i]) / radius[i] for i in range(3)]).length for p in points)
radius = radius * min(grow, 1.18) + Vector((0.016, 0.016, 0.016))


def on_shell(azimuth, z, push=1.0):
    """Point on the ellipsoid; azimuth 0 is straight ahead (-Y)."""
    h = max(0.0, 1 - ((z - centre.z) / radius.z) ** 2) ** 0.5
    return Vector((radius.x * h * math.sin(azimuth) * push,
                   centre.y - radius.y * h * math.cos(azimuth) * push, z))


def helmet_shell(bm):
    bmesh.ops.create_uvsphere(bm, u_segments=28, v_segments=18, radius=1.0)
    for v in bm.verts:
        v.co = Vector([v.co[i] * radius[i] for i in range(3)]) + centre

    def opening(c):
        front = (centre.y - c.y) / radius.y
        low = (c.z - centre.z) / radius.z
        return (front > 0.45 and -1.0 < low < 0.28) or low < -0.72
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if opening(f.calc_center_median())],
                     context="FACES")
    inner = bmesh.ops.duplicate(bm, geom=list(bm.faces))["geom"]
    faces = [g for g in inner if isinstance(g, bmesh.types.BMFace)]
    for v in [g for g in inner if isinstance(g, bmesh.types.BMVert)]:
        v.co = centre + (v.co - centre) * 0.94
    bmesh.ops.reverse_faces(bm, faces=faces)
    for f in bm.faces:
        f.smooth = True


def face_mask(bm):
    for z, half in ((centre.z - radius.z * 0.18, 1.05), (centre.z - radius.z * 0.52, 0.95)):
        tube(bm, [on_shell(a, z, 1.16 - 0.14 * (abs(a) / half) ** 3)
                  for a in (half * (k / 6 - 1) for k in range(13))], 0.006)
    for a in (-0.35, 0.35):
        tube(bm, [on_shell(a, centre.z - radius.z * f, 1.15) for f in (0.18, 0.52)], 0.005)


def stripe(bm):
    arc = [math.radians(d) for d in range(35, 215, 10)]  # over the crown, front to back
    left, right = [], []
    for a in arc:
        p = Vector((0, centre.y - radius.y * math.cos(a) * 1.012,
                    centre.z + radius.z * math.sin(a) * 1.012))
        left.append(bm.verts.new(p + Vector((-0.018, 0, 0))))
        right.append(bm.verts.new(p + Vector((0.018, 0, 0))))
    for i in range(len(arc) - 1):
        bm.faces.new((left[i], left[i + 1], right[i + 1], right[i]))
    bm.normal_update()
    if bm.faces and sum((f.normal.dot(f.calc_center_median() - centre) for f in bm.faces)) < 0:
        bmesh.ops.reverse_faces(bm, faces=list(bm.faces))


helmet = solid("Gear_Helmet", helmet_shell, "Head")
parts = [solid("facemask", face_mask, "Head"), solid("stripe", stripe, "Head")]
# Shell, face mask and stripe read separate swatches of a tiny three-colour mask.
for obj, u in zip([helmet] + parts, (1 / 6, 5 / 6, 3 / 6)):
    if not obj.data.uv_layers:
        obj.data.uv_layers.new(name="UVMap")
    for loop in obj.data.uv_layers[0].data:
        loop.uv = (u, 0.5)
swatch = np.zeros((SIZE, SIZE, 4), np.float32)
third = SIZE // 3
swatch[:, :third] = (1, 0, 0, 1)
swatch[:, third:2 * third] = (0, 1, 0, 1)
swatch[:, 2 * third:] = (0, 0, 1, 1)
image = bpy.data.images.new("helmet", SIZE, SIZE, alpha=True)
image.pixels.foreach_set(swatch.ravel())
image.filepath_raw, image.file_format = f"{out}/gear_helmet_mask.png", "PNG"
image.save()
select(helmet)
for part in parts:
    part.select_set(True)
bpy.ops.object.join()

finish()
