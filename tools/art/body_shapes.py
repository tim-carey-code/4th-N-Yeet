"""Adds the "lean" body shape to the base player's body (issue #890).

Usage:
  python3 tools/art/body_shapes.py [assets/characters/base_player.glb]

Writes a glTF morph target named "lean" into the BodyMesh of the .glb in place. At weight 1
the bulky Iron Titan body becomes a lean speedster; the game sets a weight per body type
(PlayerLookTuning.lean_by_body_type). Nothing else in the file changes: the skeleton, the
clips, the textures and the head stay byte for byte as they were, so no clip needs a rebuild.
Re-running recomputes the target from the unchanged rest positions.

How a vertex slims: each bone it is skinned to pulls it toward the nearest point on that
bone (from the joint to its child joint), weighted like the skin. The vertex moves that far
times the bone's `LEAN` share, so arms and shoulders lose more bulk than the legs. Hands,
fingers, feet, the neck and the head keep their size (the ball grip, foot contact and the
head seam stay put), with a soft fade so there is no crease where they meet. The offsets are
then averaged over nearby space so overlapping cloth shells (tank hem, shorts) move together.
"""
import json
import struct
import sys

import numpy as np

# Share of the distance to the bone that a vertex loses at weight 1, by bone name prefix.
# Anything not listed keeps its shape (0).
LEAN = {
    "Hips": 0.18,
    "Spine": 0.26,
    "Chest": 0.28,
    "UpperChest": 0.30,
    "LeftShoulder": 0.36, "RightShoulder": 0.36,
    "LeftUpperArm": 0.40, "RightUpperArm": 0.40,
    "LeftLowerArm": 0.25, "RightLowerArm": 0.25,
    "LeftUpperLeg": 0.22, "RightUpperLeg": 0.22,
    "LeftLowerLeg": 0.15, "RightLowerLeg": 0.15,
}
# The child that a bone's segment runs to (the rest use their only child joint).
SEGMENT_END = {"Hips": "Spine", "UpperChest": "Neck", "LeftHand": "LeftMiddleProximal",
               "RightHand": "RightMiddleProximal", "Root": "Hips"}
# The neck fades out between these heights (m): the head mesh's neck starts at 1.593, so the
# body's neck and the top of the traps keep their shape where they meet it.
NECK_FADE = (1.46, 1.56)
# The shoes keep their shape below these heights (m), fading in up the shin: some shoe
# vertices are skinned to the lower leg, and a moving sole would slide on the turf.
SHOE_FADE = (0.14, 0.26)
SMOOTH_STEPS = 6
TARGET = "lean"


def read_glb(path):
    data = open(path, "rb").read()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    offset = 20 + length
    bin_length = struct.unpack_from("<I", data, offset)[0]
    blob = bytearray(data[offset + 8:offset + 8 + bin_length])
    return doc, blob


def write_glb(path, doc, blob):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    total = 12 + 8 + len(text) + 8 + len(blob)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(text), 0x4E4F534A) + text)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))


COMPONENTS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}


