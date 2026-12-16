"""Per-clip clean-up asked for by the big, bulky body (issue #793).

The bulky rig's arms are longer and its shoulders wider than the slim body the
clips were keyed on, so a few fast arm moves land a degree or two past the motion
QA pop limit (35 degrees) on one frame. The cleanup passes in cleanup.py take that
frame out without redrawing the clip: the same `fix=dict(soften=...)` a clip spec
can ask for. They are listed here, by clip, so the spec stays the source of truth
and a new body can start from an empty table.
"""

SOFTEN = 30  # degrees, under the pop limit in data/players/motion_qa_tuning.tres

BODY_FIXES = {
    "style_hurdle": dict(soften=SOFTEN, plant=True),
    # keep the planted foot pinned on the bulky legs (and the import optimizer is off for these, see their .import)
    "celebrate_shimmy": dict(plant=True),
    "head_fake_left": dict(plant=True, soften=SOFTEN),
    "head_fake_right": dict(plant=True, soften=SOFTEN),
    "recover_scoop": dict(plant=True),
    "plant_cut_right": dict(soften=SOFTEN),
    # the two-hand hold ends a frame sooner: with the wide shoulders its last frame pops
    "qb_throw_on_run": dict(soften=33.0, keep=(0, 2)),
    "qb_throw_plant": dict(soften=33.0, keep=(0, 2)),
    "get_up": dict(plant=True),
    "qb_dropback": dict(plant=True),
    "celebrate_spike": dict(soften=SOFTEN),
    "celebrate_backflip": dict(soften=SOFTEN),
    "taunt_chest_thump": dict(soften=SOFTEN),
    "carrier_dive": dict(soften=SOFTEN),
    "strip_swipe": dict(soften=SOFTEN),
    "big_hit_react": dict(soften=SOFTEN),
    "hurdled_fall": dict(soften=SOFTEN),
    "get_up_prone": dict(soften=SOFTEN, plant=True),
    "shed_swim": dict(soften=SOFTEN),
    "shed_rip": dict(soften=SOFTEN),
    "fumble_jarred": dict(soften=SOFTEN),
    "land_run": dict(soften=SOFTEN),
    "whistle_tired": dict(soften=SOFTEN),
    # where the arm clearance (keyrig.TORSO_CLEAR) turns on or off inside one frame
    "juke_right": dict(soften=SOFTEN),
    "qb_pitch_lateral": dict(soften=SOFTEN),
    "stance_start_two_point": dict(soften=SOFTEN),
    "taunt_ball_spin": dict(soften=SOFTEN),
    "qb_throw_behind_back": dict(soften=SOFTEN),
    "qb_throw_through_legs": dict(soften=SOFTEN),
    # the second bulky body (titan2): its shorter, thicker arms land these a few degrees past the limit
    "wall_kick_off": dict(soften=SOFTEN),
    "celebrate_arcade_pose": dict(soften=SOFTEN),
    "style_run_through_legs": dict(soften=SOFTEN),
    "center_snap": dict(soften=SOFTEN),
    "swat_leap": dict(soften=SOFTEN),
    "catch_hands": dict(soften=SOFTEN, keep=(0, 1)),
    "qb_throw_bullet": dict(soften=SOFTEN),
    "style_stiff_arm": dict(soften=SOFTEN),
}


# Clips that keep the arms where they were keyed: keyrig.TORSO_CLEAR would flip the elbow
# across the chest inside one frame (a 61 degree hand pop in the QB pitch).
NO_ARM_CLEARANCE = ("qb_pitch_lateral", "style_hurdle")


# The two-hand holds keep their keyed hand gap: the ball is as wide as ever.
NO_HAND_RETARGET = ("catch_hands", "qb_dropback", "qb_throw_bullet", "qb_throw_lob", "qb_throw_on_run",
                    "qb_throw_plant", "qb_pocket_shuffle_right", "qb_pocket_shuffle_left", "qb_pocket_move",
                    "qb_pocket_set", "qb_drop_set", "qb_catch_snap",
                    # a one-frame arm pop and an elbow fold the retargeted hands cause
                    "celebrate_arcade_pose", "whistle_tired")


def configure(name, keyrig):
    """Sets the body's retarget and torso clearance (see keyrig) for baking `name`; a clip in
    NO_ARM_CLEARANCE keeps its poses as keyed."""
    off = name in NO_ARM_CLEARANCE
    keyrig.RETARGET = None if off else dict(keyrig.DEFAULT_RETARGET, hands=name not in NO_HAND_RETARGET)
    keyrig.TORSO_CLEAR = None if off else keyrig.DEFAULT_TORSO_CLEAR


def apply(name, spec):
    """Merge the body's fix for this clip into the spec's own `fix`."""
    extra = BODY_FIXES.get(name)
    if not extra:
        return spec
    fix = dict(spec.get("fix") or {})
    for key, value in extra.items():
        fix[key] = min(value, fix[key]) if key == "soften" and key in fix else value
    return dict(spec, fix=fix)
