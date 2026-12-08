"""Bake a raw AI-generated prop (.glb) into a low-poly game prop (issue #220).

Meshy exports cut their texture into hundreds of small UV islands. The
simplifier in tools/godot/clean_prop.gd has to keep every island edge, so it
stops at about 6k-7.5k triangles; going lower smears pixels across islands
(the football's speckles). For boxy props with a tight budget this script
instead:

1. simplifies a copy of the raw mesh that keeps its UV seams (the bake source),
2. simplifies a second copy with the seams welded, down to --target-tris,
3. lays out fresh UVs for the low mesh with xatlas,
4. bakes base colour, ORM and a tangent-space normal map from the source onto
   the new UVs, then pads each island so mipmaps do not bleed,
5. fits the bounds to --size X,Y,Z metres (axes as exported, Y up) with the
   origin at the bottom centre, and writes one .glb.

Raw downloads stay outside the repo; only the output goes in assets/.

Setup (once, any machine with Python 3.10+):
    python3 -m venv /tmp/bakevenv
    /tmp/bakevenv/bin/pip install meshoptimizer trimesh xatlas numpy pillow scipy rtree

Run:
    /tmp/bakevenv/bin/python tools/python/bake_prop.py --input /abs/raw.glb \
        --output assets/arenas/shipping_container.glb \
        --target-tris 2800 --size 6,2.6,2.4 --texture-size 1024
Then import in Godot (godot --headless --path . --import).
"""

import argparse

import meshoptimizer as mo
import numpy as np
import trimesh
import xatlas
from PIL import Image
from scipy import ndimage

SOURCE_TRIS = 60000
PAD_PX = 8


def simplify(faces: np.ndarray, verts: np.ndarray, target_tris: int) -> np.ndarray:
    idx = np.ascontiguousarray(faces, dtype=np.uint32).ravel()
    dst = np.zeros_like(idx)
    n = mo.simplify(dst, idx, np.ascontiguousarray(verts, dtype=np.float32),
                    target_index_count=target_tris * 3, target_error=1.0)
    return dst[:n].reshape(-1, 3)


def compact(faces: np.ndarray, *arrays: np.ndarray):
    used, inv = np.unique(faces.ravel(), return_inverse=True)
    return (inv.reshape(-1, 3),) + tuple(a[used] for a in arrays)


def face_tangents(v: np.ndarray, uv: np.ndarray, f: np.ndarray):
    """Per-face tangent and bitangent from positions and UVs."""
    p0, p1, p2 = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    t0, t1, t2 = uv[f[:, 0]], uv[f[:, 1]], uv[f[:, 2]]
    e1, e2 = p1 - p0, p2 - p0
    d1, d2 = t1 - t0, t2 - t0
    r = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(r) < 1e-12, 1e-12, r)
    t = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / r[:, None]
    b = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / r[:, None]
    return t, b


def normalize(a: np.ndarray) -> np.ndarray:
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def sample(img: np.ndarray, uv: np.ndarray) -> np.ndarray:
    """Bilinear sample at trimesh UVs (v up, so image row 0 is v = 1), repeat wrap."""
    h, w = img.shape[:2]
    x = (uv[:, 0] % 1.0) * w - 0.5
    y = ((1.0 - uv[:, 1]) % 1.0) * h - 0.5
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = (x - x0)[:, None], (y - y0)[:, None]
    x0, x1 = x0 % w, (x0 + 1) % w
    y0, y1 = y0 % h, (y0 + 1) % h
    top = img[y0, x0] * (1 - fx) + img[y0, x1] * fx
    bot = img[y1, x0] * (1 - fx) + img[y1, x1] * fx
    return top * (1 - fy) + bot * fy


