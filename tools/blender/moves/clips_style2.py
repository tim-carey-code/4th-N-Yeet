"""Style round 2 and offensive/defensive celebrations (issue #757, batch 12).

Conventions: forward -Y, left +X, up +Z, 30 fps, in place (hips stay over the
origin). Style carrier clips keep the ball tucked or held in the right hand
and are mirrored at runtime by ball hand for left-handed carriers.

All lengths come from game data via tuning.py, never copied numbers.
"""
import math

import clips_carrier_run
import clips_contact
import clips_qb
import tuning

from clips import ANKLE, body, body_dir, carry, heel, run_pose, yaw_pt

FPS = clips_qb.FPS

CARRIER_MOVE = "data/players/carrier_move_tuning.tres"
VISUAL_TUNING = "data/players/player_visual_tuning.tres"
FLAIR = "data/players/flair_tuning.tres"

SPIN_S = tuning.value(CARRIER_MOVE, "spin_duration_s")
DIVE_S = tuning.value(CARRIER_MOVE, "dive_duration_s")
DIVE_SLIDE_S = tuning.value(VISUAL_TUNING, "dive_slide_s")
TRUCK_S = tuning.value(CARRIER_MOVE, "truck_duration_s")
CELEBRATE_S = tuning.value(FLAIR, "celebration_s")


def _tuck_carrier_arms(p, free_pos, free_elbow, tuck_offset=(0.0, 0.0, 0.0)):
    """Right arm keeps the forearm ball tuck; left arm takes `free_pos`."""
    tuck = tuple(a + b for a, b in zip(clips_qb.TUCK_R, tuck_offset))
    clips_qb.hands(
        p,
        tuck,
        clips_carrier_run.CARRY_R_ELBOW,
        clips_qb.TUCK_R_AIM,
        free_pos,
        free_elbow,
    )
    p["r_fingers"] = clips_qb.TUCK_FINGERS
    p["l_fingers"] = 0.8


def _stand_base():
    """Balanced athletic stand used as the start/end anchor for celebrations."""
    p = {
        "hips": (0.0, 0.02, 0.90),
        "hips_rot": (2.0, 0.0, 0.0),
        "spine": (0.0, 0.0, 0.0),
        "chest": (2.0, 0.0, 0.0),
        "upper": (0.0, 0.0, 0.0),
        "l_foot": (0.14, 0.0, ANKLE),
        "r_foot": (-0.14, 0.03, ANKLE),
        "l_foot_rot": (0.0, 4.0),
        "r_foot_rot": (0.0, -4.0),
        "l_knee": (0.2, -1.0, 0.0),
        "r_knee": (-0.2, -1.0, 0.0),
    }
    clips_qb.eyes(p, 0.0, 0.0)
    return carry(p, free=(0.25, -0.04, 0.96), free_elbow=(0.7, 0.2, -0.4))


def _plant_stand(p, l_ball=(0.14, 0.0), r_ball=(-0.14, 0.03), l_pitch=0.0, r_pitch=0.0, l_yaw=4.0, r_yaw=-4.0):
    l_pos, l_rot = clips_qb.on_ball(l_ball, l_yaw, l_pitch)
    r_pos, r_rot = clips_qb.on_ball(r_ball, r_yaw, r_pitch)
    p["l_foot"] = l_pos
    p["l_foot_rot"] = l_rot
    p["r_foot"] = r_pos
    p["r_foot_rot"] = r_rot