def accessor(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    dtype = np.dtype(TYPES[acc["componentType"]])
    n = COMPONENTS[acc["type"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", dtype.itemsize * n)
    raw = np.frombuffer(bytes(blob), dtype=np.uint8, count=stride * (acc["count"] - 1) + dtype.itemsize * n,
                        offset=start)
    out = np.lib.stride_tricks.as_strided(raw, shape=(acc["count"], dtype.itemsize * n), strides=(stride, 1))
    out = np.ascontiguousarray(out).view(dtype).reshape(acc["count"], n)
    if acc.get("normalized"):
        out = out.astype(np.float64) / np.iinfo(dtype).max
    return out.astype(np.float64)


def closest_on_segments(points, heads, tails):
    """points (N,3), heads/tails (N,3): nearest point on each segment."""
    d = tails - heads
    length2 = np.maximum((d * d).sum(1), 1e-12)
    t = np.clip(((points - heads) * d).sum(1) / length2, 0.0, 1.0)
    return heads + d * t[:, None]


def lean_offsets(doc, blob, mesh_node):
    node = doc["nodes"][mesh_node]
    prim = doc["meshes"][node["mesh"]]["primitives"][0]
    skin = doc["skins"][node["skin"]]
    pos = accessor(doc, blob, prim["attributes"]["POSITION"])
    joints = accessor(doc, blob, prim["attributes"]["JOINTS_0"]).astype(int)
    weights = accessor(doc, blob, prim["attributes"]["WEIGHTS_0"])
    weights /= np.maximum(weights.sum(1, keepdims=True), 1e-9)
    ibm = accessor(doc, blob, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    heads = np.array([np.linalg.inv(m)[:3, 3] for m in ibm])
    names = [doc["nodes"][j]["name"] for j in skin["joints"]]
    slot = {j: i for i, j in enumerate(skin["joints"])}
    tails = heads.copy()
    for i, j in enumerate(skin["joints"]):
        kids = [slot[c] for c in doc["nodes"][j].get("children", []) if c in slot]
        want = SEGMENT_END.get(names[i])
        if want is not None:
            kids = [names.index(want)]
        if kids:
            tails[i] = heads[kids[0]]
    share = np.array([LEAN.get(n, 0.0) for n in names])

    # Per vertex: the skin-weighted pull toward its bones, and its lean share.
    pull = np.zeros_like(pos)
    amount = np.zeros(len(pos))
    for k in range(joints.shape[1]):
        b = joints[:, k]
        w = weights[:, k]
        near = closest_on_segments(pos, heads[b], tails[b])
        pull += w[:, None] * (near - pos)
        amount += w * share[b]
    amount *= kept(pos)
    amount = smooth(pos, doc, blob, prim, amount)
    # Fade again after the blur so it cannot carry movement into the neck or the shoes.
    return blur(pos, pull * amount[:, None]) * kept(pos)[:, None], names


def kept(pos):
    """1 where the body may slim, fading to 0 up the neck and down into the shoes."""
    low, high = NECK_FADE
    neck = np.clip((high - pos[:, 1]) / (high - low), 0.0, 1.0)
    low, high = SHOE_FADE
    shoe = np.clip((pos[:, 1] - low) / (high - low), 0.0, 1.0)
    return neck * shoe


def blur(pos, offsets, radius=0.03):
    """Averages the offsets over nearby space with a Gaussian falloff (zero at `radius`).
    The tank, shorts and skin are separate shells that overlap at hems and are skinned to
    different bones; without this they slim by different amounts and open gaps at the waist
    and the leg hems."""
    key = np.floor(pos / radius).astype(np.int64)
    buckets = {}
    for i, k in enumerate(map(tuple, key)):
        buckets.setdefault(k, []).append(i)
    buckets = {k: np.array(v) for k, v in buckets.items()}
    around = np.array(np.meshgrid([-1, 0, 1], [-1, 0, 1], [-1, 0, 1])).T.reshape(-1, 3)
    out = np.empty_like(offsets)
    sigma2 = (radius / 2.0) ** 2
    for k, members in buckets.items():
        near = np.concatenate([buckets[c] for c in map(tuple, np.array(k) + around) if c in buckets])
        d2 = ((pos[members, None, :] - pos[None, near, :]) ** 2).sum(-1)
        w = np.exp(-d2 / (2.0 * sigma2)) * (d2 < radius * radius)
        out[members] = (w @ offsets[near]) / w.sum(1, keepdims=True)
    return out


def smooth(pos, doc, blob, prim, values, steps=SMOOTH_STEPS):
    """Averages the lean share with neighbours over the welded surface (UV seams split
    vertices; they share a position), so kept parts fade in without a crease."""
    key = np.round(pos / 1e-5).astype(np.int64)
    _, weld = np.unique(key, axis=0, return_inverse=True)
    weld = weld.ravel()
    tris = accessor(doc, blob, prim["indices"]).astype(int).reshape(-1, 3)
    w = weld[tris]
    edges = np.concatenate([w[:, [0, 1]], w[:, [1, 2]], w[:, [2, 0]]])
    groups = weld.max() + 1
    vals = np.bincount(weld, values, groups) / np.bincount(weld, minlength=groups)
    degree = np.bincount(edges[:, 0], minlength=groups) + np.bincount(edges[:, 1], minlength=groups)
    for _ in range(steps):
        total = np.bincount(edges[:, 0], vals[edges[:, 1]], groups) + np.bincount(edges[:, 1], vals[edges[:, 0]], groups)
        vals = 0.5 * vals + 0.5 * total / np.maximum(degree, 1)
    return vals[weld]


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "assets/characters/base_player.glb"
    doc, blob = read_glb(path)
    mesh_node = next(i for i, n in enumerate(doc["nodes"]) if n.get("name") == "BodyMesh")
    mesh = doc["meshes"][doc["nodes"][mesh_node]["mesh"]]
    prim = mesh["primitives"][0]
    offsets, _ = lean_offsets(doc, blob, mesh_node)
    data = offsets.astype(np.float32).tobytes()
    targets = prim.get("targets")
    if targets:
        # Re-run: overwrite the earlier target's data in place.
        acc = doc["accessors"][targets[0]["POSITION"]]
        view = doc["bufferViews"][acc["bufferView"]]
        blob[view["byteOffset"]:view["byteOffset"] + len(data)] = data
    else:
        blob += b"\0" * (-len(blob) % 4)
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)})
        blob += data
        doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126,
                                 "count": len(offsets), "type": "VEC3"})
        prim["targets"] = [{"POSITION": len(doc["accessors"]) - 1}]
        acc = doc["accessors"][-1]
    acc["min"] = offsets.min(0).astype(np.float32).tolist()
    acc["max"] = offsets.max(0).astype(np.float32).tolist()
    mesh["weights"] = [0.0]
    mesh.setdefault("extras", {})["targetNames"] = [TARGET]
    doc["buffers"][0]["byteLength"] = len(blob) + (-len(blob) % 4)
    write_glb(path, doc, blob)
    moved = np.linalg.norm(offsets, axis=1)
    print("%s: '%s' on %d vertices, moves up to %.3f m (mean %.3f m)" % (
        path, TARGET, len(offsets), moved.max(), moved.mean()))


main()
