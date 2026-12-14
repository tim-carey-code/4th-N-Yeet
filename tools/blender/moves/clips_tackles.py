"""Tackle, dive and reaction clips (issue #634): dive in the air, missed dive
landing, the paired big hit and the broken tackle stumble. Same conventions as
clips.py: forward -Y, left +X, up +Z, ball in the right arm (carrier only; the
defender's hands are empty).

The big hit pair is authored with each player at his own origin, facing -Y. In
game the defender stands PAIR_GAP_M in front of the carrier, facing him
(data/players/tackle_motion_tuning.tres, tackle_anchor_distance_m).
"""
import math

from clips import ANKLE, body, body_dir, run_pose
from clips_batch1 import athletic, ball_arm, down_pose
import keyrig
import tuning

FPS = 30
TACKLE = "data/players/tackle_motion_tuning.tres"
PAIR_GAP_M = tuning.value(TACKLE, "tackle_anchor_distance_m")
BIG_HIT_S = tuning.value(TACKLE, "big_hit_clip_s")  # TackleMotion plays the pair for this long


def arms(p, left=None, l_elbow=(1, 0.2, -0.3), right=None, r_elbow=(-1, 0.2, -0.3), fingers=0.4):
    """Wrists and elbow directions given in the hips' frame (rest positions)."""
    if left is not None:
        p["l_hand"] = body(p, left)
        p["l_elbow"] = body_dir(p, l_elbow)
        p["l_fingers"] = fingers
    if right is not None:
        p["r_hand"] = body(p, right)
        p["r_elbow"] = body_dir(p, r_elbow)
        p["r_fingers"] = fingers
    return p


# ---------------------------------------------------------------- dive in the air
def dive_pose(phase):
    """Flat in the air, reaching. phase 0..1 over one loop: the arms claw
    alternately and the legs flutter, so no limb is held still."""
    s = math.sin(2 * math.pi * phase)
    c = math.cos(2 * math.pi * phase)
    p = {"hips": (0.0, 0.14, 0.70 + 0.015 * c), "hips_rot": (80, 4 * s, 0),
         "spine": (-3, 0, 0), "chest": (-6, -5 * s, 4 * s), "upper": (-5, 0, 3 * s),
         "neck": (-28, 0, 0), "head": (-34 + 3 * c, -4 * s, 0),
         "l_foot": (0.15, 0.90 - 0.06 * s, 0.70 + 0.15 * s),
         "r_foot": (-0.15, 0.90 + 0.06 * s, 0.70 - 0.15 * s),
         "l_foot_rot": (-100, 6), "r_foot_rot": (-100, -6),
         "l_toes_free": 1, "r_toes_free": 1,
         "l_knee": (0.15, 0, -1), "r_knee": (-0.15, 0, -1)}
    return arms(p, left=(0.18 + 0.07 * c, -0.10 - 0.16 * s, 1.88 + 0.08 * s), l_elbow=(1, 0.3, 0),
                right=(-0.18 - 0.07 * c, -0.10 + 0.16 * s, 1.88 - 0.08 * s), r_elbow=(-1, 0.3, 0),
                fingers=0.2)


def tackle_dive_air():
    frames = 9
    keys = [(f / FPS, dive_pose((f % frames) / frames), "linear") for f in range(frames + 1)]
    return dict(action="TackleDiveAir", duration=frames / FPS, loop=True, keys=keys,
                marks={"left arm furthest": 2, "right arm furthest": 7})