# ---------------------------------------------------------------- style_spin
def style_spin():
    """High-flair tornado 360 spin: deeper coil, wide off-arm flare for balance,
    and explosive snap out facing upfield."""
    frames = max(1, int(round(SPIN_S * FPS)))
    keys = []
    for f in range(frames + 1):
        u = f / frames
        t = u * SPIN_S
        yaw = 360.0 * (u * u * (3.0 - 2.0 * u))
        coil = math.sin(math.pi * u)
        hips_z = 0.87 - 0.13 * coil
        lean = 14.0 + 10.0 * coil
        r_lift = 0.22 * math.sin(math.pi * min(1.0, u / 0.85))
        p = {
            "hips": (0.0, 0.0, hips_z),
            "hips_rot": (lean, -6.0 * coil, yaw),
            "spine": (4.0 * coil, 0.0, 8.0 * coil),
            "chest": (6.0 * coil, 0.0, 12.0 * coil),
            "upper": (2.0 * coil, 0.0, 8.0 * coil),
            "l_foot": yaw_pt(yaw * 0.12, (0.09, -0.05, ANKLE)),
            "l_foot_rot": (0.0, yaw),
            "l_knee": body_dir({"hips_rot": (0, 0, yaw)}, (0.2, -1.0, 0.0)),
            "r_foot": yaw_pt(yaw, (-0.28, 0.04, ANKLE + r_lift)),
            "r_foot_rot": (-22.0 if r_lift > 0.03 else 0.0, yaw),
            "r_knee": body_dir({"hips_rot": (0, 0, yaw)}, (-0.3, -1.0, 0.0)),
        }
        if r_lift > 0.03:
            p["r_toes_free"] = 1
        clips_qb.eyes(p, 0.0, -6.0 * coil)
        # Ball stays tucked high in the right arm; left arm flares wide for flair.
        flare_local = (0.42 + 0.14 * coil, -0.10, 1.18 + 0.16 * coil)
        p["l_hand"] = body(p, flare_local)
        p["l_elbow"] = body_dir(p, (0.9, 0.3, 0.2))
        p["r_hand"] = body(p, (-0.22, -0.14, 1.06 + 0.06 * coil))
        p["r_elbow"] = body_dir(p, (-0.7, 0.5, -0.2))
        p["r_fingers"] = clips_qb.TUCK_FINGERS
        p["l_fingers"] = 0.0
        keys.append((t, p, "linear"))
    return dict(
        action="StyleSpin",
        duration=SPIN_S,
        loop=False,
        keys=keys,
        marks={"coil": 2, "halfway": frames // 2, "snap out": frames - 2},
        fix=dict(soften=25.0, plant=True),
    )


# ---------------------------------------------------------------- style_dive
def style_dive():
    """Superman extension dive: launches off the left foot, stretches flat with
    the ball arm extended high forward and the off-arm swept back like a wing,
    then lands prone and slides with the ball clear of the turf."""
    T1, S = DIVE_S, DIVE_SLIDE_S
    total = T1 + S

    start = run_pose(lead="r", hips_z=0.88, lean=14)
    _tuck_carrier_arms(start, (0.24, -0.30, 1.04), (0.8, 0.3, -0.3))
    start["l_toes_free"] = 1
    start["r_toes_free"] = 1

    launch = {
        "hips": (0.0, -0.02, 0.85),
        "hips_rot": (28.0, 0.0, 0.0),
        "chest": (4.0, 0.0, 0.0),
        "head": (-18.0, 0.0, 0.0),
        "l_foot": (0.12, 0.24, 0.14),
        "l_foot_rot": (-28.0, 0.0),
        "l_knee": (0.1, -1.0, 0.0),
        "r_foot": (-0.14, -0.10, 0.28),
        "r_foot_rot": (-10.0, 0.0),
        "r_knee": (-0.2, -1.0, 0.5),
        "l_toes_free": 1,
        "r_toes_free": 1,
    }
    _tuck_carrier_arms(launch, (0.28, -0.14, 1.04), (0.8, 0.4, -0.1))

    def flight(hips_z, pitch, z_feet, reach_z, l_wing, r_local_y=-0.14):
        p = {
            "hips": (0.0, 0.05, hips_z),
            "hips_rot": (pitch, -2.0, 0.0),
            "spine": (-3.0, 0.0, 0.0),
            "chest": (-5.0, 0.0, 0.0),
            "upper": (-4.0, 0.0, 0.0),
            "neck": (-18.0, 0.0, 0.0),
            "head": (-24.0, 0.0, 0.0),
            "l_foot": (0.14, 0.72, z_feet),
            "r_foot": (-0.14, 0.66, z_feet + 0.04),
            "l_foot_rot": (-72.0, 4.0),
            "r_foot_rot": (-76.0, -4.0),
            "l_toes_free": 1,
            "r_toes_free": 1,
            "l_knee": (0.12, 0.1, -1.0),
            "r_knee": (-0.12, 0.1, -1.0),
        }
        clips_contact.arms(p, left=l_wing, l_elbow=(0.7, 0.5, 0.1), fingers=0.0)
        p["r_hand"] = body(p, (-0.16, r_local_y, reach_z))
        p["r_elbow"] = body_dir(p, (-0.7, 0.3, 0.4))
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0.0, 0.0, 0.0)
        return p

    rise = flight(0.86, 50.0, 0.38, 1.38, (0.30, -0.02, 1.04), -0.16)
    soar = flight(0.92, 70.0, 0.68, 1.72, (0.34, 0.12, 1.00), -0.16)
    descend = flight(0.62, 78.0, 0.48, 1.72, (0.34, -0.08, 1.08), -0.16)
    brace = flight(0.36, 84.0, 0.28, 1.56, (0.34, -0.26, 1.04), -0.16)

    def ground(hips_z, pitch, hand_y):
        p = {
            "hips": (0.0, 0.06, hips_z),
            "hips_rot": (pitch, 0.0, 0.0),
            "spine": (-2.0, 0.0, 0.0),
            "chest": (-6.0, 0.0, 0.0),
            "upper": (-4.0, 0.0, 0.0),
            "neck": (-20.0, 0.0, 0.0),
            "head": (-24.0, 0.0, 0.0),
        }
        clips_contact.prone_legs(p, 0.30, 0.90)
        clips_contact.planted_hand(p, "l", (0.34, hand_y, 0.10), (1.0, 0.4, 0.3))
        p["r_hand"] = (-0.16, hand_y - 0.24, 0.24)
        p["r_elbow"] = (-0.6, 0.3, 0.5)
        p["r_hand_dir"] = (-0.2, -1.0, 0.2)
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0.0, 0.0, 0.0)
        return p

    land = ground(0.24, 86.0, -0.34)
    slide = ground(0.22, 88.0, -0.38)

    keys = [
        (0.0, start, "smooth"),
        (T1 * 0.18, launch, "linear"),
        (T1 * 0.38, rise, "linear"),
        (T1 * 0.58, soar, "smooth"),
        (T1 * 0.78, descend, "linear"),
        (T1 * 0.90, brace, "linear"),
        (T1, land, "in"),
        (total, slide, "smooth"),
    ]
    return dict(
        action="StyleDive",
        duration=total,
        loop=False,
        keys=keys,
        marks={"launch": 2, "apex": 7, "chest down": int(round(T1 * FPS)), "slide stop": int(round(total * FPS))},
        fix=dict(soften=30.0),
    )


