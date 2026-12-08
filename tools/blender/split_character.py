"""Split a cleaned character into Body, Head and Hair objects (issue #34).

    blender --background --python tools/blender/split_character.py -- \
        --input clean.glb --output split.glb

Head is everything above the neck height. Hair is the dark-textured part of the
top of the head, so it relies on hair being much darker than skin. Heights are
fractions of the character's height. Check the result by eye: for light hair,
change --dark. Use full paths if Blender is a Flatpak.
"""
import argparse
import os
import sys

import bpy
import bmesh


def parse_args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--neck", type=float, default=0.853)
    p.add_argument("--hairline", type=float, default=0.945, help="lowest hair at the face")
    p.add_argument("--nape", type=float, default=0.905, help="lowest hair behind the face")
    p.add_argument("--dark", type=float, default=0.16, help="max texture brightness of hair")
    args = p.parse_args(argv)
    args.input = os.path.abspath(os.path.expanduser(args.input))
    args.output = os.path.abspath(os.path.expanduser(args.output))
    return args


def base_color_image(obj):
    for node in obj.data.materials[0].node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            return node.inputs["Base Color"].links[0].from_node.image
    raise SystemExit("no base color texture found")


def classify(obj, args):
    """Return a part name for every face."""
    img = base_color_image(obj)
    w, h = img.size
    pixels = img.pixels[:]
    mesh = obj.data
    uvs = mesh.uv_layers.active.data
    zs = [v.co.z for v in mesh.vertices]
    floor, height = min(zs), max(zs) - min(zs)
    head = [v.co for v in mesh.vertices if (v.co.z - floor) / height > args.hairline]
    middle_y = (min(c.y for c in head) + max(c.y for c in head)) / 2

    parts = []
    for face in mesh.polygons:
        level = (face.center.z - floor) / height
        if level < args.neck:
            parts.append("Body")
            continue
        u = sum(uvs[i].uv.x for i in face.loop_indices) / face.loop_total
        v = sum(uvs[i].uv.y for i in face.loop_indices) / face.loop_total
        i = (int(v % 1 * h) * w + int(u % 1 * w)) * 4
        brightness = sum(pixels[i:i + 3]) / 3
        # The character faces -Y, so smaller y is the face side.
        lowest = args.hairline if face.center.y < middle_y else args.nape
        parts.append("Hair" if level > lowest and brightness < args.dark else "Head")
    return parts


def keep_only(obj, parts, name):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = [f for f in bm.faces if parts[f.index] != name]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def split(obj, args):
    """Replace obj with Body, Head and Hair objects. Vertex weights are kept."""
    parts = classify(obj, args)
    made = []
    for name in ("Body", "Head", "Hair"):
        part = obj.copy()
        part.data = obj.data.copy()
        part.name = part.data.name = name
        bpy.context.scene.collection.objects.link(part)
        keep_only(part, parts, name)
        print(f"  {name}: {sum(len(p.vertices) - 2 for p in part.data.polygons)} tris")
        made.append(part)
    bpy.data.objects.remove(obj)
    return made


def main():
    args = parse_args()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=args.input, merge_vertices=True)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    if len(meshes) != 1:
        raise SystemExit(f"expected one mesh, found {len(meshes)}")
    split(meshes[0], args)
    bpy.ops.export_scene.gltf(filepath=args.output, export_format="GLB")
    print(f"wrote {args.output}")


if __name__ == "__main__":
    main()
