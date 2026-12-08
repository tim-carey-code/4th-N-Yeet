"""Shrink a raw Meshy prop by decimating and re-baking its texture (issue #218).

Usage:
  python3 tools/art/bake_prop.py RAW.glb OUT.glb [--tris 5800] [--width 14]
                                 [--texture-size 1024]

Use this when `tools/godot/clean_prop.gd` cannot reach a prop's triangle budget.
Meshy cuts its texture into thousands of UV islands; Godot's simplifier keeps
every UV seam, so the jumbotron stopped at about 7.5k triangles against a 6k
budget. This script ignores the old UVs instead:

1. Welds the raw mesh by position and decimates it (MeshLab quadric edge
   collapse) to --tris triangles.
2. Unwraps the low mesh with xatlas into one clean atlas.
3. Bakes the raw texture onto the new atlas (MeshLab texture transfer, with
   pull-push fill so no dark gaps bleed in at the island edges).
4. Splits normals at hard edges (over 40 degrees) so steel edges stay crisp,
   orients it for the arena (Meshy exports +Y up with the front on +Z: kept),
   scales the X width to --width metres, centres it in X and Z, stands its base
   on Y = 0 and writes a .glb with one material and the baked base colour.

Meshy exports only a base colour texture for these props, so only that is baked.
Needs (not part of the game):
  pip install -r tools/art/requirements-bake-prop.txt
On a bare Linux box pymeshlab also needs libopengl0. Raw downloads stay out of
the repo; only the output goes in assets/.
"""
import argparse
import math
import os
import tempfile

import numpy as np
import pymeshlab as pml
import trimesh
import xatlas
from PIL import Image

HARD_EDGE_DEG = 40.0
PADDING_PX = 4


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("raw")
    ap.add_argument("out")
    ap.add_argument("--tris", type=int, default=5800)
    ap.add_argument("--width", type=float, default=14.0)
    ap.add_argument("--texture-size", type=int, default=1024)
    a = ap.parse_args()

    work = tempfile.mkdtemp(prefix="bake_prop_")
    raw_obj = _raw_to_obj(a.raw, work)

    ms = pml.MeshSet()
    ms.load_new_mesh(raw_obj)
    print("before: %d tris" % ms.current_mesh().face_number())
    ms.meshing_merge_close_vertices()
    ms.meshing_decimation_quadric_edge_collapse(
        targetfacenum=a.tris, qualitythr=0.3, preserveboundary=True, preservenormal=True,
        optimalplacement=True, planarquadric=True, autoclean=True)
    low_v = ms.current_mesh().vertex_matrix()
    low_f = ms.current_mesh().face_matrix()

    atlas = xatlas.Atlas()
    atlas.add_mesh(low_v.astype(np.float32), low_f.astype(np.uint32))
    po = xatlas.PackOptions()
    po.resolution = a.texture_size
    po.padding = PADDING_PX
    po.bilinear = True
    atlas.generate(pack_options=po)
    vmap, idx, uvs = atlas[0]
    print("atlas: %d charts, %.0f%% used" % (atlas.chart_count, atlas.utilization * 100.0))

    low_obj = os.path.join(work, "low.obj")
    with open(low_obj, "w") as f:
        for p in low_v[vmap]:
            f.write("v %f %f %f\n" % tuple(p))
        for u in uvs:
            f.write("vt %f %f\n" % (u[0], u[1]))
        for t in idx + 1:
            f.write("f %d/%d %d/%d %d/%d\n" % (t[0], t[0], t[1], t[1], t[2], t[2]))

    bake = pml.MeshSet()
    bake.load_new_mesh(raw_obj)  # 0: source with the Meshy texture
    bake.load_new_mesh(low_obj)  # 1: target
    bake.transfer_attributes_to_texture_per_vertex(
        sourcemesh=0, targetmesh=1, attributeenum="Texture Color",
        upperbound=pml.PercentageValue(1), textname="baked.png",
        textw=a.texture_size, texth=a.texture_size, overwrite=False, pullpush=True)
    bake.set_current_mesh(1)
    bake.save_current_mesh(os.path.join(work, "baked.obj"))  # writes baked.png beside it
    albedo = Image.open(os.path.join(work, "baked.png")).convert("RGB")

    verts, uv2, normals, faces = _split_hard_edges(low_v[vmap], uvs, idx)
    lo, hi = verts.min(axis=0), verts.max(axis=0)
    scale = a.width / (hi[0] - lo[0])
    base = np.array([(lo[0] + hi[0]) / 2.0, lo[1], (lo[2] + hi[2]) / 2.0])
    mesh = trimesh.Trimesh(vertices=(verts - base) * scale, faces=faces,
                           vertex_normals=normals, process=False)
    mesh.visual = trimesh.visual.TextureVisuals(
        uv=uv2, material=trimesh.visual.material.PBRMaterial(
            baseColorTexture=albedo, metallicFactor=0.0, roughnessFactor=0.8))
    mesh.export(a.out)
    print("after: %d tris, %d verts, size %s m -> %s" % (
        len(mesh.faces), len(mesh.vertices), np.round(mesh.extents, 3), a.out))