# ---------------------------------------------------------------- style_truck
def style_truck():
    """Heavy bull-rush truck: drops pads lower, drives the left forearm up and
    through contact with a violent uppercut chest pop, ball clamped in the
    right arm."""
    frames = max(1, int(round(TRUCK_S * FPS)))
    keys = []
    l_ball = (0.18, -0.20)
    r_ball = (-0.18, 0.24)
    for f in range(frames + 1):
        u = f / frames
        t = u * TRUCK_S
        load = math.sin(math.pi * min(1.0, u / 0.35)) if u < 0.35 else 0.0
        drive = math.sin(math.pi * max(0.0, min(1.0, (u - 0.15) / 0.80)))
        l_pos, l_rot = clips_qb.on_ball(l_ball, 10.0, 6.0 * drive)
        r_pos, r_rot = clips_qb.on_ball(r_ball, -10.0, 16.0 * drive)
        p = {
            "hips": (0.02 * drive, -0.05 * drive, 0.86 - 0.14 * load - 0.08 * drive),
            "hips_rot": (16.0 + 20.0 * load - 8.0 * drive, -5.0 * drive, -14.0 * drive),
            "spine": (6.0 * load - 4.0 * drive, 3.0 * drive, -6.0 * drive),
            "chest": (6.0 * load - 6.0 * drive, 3.0 * drive, -10.0 * drive),
            "upper": (4.0 * load - 4.0 * drive, 0.0, -6.0 * drive),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.26, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.26, -1.0, 0.0),
        }
        clips_qb.eyes(p, -6.0 * drive, 6.0 * drive)
        free_hand = (
            0.26 - 0.18 * drive,
            -0.20 - 0.20 * drive,
            1.02 + 0.30 * drive,
        )
        free_elbow = (0.65 + 0.30 * drive, 0.55 - 0.25 * drive, -0.5)
        _tuck_carrier_arms(p, free_hand, free_elbow, (0.02 * drive, -0.02 * drive, -0.02 * drive))
        keys.append((t, p, "linear"))
    return dict(
        action="StyleTruck",
        duration=TRUCK_S,
        loop=False,
        keys=keys,
        marks={"load": 3, "pop": 7, "follow": frames - 2},
    )


