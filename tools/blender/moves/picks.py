"""Contact-sheet picks (issue #719 item 8): the same clip at a few strengths
of motion, side by side, so Tim and Nick can pick the feel.

Each option scales how far every pose key moves away from the clip's own
middle (option C, x1.0, is the clip as built). A planted foot stays on the
turf: foot heights scale from the clip's lowest foot, not its middle. Arc
offsets scale too. Direction keys (knee and elbow poles, hand aim) don't.

    blender --background --python tools/blender/moves/picks.py -- \\
        assets/characters/base_player.glb out_dir --clips juke_left,spin_move [--view q34]

writes out_dir/picks_<clip>.png: one row per option (A to E), one column per
key frame (frame 0, the marks, the last frame), each tile stamped with its
option, frame and mark. The first tile of each row also says what the
motion QA (#722) finds wrong with that option beyond the clip's known issues,
so a pick that would slide a planted foot or pop a joint shows it.

A pick is one number in tools/blender/moves/feel_picks.json ({"juke_left":
1.2}). build.py applies it to that clip, so the pick survives every rebuild.
Feel picks are a CEO call (AGENTS.md "Who decides").
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
FEEL_PICKS = os.path.join(HERE, "feel_picks.json")

# Strengths shown on a contact sheet, as (letter, scale). C is as built.
OPTIONS = (("A", 0.6), ("B", 0.8), ("C", 1.0), ("D", 1.2), ("E", 1.4))

# Keys that are directions, switches or counts, not amounts of motion.
FIXED = ("_knee", "_elbow", "_hand_dir", "_hand_aim", "_toes_free")
FOOT_POS = ("l_foot", "r_foot")
# motion_qa problem wording -> the check it comes from.
QA_WORDS = (("slides", "foot slide"), ("pops", "pop"), ("jumps", "loop seam"),
            ("bends", "knee limit"), ("folds", "elbow limit"), ("apart", "hands off ball"))


def _num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _vec(v):
    return isinstance(v, tuple) and v and all(_num(x) for x in v)


def _refs(keys):
    """Per pose key: the value the motion is scaled about (its mean over the
    keys; for a foot, its lowest height, so a planted foot stays down)."""
    seen = {}
    for key in keys:
        for name, v in key[1].items():
            if name.endswith(FIXED) or not (_num(v) or _vec(v)):
                continue
            seen.setdefault(name, []).append(v)
    refs = {}
    for name, vals in seen.items():
        if _num(vals[0]):
            refs[name] = sum(vals) / len(vals)
            continue
        n = len(vals[0])
        if any(len(v) != n for v in vals):
            continue
        mean = tuple(sum(v[i] for v in vals) / len(vals) for i in range(n))
        if name in FOOT_POS and n == 3:
            mean = mean[:2] + (min(v[2] for v in vals),)
        refs[name] = mean
    return refs


def exaggerate(spec, k):
    """The clip with every pose key's motion scaled by k about its reference
    (see _refs). k = 1 returns the spec as it is."""
    if k == 1:
        return spec
    refs = _refs(spec["keys"])

    def scale(name, v):
        ref = refs.get(name)
        if ref is None:
            return v
        if _num(v):
            out = ref + (v - ref) * k
            return min(max(out, 0.0), 2.0) if name.endswith("_fingers") else out
        return tuple(r + (x - r) * k for x, r in zip(v, ref))

    keys = []
    for key in spec["keys"]:
        pose = {name: scale(name, v) for name, v in key[1].items()}
        rest = list(key[2:])
        if len(rest) > 1 and isinstance(rest[1], dict) and "arc" in rest[1]:
            opts = dict(rest[1])
            opts["arc"] = {n: tuple(x * k for x in off) for n, off in opts["arc"].items()}
            rest[1] = opts
        keys.append((key[0], pose) + tuple(rest))
    return dict(spec, keys=keys)


def load_picks(path=FEEL_PICKS):
    if not os.path.exists(path):
        return {}
    return {name: float(k) for name, k in json.load(open(path)).items() if not name.startswith("_")}


def apply_pick(name, spec, picks=None):
    """The spec at the strength picked for it in feel_picks.json, if any."""
    k = (load_picks() if picks is None else picks).get(name)
    return spec if k is None else exaggerate(spec, k)


def render_picks(base, name, path, view="q34", options=OPTIONS, res=260):
    """Builds every option of clip `name` from `base` and writes the sheet."""
    import bpy
    import numpy as np
    import clips
    import keyrig
    import motion_qa
    import preview
    import sheet

    rows = []
    cols = None
    qa_tuning = motion_qa.load_tuning()
    qa = {}
    tmp = os.path.join(os.path.dirname(os.path.abspath(path)), "_picks_tmp")
    os.makedirs(tmp, exist_ok=True)
    for letter, k in options:
        spec = exaggerate(clips.CLIPS[name](), k)
        arm = keyrig.load_base(base)
        rig = keyrig.Rig(arm)
        act, frames = keyrig.bake(rig, spec["action"], spec["keys"], spec["duration"], spec["loop"],
                                  layer=spec.get("layer"), mirror=spec.get("mirror", False))
        keyrig.strip_other_actions(act)
        # The clip's own known issues are skipped, so this is what the option
        # breaks that the built clip doesn't.
        problems = motion_qa.check(arm, name, frames, spec["loop"], keyrig.FPS, qa_tuning)
        qa[letter] = sorted({kind for p in problems for word, kind in QA_WORDS if " %s " % word in " %s " % p})
        cam = preview.setup(res=res)
        preview.place(cam, view)
        cols, marks = sheet.pick_frames(spec, frames)
        tiles = []
        for f in cols:
            bpy.context.scene.frame_set(f)
            label = "%s x%.1f%s  f%02d  %s" % (letter, k, " (as built)" if k == 1 else "", f,
                                              " / ".join(marks.get(f, [])))
            if f == cols[0]:
                label += "  QA: " + (", ".join(qa[letter]) or "ok")
            sheet._stamp(True, label)
            p = os.path.join(tmp, "%s_%03d.png" % (letter, f))
            bpy.context.scene.render.filepath = p
            bpy.ops.render.render(write_still=True)
            tiles.append(sheet._pixels(p))
            os.remove(p)
        sheet._stamp(False)
        rows.append(np.concatenate(tiles, axis=1))
    os.rmdir(tmp)
    grid = np.concatenate(rows[::-1], axis=0)  # Blender images are bottom-up
    h, w = grid.shape[:2]
    img = bpy.data.images.new("picks", w, h, alpha=True)
    img.pixels.foreach_set(grid.ravel())
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()
    return cols, qa


if __name__ == "__main__":
    sys.path.insert(0, HERE)
    import clips, clips_batch1, clips_batch3, clips_blocking, clips_qb, clips_tackles
    for m in (clips_batch1, clips_tackles, clips_batch3, clips_qb, clips_blocking):
        clips.CLIPS.update(m.CLIPS)
    argv = sys.argv[sys.argv.index("--") + 1:]
    base, out = argv[0], argv[1]
    names = argv[argv.index("--clips") + 1].split(",")
    view = argv[argv.index("--view") + 1] if "--view" in argv else "q34"
    os.makedirs(out, exist_ok=True)
    for name in names:
        cols, qa = render_picks(base, name, os.path.join(out, "picks_%s.png" % name), view)
        print("PICKS", name, cols, json.dumps(qa))
