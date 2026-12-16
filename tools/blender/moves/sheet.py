"""Frame sheets for the render-and-critique loop (issue #719 item 2).

One PNG per clip: a row per camera view, a column per chosen frame, each
frame stamped with its number and any mark on it. Look at the sheet, write
down what is wrong against docs/tools/clip-critique.md, fix the keys, build
again, compare sheets. Judge from sheets of every key moment, not from a
final demo GIF.

Headless (any clip, or all):
    blender --background --python tools/blender/moves/build.py -- \\
        assets/characters/base_player.glb out_dir --clips juke_left --sheet

In Tim's live Blender through the Blender MCP (never keyrig.load_base there:
it factory-resets the session), run in the MCP's Python:
    import sys; sys.path.insert(0, "<repo>/tools/blender/moves")
    import sheet; sheet.live("juke_left", "/tmp/juke_left_sheet.png")
then open the PNG with the MCP's look tool or the file reader. live() bakes in
its own scene ("Sheet_<clip>") and leaves the user's scenes alone.
"""
import os

import bpy
import numpy as np

import keyrig
import preview

MAX_COLUMNS = 10
MIN_COLUMNS = 6


def pick_frames(spec, frames):
    """Frame 0, every mark, the last frame, and evenly spaced frames between
    until there are MIN_COLUMNS (at most MAX_COLUMNS, marks first)."""
    marks = {}
    for name, f in spec.get("marks", {}).items():
        if 0 <= f <= frames:
            marks.setdefault(f, []).append(name)
    picked = sorted({0, frames} | set(marks))
    n = 2
    while len(picked) < min(MIN_COLUMNS, frames + 1):
        n += 1
        picked = sorted(set(picked) | {round(i * frames / (n - 1)) for i in range(n)})
    if len(picked) > MAX_COLUMNS:  # keep the ends and the marks, drop fillers
        keep = sorted({0, frames} | set(marks))[:MAX_COLUMNS]
        picked = keep
    return picked, marks


def _stamp(on, text=""):
    r = bpy.context.scene.render
    r.use_stamp = on
    if not on:
        return
    for attr in dir(r):
        if attr.startswith("use_stamp_") and attr not in ("use_stamp_note", "use_stamp_labels"):
            try:
                setattr(r, attr, False)
            except (AttributeError, TypeError):
                pass
    r.use_stamp_note = True
    r.stamp_note_text = text
    r.stamp_font_size = 14
    r.stamp_foreground = (1, 1, 1, 1)
    r.stamp_background = (0, 0, 0, 0.75)


def _pixels(path):
    img = bpy.data.images.load(path, check_existing=False)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    bpy.data.images.remove(img)
    return px.reshape(h, w, 4)


def render_sheet(arm, spec, frames, path, views=("side", "q34", "front"), res=300):
    """Renders the armature's active action into one sheet at `path`. `frames`
    is the clip's last frame. Returns the frame numbers in the columns."""
    cam = bpy.context.scene.camera or preview.setup(res=res)
    bpy.context.scene.render.resolution_x = bpy.context.scene.render.resolution_y = res
    cols, marks = pick_frames(spec, frames)
    tmp = os.path.join(os.path.dirname(os.path.abspath(path)), "_sheet_tmp")
    os.makedirs(tmp, exist_ok=True)
    rows = []
    try:
        for view in views:
            preview.place(cam, view)
            tiles = []
            for f in cols:
                bpy.context.scene.frame_set(f)
                label = "%s  f%02d  %s" % (view, f, " / ".join(marks.get(f, [])))
                _stamp(True, label)
                p = os.path.join(tmp, "%s_%03d.png" % (view, f))
                bpy.context.scene.render.filepath = p
                bpy.ops.render.render(write_still=True)
                tiles.append(_pixels(p))
                os.remove(p)
            rows.append(np.concatenate(tiles, axis=1))
    finally:
        _stamp(False)
        if os.path.isdir(tmp) and not os.listdir(tmp):
            os.rmdir(tmp)
    grid = np.concatenate(rows[::-1], axis=0)  # Blender images are bottom-up
    h, w = grid.shape[:2]
    out = bpy.data.images.new("sheet", w, h, alpha=True)
    out.pixels.foreach_set(grid.ravel())
    out.filepath_raw = path
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    return cols