def rasterize(uv: np.ndarray, f: np.ndarray, size: int):
    """Texel centres covered by each triangle: returns (pixel ys, xs, face ids, barycentrics)."""
    ys, xs, fids, bars = [], [], [], []
    px = np.stack([uv[:, 0], 1.0 - uv[:, 1]], axis=1) * size
    for fi, tri in enumerate(f):
        a, b, c = px[tri[0]], px[tri[1]], px[tri[2]]
        lo = np.floor(np.minimum(np.minimum(a, b), c)).astype(int)
        hi = np.ceil(np.maximum(np.maximum(a, b), c)).astype(int)
        lo, hi = np.clip(lo, 0, size - 1), np.clip(hi, 0, size - 1)
        gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        p = np.stack([gx.ravel() + 0.5, gy.ravel() + 0.5], axis=1)
        v0, v1, v2 = b - a, c - a, p - a
        den = v0[0] * v1[1] - v1[0] * v0[1]
        if abs(den) < 1e-12:
            continue
        w1 = (v2[:, 0] * v1[1] - v1[0] * v2[:, 1]) / den
        w2 = (v0[0] * v2[:, 1] - v2[:, 0] * v0[1]) / den
        w0 = 1 - w1 - w2
        # Small tolerance so texels on island edges are filled too.
        inside = (w0 >= -0.02) & (w1 >= -0.02) & (w2 >= -0.02)
        if not inside.any():
            continue
        xs.append(gx.ravel()[inside])
        ys.append(gy.ravel()[inside])
        fids.append(np.full(inside.sum(), fi))
        bars.append(np.stack([w0, w1, w2], axis=1)[inside])
    return np.concatenate(ys), np.concatenate(xs), np.concatenate(fids), np.concatenate(bars)


