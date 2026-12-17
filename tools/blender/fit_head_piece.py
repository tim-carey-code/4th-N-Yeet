"""Clean a Meshy hair or headwear model and fit it to the base player's head (issue #891).

Usage (headless Blender 4.2+ or the bpy wheel):
  blender --background --python tools/blender/fit_head_piece.py -- \
      --input raw.glb --output assets/characters/looks/hair_afro.glb --piece hair_afro \
      [--base assets/characters/base_player.glb]

The settings for each piece (which texels to keep, triangle budget, how wide and how high
it sits on the head) are in PIECES below, so a re-run gives the same result. Steps:
  1. Import, join, apply transforms and weld seam vertices.
  2. Rough decimate (Meshy image-to-3D gives 1 to 2 million faces).
  3. Drop faces by texture colour: Meshy sometimes adds a mannequin head or a face under
     the hair. Then drop loose bits smaller than 2% of what is left.
  4. Decimate to the piece's triangle budget.
  5. Scale uniformly to the base head's width (or depth), centre it on the head and set
     its height by the bottom edge of its front (or by its top).
  6. Shrink the textures and export a plain mesh in the base player's rest space. The game
     hangs it on the Head bone (PlayerLook), so it needs no skin weights.
Prints the triangle count, the final bounds and the texture's detail reference.
"""
import argparse
import colorsys
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

# keep: "all", "dark" (drop white/grey mannequin), "light" (drop darker mannequin),
#       "not_skin" (drop a face that came with the hair).
# Size: "width" = piece width over the base head's width, or "length" = piece depth (front
# to back) over the head's depth (for a narrow strip like a mohawk).
# Height: "front" = where the bottom edge of the piece's front sits (m, model space; the base
# head's brows are at about 1.745, its hairline at about 1.79, its top at 1.835), or "top" = piece top above
# the head top (m). depth: shift toward the back of the head (m).
# cut_face: drop what hangs in front of the face below the hairline (a face Meshy added).
# tilt: degrees about the side-to-side axis after scaling (negative tips the back down, as a
#   cap is worn). zscale: extra height scale (a cap crown shorter than the model's).
# conform: lay the piece's base along the scalp (a crest like a mohawk): every vertex moves
#   down by the gap between the piece's underside and the lowest scalp of all heads at its
#   front-to-back position, so the crest keeps its shape and sits on the head.
# hug: after sizing, push every vertex that sits inside any head (the base head with its short
#   hair, and each swapped-in head) out to `hug` metres above that head's surface, so the
#   piece can be sized snug without the skull poking through it.
# strip: squeeze the piece side to side into a crest this many metres either side of the
#   head's centre line, then drop what still hangs below the scalp (a mohawk model that came
#   as a swept mane with side locks). underside: see conform(); used on the second pass.
# turn: model the piece turned half round first (a cap worn backwards gets its own fit).
# tex: texture size.
PIECES = {
    "cap": {"keep": "all", "tris": 2500, "width": 0.94, "zscale": 0.75, "tilt": -5.0, "front": 1.757, "depth": -0.012,
            "hug": 0.004, "tex": 512},
    "cap_backwards": {"keep": "all", "tris": 2500, "width": 0.94, "zscale": 0.75, "tilt": 5.0, "turn": True,
                      "front": 1.762, "depth": 0.002, "hug": 0.004, "tex": 512},
    "beanie": {"keep": "all", "tris": 2500, "width": 0.93, "front": 1.772, "depth": 0.005, "hug": 0.004, "tex": 512},
    "headband": {"keep": "all", "tris": 1500, "length": 0.82, "zscale": 0.7, "tilt": -12.0, "front": 1.755, "depth": 0.0, "hug": 0.004, "tex": 512},
    "durag": {"keep": "light", "tris": 2500, "width": 0.88, "front": 1.775, "depth": 0.005, "hug": 0.003, "tex": 512},
    "hair_afro": {"keep": "dark", "tris": 4000, "width": 1.8, "front": 1.78, "depth": 0.015, "tex": 512},
    "hair_mohawk": {"keep": "dark", "tris": 3000, "length": 0.85, "front": 1.81, "depth": 0.01, "zscale": 0.6, "conform": True,
                    "strip": 0.035, "underside": 15.0, "tex": 512},
    "hair_flat_top": {"keep": "all", "tris": 3000, "width": 1.2, "front": 1.785, "depth": 0.0, "tex": 512},
    "hair_dreads": {"keep": "not_skin", "tris": 4000, "width": 1.7, "top": 0.02, "depth": 0.02,
                    "cut_face": True, "tex": 512},
    "hair_spiky": {"keep": "all", "tris": 4000, "width": 1.45, "front": 1.775, "depth": 0.0, "tex": 512},
    "hair_curly": {"keep": "all", "tris": 3500, "width": 1.18, "front": 1.8, "depth": 0.0, "tex": 512},
}
ROUGH_FACES = 120000


