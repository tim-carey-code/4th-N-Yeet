"""Clean up a raw Meshy character for the 4th N Yeet pipeline (issue #34).

Run with Blender 4.2 or newer, in the background:

    blender --background --python tools/blender/clean_character.py -- \
        --input raw.glb --output clean.glb [--target-tris 25000] [--height 1.83]
    blender --background --python tools/blender/clean_character.py -- \
        --input raw.glb --report-only

What it does: imports the file, joins nothing, scales every mesh together to the
reference height, puts the feet on Z=0 and the model centered, applies transforms,
welds the seam vertices glTF splits, decimates to the triangle target, recalculates normals, and prints a report.
It does NOT split body/head/hair/gear, fix the pose, bake textures or rig.
Run it on the UNRIGGED mesh: decimating a skinned mesh breaks the weights.
Tested on Blender 5.3. Fix it in place if an API call has moved, and note the
change in assets/characters/README.md.
"""
import argparse
import os
import sys

import bmesh
import bpy
from mathutils import Vector

TRI_MIN = 20000
TRI_MAX = 30000


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--output")
    p.add_argument("--target-tris", type=int, default=25000)
    p.add_argument("--height", type=float, default=1.83)
    p.add_argument("--report-only", action="store_true")
    args = p.parse_args(argv)
    if not args.report_only and not args.output:
        p.error("--output is required unless --report-only")
    # Resolve against the shell's working directory, not Blender's.
    args.input = os.path.abspath(os.path.expanduser(args.input))
    if args.output:
        args.output = os.path.abspath(os.path.expanduser(args.output))
    if not os.path.isfile(args.input):
        p.error(f"input file not found: {args.input} (if Blender is a Flatpak, "
                "it cannot see folders outside its sandbox; see assets/characters/README.md)")
    return args


def meshes():
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]


def tri_count(obj):
    # Evaluated mesh, so modifiers count. Faces with n sides give n - 2 triangles.
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = obj.evaluated_get(dg).to_mesh()
    n = sum(len(p.vertices) - 2 for p in mesh.polygons)
    obj.evaluated_get(dg).to_mesh_clear()
    return n


def bounds(objs):
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w))
            hi = Vector(map(max, hi, w))
    return lo, hi


def weld(obj):
    # glTF splits vertices along UV seams. Decimating those loose edges tears the
    # mesh open, so merge them first. UVs are stored per face corner and survive.
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bm.to_mesh(obj.data)
    bm.free()


def report(label):
    objs = meshes()
    lo, hi = bounds(objs)
    total = 0
    print(f"--- {label} ---")
    for o in objs:
        t = tri_count(o)
        total += t
        uv = "UV ok" if o.data.uv_layers else "NO UVs"
        mats = len([m for m in o.data.materials if m])
        print(f"  {o.name}: {t} tris, {uv}, {mats} material(s)")
    height = hi.z - lo.z
    ok = TRI_MIN <= total <= TRI_MAX
    print(f"  total {total} tris (target {TRI_MIN}-{TRI_MAX}: {'ok' if ok else 'OUT OF RANGE'})")
    print(f"  height {height:.3f} m, {len(objs)} mesh object(s)")
    if any(o.parent and o.parent.type == "ARMATURE" for o in objs) or \
            any(o.type == "ARMATURE" for o in bpy.context.scene.objects):
        print("  WARNING: armature found. Run this on the unrigged mesh.")


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=args.input)
    report("before")
    if args.report_only:
        return

    objs = meshes()
    bpy.ops.object.select_all(action="DESELECT")
    # Scale all meshes by the same factor so the parts keep their relation.
    lo, hi = bounds(objs)
    factor = args.height / (hi.z - lo.z)
    for o in bpy.context.scene.objects:
        if o.parent is None:
            o.scale *= factor
    bpy.context.view_layer.update()
    lo, hi = bounds(objs)
    shift = Vector((-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -lo.z))
    for o in bpy.context.scene.objects:
        if o.parent is None:
            o.location += shift
    bpy.context.view_layer.update()

    for o in objs:
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    for o in objs:
        weld(o)

    # Decimate each mesh by its share of the total, toward the target.
    total = sum(tri_count(o) for o in objs)
    ratio = min(1.0, args.target_tris / max(total, 1))
    for o in objs:
        bpy.context.view_layer.objects.active = o
        if ratio < 1.0:
            mod = o.modifiers.new("Decimate", "DECIMATE")
            mod.ratio = ratio
            bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.normals_make_consistent(inside=False)
        bpy.ops.object.mode_set(mode="OBJECT")
        o.data.shade_smooth()

    report("after")
    bpy.ops.export_scene.gltf(filepath=args.output, export_format="GLB", export_apply=True)
    print(f"wrote {args.output}")


main()
