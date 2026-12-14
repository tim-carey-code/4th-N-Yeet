"""Batch 3 clip definitions (issue #630): plant cuts left and right, run start
and run stop. Same conventions as clips.py: forward -Y, left +X, up +Z, ball in
the right arm (a left-handed carrier is mirrored at runtime, #632).

All four are in place: the game moves and turns the capsule, so a planted foot
sweeps backwards under a body that is speeding up, and holds still under a body
that is cutting.
"""
import math

from clips import ANKLE, body, body_dir, heel
from clips_batch1 import ball_arm

FPS = 30
# The ball of the foot sits this far ahead of the ankle; see heel().
BALL_ARM_R = 0.182
# Idle_A frame 0 on the base_player rig, where the run starts from.
IDLE_HIPS = (0.005, 0.063, 0.879)
IDLE_L_FOOT = (0.213, -0.087, ANKLE)
IDLE_R_FOOT = (-0.146, 0.303, ANKLE)
IDLE_L_HAND = (0.316, -0.028, 0.947)
# Where the braking (right) foot sits flat from frame 4 of the stop to the end.
BRAKE_FOOT = (-0.16, -0.27)
# Added to every ball-arm wrist in these low, bent-over clips: up (the chest
# pitches further than the hips), out and forward, and the elbow a little wider,
# so the forearm sits on the ribs instead of in them.
TUCK_SHIFT = (-0.05, -0.04, 0.08)
TUCK_ELBOW_OUT = -0.25


def foot(x, y, raise_deg=0.0, yaw=0.0):
    """Ankle position and foot rotation for a foot whose flat ankle would be at
    (x, y) with its heel raised by raise_deg: the ball of the foot does not move."""
    if raise_deg <= 0:
        return (x, y, ANKLE), (-raise_deg, yaw)
    reach = BALL_ARM_R * (math.cos(math.radians(27.1)) - math.cos(math.radians(27.1 + raise_deg)))
    a = math.radians(yaw)
    return (x + reach * math.sin(a), y - reach * math.cos(a), heel(raise_deg)), (-raise_deg, yaw)


def put(p, side, spec):
    p[side + "_foot"], p[side + "_foot_rot"] = spec


def arms(p, free, free_elbow, ball, ball_elbow=(0, 0, 0), ball_wrist=(0, 0, 0)):
    """Off (left) wrist and elbow direction in the hips' frame, and the ball arm
    as an offset from the fixed tuck so it pumps with the body."""
    p["l_hand"] = body(p, free)
    p["l_elbow"] = body_dir(p, free_elbow)
    p["l_fingers"] = 0.8
    return ball_arm(p, tuple(a + b for a, b in zip(ball, TUCK_SHIFT)),
                    (ball_elbow[0] + TUCK_ELBOW_OUT, ball_elbow[1], ball_elbow[2]), ball_wrist)


