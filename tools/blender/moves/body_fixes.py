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
    "head_fake_left": dict(plant=True),
    "head_fake_right": dict(plant=True),
    "recover_scoop": dict(plant=True),
    "plant_cut_right": dict(soften=SOFTEN),
    # the two-hand hold ends a frame sooner: with the wide shoulders its last frame pops
    "qb_throw_on_run": dict(soften=33.0, keep=(0, 2)),
    "qb_throw_plant": dict(soften=33.0, keep=(0, 2)),
    "get_up": dict(plant=True),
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
}


def apply(name, spec):
    """Merge the body's fix for this clip into the spec's own `fix`."""
    extra = BODY_FIXES.get(name)
    if not extra:
        return spec
    fix = dict(spec.get("fix") or {})
    for key, value in extra.items():
        fix[key] = min(value, fix[key]) if key == "soften" and key in fix else value
    return dict(spec, fix=fix)