def args():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--input", required=True)
    p.add_argument("--output", required=True)
    p.add_argument("--piece", required=True, choices=sorted(PIECES))
    p.add_argument("--base", default="assets/characters/base_player.glb")
    p.add_argument("--heads", nargs="*", default=["assets/characters/looks/head_a.glb",
                   "assets/characters/looks/head_b.glb", "assets/characters/looks/head_c.glb"],
                   help="swapped-in heads (#891), for the lowest scalp under a conformed piece")
    return p.parse_args(argv)


def import_any(path):
    before = set(bpy.data.objects)
    if path.lower().endswith(".fbx"):
        bpy.ops.import_scene.fbx(filepath=path)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    return [o for o in bpy.data.objects if o not in before]


## The skull: the head mesh above the jaw plus the short hair on top. The head mesh's own
## bounds are far wider (the thick neck flares at its bottom edge).
SKULL_FROM_Z = 1.66


def head_box(base):
    objs = import_any(base)
    pts = []
    for o in objs:
        if o.type == "MESH" and (o.name.startswith("HeadMesh") or o.name.startswith("HairMesh")):
            pts += [o.matrix_world @ v.co for v in o.data.vertices]
    pts = np.array(pts)
    pts = pts[pts[:, 2] > SKULL_FROM_Z]
    lo, hi = pts.min(0), pts.max(0)
    for o in objs:
        bpy.data.objects.remove(o, do_unlink=True)
    print("skull %s to %s" % (np.round(lo, 3), np.round(hi, 3)))
    return lo, hi


def join(objs):
    meshes = [o for o in objs if o.type == "MESH"]
    for o in objs:
        if o.type != "MESH":
            o.select_set(False)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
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
    """Meshy splits vertices at UV seams; weld them so islands and decimation see one surface."""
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


def base_color_image(obj):
    for mat in obj.data.materials:
        if mat and mat.node_tree:
            for node in mat.node_tree.nodes:
                if node.type == "BSDF_PRINCIPLED":
                    link = node.inputs["Base Color"].links
                    if link and link[0].from_node.type == "TEX_IMAGE":
                        return link[0].from_node.image
    return None


def keep_face(rgb, rule):
    h, s, v = colorsys.rgb_to_hsv(*rgb)
    hue = h * 360.0
    if rule == "dark":
        return v < 0.62 or s > 0.25
    if rule == "light":
        return v > 0.66 and s < 0.12
    if rule == "not_skin":
        skin = 5.0 < hue < 40.0 and s > 0.25 and v > 0.42
        white = v > 0.8 and s < 0.15
        return not (skin or white)
    return True


def filter_faces(obj, rule):
    if rule == "all":
        return
    image = base_color_image(obj)
    w, h = image.size
    px = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    uv = bm.loops.layers.uv.active
    drop = []
    for f in bm.faces:
        c = Vector((0.0, 0.0))
        for loop in f.loops:
            c += loop[uv].uv
        c /= len(f.loops)
        x = min(max(int(c.x * w), 0), w - 1)
        y = min(max(int(c.y * h), 0), h - 1)
        # Image pixels are linear in Blender; the rules are written for sRGB.
        rgb = np.clip(px[y, x, :3], 0.0, 1.0) ** (1.0 / 2.2)
        if not keep_face(tuple(rgb), rule):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    print("dropped %d faces by colour" % len(drop))


def detail_reference(obj):
    """Mean linear brightness of the texels the faces use: the game's tint divides by it to
    keep the painted shading (HeadPiece.detail_reference)."""
    image = base_color_image(obj)
    if image is None:
        return 0.0
    w, h = image.size
    px = np.empty(w * h * 4, dtype=np.float32)
    image.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)
    uv = obj.data.uv_layers.active.data
    total = 0.0
    count = 0
    for poly in obj.data.polygons:
        c = sum((uv[i].uv for i in poly.loop_indices), Vector((0.0, 0.0))) / poly.loop_total
        x = min(max(int(c.x * w), 0), w - 1)
        y = min(max(int(c.y * h), 0), h - 1)
        total += float(np.dot(px[y, x, :3], (0.2126, 0.7152, 0.0722)))
        count += 1
    return total / max(count, 1)


