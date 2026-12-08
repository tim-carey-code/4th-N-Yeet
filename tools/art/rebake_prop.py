"""Shrink a raw textured AI prop (.glb) by decimating it and re-baking its textures.

Why (issue #217): Godot's simplifier in tools/godot/clean_prop.gd will not
collapse edges across UV seams, and Meshy cuts its texture atlas into thousands
of tiny islands. On the floodlight tower that stalls at about 13.7k triangles
(budget 5k). MeshLab's texture-aware decimation gets lower but drags dark
texels across the lamp faces. So this script:

1. decimates the geometry on its own (MeshLab quadric edge collapse),
2. lays out fresh UVs (one small square per pair of triangles),
3. bakes the albedo and metal/roughness maps from the raw model onto them,
4. writes a .glb with smooth normals (hard edges over --crease-deg).

The normal map is dropped: at prop distance it adds nothing for its cost.
Feed the output to clean_prop.gd for orientation and scale:

    /tmp/venv/bin/python -I tools/art/rebake_prop.py raw.glb /tmp/baked.glb --tris 4950
    godot --headless --path . -s res://tools/godot/clean_prop.gd -- \
        --input /tmp/baked.glb --output assets/arenas/floodlight_tower.glb \
        --target-tris 4950 --length 20 --orient upright --yaw-deg 180 --name FloodlightTower

Setup, once, outside the repo (Linux also needs `apt-get install libopengl0`):
    python3 -m venv /tmp/venv
    /tmp/venv/bin/pip install pymeshlab pygltflib numpy pillow

Raw downloads stay outside the repo.
"""
import argparse
import io
import os
import tempfile

import numpy as np
import pygltflib
import pymeshlab
from PIL import Image

_DTYPES = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
_WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def _read(g, blob, i):
    a = g.accessors[i]
    bv = g.bufferViews[a.bufferView]
    dt = np.dtype(_DTYPES[a.componentType])
    n = _WIDTH[a.type]
    off = (bv.byteOffset or 0) + (a.byteOffset or 0)
    stride = bv.byteStride or n * dt.itemsize
    raw = np.frombuffer(blob, dtype=np.uint8, count=stride * (a.count - 1) + n * dt.itemsize, offset=off)
    return np.lib.stride_tricks.as_strided(
        raw.view(dt), shape=(a.count, n), strides=(stride, dt.itemsize)).copy()


def _image(g, blob, tex_info):
    bv = g.bufferViews[g.images[g.textures[tex_info.index].source].bufferView]
    start = bv.byteOffset or 0
    return Image.open(io.BytesIO(blob[start:start + bv.byteLength])).convert("RGB")


def _write_obj(path, pos, uv, faces, texture_name):
    with open(path + ".mtl", "w") as m:
        m.write("newmtl m\nKd 1 1 1\nmap_Kd %s\n" % texture_name)
    f = faces + 1
    with open(path, "w") as o:
        o.write("mtllib %s.mtl\n" % os.path.basename(path))
        np.savetxt(o, pos, fmt="v %.6f %.6f %.6f")
        np.savetxt(o, np.column_stack([uv[:, 0], 1.0 - uv[:, 1]]), fmt="vt %.6f %.6f")
        o.write("usemtl m\n")
        np.savetxt(o, np.column_stack([f[:, 0], f[:, 0], f[:, 1], f[:, 1], f[:, 2], f[:, 2]]),
                   fmt="f %d/%d %d/%d %d/%d")


def _bake(work, maps, tris, size):
    """Decimate the raw OBJ and bake each named texture. Returns (pos, faces, wedge_uv, {name: Image})."""
    baked = {}
    geo = None
    for name in maps:
        ms = pymeshlab.MeshSet()
        src = os.path.join(work, "raw_%s.obj" % name)
        ms.load_new_mesh(src)  # 0: raw model, carries this texture
        ms.transfer_texture_to_color_per_vertex()
        if geo is None:
            ms.load_new_mesh(src)
            ms.meshing_merge_close_vertices()
            ms.meshing_decimation_quadric_edge_collapse(
                targetfacenum=tris, qualitythr=0.5, preserveboundary=False, preservenormal=True,
                optimalplacement=True, planarquadric=True, autoclean=True)
            ms.compute_texcoord_parametrization_triangle_trivial_per_wedge(textdim=size, border=2, method=1)
            geo = os.path.join(work, "low.obj")
            ms.save_current_mesh(geo)
        else:
            ms.load_new_mesh(geo)
        out = "bake_%s.png" % name
        ms.transfer_attributes_to_texture_per_vertex(
            sourcemesh=0, targetmesh=1, textname=out, textw=size, texth=size, pullpush=True)
        # MeshLab writes the baked image next to the mesh when the mesh is saved.
        ms.save_current_mesh(os.path.join(work, "low_%s.obj" % name))
        m = ms.current_mesh()
        baked[name] = Image.open(os.path.join(work, out)).convert("RGB")
        pos, faces, wuv = m.vertex_matrix(), m.face_matrix(), m.wedge_tex_coord_matrix().reshape(-1, 3, 2)
    return pos, faces, wuv, baked