# ---------------------------------------------------------------- celebrations helper
def _celebrate_clip(action_name, frame_fn, marks):
    frames = max(1, int(round(CELEBRATE_S * FPS)))
    keys = []
    for f in range(frames + 1):
        u = f / frames
        t = u * CELEBRATE_S
        p = frame_fn(u)
        keys.append((t, p, "linear"))
    return dict(action=action_name, duration=CELEBRATE_S, loop=False, keys=keys, marks=marks)


# ---------------------------------------------------------------- 5 TD celebrations
def celebrate_shimmy():
    """Rapid alternating shoulder-and-hip shimmy with knee bounce."""
    def pose(u):
        env = math.sin(math.pi * u) ** 0.5
        beat = math.sin(u * math.tau * 4.0) * env
        bounce = abs(math.sin(u * math.tau * 2.0)) * env
        p = _stand_base()
        p["hips"] = (0.03 * beat, 0.02, 0.88 - 0.06 * bounce)
        p["hips_rot"] = (8.0 * env, 8.0 * beat, 12.0 * beat)
        p["spine"] = (4.0 * env, -6.0 * beat, -10.0 * beat)
        p["chest"] = (2.0 * env, -10.0 * beat, -18.0 * beat)
        _plant_stand(p, (0.16, -0.02), (-0.16, 0.02))
        clips_qb.eyes(p, 0.0, 10.0 * beat)
        clips_qb.hands(
            p,
            (-0.30, -0.14 - 0.06 * beat, 1.14 + 0.06 * beat),
            (-0.7, 0.4, -0.3),
            (-0.2, -1.0, 0.2, 0.0, 0.0, 1.0),
            (0.30, -0.14 + 0.06 * beat, 1.14 - 0.06 * beat),
            (0.7, 0.4, -0.3),
        )
        p["l_fingers"] = 0.3
        p["r_fingers"] = 0.3
        return p

    return _celebrate_clip("CelebrateShimmy", pose, {"shimmy start": 6, "peak": 30, "settle": 54})


def celebrate_bow():
    """Courteous deep waist bow with a sweeping off-arm flourish, then rise."""
    def pose(u):
        bow = math.sin(math.pi * max(0.0, min(1.0, (u - 0.1) / 0.75))) ** 1.1
        p = _stand_base()
        p["hips"] = (0.0, 0.05 * bow, 0.90 - 0.06 * bow)
        p["hips_rot"] = (42.0 * bow, 0.0, 0.0)
        p["spine"] = (14.0 * bow, 0.0, 0.0)
        p["chest"] = (12.0 * bow, 0.0, 0.0)
        p["neck"] = (-10.0 * bow, 0.0, 0.0)
        _plant_stand(p, (0.14, -0.06), (-0.14, 0.08), 0.0, 10.0 * bow)
        clips_qb.eyes(p, -8.0 * bow, 0.0)
        clips_qb.hands(
            p,
            (-0.16, -0.16, 1.06 - 0.14 * bow),
            (-0.5, 0.4, -0.5),
            (0.3, -0.8, 0.1, 0.0, 0.0, 1.0),
            (0.36 * bow + 0.24 * (1.0 - bow), -0.12 + 0.22 * bow, 0.96 - 0.12 * bow),
            (0.9, 0.3, -0.2),
        )
        p["l_fingers"] = 0.1
        p["r_fingers"] = 0.6
        return p

    return _celebrate_clip("CelebrateBow", pose, {"bow in": 12, "deepest": 28, "rise": 50})