# ---------------------------------------------------------------- plant cuts
def plant_cut(s):
    """s +1 = cut left (plant the right foot), -1 = cut right (plant the left).

    Numbers below are written with +x toward the PLANT foot, and roll and yaw
    positive INTO the new direction; wx() and the sign s turn them into rig
    space."""
    plant = "r" if s > 0 else "l"
    inner = "l" if s > 0 else "r"

    def wx(v):
        return (-s * v[0], v[1], v[2])

    def torso(hx, hy, hz, pitch, roll, yaw, chest_roll, chest_yaw, head_yaw):
        return {"hips": (-s * hx, hy, hz), "hips_rot": (pitch, s * roll, s * yaw),
                "spine": (2, s * chest_roll * 0.5, 0), "chest": (5, s * chest_roll, s * chest_yaw),
                "head": (-pitch * 0.8, -s * (roll * 0.6), s * head_yaw),
                plant + "_knee": wx((0.45, -1, 0)), inner + "_knee": wx((-0.3, -1, 0))}

    def feet(p, plant_spec, inner_spec):
        put(p, plant, plant_spec)
        put(p, inner, inner_spec)
        return p

    def planted(raise_deg):
        # the same spot for every frame on the ground, toes turned into the cut
        spec = foot(-s * 0.50, -0.08, raise_deg, s * 24)
        return spec

    def air(x, y, z, pitch, yaw):
        return (-s * x, y, z), (pitch, s * yaw)

    # free (left) arm: inside of a left cut, outside of a right cut
    if s > 0:
        free = {0: (0.26, 0.18, 0.95), 1: (0.44, 0.02, 1.08), 3: (0.56, -0.08, 1.16),
                5: (0.40, 0.14, 1.04), 7: (0.36, 0.24, 1.08), 9: (0.30, -0.12, 1.10)}
        free_elbow = {0: (0.3, 1, -0.6), 1: (0.8, 0.5, -0.3), 3: (1, 0.3, 0.0),
                      5: (0.6, 0.9, -0.2), 7: (0.3, 1, -0.3), 9: (0.5, 0.8, -0.5)}
    else:
        free = {0: (0.22, -0.26, 1.04), 1: (0.40, -0.10, 1.08), 3: (0.50, 0.08, 1.10),
                5: (0.24, -0.28, 1.34), 7: (0.14, -0.30, 1.36), 9: (0.32, -0.10, 1.15)}
        free_elbow = {0: (0.4, 1, -0.6), 1: (0.9, 0.5, -0.3), 3: (1, 0.5, 0.0),
                      5: (1, 0.2, -0.4), 7: (1, 0.1, -0.5), 9: (0.5, 0.8, -0.6)}
    # ball arm: the wrist leaves the fixed tuck as the body loads and drives
    ball = {0: (0.0, -0.03, 0.02), 1: (0.02, 0.02, -0.06), 3: (0.03, 0.04, -0.09),
            5: (-0.04, -0.09, 0.05), 7: (-0.05, -0.05, 0.08), 9: (0.0, 0.07, -0.05)}
    ball_elbow = {0: (0, -0.1, 0), 1: (-0.1, 0.1, 0.1), 3: (-0.2, 0.3, 0.2),
                  5: (0.1, -0.5, 0), 7: (0.1, -0.4, -0.1), 9: (-0.1, 0.4, 0.1)}

    if s < 0:  # ball arm on the inside of the turn: keep the hand clear of the rising thigh
        ball[3] = (ball[3][0], ball[3][1], ball[3][2] + 0.10)
        ball[5] = (ball[5][0], ball[5][1], ball[5][2] + 0.05)

    def pose(f, p):
        return arms(p, free[f], free_elbow[f], ball[f], ball_elbow[f])

    # 0: last running stride, the plant foot already swinging out
    entry = feet(torso(0.0, 0.03, 0.87, 14, 0, 0, 0, 0, 0),
                 air(0.26, 0.04, 0.22, -20, 8), foot(-s * -0.10, -0.14, 0, 0))
    # 1: wide outer-foot plant
    touch = feet(torso(0.05, 0.05, 0.79, 16, 8, 2, 4, 4, 14),
                 planted(0), air(-0.08, 0.04, 0.22, -30, 4))
    # 3: lowest, weight stacked inside the plant foot, inner foot picked up
    deep = feet(torso(0.08, 0.06, 0.68, 24, 17, 6, 8, 8, 26),
                planted(0), air(-0.06, -0.02, 0.27, -35, 18))
    # 5: drive out of the plant, inner foot reaching into the new line
    drive = feet(torso(-0.05, 0.0, 0.76, 28, 21, 16, 6, 6, 14),
                 planted(32), air(-0.28, -0.24, 0.25, -5, 30))
    # 7: inner foot down, plant leg whipping through
    land = feet(torso(-0.12, -0.02, 0.80, 27, 18, 18, 4, -4, 8),
                air(0.22, 0.20, 0.32, -50, 20), foot(-s * -0.30, -0.24, 0, s * 22))
    # 9: first stride on the new line, still leaning in
    exit_ = feet(torso(-0.09, -0.01, 0.83, 23, 12, 12, 2, -6, 4),
                 air(0.10, -0.18, 0.30, -15, 14), foot(-s * -0.24, 0.04, 8, s * 16))

    keys = [(0.0, pose(0, entry), "smooth"), (1 / FPS, pose(1, touch), "out"),
            (3 / FPS, pose(3, deep), "smooth"), (5 / FPS, pose(5, drive), "in"),
            (7 / FPS, pose(7, land), "linear"), (9 / FPS, pose(9, exit_), "smooth")]
    return dict(action="PlantCutLeft" if s > 0 else "PlantCutRight", duration=0.30, loop=False,
                keys=keys, marks={"plant foot down": 1, "lowest": 3, "push-off": 5,
                                  "inside foot lands": 7, "new line": 9})


