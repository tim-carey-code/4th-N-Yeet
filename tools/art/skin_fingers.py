#!/usr/bin/env python3
"""Fit the finger bones to the hands of base_player.glb and skin them (issue #719, item 1).

    python3 tools/art/skin_fingers.py assets/characters/base_player.glb [--report]

Two things kept the fingers from moving:

1. The rig step (tools/blender/rig_character.py) weighted every hand vertex to
   the hand bone only.
2. The finger chains it placed sit about one finger over from the mesh fingers
   (the index chain lies outside the hand, the little finger has none) and
   short of the knuckles, and the thumb chain hangs below the mesh thumb.

This script finds the five fingers of each hand on the mesh, slides each
finger chain (without turning it) so it runs down the middle of its mesh
finger, then shares each hand vertex's hand weight out over the hand and that
side's 15 finger bones by distance to each bone. Only the chain roots' rest
translations, the inverse bind matrices, the embedded clips' constant chain
root translation keys and JOINTS_0 / WEIGHTS_0 change. Bone orientations stay,
so finger curl keyed by tools/blender/moves/keyrig.py and the imported clips'
rotation tracks keep their meaning. Every other byte (meshes, textures, other
tracks) is left as it is.

Run it on the original rig output once. --report measures without writing.
"""
import json
import struct
import sys
from collections import defaultdict

import numpy as np

FINGERS = ("Thumb", "Index", "Middle", "Ring", "Little")
LEAF = {"Thumb": "thumb", "Index": "index", "Middle": "middle", "Ring": "ring", "Little": "pinky"}
# Softness of the blends, in meters of extra distance. Fingers sit about
# 20 mm apart, so 3 mm keeps neighbouring fingers apart; along one finger (and
# from the palm into it) the joints blend over a wider band so a curl bends
# the skin instead of creasing it.
SIGMA_FINGER = 0.003
SIGMA_JOINT = 0.008
TIP_INSET = 0.006  # leaf joint sits this far inside the mesh fingertip
BASE_SHARE = 0.4  # inner share of a free finger used to centre its chain
MAX_INFLUENCES = 4
MIN_WEIGHT = 0.01
POOLED = 0.3  # a vertex with at least this much hand + finger weight is a hand vertex
STEP = 0.002  # meters, sweep step when cutting fingers off the palm


# --- glTF in and out ---------------------------------------------------------

def read(path):
    data = open(path, "rb").read()
    size = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + size])
    blob = bytearray(data[28 + size:28 + size + struct.unpack_from("<I", data, 20 + size)[0]])
    return doc, blob


def write(path, doc, blob):
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def accessor(doc, blob, index):
    """Writable numpy view of an accessor."""
    acc = doc["accessors"][index]
    bv = doc["bufferViews"][acc["bufferView"]]
    dtype = {5126: np.float32, 5121: np.uint8, 5123: np.uint16, 5125: np.uint32}[acc["componentType"]]
    width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[acc["type"]]
    if bv.get("byteStride") not in (None, width * np.dtype(dtype).itemsize):
        raise SystemExit("interleaved buffer views are not supported")
    offset = bv.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return np.frombuffer(blob, dtype, acc["count"] * width, offset).reshape(acc["count"], width)