def celebrate_double_flex():
    """Wide stomp into a power squat with double biceps flex overhead."""
    def pose(u):
        flex = math.sin(math.pi * max(0.0, min(1.0, (u - 0.08) / 0.82))) ** 0.75
        p = _stand_base()
        p["hips"] = (0.0, 0.02, 0.90 - 0.14 * flex)
        p["hips_rot"] = (-8.0 * flex, 0.0, 0.0)
        p["spine"] = (-6.0 * flex, 0.0, 0.0)
        p["chest"] = (-10.0 * flex, 0.0, 0.0)
        _plant_stand(p, (0.22, -0.02), (-0.22, -0.02), 8.0 * flex, 8.0 * flex, 10.0, -10.0)
        clips_qb.eyes(p, -10.0 * flex, 0.0)
        clips_qb.hands(
            p,
            (-0.34, -0.04, 1.02 + 0.46 * flex),
            (-0.9, 0.2, 0.2),
            (0.4, -0.3, 0.8, 0.0, 0.0, 1.0),
            (0.34, -0.04, 1.02 + 0.46 * flex),
            (0.9, 0.2, 0.2),
        )
        p["l_fingers"] = 2.0 * flex
        p["r_fingers"] = 2.0 * flex
        return p

    return _celebrate_clip("CelebrateDoubleFlex", pose, {"stomp": 8, "flex": 28, "release": 52})


def celebrate_knee_slide():
    """Smooth drop onto both knees with insteps on the turf behind the knees
    and arms swept wide in victory, then rise."""
    def pose(u):
        drop = math.sin(math.pi * u) ** 0.75
        swing_lift = math.sin(math.pi * drop) * 0.08
        p = _stand_base()
        p["hips"] = (0.0, 0.04 * drop, 0.90 - 0.56 * drop)
        p["hips_rot"] = (-6.0 * drop, 0.0, 0.0)
        p["chest"] = (-8.0 * drop, 0.0, 0.0)
        # Feet travel from the stand (on the ball) to the kneel, insteps on the
        # turf behind the knees and toes pointing rearward.
        for side, x, yaw in (("l", 0.15, 4.0), ("r", -0.15, -4.0)):
            stand, _ = clips_qb.on_ball((x, 0.0), yaw)
            kneel = (x, 0.42, ANKLE + 0.125)
            foot = [a + (b - a) * drop for a, b in zip(stand, kneel)]
            foot[2] += swing_lift
            p[side + "_foot"] = tuple(foot)
            p[side + "_foot_rot"] = (-75.0 * drop, yaw)
            if drop > 0.15:  # off the turf: the toes follow the foot
                p[side + "_toes_free"] = 1
        clips_qb.eyes(p, -14.0 * drop, 0.0)
        clips_qb.hands(
            p,
            (-0.24 - 0.26 * drop, -0.06 + 0.08 * drop, 1.00 - 0.26 * drop),
            (-0.8, 0.3, 0.2),
            (-0.3, -0.8, 0.4, 0.0, 0.0, 1.0),
            (0.24 + 0.26 * drop, -0.06 + 0.08 * drop, 1.00 - 0.26 * drop),
            (0.8, 0.3, 0.2),
        )
        p["l_fingers"] = 0.0
        p["r_fingers"] = 0.2
        return p

    return _celebrate_clip("CelebrateKneeSlide", pose, {"drop": 10, "slide": 30, "rise": 52})