def pad(img: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """Copy each island's edge texels outward so filtering never reads empty space."""
    _, (iy, ix) = ndimage.distance_transform_edt(~mask, return_indices=True)
    near = ndimage.distance_transform_edt(~mask) <= PAD_PX
    out = img.copy()
    out[near & ~mask] = img[iy[near & ~mask], ix[near & ~mask]]
    return out


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--input", required=True)
    ap.add_argument("--output", required=True)
    ap.add_argument("--target-tris", type=int, default=2800)
    ap.add_argument("--size", default="6,2.6,2.4")
    ap.add_argument("--texture-size", type=int, default=1024)
    args = ap.parse_args()
    size = args.texture_size

    raw = trimesh.load(args.input, force="mesh", process=False)
    mat = raw.visual.material
    tex_albedo = np.asarray(mat.baseColorTexture.convert("RGB"), dtype=np.float32) / 255.0
    tex_orm = np.asarray(mat.metallicRoughnessTexture.convert("RGB"), dtype=np.float32) / 255.0
    tex_normal = np.asarray(mat.normalTexture.convert("RGB"), dtype=np.float32) / 255.0
    rv = np.asarray(raw.vertices, dtype=np.float64)
    ruv = np.asarray(raw.visual.uv, dtype=np.float64)
    print(f"raw: {len(raw.faces)} tris")

    # Fit to --size with the origin at the bottom centre (applied to both meshes).
    want = np.array([float(s) for s in args.size.split(",")])
    lo, hi = rv.min(axis=0), rv.max(axis=0)
    scale = want / (hi - lo)
    offset = np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])
    rv = (rv - offset) * scale

    # 1. Bake source: keeps UV seams so its texture lookups stay exact.
    sf, sv, suv = compact(simplify(raw.faces, rv, SOURCE_TRIS), rv, ruv)
    src = trimesh.Trimesh(sv, sf, process=False)
    st, sb = face_tangents(sv, suv, sf)
    print(f"bake source: {len(sf)} tris")

    # 2. Low mesh: weld positions so seams can collapse, then simplify.
    wv, inv = np.unique(rv.round(6), axis=0, return_inverse=True)
    wf = inv.ravel()[np.asarray(raw.faces)]
    lf, lv = compact(simplify(wf, wv, args.target_tris), wv)
    low = trimesh.Trimesh(lv, lf, process=True)
    low.remove_unreferenced_vertices()
    print(f"low: {len(low.faces)} tris")

    # 3. Fresh UVs.
    atlas = xatlas.Atlas()
    atlas.add_mesh(low.vertices.astype(np.float32), low.faces.astype(np.uint32))
    pack = xatlas.PackOptions()
    pack.resolution = size
    pack.padding = 4
    pack.bilinear = True
    atlas.generate(pack_options=pack)
    vmap, of, ouv = atlas[0]
    ov = low.vertices[vmap]
    # Normals: average the face normals around each vertex inside its UV chart;
    # charts break at the container's hard edges, so corners stay crisp.
    fn = trimesh.Trimesh(ov, of, process=False).face_normals
    on = np.zeros_like(ov)
    for k in range(3):
        np.add.at(on, of[:, k], fn)
    on = normalize(on)
    ot, ob = face_tangents(ov, ouv, of)
    print(f"output: {len(of)} tris, {len(ov)} verts")

    # 4. Bake. UVs are in trimesh's convention (v up); trimesh flips them for glTF.
    ys, xs, fid, bar = rasterize(ouv, of, size)
    tri = of[fid]
    p = (ov[tri] * bar[:, :, None]).sum(axis=1)
    n = normalize((on[tri] * bar[:, :, None]).sum(axis=1))
    closest, _, sfid = trimesh.proximity.closest_point(src, p)
    sbar = trimesh.triangles.points_to_barycentric(src.triangles[sfid], closest)
    s_uv = (suv[sf[sfid]] * sbar[:, :, None]).sum(axis=1)
    albedo = sample(tex_albedo, s_uv)
    orm = sample(tex_orm, s_uv)
    tn = sample(tex_normal, s_uv) * 2 - 1
    sn = src.face_normals[sfid]
    st_f = normalize(st[sfid] - sn * (st[sfid] * sn).sum(1, keepdims=True))
    sb_f = normalize(np.cross(sn, st_f)) * np.sign((np.cross(sn, st_f) * sb[sfid]).sum(1, keepdims=True))
    obj_n = normalize(st_f * tn[:, 0:1] + sb_f * tn[:, 1:2] + sn * tn[:, 2:3])
    lt = normalize(ot[fid] - n * (ot[fid] * n).sum(1, keepdims=True))
    lb = normalize(np.cross(n, lt)) * np.sign((np.cross(n, lt) * ob[fid]).sum(1, keepdims=True))
    out_n = np.stack([(obj_n * lt).sum(1), (obj_n * lb).sum(1), (obj_n * n).sum(1)], axis=1)
    out_n = normalize(out_n) * 0.5 + 0.5

    mask = np.zeros((size, size), dtype=bool)
    mask[ys, xs] = True
    images = []
    for data, fill in ((albedo, (0.5, 0.5, 0.5)), (orm, (1.0, 1.0, 0.0)), (out_n, (0.5, 0.5, 1.0))):
        img = np.zeros((size, size, 3), dtype=np.float32)
        img[:] = fill
        img[ys, xs] = data
        images.append(Image.fromarray((np.clip(pad(img, mask), 0, 1) * 255).astype(np.uint8)))

    # 5. Write.
    material = trimesh.visual.material.PBRMaterial(
        baseColorTexture=images[0], metallicRoughnessTexture=images[1], normalTexture=images[2],
        metallicFactor=1.0, roughnessFactor=1.0, doubleSided=False)
    out = trimesh.Trimesh(ov, of, vertex_normals=on, process=False,
                          visual=trimesh.visual.TextureVisuals(uv=ouv, material=material))
    bounds = out.bounds
    print(f"size {bounds[1] - bounds[0]} m, min y {bounds[0][1]:.4f}")
    out.export(args.output)
    print(f"wrote {args.output}")


if __name__ == "__main__":
    main()