def quat_matrix(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


# --- the skeleton ------------------------------------------------------------

class Skeleton:
    def __init__(self, doc, blob):
        self.doc, self.blob = doc, blob
        skin = doc["skins"][0]
        self.joints = skin["joints"]
        self.names = [doc["nodes"][j]["name"] for j in self.joints]
        self.node = {doc["nodes"][j]["name"]: j for j in self.joints}
        self.ibm = accessor(doc, blob, skin["inverseBindMatrices"])
        self.bind = {n: np.linalg.inv(m.reshape(4, 4).T) for n, m in zip(self.names, self.ibm)}

    def head(self, name):
        return self.bind[name][:3, 3].copy()

    def chain(self, side, finger):
        word = "Left" if side == "l" else "Right"
        joints = ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" else \
            ["Proximal", "Intermediate", "Distal"]
        return [f"{word}{finger}{j}" for j in joints] + [f"{LEAF[finger]}_04_leaf_{side}"]

    def slide(self, side, finger, delta):
        """Move a finger chain by delta (bind space) without turning it."""
        chain = self.chain(side, finger)
        for name in chain:
            b = self.bind[name]
            b[:3, 3] += delta
            self.ibm[self.names.index(name)] = np.linalg.inv(b).T.reshape(16)
        root = self.doc["nodes"][self.node[chain[0]]]
        parent = self.bind["LeftHand" if side == "l" else "RightHand"][:3, :3]
        local = np.linalg.solve(parent, delta)
        root["translation"] = [float(a + b) for a, b in zip(root["translation"], local)]
        return self.node[chain[0]], local


def shift_clip_keys(doc, blob, moved):
    """Embedded clips key the chain roots' translation: move those keys too."""
    seen = {}
    for anim in doc.get("animations", []):
        for ch in anim["channels"]:
            node, path = ch["target"].get("node"), ch["target"]["path"]
            if node in moved and path == "translation":
                out = anim["samplers"][ch["sampler"]]["output"]
                if seen.setdefault(out, node) != node:
                    raise SystemExit("a translation accessor is shared between finger chains")
    users = defaultdict(set)
    for anim in doc.get("animations", []):
        for ch in anim["channels"]:
            users[anim["samplers"][ch["sampler"]]["output"]].add(
                (ch["target"].get("node"), ch["target"]["path"]))
    for out, node in seen.items():
        if users[out] != {(node, "translation")}:
            raise SystemExit("a finger translation accessor is shared with another track")
        accessor(doc, blob, out)[:] += moved[node].astype(np.float32)
    return len(seen)


# --- the mesh ----------------------------------------------------------------

def hand_graph(pos, indices, members):
    """Welded vertex graph over the given vertices (UV seams split glTF vertices)."""
    key = np.round(pos / 1e-5).astype(np.int64)
    _, weld = np.unique(key, axis=0, return_inverse=True)
    weld = weld.ravel()
    keep = set(weld[members])
    adj = defaultdict(set)
    for tri in weld[indices].reshape(-1, 3):
        for a, b in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
            if a in keep and b in keep and a != b:
                adj[a].add(b)
                adj[b].add(a)
    point = {}
    for i in members:
        point[weld[i]] = pos[i]
    return keep, adj, point, weld


def components(nodes, adj):
    seen, out = set(), []
    for n in nodes:
        if n in seen:
            continue
        stack, comp = [n], []
        seen.add(n)
        while stack:
            u = stack.pop()
            comp.append(u)
            for v in adj[u]:
                if v in nodes and v not in seen:
                    seen.add(v)
                    stack.append(v)
        out.append(comp)
    return [c for c in out if len(c) >= 4]


def thumb_by_distance(skel, side, nodes, point, finger_ids):
    word = "Left" if side == "l" else "Right"
    segs = segments(skel, side)  # hand, then three bones per finger (thumb is last)
    rest = [n for n in nodes if n not in finger_ids]
    if not rest:
        return None
    d = distance_to_segments(np.array([point[n] for n in rest]), segs)
    nearest = d.argmin(axis=1)
    thumb_first = 1 + 3 * FINGERS.index("Thumb")
    pick = [n for n, k in zip(rest, nearest) if k >= thumb_first]
    return pick if len(pick) >= 4 else None


def find_fingers(skel, side, nodes, adj, point):
    """{finger: welded vertex ids of the part beyond the webbing}."""
    word = "Left" if side == "l" else "Right"
    hand = skel.head(word + "Hand")
    knuckles = np.mean([skel.head(f"{word}{f}Proximal") for f in FINGERS[1:]], axis=0)
    axis = (knuckles - hand) / np.linalg.norm(knuckles - hand)
    along = {n: float((point[n] - hand) @ axis) for n in nodes}
    top = max(along.values())
    # Sweep down from the fingertips: the four fingers are the four parts at
    # the lowest cut that still leaves them apart.
    four, cut = None, top
    while cut > 0:
        comps = components({n for n in nodes if along[n] > cut}, adj)
        if len(comps) == 4:
            four = comps
        elif four is not None and len(comps) < 4:
            break
        cut -= STEP
    if four is None:
        raise SystemExit(f"could not find four fingers on the {word.lower()} hand")
    finger_ids = set().union(*four)
    # Keep sweeping: the thumb is the part apart from the fingers' block.
    thumb = None
    while cut > 0:
        comps = components({n for n in nodes if along[n] > cut}, adj)
        rest = [c for c in comps if not finger_ids & set(c)]
        block = [c for c in comps if finger_ids & set(c)]
        if len(block) == 1 and len(rest) == 1:
            thumb = rest[0]
        elif thumb is not None:
            break
        cut -= STEP
    if thumb is None:
        # Fat, relaxed thumbs (the bulky body, #793) stay welded to the palm all
        # the way down, so no sweep leaves them apart. Take the mesh nearer the
        # thumb chain than to the hand or any finger chain, off the fingers.
        thumb = thumb_by_distance(skel, side, nodes, point, finger_ids)
    if thumb is None:
        raise SystemExit(f"could not find the {word.lower()} thumb")
    # Index to little, by order across the hand.
    across = skel.head(f"{word}IndexProximal") - skel.head(f"{word}LittleProximal")
    four.sort(key=lambda c: -float(np.mean([point[n] for n in c], axis=0) @ across))
    out = dict(zip(FINGERS[1:], four))
    out["Thumb"] = thumb
    return out


def fit_chain(skel, side, finger, verts):
    """Slide for one chain: leaf to the mesh tip, chain down the finger's middle."""
    chain = skel.chain(side, finger)
    heads = np.array([skel.head(n) for n in chain])
    pts = np.array(verts)
    direction = heads[-1] - heads[0]
    direction /= np.linalg.norm(direction)
    s = pts @ direction
    tip = s.max()
    # Across the finger: the mean offset of the mesh finger from the chain's
    # line, over the free part nearest the knuckle (the fingers droop toward
    # the tips, and the knuckle is the pivot that matters most for a curl).
    # Along it: leaf to tip.
    base = pts[s < s.min() + BASE_SHARE * (tip - s.min())]
    off = base - heads[0]
    across = off - np.outer(off @ direction, direction)
    delta = across.mean(axis=0)
    delta += direction * (tip - TIP_INSET - heads[-1] @ direction)
    return delta


PALM_DROOP_MAX = 0.02  # m a chain may sit toward the palm side of the hand's own plane


def hold_off_palm(skel, side, finger, delta):
    """A splayed mesh pinky can hang well below the palm plane, and a chain fitted
    to it then sits where a held ball goes. Keep the non-thumb chains within
    PALM_DROOP_MAX of the hand's plane, measured from where the chain already is."""
    if finger == "Thumb":
        return delta
    word = "Left" if side == "l" else "Right"
    hand = skel.bind[word + "Hand"][:3, :3]
    axis = hand[:, 0] / np.linalg.norm(hand[:, 0])
    palm = 1.0 if side == "l" else -1.0
    root = skel.head(skel.chain(side, finger)[0]) - skel.head(word + "Hand")
    toward = palm * (root + delta) @ axis
    if toward <= PALM_DROOP_MAX:
        return delta
    return delta - palm * axis * (toward - PALM_DROOP_MAX)


# --- weights -----------------------------------------------------------------

def segments(skel, side):
    word = "Left" if side == "l" else "Right"
    knuckles = np.mean([skel.head(f"{word}{f}Proximal") for f in FINGERS[1:]], axis=0)
    out = [(skel.names.index(word + "Hand"), skel.head(word + "Hand"), knuckles)]
    for f in FINGERS:
        chain = skel.chain(side, f)
        for a, b in zip(chain, chain[1:]):
            out.append((skel.names.index(a), skel.head(a), skel.head(b)))
    return out


def distance_to_segments(points, segs):
    """Distance to each bone; behind a finger bone's start counts double, so
    palm skin under the knuckles stays with the hand when a finger curls."""
    d = np.empty((len(points), len(segs)))
    for i, (_, a, b) in enumerate(segs):
        ab = b - a
        along = (points - a) @ ab / ab.dot(ab)
        t = np.clip(along, 0, 1)
        d[:, i] = np.linalg.norm(points - (a + t[:, None] * ab), axis=1)
        if i > 0:
            d[:, i] += np.maximum(0, -along) * np.linalg.norm(ab)
    return d


def share(joints, weights, positions, segs):
    """Share each vertex's hand + finger weight out over segs. Returns rows changed."""
    pool = [s[0] for s in segs]
    pooled = np.where(np.isin(joints, pool), weights, 0).sum(axis=1)
    rows = np.nonzero(pooled > 1e-4)[0]
    d = distance_to_segments(positions[rows], segs)
    w = np.zeros_like(d)
    # segs[0] is the hand; then three per finger. Which finger first, by the
    # nearest bone of each; then hand and that finger's bones along it.
    groups = [[0, 1 + 3 * f, 2 + 3 * f, 3 + 3 * f] for f in range(len(FINGERS))]
    near = np.stack([d[:, g[1:]].min(axis=1) for g in groups], axis=1)
    member = np.exp(-(near - near.min(axis=1, keepdims=True)) / SIGMA_FINGER)
    member /= member.sum(axis=1, keepdims=True)
    for f, g in enumerate(groups):
        dg = d[:, g]
        wg = np.exp(-(dg - dg.min(axis=1, keepdims=True)) / SIGMA_JOINT)
        w[:, g] += member[:, f:f + 1] * wg / wg.sum(axis=1, keepdims=True)
    for k, r in enumerate(rows):
        total = {}
        for j, x in zip(joints[r], weights[r]):
            if x > 0 and j not in pool:
                total[int(j)] = total.get(int(j), 0) + float(x)
        for i, bone in enumerate(pool):
            if w[k, i] > 0:
                total[bone] = total.get(bone, 0) + pooled[r] * w[k, i]
        top = sorted(total.items(), key=lambda kv: -kv[1])[:MAX_INFLUENCES]
        top = [(j, x) for j, x in top if x >= MIN_WEIGHT] or top[:1]
        s = sum(x for _, x in top)
        joints[r] = 0
        weights[r] = 0
        for i, (j, x) in enumerate(top):
            joints[r, i] = j
            weights[r, i] = x / s
    return len(rows)


def main():
    path = sys.argv[1]
    report = "--report" in sys.argv
    doc, blob = read(path)
    skel = Skeleton(doc, blob)
    body = next(m for m in doc["meshes"] if m["name"] == "BodyMesh")["primitives"][0]
    attrs = body["attributes"]
    pos = accessor(doc, blob, attrs["POSITION"])
    indices = accessor(doc, blob, body["indices"]).ravel()
    joints = accessor(doc, blob, attrs["JOINTS_0"])
    weights = accessor(doc, blob, attrs["WEIGHTS_0"])

    moved = {}
    for side in ("l", "r"):
        word = "Left" if side == "l" else "Right"
        pool = [skel.names.index(word + "Hand")] + \
            [skel.names.index(n) for f in FINGERS for n in skel.chain(side, f)[:3]]
        pooled = np.where(np.isin(joints, pool), weights, 0).sum(axis=1)
        members = np.nonzero(pooled >= POOLED)[0]
        nodes, adj, point, _ = hand_graph(pos, indices, members)
        fingers = find_fingers(skel, side, nodes, adj, point)
        for f in FINGERS:
            delta = fit_chain(skel, side, f, [point[n] for n in fingers[f]])
            delta = hold_off_palm(skel, side, f, delta)
            print(f"{word} {f}: {len(fingers[f])} tip vertices, chain moved "
                  f"{np.linalg.norm(delta) * 1000:.1f} mm {np.round(delta * 1000, 1).tolist()}")
            node, local = skel.slide(side, f, delta)
            moved[node] = local
    keys = shift_clip_keys(doc, blob, moved)
    print(f"moved {keys} embedded clip translation tracks")

    for side in ("l", "r"):
        n = share(joints, weights, pos, segments(skel, side))
        print(f"{'Left' if side == 'l' else 'Right'} hand: {n} vertices weighted")
    fingers = {skel.names.index(n) for side in "lr" for f in FINGERS for n in skel.chain(side, f)[:3]}
    print(f"{int((np.isin(joints, list(fingers)) & (weights > MIN_WEIGHT)).sum())} finger influences")
    if not report:
        write(path, doc, blob)
        print(f"wrote {path}")


if __name__ == "__main__":
    main()