def celebrate_point_sky():
    """Plant wide, lift chest, and point both hands skyward."""
    def pose(u):
        lift = math.sin(math.pi * max(0.0, min(1.0, (u - 0.08) / 0.84))) ** 0.75
        p = _stand_base()
        p["hips"] = (0.0, 0.0, 0.90 + 0.02 * lift)
        p["hips_rot"] = (-8.0 * lift, 0.0, 0.0)
        p["chest"] = (-10.0 * lift, 0.0, 0.0)
        p["neck"] = (-16.0 * lift, 0.0, 0.0)
        _plant_stand(p, (0.16, 0.0), (-0.16, 0.02))
        clips_qb.eyes(p, -20.0 * lift, 0.0)
        clips_qb.hands(
            p,
            (-0.20, -0.10, 1.04 + 0.78 * lift),
            (-0.4, 0.3, 0.6),
            (0.0, -0.2, 1.0, 0.0, 0.0, 1.0),
            (0.20, -0.10, 1.04 + 0.78 * lift),
            (0.4, 0.3, 0.6),
        )
        p["l_fingers"] = 1.0
        p["r_fingers"] = 1.0
        return p

    return _celebrate_clip("CelebratePointSky", pose, {"raise": 12, "hold": 30, "lower": 52})


# ---------------------------------------------------------------- 4 defensive celebrations
def celebrate_sack():
    """Defensive sack celebration: heavy stomp, seatbelt wrap pull-in, and chest roar."""
    def pose(u):
        pull = math.sin(math.pi * max(0.0, min(1.0, (u - 0.1) / 0.8))) ** 0.8
        roar = math.sin(math.pi * max(0.0, min(1.0, (u - 0.45) / 0.45)))
        p = _stand_base()
        p["hips"] = (0.0, 0.02, 0.90 - 0.10 * pull)
        p["hips_rot"] = (10.0 * pull - 12.0 * roar, 0.0, 0.0)
        p["chest"] = (8.0 * pull - 14.0 * roar, 0.0, 0.0)
        _plant_stand(p, (0.20, -0.04), (-0.20, 0.04), 6.0 * pull, 6.0 * pull, 8.0, -8.0)
        clips_qb.eyes(p, -12.0 * roar, 0.0)
        clips_qb.hands(
            p,
            (-0.22 + 0.28 * pull, -0.22, 1.12 + 0.18 * roar),
            (-0.8, 0.4, 0.1),
            (0.2, -0.7, 0.5, 0.0, 0.0, 1.0),
            (0.22 - 0.28 * pull, -0.24, 1.12 + 0.18 * roar),
            (0.8, 0.4, 0.1),
        )
        p["l_fingers"] = 2.0
        p["r_fingers"] = 2.0
        return p

    return _celebrate_clip("CelebrateSack", pose, {"wrap": 12, "roar": 36, "settle": 54})


def celebrate_pick():
    """Interception celebration: high snatch, then sweeping no-fly-zone wave-off."""
    def pose(u):
        snatch = math.sin(math.pi * min(1.0, u / 0.38))
        wave_env = math.sin(math.pi * max(0.0, min(1.0, (u - 0.35) / 0.6)))
        wave = math.sin(u * math.tau * 1.5) * wave_env
        p = _stand_base()
        p["hips"] = (0.02 * wave, 0.02, 0.90 - 0.04 * snatch)
        p["hips_rot"] = (-6.0 * snatch, 0.0, 8.0 * wave)
        p["chest"] = (-6.0 * snatch, 0.0, 10.0 * wave)
        _plant_stand(p, (0.16, 0.0), (-0.16, 0.02))
        clips_qb.eyes(p, -8.0 * snatch, -8.0 * wave)
        clips_qb.hands(
            p,
            (-0.20, -0.14, 1.04 + 0.62 * snatch),
            (-0.4, 0.4, 0.4),
            (0.0, -0.8, 0.4, 0.0, 0.0, 1.0),
            (0.24 + 0.22 * wave, -0.22, 1.04 + 0.22 * wave_env + 0.32 * snatch),
            (0.6, 0.4, 0.2),
        )
        p["l_fingers"] = 0.0
        p["r_fingers"] = 2.0 * snatch
        return p

    return _celebrate_clip("CelebratePick", pose, {"snatch": 9, "wave off": 36, "settle": 54})