def _split(pos, faces, wuv, crease_deg):
    """One glTF vertex per (position, uv, smoothing) corner, with smooth normals below the crease."""
    fn = np.cross(pos[faces[:, 1]] - pos[faces[:, 0]], pos[faces[:, 2]] - pos[faces[:, 0]])
    area = np.linalg.norm(fn, axis=1, keepdims=True)
    unit = fn / np.where(area == 0, 1, area)
    around = [[] for _ in range(len(pos))]
    for fi, tri in enumerate(faces):
        for v in tri:
            around[v].append(fi)
    cos_crease = np.cos(np.radians(crease_deg))
    keys, out_pos, out_nrm, out_uv, out_idx = {}, [], [], [], []
    for fi, tri in enumerate(faces):
        for c, v in enumerate(tri):
            group = [f for f in around[v] if np.dot(unit[f], unit[fi]) >= cos_crease]
            n = fn[group].sum(0)
            n = n / (np.linalg.norm(n) or 1.0)
            u = (round(float(wuv[fi, c, 0]), 6), round(1.0 - float(wuv[fi, c, 1]), 6))
            k = (int(v), u, tuple(np.round(n, 3)))
            if k not in keys:
                keys[k] = len(out_pos)
                out_pos.append(pos[v])
                out_nrm.append(n)
                out_uv.append(u)
            out_idx.append(keys[k])
    return (np.array(out_pos, np.float32), np.array(out_nrm, np.float32),
            np.array(out_uv, np.float32), np.array(out_idx, np.uint32))


def _write_glb(path, pos, nrm, uv, idx, albedo, orm):
    chunks, views, accessors = [], [], []

    def view(data, target=None):
        off = sum(len(c) for c in chunks)
        pad = (-off) % 4
        if pad:
            chunks.append(b"\0" * pad)
            off += pad
        chunks.append(data)
        views.append(pygltflib.BufferView(buffer=0, byteOffset=off, byteLength=len(data), target=target))
        return len(views) - 1

    def acc(arr, kind, comp, target, minmax=False):
        a = pygltflib.Accessor(bufferView=view(arr.tobytes(), target), componentType=comp,
                               count=arr.shape[0], type=kind)
        if minmax:
            a.min, a.max = arr.min(0).tolist(), arr.max(0).tolist()
        accessors.append(a)
        return len(accessors) - 1

    def png(img):
        b = io.BytesIO()
        img.save(b, format="PNG", optimize=True)
        return view(b.getvalue())

    attrs = pygltflib.Attributes(
        POSITION=acc(pos, "VEC3", 5126, pygltflib.ARRAY_BUFFER, True),
        NORMAL=acc(nrm, "VEC3", 5126, pygltflib.ARRAY_BUFFER),
        TEXCOORD_0=acc(uv, "VEC2", 5126, pygltflib.ARRAY_BUFFER))
    indices = acc(idx.reshape(-1, 1), "SCALAR", 5125, pygltflib.ELEMENT_ARRAY_BUFFER)
    images = [pygltflib.Image(bufferView=png(albedo), mimeType="image/png"),
              pygltflib.Image(bufferView=png(orm), mimeType="image/png")]
    g = pygltflib.GLTF2(
        scene=0, scenes=[pygltflib.Scene(nodes=[0])], nodes=[pygltflib.Node(mesh=0, name="Mesh")],
        meshes=[pygltflib.Mesh(primitives=[pygltflib.Primitive(attributes=attrs, indices=indices, material=0)])],
        materials=[pygltflib.Material(pbrMetallicRoughness=pygltflib.PbrMetallicRoughness(
            baseColorTexture=pygltflib.TextureInfo(index=0), metallicRoughnessTexture=pygltflib.TextureInfo(index=1),
            metallicFactor=1.0, roughnessFactor=1.0))],
        samplers=[pygltflib.Sampler()], textures=[pygltflib.Texture(sampler=0, source=0), pygltflib.Texture(sampler=0, source=1)],
        images=images, accessors=accessors, bufferViews=views)
    data = b"".join(chunks)
    data += b"\0" * ((-len(data)) % 4)
    g.buffers = [pygltflib.Buffer(byteLength=len(data))]
    g.set_binary_blob(data)
    g.save_binary(path)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("input")
    ap.add_argument("output")
    ap.add_argument("--tris", type=int, default=4950)
    ap.add_argument("--texture-size", type=int, default=1024)
    ap.add_argument("--crease-deg", type=float, default=50.0)
    a = ap.parse_args()

    g = pygltflib.GLTF2().load(a.input)
    blob = g.binary_blob()
    if len(g.meshes) != 1 or len(g.meshes[0].primitives) != 1:
        raise SystemExit("rebake_prop: expected one mesh with one primitive")
    prim = g.meshes[0].primitives[0]
    pbr = g.materials[prim.material].pbrMetallicRoughness
    pos = _read(g, blob, prim.attributes.POSITION)
    uv = _read(g, blob, prim.attributes.TEXCOORD_0)
    faces = _read(g, blob, prim.indices).reshape(-1, 3)
    print("before: %d tris, %d verts" % (len(faces), len(pos)))
    with tempfile.TemporaryDirectory() as work:
        maps = {"albedo": pbr.baseColorTexture, "orm": pbr.metallicRoughnessTexture}
        for name, info in maps.items():
            _image(g, blob, info).save(os.path.join(work, "%s.png" % name))
            _write_obj(os.path.join(work, "raw_%s.obj" % name), pos, uv, faces, "%s.png" % name)
        lpos, lfaces, wuv, baked = _bake(work, list(maps), a.tris, a.texture_size)
    p, n, t, i = _split(lpos, lfaces, wuv, a.crease_deg)
    _write_glb(a.output, p, n, t, i, baked["albedo"], baked["orm"])
    print("after: %d tris, %d verts, wrote %s" % (len(i) // 3, len(p), a.output))


if __name__ == "__main__":
    main()
