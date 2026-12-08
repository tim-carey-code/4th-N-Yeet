#!/usr/bin/env python3
"""Add sprint, stop and turn clips to base_player.glb (issue #125).

    python3 tools/art/add_clips.py assets/characters/base_player.glb decoded_dir

decoded_dir holds jog (skeleton rest only), sprint, idle-a, crouch-idle, turn-left-90 and
turn-right-90 from the Mesh2Motion CC0 human library, after
tools/blender/decode_clips.py. Only animation data is appended; meshes,
textures and the existing Idle_A and Jog clips are left byte for byte.
"""
import json
import math
import struct
import sys

FPS = 24.0
TURN_SECONDS = 1.0
CROUCH = 0.45  # how far the brake pose drops from idle toward the crouch
STOP_KEYS = [0.0, 0.25, 0.5, 0.75]  # sprint pose, brake, rising, idle


def read(path):
    data = open(path, "rb").read()
    size = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + size]), bytearray(data[28 + size:])


def write(path, doc, blob):
    doc["buffers"][0]["byteLength"] = len(blob)
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    blob += b"\0" * (-len(blob) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(blob), b"BIN\0") + blob)


def values(doc, blob, index):
    acc = doc["accessors"][index]
    view = doc["bufferViews"][acc["bufferView"]]
    assert acc["componentType"] == 5126, "run decode_clips.py first"
    width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[acc["type"]]
    start = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    stride = view.get("byteStride", width * 4)
    return [list(struct.unpack_from("<%df" % width, blob, start + i * stride))
            for i in range(acc["count"])]


def channels(doc, blob, clip):
    """{(bone, path): (times, values)} in file order."""
    out = {}
    for channel in clip["channels"]:
        sampler = clip["samplers"][channel["sampler"]]
        bone = doc["nodes"][channel["target"]["node"]]["name"]
        out[(bone, channel["target"]["path"])] = (
            [t[0] for t in values(doc, blob, sampler["input"])],
            values(doc, blob, sampler["output"]))
    return out


def mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return [aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz]


def conj(q):
    return [-q[0], -q[1], -q[2], q[3]]


def rotate(q, v):
    return mul(mul(q, list(v) + [0.0]), conj(q))[:3]


def slerp(a, b, t):
    dot = sum(x * y for x, y in zip(a, b))
    if dot < 0:
        b, dot = [-x for x in b], -dot
    if dot > 0.9995:
        q = [x + (y - x) * t for x, y in zip(a, b)]
    else:
        angle = math.acos(dot)
        q = [(math.sin((1 - t) * angle) * x + math.sin(t * angle) * y) / math.sin(angle)
             for x, y in zip(a, b)]
    length = math.sqrt(sum(x * x for x in q))
    return [x / length for x in q]


def mix(a, b, t):
    """Blend two poses: quaternions slerp, positions lerp."""
    return {k: slerp(a[k], b[k], t) if len(a[k]) == 4 else
            [x + (y - x) * t for x, y in zip(a[k], b[k])] for k in a}


def humanoid_name(name):
    """Same mapping as tools/blender/rig_character.py (which needs Blender to import)."""
    fixed = {"root": "Root", "pelvis": "Hips", "spine_01": "Spine", "spine_02": "Chest",
             "spine_03": "UpperChest", "neck_01": "Neck", "head": "Head"}
    if name in fixed:
        return fixed[name]
    side = {"l": "Left", "r": "Right"}.get(name.rsplit("_", 1)[-1])
    if not side or "leaf" in name:
        return name
    stem = name.rsplit("_", 1)[0]
    limbs = {"clavicle": "Shoulder", "upperarm": "UpperArm", "lowerarm": "LowerArm",
             "hand": "Hand", "thigh": "UpperLeg", "calf": "LowerLeg", "foot": "Foot",
             "ball": "Toes"}
    if stem in limbs:
        return side + limbs[stem]
    finger, number = stem.rsplit("_", 1)
    finger = {"pinky": "Little"}.get(finger, finger.title())
    joints = ["Metacarpal", "Proximal", "Distal"] if finger == "Thumb" \
        else ["Proximal", "Intermediate", "Distal"]
    return side + finger + joints[int(number) - 1]


class Rig:
    def __init__(self, doc):
        self.nodes = doc["nodes"]
        self.index = {n["name"]: i for i, n in enumerate(self.nodes)}
        self.parent = {c: i for i, n in enumerate(self.nodes) for c in n.get("children", [])}

    def rest(self, bone):
        return self.nodes[self.index[bone]].get("translation", [0.0, 0.0, 0.0])

    def height(self, bone, pose):
        """World height (glTF Y) of a bone's origin in a pose."""
        i, point = self.index[bone], [0.0, 0.0, 0.0]
        while i is not None:
            node = self.nodes[i]
            name = node["name"]
            turn = pose.get((name, "rotation"), node.get("rotation", [0, 0, 0, 1]))
            move = pose.get((name, "translation"), node.get("translation", [0, 0, 0]))
            point = [p + m for p, m in zip(rotate(turn, point), move)]
            i = self.parent.get(i)
        return point[1]