# ---------------------------------------------------------------- whiff landing
def tackle_whiff_land():
    """Belly flop on the turf, short chest slide, then a fast push-up to a ready
    stance. Starts on the dive loop's first pose."""
    start = dive_pose(0.0)

    def prone(hips_y, hips_z, pitch, feet_z, feet_y=0.90):
        return {"hips": (0.0, hips_y, hips_z), "hips_rot": (pitch, 0, 0),
                "spine": (-2, 0, 0), "chest": (-6, 0, 0), "upper": (-5, 0, 0),
                "neck": (-24, 0, 0), "head": (-28, 0, 0),
                "l_foot": (0.18, feet_y, feet_z), "r_foot": (-0.18, feet_y - 0.04, feet_z),
                "l_foot_rot": (-100, 12), "r_foot_rot": (-100, -12),
                "l_toes_free": 1, "r_toes_free": 1,
                "l_knee": (0.2, 0, -1), "r_knee": (-0.2, 0, -1)}

    fall = prone(0.10, 0.40, 87, 0.52)
    fall.update(l_hand=(0.26, -0.90, 0.20), r_hand=(-0.26, -0.90, 0.20),
                l_elbow=(1, 0.2, 0.2), r_elbow=(-1, 0.2, 0.2), l_fingers=0.0, r_fingers=0.0)
    # chest hits: arms skid out wide, heels kick up behind
    impact = prone(0.06, 0.17, 88, 0.42, 0.80)
    impact.update(neck=(-30, 0, 0), head=(-36, 0, 0),
                  l_hand=(0.46, -0.78, 0.07), r_hand=(-0.46, -0.78, 0.07),
                  l_elbow=(1, 0.3, 0.3), r_elbow=(-1, 0.3, 0.3), l_fingers=0.0, r_fingers=0.0,
                  l_hand_dir=(0.3, -1, 0), r_hand_dir=(-0.3, -1, 0))
    rebound = prone(0.01, 0.24, 84, 0.52, 0.76)
    rebound.update(neck=(-10, 0, 0), head=(-6, 0, 0),
                   l_hand=(0.54, -0.66, 0.16), r_hand=(-0.54, -0.66, 0.16),
                   l_elbow=(1, 0.3, 0.6), r_elbow=(-1, 0.3, 0.6), l_fingers=0.0, r_fingers=0.0,
                   l_hand_dir=(0.4, -1, 0), r_hand_dir=(-0.4, -1, 0))
    slide = prone(-0.04, 0.17, 86, 0.21)
    slide.update(neck=(-18, 0, 0), head=(-20, 0, 6),
                 l_hand=(0.48, -0.66, 0.07), r_hand=(-0.44, -0.72, 0.07),
                 l_elbow=(1, 0.5, 0.4), r_elbow=(-1, 0.5, 0.4), l_fingers=0.0, r_fingers=0.0,
                 l_hand_dir=(0.3, -1, 0), r_hand_dir=(-0.3, -1, 0))
    # hands pulled in under the shoulders, elbows cocked
    plant = prone(-0.02, 0.19, 84, 0.20)
    plant.update(l_hand=(0.33, -0.48, 0.08), r_hand=(-0.33, -0.48, 0.08),
                 l_elbow=(0.7, 0.7, 0.7), r_elbow=(-0.7, 0.7, 0.7),
                 l_hand_dir=(0.2, -1, 0), r_hand_dir=(-0.2, -1, 0), l_fingers=0.0, r_fingers=0.0)
    # push: arms straighten, chest comes up, right knee starts under
    push = {"hips": (0.0, 0.08, 0.38), "hips_rot": (68, 0, -4), "spine": (-4, 0, 0),
            "chest": (-4, 0, 0), "neck": (-22, 0, 0), "head": (-24, 0, 0),
            "l_foot": (0.19, 0.84, 0.20), "r_foot": (-0.22, 0.42, 0.25),
            "l_foot_rot": (-80, 8), "r_foot_rot": (-55, -10), "l_toes_free": 1, "r_toes_free": 1,
            "l_knee": (0.2, -0.3, -1), "r_knee": (-0.6, -1, -0.3),
            "l_hand": (0.30, -0.47, 0.09), "r_hand": (-0.30, -0.47, 0.09),
            "l_elbow": (0.6, 0.8, 0.2), "r_elbow": (-0.6, 0.8, 0.2),
            "l_hand_dir": (0.2, -1, 0), "r_hand_dir": (-0.2, -1, 0), "l_fingers": 0.0, "r_fingers": 0.0}
    # scramble: right foot under the hips, left hand still pushing off
    scramble = {"hips": (0.0, 0.05, 0.58), "hips_rot": (50, 4, 6), "chest": (6, 0, -6),
                "head": (-30, 0, 0),
                "l_foot": (0.18, 0.40, 0.22), "r_foot": (-0.20, -0.14, ANKLE),
                "l_foot_rot": (-50, 8), "r_foot_rot": (0, -10),
                "l_knee": (0.3, -1, -0.4), "r_knee": (-0.3, -1, 0.2),
                "l_hand": (0.34, -0.36, 0.20), "l_elbow": (0.8, 0.5, 0.1),
                "l_hand_dir": (0.3, -1, 0), "l_fingers": 0.0}
    scramble["r_hand"] = body(scramble, (-0.30, 0.06, 1.02))  # already swinging through
    scramble["r_elbow"] = body_dir(scramble, (-0.6, 1.0, -0.4))
    scramble["r_fingers"] = 0.8

    end = {"hips": (0, 0.04, 0.81), "hips_rot": (26, 0, 0), "chest": (6, 0, 0),
           "head": (-22, 0, 0),
           "l_foot": (0.19, 0.12, 0.146), "r_foot": (-0.20, -0.12, ANKLE),
           "l_foot_rot": (-15, 8), "r_foot_rot": (0, -10),
           "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    arms(end, left=(0.28, -0.34, 1.06), l_elbow=(1, 0.5, -0.6),
         right=(-0.30, -0.20, 0.98), r_elbow=(-1, 0.6, -0.5), fingers=0.8)

    keys = [(0.0, start, "linear"), (2 / FPS, fall, "in"), (4 / FPS, impact, "in"),
            (5 / FPS, rebound, "out"), (7 / FPS, slide, "smooth"), (9 / FPS, plant, "smooth"), (11 / FPS, push, "out"),
            (13 / FPS, scramble, "linear"), (15 / FPS, end, "out")]
    return dict(action="TackleWhiffLand", duration=0.5, loop=False, keys=keys, fix=dict(soften=30.0, plant={"r": [(13, 15)]}),
                marks={"chest hits": 4, "rebound": 5, "slide stops": 7, "hands planted": 9,
                       "arms straight": 11, "foot under": 13, "ready": 15})


