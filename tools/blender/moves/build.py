"""Build one or more move clips (batch 2, issue #497; batch 1, issue #517; tackles, issue #634; batch 3, issue #630; QB pack, issue #704; blocking, PR 717).

    python tools/blender/moves/build.py base_player.glb out_dir [--render] [--clips a,b] [--strict]
    blender --background --python tools/blender/moves/build.py -- base_player.glb out_dir ...

Every clip is run through motion_qa (foot slide, pops, joint limits, two-hand
holds; thresholds in data/players/motion_qa_tuning.tres) and its problems are
printed and kept in the summary. --strict exits with an error if any clip has
one, so a broken clip is caught before it is exported to the game.
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import keyrig, clips, clips_batch1, clips_batch3, clips_blocking, clips_qb, clips_tackles, motion_qa, preview

clips.CLIPS.update(clips_batch1.CLIPS)
clips.CLIPS.update(clips_tackles.CLIPS)
clips.CLIPS.update(clips_batch3.CLIPS)
clips.CLIPS.update(clips_qb.CLIPS)  # replaces the batch 2 qb_dropback
clips.CLIPS.update(clips_blocking.CLIPS)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
base, out = argv[0], argv[1]
do_render = "--render" in argv
strict = "--strict" in argv
tuning = motion_qa.load_tuning()
failed = []
names = list(clips.CLIPS)
if "--clips" in argv:
    names = argv[argv.index("--clips") + 1].split(",")
os.makedirs(out, exist_ok=True)
summary = {}
for name in names:
    spec = clips.CLIPS[name]()
    arm = keyrig.load_base(base)
    rig = keyrig.Rig(arm)
    act, frames = keyrig.bake(rig, spec["action"], spec["keys"], spec["duration"], spec["loop"])
    keyrig.strip_other_actions(act)
    # lowest point of the feet over the clip (sinking check)
    low = 9.0
    for f in range(frames + 1):
        bpy.context.scene.frame_set(f)
        for b in ("LeftToes", "RightToes", "LeftFoot", "RightFoot", "ball_leaf_l", "ball_leaf_r"):
            low = min(low, (arm.matrix_world @ arm.pose.bones[b].head).z)
    problems = motion_qa.check(arm, name, frames, spec["loop"], keyrig.FPS, tuning)
    for p in problems:
        print("QA", name, p)
    if problems:
        failed.append(name)
    if not (strict and problems):
        keyrig.export(arm, os.path.join(out, name + ".glb"))
    summary[name] = dict(action=spec["action"], frames=frames, seconds=round(frames / keyrig.FPS, 3),
                         loop=spec["loop"], marks=spec["marks"], lowest_joint_z=round(low, 3),
                         qa=problems)
    if do_render:
        cam = preview.setup()
        preview.render_frames(cam, os.path.join(out, "frames", name), list(range(frames + 1)),
                               views=tuple(argv[argv.index("--views") + 1].split(",")) if "--views" in argv else ("side", "q34", "front"))
    print("BUILT", name, json.dumps(summary[name]))
json.dump(summary, open(os.path.join(out, "summary_%s.json" % "_".join(names) if len(names) < 3 else os.path.join(out, "summary.json")), "w"), indent=1)
if failed:
    print("QA FAILED:", ", ".join(failed))
    if strict:
        sys.exit(1)