def celebrate_big_hit():
    """Big hit celebration: shoulder pop, double-fist ground slam, then stand tall."""
    def pose(u):
        slam = math.sin(math.pi * max(0.0, min(1.0, (u - 0.12) / 0.72))) ** 1.1
        p = _stand_base()
        p["hips"] = (0.0, 0.02, 0.90 - 0.18 * slam)
        p["hips_rot"] = (24.0 * slam, 0.0, 0.0)
        p["spine"] = (10.0 * slam, 0.0, 0.0)
        p["chest"] = (10.0 * slam, 0.0, 0.0)
        _plant_stand(p, (0.20, -0.04), (-0.20, 0.04), 10.0 * slam, 10.0 * slam)
        clips_qb.eyes(p, 8.0 * slam, 0.0)
        clips_qb.hands(
            p,
            (-0.24, -0.24 - 0.10 * slam, 1.06 - 0.46 * slam),
            (-0.8, 0.4, -0.2),
            (0.0, -0.7, -0.6, 0.0, 0.0, 1.0),
            (0.24, -0.24 - 0.10 * slam, 1.06 - 0.46 * slam),
            (0.8, 0.4, -0.2),
        )
        p["l_fingers"] = 2.0
        p["r_fingers"] = 2.0
        return p

    return _celebrate_clip("CelebrateBigHit", pose, {"wind": 10, "slam": 28, "rise": 52})


def celebrate_forced_fumble():
    """Forced fumble celebration: right-fist peanut-punch uppercut then point."""
    def pose(u):
        punch = math.sin(math.pi * min(1.0, u / 0.42))
        point = math.sin(math.pi * max(0.0, min(1.0, (u - 0.42) / 0.50)))
        p = _stand_base()
        p["hips"] = (0.0, 0.02, 0.90 - 0.08 * punch)
        p["hips_rot"] = (10.0 * punch + 6.0 * point, 0.0, -18.0 * punch + 10.0 * point)
        p["chest"] = (6.0 * punch, 0.0, -16.0 * punch + 12.0 * point)
        _plant_stand(p, (0.18, -0.03), (-0.18, 0.04), 6.0 * punch, 6.0 * punch)
        clips_qb.eyes(p, 6.0 * point, 10.0 * punch)
        clips_qb.hands(
            p,
            (-0.24 - 0.10 * punch, -0.28 * punch - 0.24 * point, 1.02 + 0.34 * punch - 0.14 * point),
            (-0.7, 0.4, 0.2),
            (-0.1, -0.9, 0.2, 0.0, 0.0, 1.0),
            (0.26, -0.14 - 0.16 * point, 1.00 - 0.16 * point),
            (0.7, 0.4, -0.3),
        )
        p["r_fingers"] = 2.0
        p["l_fingers"] = 1.0 if point > 0.3 else 0.5
        return p

    return _celebrate_clip("CelebrateForcedFumble", pose, {"punch": 10, "point": 38, "settle": 54})


CLIPS = {
    "style_spin": style_spin,
    "style_dive": style_dive,
    "style_truck": style_truck,
    "celebrate_shimmy": celebrate_shimmy,
    "celebrate_bow": celebrate_bow,
    "celebrate_double_flex": celebrate_double_flex,
    "celebrate_knee_slide": celebrate_knee_slide,
    "celebrate_point_sky": celebrate_point_sky,
    "celebrate_sack": celebrate_sack,
    "celebrate_pick": celebrate_pick,
    "celebrate_big_hit": celebrate_big_hit,
    "celebrate_forced_fumble": celebrate_forced_fumble,
}
