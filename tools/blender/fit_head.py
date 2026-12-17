"""Fit a Meshy head bust onto the base player's neck as a new skinned head (issue #891).

Usage (headless Blender 4.2+ or the bpy wheel):
  blender --background --python tools/blender/fit_head.py -- \
      --input raw.glb --output assets/characters/looks/head_a.glb --head head_a \
      [--base assets/characters/base_player.glb]

The game swaps the base player's HeadMesh for this mesh (PlayerLook.apply_face). The base
head's thick neck and traps stay, so the seam with the body never moves; the new head covers
them from the jaw up, and its own neck is pulled onto the base neck so no gap shows. Steps:
  1. Import the base player. Its HeadMesh, cut below the jaw line (NECK_SPLIT), is the neck.
  2. Import the bust, join, weld and decimate to the head's triangle budget.
  3. Scale it uniformly so its skull is as wide as the base skull near the top, put its top
     at the base skull top and its brow where the base brow is.
  4. Cut the bust's chest away a little below the split and pull its lowest band onto the
     base neck (shrinkwrap with a falloff), so it overlaps the neck's top edge.
  5. Copy the Head/Neck/shoulder skin weights from the base head, join with the neck and
     export the mesh skinned to the base armature. The neck keeps a material named
     titan_atlas with no texture: the game gives that surface the body's own material.
Prints the triangle count, the fitted bounds and the scale.
"""
import argparse
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

# tris: triangle budget for the new head. top: its top (m, model space; the base skull with its
# short hair tops out at 1.835). width: skull width target at `top - 0.055`, as a share of the
# base skull's width there. brow: forward/back shift of the brow line (m, + = back).
HEADS = {
    "head_a": {"tris": 6000, "top": 1.822, "width": 1.0, "brow": 0.0, "tex": 1024},
    "head_b": {"tris": 6000, "top": 1.822, "width": 1.0, "brow": 0.0, "tex": 1024},
    "head_c": {"tris": 6000, "top": 1.822, "width": 1.0, "brow": 0.0, "tex": 1024},
}
ROUGH_FACES = 150000
ATLAS_MATERIAL = "titan_atlas"
BROW_Z = 1.76


def neck_split(y):
    """Height of the cut between kept base neck and new head: just under the jaw at the front,
    behind the ears at the back (the base neck rises high there)."""
    return 1.612 + 0.30 * max(0.0, y + 0.03)


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--head", required=True, choices=sorted(HEADS))
    p.add_argument("--base", default="assets/characters/base_player.glb")
    return p.parse_args(argv)