# ---------------------------------------------------------------- run start
def run_start():
    """From the idle stance: drop the pads, drive off the back (right) foot,
    two quick steps (right, then left) with the pads low."""
    def torso(hy, hz, pitch, yaw, roll=0.0):
        return {"hips": (0.0, hy, hz), "hips_rot": (pitch, roll, yaw),
                "chest": (5, 0, -yaw * 1.6), "upper": (2, 0, -yaw * 0.6),
                "head": (-pitch * 0.85, 0, 0),
                "l_knee": (0.15, -1, 0), "r_knee": (-0.15, -1, 0)}

    def feet(p, left, right):
        put(p, "l", left)
        put(p, "r", right)
        return p

    idle = feet(torso(IDLE_HIPS[1], IDLE_HIPS[2], 5, 0),
                (IDLE_L_FOOT, (0, 12)), (IDLE_R_FOOT, (0, -12)))
    idle["hips"] = IDLE_HIPS
    arms(idle, (0, 0, 0), (0, 0, 0), (-0.03, 0.02, -0.13), (-0.1, 0.1, 0))
    idle["l_hand"], idle["l_elbow"], idle["l_fingers"] = IDLE_L_HAND, (0.3, 1, -0.3), 1.0

    # 2: pads drop, weight tips over the front foot
    load = feet(torso(-0.02, 0.73, 36, -4),
                foot(IDLE_L_FOOT[0], IDLE_L_FOOT[1], 6, 12), foot(IDLE_R_FOOT[0], IDLE_R_FOOT[1], 34, -12))
    arms(load, (0.26, -0.24, 1.12), (0.7, 0.8, -0.3), (0.01, 0.04, -0.04), (-0.1, 0.2, 0))
    # 4: right knee drives through, left pushes
    drive1 = feet(torso(-0.07, 0.77, 40, 6),
                  foot(0.205, 0.08, 24, 8), ((-0.11, -0.12, 0.33), (-25, 0)))
    arms(drive1, (0.20, -0.38, 1.22), (0.8, 0.5, -0.7), (-0.03, 0.15, -0.08), (0, 0.6, 0.1))
    # 5: first step lands under the pads
    step1 = feet(torso(-0.07, 0.76, 39, 6),
                 foot(0.19, 0.20, 46, 4), foot(-0.11, -0.18))
    arms(step1, (0.21, -0.36, 1.18), (0.8, 0.6, -0.7), (-0.03, 0.12, -0.07), (0, 0.5, 0.1))
    # 7: left knee drives through
    drive2 = feet(torso(-0.07, 0.79, 35, -6),
                  ((0.11, -0.04, 0.35), (-30, 0)), foot(-0.11, 0.07, 18))
    arms(drive2, (0.32, 0.14, 1.00), (0.3, 1, -0.3), (0.0, -0.08, 0.05), (0, -0.4, 0))
    # 9: second step lands
    step2 = feet(torso(-0.05, 0.81, 30, -6),
                 foot(0.11, -0.22), foot(-0.11, 0.33, 44))
    arms(step2, (0.30, 0.25, 0.98), (0.3, 1, -0.3), (0.0, -0.11, 0.09), (0, -0.5, 0))
    # 10: into the run
    run = feet(torso(-0.04, 0.83, 27, -4),
               foot(0.11, -0.09), ((-0.11, 0.42, 0.27), (-45, 0)))
    arms(run, (0.28, 0.22, 0.98), (0.3, 1, -0.4), (0.0, -0.08, 0.07), (0, -0.4, 0))

    keys = [(0.0, idle, "smooth"), (2 / FPS, load, "out"), (4 / FPS, drive1, "linear"),
            (5 / FPS, step1, "in"), (7 / FPS, drive2, "linear"), (9 / FPS, step2, "linear"),
            (10 / FPS, run, "linear")]
    return dict(action="RunStart", duration=10 / FPS, loop=False, keys=keys, fix=dict(plant=True),
                marks={"pads drop": 2, "first step (right)": 5, "second step (left)": 9})