def live(clip_name, path, base=None, views=("side", "q34", "front"), res=300):
    """Builds `clip_name` in its own scene of the running Blender and writes
    its sheet to `path`. For Tim's live session over the Blender MCP: no
    factory reset, no export, the user's scenes and actions untouched. The
    sheet scene stays so the clip can be scrubbed; run it again to rebuild."""
    base = base or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..",
                                "assets", "characters", "base_player.glb")
    win = bpy.context.window
    user_scene = win.scene
    try:
        return _live(win, clip_name, path, base, views, res)
    finally:
        win.scene = user_scene  # back to the scene the user was in


def _live(win, clip_name, path, base, views, res):
    import clips, clips_batch1, clips_batch3, clips_blocking, clips_celebrate, clips_contact, clips_qb, clips_snap, clips_style, clips_tackles
    for m in (clips_batch1, clips_tackles, clips_batch3, clips_qb, clips_blocking, clips_snap, clips_celebrate, clips_contact, clips_style):
        clips.CLIPS.update(m.CLIPS)
    import clips_snap_air  # batch 4
    clips.CLIPS.update(clips_snap_air.CLIPS)
    import clips_carrier_run  # batch 7
    clips.CLIPS.update(clips_carrier_run.CLIPS)
    import clips_carrier_moves  # batch 8
    clips.CLIPS.update(clips_carrier_moves.CLIPS)
    import clips_tackling  # batch 9
    clips.CLIPS.update(clips_tackling.CLIPS)
    import clips_ball_plays  # batch 10
    clips.CLIPS.update(clips_ball_plays.CLIPS)
    import clips_wall_react  # batch 11
    clips.CLIPS.update(clips_wall_react.CLIPS)
    import clips_style2  # batch 12
    clips.CLIPS.update(clips_style2.CLIPS)
    import clips_dead_ball  # batch 13
    clips.CLIPS.update(clips_dead_ball.CLIPS)
    import clips_haymaker  # batch 14
    clips.CLIPS.update(clips_haymaker.CLIPS)
    name = "Sheet_" + clip_name
    old = bpy.data.scenes.get(name)
    if old is not None:
        for ob in list(old.objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.scenes.remove(old)
        for act in list(bpy.data.actions):  # the last run's sheet action
            if act.name.startswith("Sheet_") and act.users == 0:
                bpy.data.actions.remove(act)
    scene = bpy.data.scenes.new(name)
    win.scene = scene
    if bpy.context.scene != scene:
        raise RuntimeError("could not switch to the sheet scene")
    before = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=os.path.normpath(base))
    arm = next(o for o in scene.objects if o.type == "ARMATURE")
    for ob in list(scene.objects):  # the importer's stray helpers
        if ob.name.startswith("Icosphere"):
            bpy.data.objects.remove(ob, do_unlink=True)
    imported = [a for a in bpy.data.actions if a not in before]
    idle = next((a for a in imported if a.name.startswith("Idle_A")), None)
    # Rig reads the action named Idle_A: lend that name to this import's copy
    # while it builds, so it never reads another scene's armature's action.
    other = bpy.data.actions.get("Idle_A")
    if idle is not None and other is not None and other is not idle:
        other.name = "Idle_A__sheet_keep"
        idle.name = "Idle_A"
    try:
        rig = keyrig.Rig(arm)
    finally:
        if idle is not None and other is not None and other is not idle:
            idle.name = "Idle_A__sheet"
            other.name = "Idle_A"
    if arm.animation_data:
        for track in list(arm.animation_data.nla_tracks):
            arm.animation_data.nla_tracks.remove(track)
    import body_fixes, picks  # the same spec build.py bakes (#793)
    spec = body_fixes.apply(clip_name, picks.apply_pick(clip_name, clips.CLIPS[clip_name](), picks.load_picks()))
    body_fixes.configure(clip_name, keyrig)
    act, frames = keyrig.bake(rig, "Sheet_" + spec["action"], spec["keys"], spec["duration"], spec["loop"],
                              fix=spec.get("fix"))
    if getattr(act, "slots", None) and len(act.slots):
        arm.animation_data.action_slot = act.slots[0]
    for a in imported:  # the base file's clips: only the sheet's own action stays
        if a.users == 0:
            bpy.data.actions.remove(a)
    scene.camera = preview.setup(res=res)
    return render_sheet(arm, spec, frames, path, views, res)
