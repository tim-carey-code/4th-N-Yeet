"""Build one or more move clips (batch 2, issue #497; batch 1, issue #517; tackles, issue #634; batch 3, issue #630; QB pack, issue #704; blocking, PR 717).

    python tools/blender/moves/build.py base_player.glb out_dir [--render] [--clips a,b] [--strict]
    blender --background --python tools/blender/moves/build.py -- base_player.glb out_dir ...
    ... --sheet   (also write out_dir/sheets/<clip>.png, see sheet.py)
    ... --combo qb_throw_on_run:qb_pocket_move   (preview an upper-body clip over a leg set)

A spec with layer="upper" (or "lower") keys only that layer's bones, so it is
its own action the way the game layers it (issue #719 item 5).

Every clip is run through motion_qa (foot slide, pops, joint limits, two-hand
holds; thresholds in data/players/motion_qa_tuning.tres) and its problems are
printed and kept in the summary. --strict exits with an error if any clip has
one, so a broken clip is caught before it is exported to the game.
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import keyrig, picks, sheet, clips, clips_batch1, clips_batch3, clips_blocking, clips_celebrate, clips_contact, clips_qb, clips_snap, clips_style, clips_tackles, motion_qa, preview
import clips_snap_air  # batch 4
import clips_carrier_run  # batch 7
import clips_carrier_moves  # batch 8
import clips_tackling  # batch 9
import clips_ball_plays  # batch 10
import clips_wall_react  # batch 11
import clips_style2  # batch 12
import clips_dead_ball  # batch 13
import clips_haymaker  # batch 14
import body_fixes  # the bulky body (#793)

clips.CLIPS.update(clips_batch1.CLIPS)
clips.CLIPS.update(clips_tackles.CLIPS)
clips.CLIPS.update(clips_batch3.CLIPS)
clips.CLIPS.update(clips_qb.CLIPS)  # replaces the batch 2 qb_dropback
clips.CLIPS.update(clips_blocking.CLIPS)
clips.CLIPS.update(clips_snap.CLIPS)
clips.CLIPS.update(clips_celebrate.CLIPS)
clips.CLIPS.update(clips_contact.CLIPS)
clips.CLIPS.update(clips_style.CLIPS)
clips.CLIPS.update(clips_snap_air.CLIPS)
clips.CLIPS.update(clips_carrier_run.CLIPS)
clips.CLIPS.update(clips_carrier_moves.CLIPS)
clips.CLIPS.update(clips_tackling.CLIPS)
clips.CLIPS.update(clips_ball_plays.CLIPS)
clips.CLIPS.update(clips_wall_react.CLIPS)
clips.CLIPS.update(clips_style2.CLIPS)
clips.CLIPS.update(clips_dead_ball.CLIPS)
clips.CLIPS.update(clips_haymaker.CLIPS)

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
base, out = argv[0], argv[1]
do_render = "--render" in argv
strict = "--strict" in argv
tuning = motion_qa.load_tuning()
feel = picks.load_picks()
failed = []
names = list(clips.CLIPS)
if "--clips" in argv:
    names = argv[argv.index("--clips") + 1].split(",")
# --combo upper:legs[,upper:legs] (#719 item 5) builds preview files
# combo_<upper>__<legs>.glb: the upper clip's upper layer over the legs clip's
# lower layer. They are for looking at combinations, not for the game.
combos = {}
if "--combo" in argv:
    for pair in argv[argv.index("--combo") + 1].split(","):
        upper, under = pair.split(":")
        combos["combo_%s__%s" % (upper, under)] = under
        clips.CLIPS["combo_%s__%s" % (upper, under)] = clips.CLIPS[upper]
    names = list(combos) if "--clips" not in argv else names + list(combos)
os.makedirs(out, exist_ok=True)
summary = {}
for name in names:
    spec = picks.apply_pick(name, clips.CLIPS[name](), feel)  # Tim and Nick's feel pick, if any (#719 item 8)
    spec = body_fixes.apply(name, spec)
    body_fixes.configure(name, keyrig)
    arm = keyrig.load_base(base)
    rig = keyrig.Rig(arm)
    legs = None
    if name in combos:  # preview only: an upper-body clip over a leg set
        under = clips.CLIPS[combos[name]]()
        legs = (under["keys"], under["duration"], under["loop"])
    act, frames = keyrig.bake(rig, spec["action"], spec["keys"], spec["duration"], spec["loop"],
                              layer=None if legs else spec.get("layer"), legs=legs,
                              mirror=spec.get("mirror", False), fix=spec.get("fix"))
    # A clip with a ball_holds window gets the carry arm swung out of the ball's way
    # wherever the ball seated on the palm would sink into the body (#760).
    hold = tuning.get("ball_holds", {}).get(name)
    if hold and name not in combos:
        import cleanup
        cleanup.ball_clear(arm, frames, hold)
    keyrig.strip_other_actions(act)
    # lowest point of the feet over the clip (sinking check)
    low = 9.0
    for f in range(frames + 1):
        bpy.context.scene.frame_set(f)
        for b in ("LeftToes", "RightToes", "LeftFoot", "RightFoot", "ball_leaf_l", "ball_leaf_r"):
            low = min(low, (arm.matrix_world @ arm.pose.bones[b].head).z)
    problems = [] if name in combos else motion_qa.check(arm, name, frames, spec["loop"], keyrig.FPS, tuning)
    for p in problems:
        print("QA", name, p)
    if problems:
        failed.append(name)
    if not (strict and problems):
        keyrig.export(arm, os.path.join(out, name + ".glb"))
    summary[name] = dict(action=spec["action"], frames=frames, seconds=round(frames / keyrig.FPS, 3),
                         loop=spec["loop"], marks=spec["marks"], lowest_joint_z=round(low, 3),
                         qa=problems)
    if "--sheet" in argv:  # one frame sheet per clip for the critique loop (#719 item 2)
        os.makedirs(os.path.join(out, "sheets"), exist_ok=True)
        cols = sheet.render_sheet(arm, spec, frames, os.path.join(out, "sheets", name + ".png"))
        print("SHEET", name, cols)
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