# ---------------------------------------------------------------- run stop
def run_stop():
    """Running stride into a right-heel dig: shoulders and hips sit back behind
    the foot, which then stays put while the body rides forward over it and a
    left step squares him up."""
    def torso(hy, hz, pitch, yaw, head=None, roll=0.0):
        return {"hips": (0.0, hy, hz), "hips_rot": (pitch, roll, yaw),
                "chest": (4, 0, -yaw), "head": (-pitch * 0.7 if head is None else head, 0, 0),
                "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}

    def feet(p, left, right):
        put(p, "l", left)
        put(p, "r", right)
        return p

    run = feet(torso(0.02, 0.87, 17, 4),
               foot(0.11, -0.16), ((-0.11, 0.30, 0.28), (-45, 0)))
    arms(run, (0.28, 0.20, 0.96), (0.3, 1, -0.4), (0.0, -0.08, 0.06), (0, -0.4, 0))
    # 2: right heel stabs in front, toes up, shoulders thrown back behind the hips
    dig = feet(torso(0.06, 0.81, -6, -8, head=8),
               foot(0.13, 0.12, 22), ((-0.14, -0.30, 0.135), (30, -16)))
    dig["chest"] = (-4, 0, 8)
    arms(dig, (0.32, -0.28, 1.14), (0.9, 0.4, -0.3), (-0.02, 0.02, -0.02), (-0.1, 0.1, 0))
    # 4: the brake: hips drop back behind the heel, the sole rolls flat. From
    # here the right foot does not move: the body comes over it, not the reverse.
    sit = feet(torso(0.08, 0.70, -12, -14, head=12),
               foot(0.14, 0.19, 36, 4), foot(*BRAKE_FOOT, 0, -16))
    sit["chest"] = (-2, 0, 12)
    arms(sit, (0.46, -0.34, 1.24), (1, 0.3, -0.2), (-0.05, -0.08, -0.04), (-0.3, -0.3, 0))
    # 6: left heel comes through for the second brake step, the body rides forward
    step = feet(torso(-0.02, 0.73, 2, -6),
                ((0.21, -0.16, 0.125), (20, 14)), foot(*BRAKE_FOOT, 0, -16))
    arms(step, (0.48, -0.20, 1.14), (1, 0.4, -0.2), (-0.03, -0.02, -0.08), (-0.2, 0, 0))
    # 8: left foot down level with the right, the chest rocks forward over them
    catch = feet(torso(-0.11, 0.78, 18, -2),
                 foot(0.20, -0.20, 0, 12), foot(*BRAKE_FOOT, 0, -16))
    arms(catch, (0.38, -0.14, 0.98), (0.8, 0.7, -0.4), (0.02, 0.03, -0.09), (0, 0.2, 0))
    # 10: settled, ready to stand or go again
    ready = feet(torso(-0.12, 0.85, 10, 0),
                 foot(0.20, -0.20, 0, 12), foot(*BRAKE_FOOT, 0, -16))
    arms(ready, (0.32, -0.08, 0.95), (0.4, 1, -0.3), (-0.02, 0.02, -0.09), (-0.1, 0.1, 0))

    keys = [(0.0, run, "smooth"), (2 / FPS, dig, "out"), (4 / FPS, sit, "out"),
            (6 / FPS, step, "smooth"), (8 / FPS, catch, "smooth"), (10 / FPS, ready, "out")]
    return dict(action="RunStop", duration=10 / FPS, loop=False, keys=keys, fix=dict(soften=30.0, plant=True),
                marks={"right heel digs": 2, "lowest": 4, "left heel": 6, "both feet down": 8,
                       "settled": 10})


CLIPS = {
    "plant_cut_left": lambda: plant_cut(+1),
    "plant_cut_right": lambda: plant_cut(-1),
    "run_start": run_start,
    "run_stop": run_stop,
}