def drop_small_islands(obj, share=0.02):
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
    total = len(bm.faces)
    drop = [f for isl in islands if len(isl) < share * total for f in isl]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def fit(obj, piece, lo, hi):
    pts = np.array([v.co[:] for v in obj.data.vertices])
    plo, phi = pts.min(0), pts.max(0)
    if "length" in piece:
        scale = piece["length"] * (hi[1] - lo[1]) / (phi[1] - plo[1])
    else:
        scale = piece["width"] * (hi[0] - lo[0]) / (phi[0] - plo[0])
    pts = pts * scale
    if piece.get("turn"):
        pts[:, :2] *= -1.0
    pts[:, 2] *= piece.get("zscale", 1.0)
    if piece.get("tilt"):
        c = (pts.min(0) + pts.max(0)) / 2.0
        t = np.radians(piece["tilt"])
        y, z = pts[:, 1] - c[1], pts[:, 2] - c[2]
        pts[:, 1] = c[1] + y * np.cos(t) - z * np.sin(t)
        pts[:, 2] = c[2] + y * np.sin(t) + z * np.cos(t)
    plo, phi = pts.min(0), pts.max(0)
    centre = (plo + phi) / 2.0
    head_centre = (lo + hi) / 2.0
    if "front" in piece:
        # The front quarter of the piece (Blender -Y is the face side), near the middle.
        size = phi - plo
        front = pts[(pts[:, 1] < plo[1] + 0.25 * size[1]) & (np.abs(pts[:, 0] - centre[0]) < 0.3 * size[0])]
        z = piece["front"] - front[:, 2].min()
    else:
        z = hi[2] + piece["top"] - phi[2]
    pts = pts + np.array([head_centre[0] - centre[0], head_centre[1] + piece["depth"] - centre[1], z])
    for v, p in zip(obj.data.vertices, pts):
        v.co = Vector(p)
    obj.data.update()


def head_targets(paths):
    """One mesh object per head (base head + short hair joined, and each swapped-in head),
    left in the scene as shrinkwrap targets."""
    targets = []
    for path in paths:
        objs = import_any(path)
        names = [o.name for o in objs]
        meshes = [o for o in objs if o.type == "MESH" and (o.name.startswith("HeadMesh") or o.name.startswith("HairMesh"))]
        for o in objs:
            if o.type == "ARMATURE":
                o.data.pose_position = "REST"
        bpy.ops.object.select_all(action="DESELECT")
        for o in meshes:
            o.select_set(True)
        bpy.context.view_layer.objects.active = meshes[0]
        for o in meshes:
            for m in list(o.modifiers):
                o.modifiers.remove(m)
        if len(meshes) > 1:
            bpy.ops.object.join()
        target = bpy.context.view_layer.objects.active
        target.parent = None
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        for name in names:
            if name != target.name and name in bpy.data.objects:
                bpy.data.objects.remove(bpy.data.objects[name], do_unlink=True)
        targets.append(target)
    return targets


def hug(obj, targets, offset):
    """Pushes vertices inside any head out to `offset` above it (shrinkwrap, outside only),
    smooths away the dents that leaves, then pushes out again by half the offset."""
    _push_out(obj, targets, offset)
    mod = obj.modifiers.new("smooth", "SMOOTH")
    mod.factor = 0.5
    mod.iterations = 6
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    _push_out(obj, targets, offset * 0.5)
    for target in targets:
        bpy.data.objects.remove(target, do_unlink=True)


def _push_out(obj, targets, offset):
    for target in targets:
        mod = obj.modifiers.new("hug", "SHRINKWRAP")
        mod.target = target
        mod.wrap_method = "NEAREST_SURFACEPOINT"
        mod.wrap_mode = "OUTSIDE"
        mod.offset = offset
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)


def scalp_profile(paths, half_width=0.02, step=0.01):
    """Lowest scalp height along the head's centre line, by front-to-back position: the base
    head with its short hair, and each swapped-in head, whichever is lowest there."""
    ys = np.arange(-0.16, 0.16 + step, step)
    best = np.full(len(ys), np.inf)
    for path in paths:
        objs = import_any(path)
        pts = []
        for o in objs:
            if o.type == "MESH" and not o.name.startswith("Body") and not o.name.startswith("Ico"):
                pts += [(o.matrix_world @ v.co)[:] for v in o.data.vertices]
        for o in objs:
            bpy.data.objects.remove(o, do_unlink=True)
        pts = np.array(pts)
        pts = pts[(np.abs(pts[:, 0]) < half_width) & (pts[:, 2] > SKULL_FROM_Z)]
        for i, y in enumerate(ys):
            band = pts[np.abs(pts[:, 1] - y) < step]
            if len(band):
                best[i] = min(best[i], band[:, 2].max())
    keep = np.isfinite(best)
    return ys[keep], best[keep]