def import_glb(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


def select_only(objs, active):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active


def join(objs):
    meshes = [o for o in objs if o.type == "MESH"]
    select_only(meshes, meshes[0])
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in objs:
        if o != obj and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    return obj


def weld(obj, dist=1e-5):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bm.to_mesh(obj.data)
    bm.free()


def decimate(obj, faces):
    n = len(obj.data.polygons)
    if n <= faces:
        return
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.ratio = faces / n
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def world_points(obj):
    return np.array([(obj.matrix_world @ v.co)[:] for v in obj.data.vertices])


def slice_of(pts, z, half=0.005):
    return pts[np.abs(pts[:, 2] - z) < half]


def delete_faces(obj, test):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = [f for f in bm.faces if test(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def keep_biggest_island(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.faces.ensure_lookup_table()
    seen = set()
    islands = []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        island = []
        seen.add(f.index)
        while stack:
            cur = stack.pop()
            island.append(cur)
            for e in cur.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        islands.append(island)
    islands.sort(key=len, reverse=True)
    drop = [f for isl in islands[1:] if len(isl) < 0.05 * len(bm.faces) for f in isl]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def fit(obj, spec, skull):
    """Uniform scale and move: width near the top, top height, brow position."""
    pts = np.array([v.co[:] for v in obj.data.vertices])
    target_w = spec["width"] * skull["width"]
    scale = 0.2 / (pts[:, 2].max() - pts[:, 2].min())
    for _ in range(8):
        top = pts[:, 2].max()
        s = slice_of(pts, top - 0.055 / scale, 0.004 / scale)
        scale = target_w / (s[:, 0].max() - s[:, 0].min())
    pts = pts * scale
    s = slice_of(pts, pts[:, 2].max() - 0.055, 0.004)
    cx = (s[:, 0].max() + s[:, 0].min()) / 2.0
    dz = spec["top"] - pts[:, 2].max()
    brow = slice_of(pts, BROW_Z - dz, 0.004)
    dy = skull["brow_y"] + spec["brow"] - brow[:, 1].min()
    obj.data.transform(Matrix.Translation(Vector((-cx, dy, dz))) @ Matrix.Scale(scale, 4))
    obj.data.update()
    return scale


def conform(obj, neck):
    """Pull the bust's lowest band onto the base neck, fading out above the split."""
    group = obj.vertex_groups.new(name="conform")
    for v in obj.data.vertices:
        top = neck_split(v.co.y) + 0.035
        w = min(max((top - v.co.z) / 0.04, 0.0), 1.0)
        if w > 0.0:
            group.add([v.index], w * w * (3.0 - 2.0 * w), "REPLACE")
    mod = obj.modifiers.new("conform", "SHRINKWRAP")
    mod.target = neck
    mod.wrap_method = "NEAREST_SURFACEPOINT"
    mod.wrap_mode = "ON_SURFACE"
    mod.offset = 0.002
    mod.vertex_group = group.name
    select_only([obj], obj)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.vertex_groups.remove(obj.vertex_groups["conform"])


def copy_weights(obj, source, k=4):
    """Each new vertex takes the inverse-distance blend of the skin weights of its `k` nearest
    base head vertices (Head, Neck and the shoulders near the neck)."""
    from mathutils.kdtree import KDTree
    names = [g.name for g in source.vertex_groups]
    weights = np.zeros((len(source.data.vertices), len(names)))
    tree = KDTree(len(source.data.vertices))
    for v in source.data.vertices:
        tree.insert(source.matrix_world @ v.co, v.index)
        for g in v.groups:
            weights[v.index, g.group] = g.weight
    tree.balance()
    groups = {}
    for v in obj.data.vertices:
        found = tree.find_n(obj.matrix_world @ v.co, k)
        w = np.zeros(len(names))
        total = 0.0
        for _co, index, dist in found:
            f = 1.0 / max(dist, 1e-4)
            w += f * weights[index]
            total += f
        w /= max(total, 1e-9)
        w[w < 0.01] = 0.0
        w /= max(w.sum(), 1e-9)
        for gi in np.nonzero(w)[0]:
            name = names[gi]
            if name not in groups:
                groups[name] = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
            groups[name].add([v.index], float(w[gi]), "REPLACE")


def head_material(obj, tex):
    """Keep only the base colour and normal maps, shrunk to `tex`."""
    for mat in obj.data.materials:
        if not (mat and mat.node_tree):
            continue
        bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        for name in ("Metallic", "Roughness"):
            for link in list(bsdf.inputs[name].links):
                mat.node_tree.links.remove(link)
        bsdf.inputs["Metallic"].default_value = 0.0
        bsdf.inputs["Roughness"].default_value = 0.6
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None and node.image.size[0] > tex:
                node.image.scale(tex, tex)


def main():
    a = args()
    spec = HEADS[a.head]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    base = import_glb(a.base)
    arm = next(o for o in base if o.type == "ARMATURE")
    arm.data.pose_position = "REST"
    source = next(o for o in base if o.type == "MESH" and o.name.startswith("HeadMesh"))
    hair = next(o for o in base if o.type == "MESH" and o.name.startswith("HairMesh"))
    pts = np.vstack([world_points(source), world_points(hair)])
    top = pts[:, 2].max()
    s = slice_of(pts, top - 0.055)
    skull = {"width": s[:, 0].max() - s[:, 0].min(),
             "brow_y": slice_of(world_points(source), BROW_Z)[:, 1].min()}
    print("base skull width %.3f, brow y %.3f" % (skull["width"], skull["brow_y"]))

    neck = source.copy()
    neck.data = source.data.copy()
    bpy.context.scene.collection.objects.link(neck)
    delete_faces(neck, lambda c: c.z > neck_split(c.y))
    neck.data.materials.clear()
    neck.data.materials.append(bpy.data.materials.new(ATLAS_MATERIAL))

    head = join(import_glb(a.input))
    weld(head)
    decimate(head, ROUGH_FACES)
    scale = fit(head, spec, skull)
    delete_faces(head, lambda c: c.z < neck_split(c.y) - 0.02)
    keep_biggest_island(head)
    decimate(head, spec["tris"])
    conform(head, neck)
    head_material(head, spec["tex"])
    copy_weights(head, source)
    bpy.ops.object.shade_smooth()

    # One skinned mesh: base neck (titan_atlas) + new head.
    for o in base:
        if o.type == "MESH" and o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    select_only([neck, head], head)
    bpy.ops.object.join()
    head = bpy.context.view_layer.objects.active
    head.name = "HeadMesh"
    head.data.name = a.head
    head.parent = arm
    head.matrix_parent_inverse = arm.matrix_world.inverted()
    mod = next((m for m in head.modifiers if m.type == "ARMATURE"), None) or head.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    select_only([arm, head], head)
    bpy.ops.export_scene.gltf(filepath=a.output, use_selection=True, export_format="GLB",
                              export_image_format="JPEG", export_jpeg_quality=88,
                              export_animations=False, export_skins=True)
    pts = world_points(head)
    print("%s: scale %.4f, %d triangles, bounds %s to %s" % (
        a.head, scale, sum(len(p.vertices) - 2 for p in head.data.polygons),
        np.round(pts.min(0), 3), np.round(pts.max(0), 3)))


main()