# ---------------------------------------------------------------- big hit, defender
def tackle_big_hit_defender():
    """Gathers low, drives the right shoulder into the chest, wraps up through
    the hit and finishes standing over him."""
    start = {"hips": (0, 0.06, 0.87), "hips_rot": (18, 0, 0), "chest": (4, 0, 0),
             "head": (-16, 0, 0),
             "l_foot": (0.13, -0.16, ANKLE), "r_foot": (-0.13, 0.32, 0.24),
             "r_foot_rot": (-35, 0), "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0)}
    arms(start, left=(0.30, 0.16, 0.98), l_elbow=(0.6, 1, -0.4),
         right=(-0.32, -0.02, 1.02), r_elbow=(-0.8, 0.8, -0.4), fingers=1.2)

    load = {"hips": (0, 0.08, 0.72), "hips_rot": (34, -4, -8), "spine": (4, 0, 0),
            "chest": (6, 0, -6), "head": (-30, 0, 8),
            "l_foot": (0.20, -0.22, ANKLE), "r_foot": (-0.17, 0.34, 0.16),
            "r_foot_rot": (-30, -8), "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    arms(load, left=(0.50, 0.30, 0.98), l_elbow=(0.6, 0.8, 0.2),
         right=(-0.50, 0.30, 0.98), r_elbow=(-0.6, 0.8, 0.2), fingers=0.3)  # cocked back wide

    hit = {"hips": (0.13, -0.20, 0.79), "hips_rot": (48, 6, 24), "spine": (6, 0, 4),
           "chest": (8, 0, 10), "upper": (4, 0, 8), "neck": (-26, 0, -14), "head": (-28, 0, -16),
           "l_foot": (0.19, -0.36, ANKLE), "r_foot": (-0.16, 0.26, 0.19),
           "r_foot_rot": (-40, -5), "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(hit, left=(0.52, -0.26, 1.34), l_elbow=(1, 0.5, -0.2),
         right=(-0.56, -0.16, 1.34), r_elbow=(-1, 0.4, -0.1), fingers=0.6)

    drive = {"hips": (0.11, -0.19, 0.88), "hips_rot": (22, 0, 12), "chest": (2, 0, 4),
             "neck": (-10, 0, -6), "head": (-12, 0, -8),
             "l_foot": (0.19, -0.38, ANKLE), "r_foot": (-0.15, 0.04, 0.22),
             "r_foot_rot": (-35, 0), "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0.2)}
    arms(drive, left=(0.42, -0.34, 1.54), l_elbow=(1, 0.2, -0.3),
         right=(-0.46, -0.30, 1.52), r_elbow=(-1, 0.2, -0.3), fingers=1.2)  # drives up and through

    follow = {"hips": (0.06, -0.08, 0.79), "hips_rot": (36, 0, 4), "chest": (8, 0, 0),
              "head": (-28, 0, 0),
              "l_foot": (0.19, -0.38, ANKLE), "r_foot": (-0.34, 0.12, ANKLE),
              "r_foot_rot": (0, -10), "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(follow, left=(0.34, -0.38, 0.92), l_elbow=(1, 0.3, -0.2),
         right=(-0.34, -0.36, 0.90), r_elbow=(-1, 0.3, -0.2), fingers=1.0)

    stand = {"hips": (0.0, 0.08, 0.80), "hips_rot": (16, 0, 0), "chest": (-6, 0, 0),
             "neck": (8, 0, 0), "head": (14, 0, 0),  # looks down at him
             "l_foot": (0.34, -0.14, ANKLE), "r_foot": (-0.34, 0.12, ANKLE),
             "l_foot_rot": (0, 10), "r_foot_rot": (0, -10),
             "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(stand, left=(0.40, -0.02, 1.68), l_elbow=(1, 0.0, -0.45),
         right=(-0.40, -0.02, 1.68), r_elbow=(-1, 0.0, -0.45), fingers=2.0)  # flex
    stand["l_wrist"], stand["r_wrist"] = (0, -65, 0), (0, 65, 0)  # fists curled in

    settle = dict(stand, hips=(0.0, 0.10, 0.84), hips_rot=(12, 0, -4), chest=(-10, 0, 0),
                  head=(20, 0, 0))
    arms(settle, left=(0.33, -0.04, 1.71), l_elbow=(1, 0.0, -0.3),
         right=(-0.33, -0.04, 1.71), r_elbow=(-1, 0.0, -0.3), fingers=2.0)

    keys = [(0.0, start, "smooth"), (3 / FPS, load, "out"), (5 / FPS, hit, "in"),
            (8 / FPS, drive, "out"), (11 / FPS, follow, "smooth", {"arc": {"r_foot": (0, 0, 0.14)}}),
            (15 / FPS, stand, "out", {"arc": {"l_foot": (0, 0, 0.14)}}), (18 / FPS, settle, "smooth")]
    return keyrig.retime(dict(action="TackleBigHitDefender", duration=18 / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"gather": 3, "contact": 5, "drive through": 8, "follow through": 11,
                       "stands over him": 15}), BIG_HIT_S)


# ---------------------------------------------------------------- big hit, carrier
def tackle_big_hit_carrier():
    """Takes the shoulder in the chest, leaves his feet going backward and lands
    flat on his back. Ends on the pose get_up starts from."""
    start = ball_arm(run_pose(lead="r", hips_z=0.88, lean=12), (0.0, -0.02, 0.0), (0, -0.2, 0))

    brace = {"hips": (0, 0.02, 0.84), "hips_rot": (14, 0, -6), "chest": (8, 0, -4),
             "head": (-14, 0, 0),
             "l_foot": (0.16, -0.20, ANKLE), "r_foot": (-0.16, 0.14, ANKLE),
             "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(brace, left=(0.26, -0.14, 1.20), l_elbow=(1, 0.5, -0.5))  # sees it coming
    ball_arm(brace, (0.07, 0.07, 0.02), (0.2, -0.1, 0))

    hit = {"hips": (0, 0.11, 0.91), "hips_rot": (-12, 0, -10), "spine": (-8, 0, 0),
           "chest": (-10, 0, -6), "upper": (-4, 0, 0), "neck": (20, 0, 0), "head": (20, 0, 0),
           "l_foot": (0.18, -0.20, 0.13), "r_foot": (-0.17, 0.10, 0.15),
           "r_foot_rot": (-20, 0), "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(hit, left=(0.60, -0.10, 1.45), l_elbow=(0.8, 0.5, -0.4))
    ball_arm(hit, (0.05, 0.09, 0.06), (-0.4, 0.0, 0.1), (0, 0, 20))

    fly = {"hips": (0, 0.23, 0.98), "hips_rot": (-38, 8, -10), "spine": (-4, 0, 0),
           "chest": (-4, 0, 0), "neck": (16, 0, 0), "head": (14, 0, 0),
           "l_foot": (0.22, -0.20, 0.36), "r_foot": (-0.20, -0.08, 0.24),
           "l_foot_rot": (20, 12), "r_foot_rot": (10, -12),
           "l_knee": (0.3, -0.4, 1), "r_knee": (-0.3, -0.6, 1)}
    arms(fly, left=(0.62, 0.06, 1.84), l_elbow=(0.8, 0.5, 0))  # flung up and out
    ball_arm(fly, (-0.28, 0.02, 0.14), (-0.8, -0.4, 0.4), (0, 0, 20))

    falling = {"hips": (0, 0.23, 0.55), "hips_rot": (-66, 14, -4), "spine": (6, 0, 0),
               "chest": (8, 0, 0), "upper": (6, 0, 0), "neck": (24, 0, 0), "head": (18, 0, 0),
               "l_foot": (0.30, -0.36, 0.46), "r_foot": (-0.26, -0.24, 0.32),
               "l_foot_rot": (25, 14), "r_foot_rot": (15, -12),
               "l_knee": (0.4, -0.3, 1), "r_knee": (-0.2, -0.4, 1)}
    arms(falling, left=(0.74, -0.14, 1.66), l_elbow=(0.6, 0.6, 0.2))
    ball_arm(falling, (-0.08, -0.14, -0.02), (-0.5, -0.2, 0.2), (0, 0, 20))

    slam = down_pose()
    slam.update(l_foot=(0.34, -0.46, 0.44), r_foot=(-0.28, -0.36, 0.30), neck=(30, 0, 0),
                head=(22, 0, 0), l_hand=(0.62, 0.02, 0.34))
    bounce = down_pose()
    bounce.update(hips=(0.0, 0.11, 0.22), l_foot=(0.28, -0.53, 0.26), r_foot=(-0.20, -0.37, 0.17),
                  neck=(12, 0, 0), head=(6, 0, 0), l_hand=(0.60, 0.20, 0.14))
    end = down_pose()

    keys = [(0.0, start, "smooth"), (3 / FPS, brace, "smooth"), (5 / FPS, hit, "in"),
            (8 / FPS, fly, "out"), (11 / FPS, falling, "linear"), (13 / FPS, slam, "in"),
            (15 / FPS, bounce, "out"), (18 / FPS, end, "in")]
    return keyrig.retime(dict(action="TackleBigHitCarrier", duration=18 / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"brace": 3, "contact": 5, "off his feet": 8, "back hits": 13,
                       "settled": 18}), BIG_HIT_S)


# ---------------------------------------------------------------- broken tackle
def _churn_foot(cycle, x):
    """One foot of a driving run, in place. cycle 0..1: planted while it sweeps
    back for the first half, then knee up and through."""
    if cycle < 0.5:
        u = cycle / 0.5
        return (x, -0.22 + 0.46 * u, ANKLE + 0.07 * u * u), (-30 * u * u, 0)
    u = (cycle - 0.5) / 0.5
    s = u * u * (3 - 2 * u)
    lift = math.sin(math.pi * u)
    return ((x, 0.24 - 0.46 * s, ANKLE + 0.07 * (1 - u) + 0.19 * lift),
            (-30 * (1 - u) - 15 * lift, 0))


def broken_tackle_stumble():
    """Ducks the left shoulder through contact, off hand nearly to the turf,
    feet never stop, comes back up. Two steps over the clip."""
    frames = 12

    def torso(hips_z, pitch, roll, yaw, chest, head, free, free_elbow, ball, ball_elbow):
        p = {"hips": (0, 0.05, hips_z), "hips_rot": (pitch, roll, yaw), "chest": chest,
             "head": head}
        arms(p, left=free, l_elbow=free_elbow, fingers=0.3)
        return ball_arm(p, ball, ball_elbow)

    start = torso(0.88, 14, 0, 0, (3, 0, 0), (-12, 0, 0),
                  (0.28, 0.22, 0.94), (0.4, 1, -0.4), (0, 0, 0), (0, 0, 0))
    dip = torso(0.73, 40, 10, -16, (14, 0, -8), (-30, 0, 10),
                (0.48, -0.36, 0.88), (1, 0.4, 0.2), (0.02, 0.02, 0.17), (0.3, 0.2, 0))
    deep = torso(0.70, 48, 13, -18, (16, 0, -10), (-36, 0, 12),
                 (0.52, -0.38, 0.80), (1, 0.4, 0.3), (0.03, 0.02, 0.22), (0.3, 0.3, 0))
    deep["l_wrist"] = (45, 0, 0)
    rise = torso(0.78, 30, 4, -4, (8, 0, -2), (-24, 0, 4),
                 (0.52, -0.10, 1.10), (0.8, 0.6, -0.3), (-0.04, -0.08, -0.04), (-0.4, 0, 0))
    up = torso(0.86, 18, -2, 6, (4, 0, 4), (-16, 0, -2),
               (0.30, -0.30, 1.10), (0.4, 1, -0.6), (-0.02, 0.06, -0.06), (-0.2, 0.4, 0))
    body_keys = [(0.0, start, "smooth"), (3 / FPS, dip, "out"), (5 / FPS, deep, "smooth"),
                 (8 / FPS, rise, "smooth"), (10 / FPS, up, "smooth"), (12 / FPS, start, "smooth")]

    keys = []
    for f in range(frames + 1):
        p = keyrig.sample(body_keys, f / FPS)
        cycle = (f % frames) / frames
        p["l_foot"], p["l_foot_rot"] = _churn_foot(cycle, 0.14)
        p["r_foot"], p["r_foot_rot"] = _churn_foot((cycle + 0.5) % 1.0, -0.14)
        p["l_knee"], p["r_knee"] = (0.15, -1, 0), (-0.15, -1, 0)
        keys.append((f / FPS, p, "linear"))
    return dict(action="BrokenTackleStumble", duration=frames / FPS, loop=False, keys=keys, fix=dict(soften=30.0),
                marks={"left plant": 0, "shoulder lowest": 5, "right plant": 6, "upright": 12})


CLIPS = {
    "tackle_dive_air": tackle_dive_air,
    "tackle_whiff_land": tackle_whiff_land,
    "tackle_big_hit_defender": tackle_big_hit_defender,
    "tackle_big_hit_carrier": tackle_big_hit_carrier,
    "broken_tackle_stumble": broken_tackle_stumble,
}