def main():
    path, folder = sys.argv[1:]
    doc, blob = read(path)
    rig = Rig(doc)
    names = {a["name"] for a in doc["animations"]}
    if "Sprint" in names:
        raise SystemExit("clips already added")

    def load(clip):
        source, data = read(f"{folder}/{clip}.glb")
        return source, channels(source, data, source["animations"][0])

    source = load("jog")[0]
    source_hips = Rig(source).rest("pelvis")
    hips = rig.rest("Hips")
    scale = hips[2] / source_hips[2]

    def frames(clip):
        """A source clip as (times, [pose per key]) on our skeleton."""
        _, data = load(clip)
        times = data[("pelvis", "rotation")][0]
        poses = [{} for _ in times]
        for (bone, kind), (stamps, keys) in data.items():
            name = humanoid_name(bone)
            if kind != "rotation" and not (kind == "translation" and name == "Hips"):
                continue
            for i, pose in enumerate(poses):
                value = keys[min(i, len(keys) - 1)]
                if kind == "translation":
                    value = [h + (v - s) * scale for h, v, s in zip(hips, value, source_hips)]
                pose[(name, kind)] = value
        return times, poses

    def add(name, times, poses):
        def accessor(rows, kind):
            blob.extend(b"\0" * (-len(blob) % 4))
            flat = [x for row in rows for x in row]
            doc["bufferViews"].append({"buffer": 0, "byteOffset": len(blob),
                                       "byteLength": len(flat) * 4})
            blob.extend(struct.pack("<%df" % len(flat), *flat))
            acc = {"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126,
                   "count": len(rows), "type": kind}
            if kind == "SCALAR":
                acc["min"], acc["max"] = [min(flat)], [max(flat)]
            doc["accessors"].append(acc)
            return len(doc["accessors"]) - 1

        stamps = accessor([[t] for t in times], "SCALAR")
        clip = {"name": name, "channels": [], "samplers": []}
        for bone, kind in poses[0]:
            output = accessor([p[(bone, kind)] for p in poses],
                              "VEC4" if kind == "rotation" else "VEC3")
            clip["channels"].append({"sampler": len(clip["samplers"]), "target": {
                "node": rig.index[bone], "path": kind}})
            clip["samplers"].append({"input": stamps, "output": output,
                                     "interpolation": "LINEAR"})
        doc["animations"].append(clip)
        print(f"{name}: {times[-1]:.3f} s, {len(times)} keys")

    # Sprint: the library clip stops one frame short of its cycle, so close it.
    times, sprint = frames("sprint")
    add("Sprint", times + [times[-1] + 1 / FPS], sprint + [sprint[0]])

    # Stop: no library clip exists, so ease sprint -> low brace -> idle.
    idle = frames("idle-a")[1][0]
    brake = mix(idle, frames("crouch-idle")[1][0], CROUCH)
    keys = [sprint[0], brake, mix(brake, idle, 0.6), idle]
    feet = ("LeftFoot", "RightFoot", "LeftToes", "RightToes")
    floor = min(rig.height(f, idle) for f in feet)
    times, poses = [], []
    for i in range(round(STOP_KEYS[-1] * FPS) + 1):
        t = i / FPS
        k = max(n for n in range(len(STOP_KEYS) - 1) if STOP_KEYS[n] <= t + 1e-6)
        u = min(1.0, (t - STOP_KEYS[k]) / (STOP_KEYS[k + 1] - STOP_KEYS[k]))
        pose = mix(keys[k], keys[k + 1], u * u * (3 - 2 * u))
        # Keep the lower foot on the floor once braced (the sprint pose is airborne).
        drop = (min(rig.height(f, pose) for f in feet) - floor) * min(1.0, t / STOP_KEYS[1])
        x, y, z = pose[("Hips", "translation")]
        pose[("Hips", "translation")] = [x, y, z - drop]  # Root space: Z is up
        times.append(t)
        poses.append(pose)
    add("Stop", times, poses)

    # Turns: take the hips' yaw out so game code owns the facing (no root motion).
    for name, clip in (("Turn_Left_90", "turn-left-90"), ("Turn_Right_90", "turn-right-90")):
        times, poses = frames(clip)
        start = poses[0][("Hips", "rotation")]
        for pose in poses:
            turn = pose[("Hips", "rotation")]
            delta = mul(turn, conj(start))
            length = math.hypot(delta[2], delta[3])
            undo = [0.0, 0.0, -delta[2] / length, delta[3] / length]
            pose[("Hips", "rotation")] = mul(undo, turn)
            pose[("Hips", "translation")] = rotate(undo, pose[("Hips", "translation")])
        add(name, [t * TURN_SECONDS / times[-1] for t in times], poses)

    write(path, doc, blob)


main()