def conform(obj, profile, sink=0.004, half_width=0.03, underside=0.0):
    """Moves every vertex down by the gap between the piece's underside and the scalp at its
    front-to-back position (smoothed), so the base sits `sink` into the scalp. `underside` is
    the percentile of the band's heights taken as its underside: 0 = the lowest vertex; higher
    lets the main mass sit down when a few thin strands hang under it (strip drops those)."""
    ys, scalp = profile
    pts = np.array([v.co[:] for v in obj.data.vertices])
    gaps = np.full(len(ys), np.nan)
    centre = pts[np.abs(pts[:, 0]) < half_width]
    for i, y in enumerate(ys):
        band = centre[np.abs(centre[:, 1] - y) < 0.01, 2] - scalp[i]
        # Locks that hang down outside the head (below the scalp) are not the base.
        band = band[band > -0.01]
        if len(band):
            gaps[i] = np.percentile(band, underside) + sink
    ok = ~np.isnan(gaps)
    gaps = np.interp(ys, ys[ok], gaps[ok])
    gaps = np.convolve(np.pad(gaps, 2, mode="edge"), np.ones(5) / 5.0, mode="valid")
    print("conform gaps (m) by y:", " ".join("%.2f:%.3f" % (y, g) for y, g in zip(ys, gaps)))
    drop = np.interp(pts[:, 1], ys, gaps)
    for v, d in zip(obj.data.vertices, drop):
        v.co.z -= float(d)
    obj.data.update()


def squeeze(obj, half_width):
    """Scales the piece side to side so it spans `half_width` either side of the centre line."""
    xs = np.array([v.co.x for v in obj.data.vertices])
    k = half_width / max(np.abs(xs).max(), 1e-6)
    for v in obj.data.vertices:
        v.co.x *= k
    obj.data.update()
    print("squeeze x by %.2f" % k)


def strip(obj, profile, below=0.006):
    """Drops faces whose centre is more than `below` under the scalp at its front-to-back
    position (locks hanging down the sides or the back)."""
    ys, scalp = profile
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z < float(np.interp(c.y, ys, scalp)) - below:
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()
    print("strip dropped %d faces" % len(drop))


def cut_face(obj, lo, hi, hairline=1.79):
    """Drops faces in front of the base head's face below the hairline."""
    mid_y = (lo[1] + hi[1]) / 2.0
    half_w = 0.42 * (hi[0] - lo[0])
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = [f for f in bm.faces if (c := f.calc_center_median()).z < hairline
            and c.y < mid_y and abs(c.x) < half_w]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()


def shrink_textures(obj, size):
    for mat in obj.data.materials:
        if not (mat and mat.node_tree):
            continue
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None and node.image.size[0] > size:
                node.image.scale(size, size)


def main():
    a = args()
    piece = PIECES[a.piece]
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lo, hi = head_box(a.base)
    obj = join(import_any(a.input))
    weld(obj)
    decimate(obj, ROUGH_FACES)
    filter_faces(obj, piece["keep"])
    drop_small_islands(obj)
    decimate(obj, piece["tris"])
    fit(obj, piece, lo, hi)
    if piece.get("conform"):
        profile = scalp_profile([a.base] + a.heads)
        if piece.get("strip"):
            squeeze(obj, piece["strip"])
        conform(obj, profile)
        if piece.get("strip"):
            # Dropping the hanging locks can leave an arch over the scalp where they were the
            # lowest part: lay what is left down again, then drop what that pushes under.
            strip(obj, profile)
            drop_small_islands(obj)
            conform(obj, profile, underside=piece.get("underside", 0.0))
            strip(obj, profile)
            drop_small_islands(obj)
    if piece.get("hug"):
        hug(obj, head_targets([a.base] + a.heads), piece["hug"])
    if piece.get("cut_face"):
        cut_face(obj, lo, hi)
        drop_small_islands(obj)
    bpy.ops.object.shade_smooth()
    shrink_textures(obj, piece["tex"])
    obj.name = a.piece
    obj.data.name = a.piece
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=a.output, use_selection=True, export_format="GLB",
                              export_image_format="JPEG", export_jpeg_quality=85)
    print("%s: detail_reference = %.4f" % (a.piece, detail_reference(obj)))
    pts = np.array([v.co[:] for v in obj.data.vertices])
    print("%s: %d triangles, bounds %s to %s" % (a.piece, sum(len(p.vertices) - 2 for p in obj.data.polygons),
                                                 np.round(pts.min(0), 3), np.round(pts.max(0), 3)))


main()