def _split_hard_edges(v: np.ndarray, uv: np.ndarray, f: np.ndarray):
    """Per-corner normals: average the face normals around a vertex, but only
    faces within HARD_EDGE_DEG of the corner's own face. Corners that end up with
    the same position, UV and normal share one vertex again."""
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    area_n = fn.copy()  # area-weighted
    fn = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    cos_lim = math.cos(math.radians(HARD_EDGE_DEG))
    pos_key = {}
    for fi, tri in enumerate(f):
        for vi in tri:
            pos_key.setdefault(tuple(np.round(v[vi], 6)), []).append(fi)
    out_v, out_uv, out_n, out_f, seen = [], [], [], [], {}
    for fi, tri in enumerate(f):
        new_tri = []
        for vi in tri:
            ring = pos_key[tuple(np.round(v[vi], 6))]
            near = [g for g in ring if np.dot(fn[g], fn[fi]) >= cos_lim]
            n = area_n[near].sum(axis=0)
            n = n / max(np.linalg.norm(n), 1e-12)
            key = (vi, tuple(np.round(n, 3)))
            if key not in seen:
                seen[key] = len(out_v)
                out_v.append(v[vi])
                out_uv.append(uv[vi])
                out_n.append(n)
            new_tri.append(seen[key])
        out_f.append(new_tri)
    return np.array(out_v), np.array(out_uv), np.array(out_n), np.array(out_f)


def _raw_to_obj(raw: str, work: str) -> str:
    """MeshLab reads OBJ + PNG reliably; Meshy ships a .glb with a JPEG."""
    scene = trimesh.load(raw)
    if isinstance(scene, trimesh.Scene):
        assert len(scene.geometry) == 1, "expected one mesh in the Meshy export"
        mesh = next(iter(scene.geometry.values()))
    else:
        mesh = scene
    tex = mesh.visual.material.baseColorTexture if hasattr(mesh.visual.material, "baseColorTexture") \
        else mesh.visual.material.image
    obj = os.path.join(work, "raw.obj")
    with open(obj, "w") as f:
        f.write("mtllib raw.mtl\nusemtl raw\n")
        for p in mesh.vertices:
            f.write("v %f %f %f\n" % tuple(p))
        for u in mesh.visual.uv:
            f.write("vt %f %f\n" % (u[0], u[1]))
        for t in mesh.faces + 1:
            f.write("f %d/%d %d/%d %d/%d\n" % (t[0], t[0], t[1], t[1], t[2], t[2]))
    with open(os.path.join(work, "raw.mtl"), "w") as f:
        f.write("newmtl raw\nKd 1 1 1\nmap_Kd raw.png\n")
    tex.convert("RGB").save(os.path.join(work, "raw.png"))
    return obj


if __name__ == "__main__":
    main()
