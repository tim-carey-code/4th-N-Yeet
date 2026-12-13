"""Batch 2 clip definitions (issue #497). Character space: forward -Y, left +X, up +Z.

Each builder returns dict(action, duration, loop, keys, marks). keys is the
list keyrig.sample() reads: (time_s, pose, ease into this key). marks are the
named key frames reported in the notes (30 fps frame numbers).
"""
import math

from mathutils import Euler, Vector

FPS = 30
HIPS_REST = Vector((0, 0.027, 0.919))
ANKLE = 0.106


def heel(angle):
    """Ankle height that keeps the ball of the foot on the turf with the heel
    raised by angle degrees (foot pitch -angle)."""
    return 0.023 + 0.182 * math.sin(math.radians(27.1 + angle))


def rot(e):
    return Euler([math.radians(v) for v in e], "XYZ").to_matrix()


def body(pose, local):
    """A point given relative to the rest hips, carried by the pose's hips."""
    hips = Vector(pose.get("hips", HIPS_REST))
    r = rot(pose.get("hips_rot", (0, 0, 0)))
    return tuple(hips + r @ (Vector(local) - HIPS_REST))


def body_dir(pose, d):
    return tuple(rot(pose.get("hips_rot", (0, 0, 0))) @ Vector(d))


def yaw_pt(yaw, local):
    """A floor point turned about the origin by yaw degrees."""
    return tuple(rot((0, 0, yaw)) @ Vector(local))


# Ball carried high and tight in the right arm: wrist at the front of the ribs,
# elbow pinned back against the side.
BALL_HAND = (-0.10, -0.16, 1.19)
BALL_ELBOW = (-0.5, 0.6, -1.0)
# Free left arm in a running swing.
FREE_HAND_FWD = (0.22, -0.30, 1.05)
FREE_HAND_BACK = (0.24, 0.22, 0.92)
FREE_ELBOW = (0.3, 1.0, -0.6)


def carry(pose, free=None, free_elbow=FREE_ELBOW):
    """Adds the right-arm ball tuck (and the left arm) in the pose's body frame."""
    pose["r_hand"] = body(pose, BALL_HAND)
    pose["r_elbow"] = body_dir(pose, BALL_ELBOW)
    pose["r_fingers"] = 2.0
    pose["l_hand"] = body(pose, free or FREE_HAND_FWD)
    pose["l_elbow"] = body_dir(pose, free_elbow)
    return pose


def run_pose(lead="l", yaw=0.0, hips_z=0.89, lean=12):
    """Mid-stride run pose for the start/end of carrier moves."""
    p = {"hips": (0, 0.03, hips_z), "hips_rot": (lean, 0, yaw), "chest": (3, 0, 0),
         "head": (-12, 0, 0)}
    front = yaw_pt(yaw, (0.10, -0.18, ANKLE))
    back = yaw_pt(yaw, (-0.10, 0.30, 0.24))
    if lead == "l":
        p["l_foot"], p["r_foot"] = front, back
        p["r_foot_rot"] = (-35, yaw)
        p["l_foot_rot"] = (0, yaw)
    else:
        p["r_foot"], p["l_foot"] = (-front[0], front[1], front[2]), (-back[0], back[1], back[2])
        p["l_foot_rot"] = (-35, yaw)
        p["r_foot_rot"] = (0, yaw)
    p["l_knee"] = yaw_pt(yaw, (0.1, -1, 0))
    p["r_knee"] = yaw_pt(yaw, (-0.1, -1, 0))
    return carry(p, FREE_HAND_BACK if lead == "l" else FREE_HAND_FWD)


# ---------------------------------------------------------------- stance
def stance_three_point():
    """Right hand down, right foot back, flat back, eyes up. One slow breath."""
    def pose(breath):
        p = {
            "hips": (0, 0.22, 0.60 + 0.006 * breath),
            "hips_rot": (84, 0, 0),
            "spine": (8 - 1.5 * breath, 0, 0), "chest": (8 - 1.5 * breath, 0, 0),
            "upper": (6 - 1.0 * breath, 0, 0),
            "neck": (-45, 0, 0), "head": (-42, 0, 0),
            "l_foot": (0.24, -0.02, ANKLE), "l_foot_rot": (0, 8), "l_knee": (0.35, -1, 0),
            "r_foot": (-0.22, 0.30, heel(22)), "r_foot_rot": (-22, -6), "r_knee": (-0.35, -1, 0),
            # down hand: wrist just above the turf in front of the right shoulder
            "r_hand": (-0.18, -0.46, 0.14 + 0.004 * breath), "r_elbow": (-0.4, 0.8, 0.0),
            "r_wrist": (70, 0, 0), "r_fingers": 0.6,
            # off forearm rests across the left thigh
            "l_hand": (0.20, -0.30, 0.46), "l_elbow": (0.9, 0.3, 0.2),
            "l_fingers": 1.2,
        }
        return p
    keys = [(0.0, pose(0), "smooth"), (0.75, pose(1), "smooth"), (1.5, pose(0), "smooth")]
    return dict(action="StanceThreePoint", duration=1.5, loop=True, keys=keys,
                marks={"breath in peak": 22})


# ---------------------------------------------------------------- dropback
def qb_dropback():
    """Choppy backpedal, ball held at the chest in both hands. Four steps per loop
    (two per foot), so each foot is planted 0.2 s and sweeps 0.36 m: matches about
    1.8 m/s of backwards travel at 1x playback."""
    T = 0.8
    step = T / 4
    sweep = 0.36
    lift = 0.07
    frames = int(round(T * FPS))
    keys = []

    def foot(phase, x):
        # phase 0..1 over one foot cycle (0.4 s): contact half then swing half
        if phase < 0.5:
            u = phase / 0.5
            y = 0.18 - sweep * u
            return (x, y, ANKLE + 0.01), (-12, 0)
        u = (phase - 0.5) / 0.5
        s = u * u * (3 - 2 * u)
        y = -0.18 + sweep * s
        return (x, y, ANKLE + 0.01 + lift * math.sin(math.pi * u)), (-12 - 10 * math.sin(math.pi * u), 0)

    for f in range(frames + 1):
        t = f / FPS
        cyc = (t % (2 * step)) / (2 * step)
        lf, lrot = foot(cyc, 0.13)
        rf, rrot = foot((cyc + 0.5) % 1.0, -0.13)
        bob = math.cos(2 * math.pi * t / step)  # one dip per step, lowest at plant
        twist = 4 * math.sin(2 * math.pi * t / (2 * step))
        p = {"hips": (0, 0.06, 0.845 + 0.012 * bob), "hips_rot": (12, 0, twist),
             "chest": (4, 0, -twist * 1.4), "upper": (2, 0, -twist * 0.4),
             "neck": (-6, 0, 0), "head": (-6, 0, 0),
             "l_foot": lf, "l_foot_rot": lrot, "r_foot": rf, "r_foot_rot": rrot,
             "l_knee": (0.15, -1, 0), "r_knee": (-0.15, -1, 0)}
        # ball at the chest: right hand behind the ball, left hand on its front
        p["r_hand"] = body(p, (-0.05, -0.25, 1.21))
        p["r_elbow"] = body_dir(p, (-1, 0.5, -0.9))
        p["l_hand"] = body(p, (0.05, -0.27, 1.14))
        p["l_elbow"] = body_dir(p, (1, 0.5, -0.9))
        p["r_fingers"] = 1.25
        p["l_fingers"] = 1.25
        keys.append((t, p, "linear"))
    return dict(action="QBDropback", duration=T, loop=True, keys=keys,
                marks={"left plant": 0, "right plant": 3, "left plant 2": 6, "right plant 2": 9,
                       "(steps every 6 frames from frame 0)": 0})


# ---------------------------------------------------------------- juke
def juke(side):
    """side +1 = cut left (plant right foot), -1 = cut right (plant left foot).
    Ball stays in the right arm both ways."""
    s = side
    plant = "r" if s > 0 else "l"
    other = "l" if s > 0 else "r"

    def mirror_x(v):
        return (v[0] * -s, v[1], v[2])  # x given for a left cut's plant side (right = -x)

    start = run_pose(lead=other)
    load = {"hips": (0.05 * s, 0.04, 0.80), "hips_rot": (14, 16 * s, 6 * s),
            "chest": (4, 4 * s, 8 * s), "head": (-14, -14 * s, 10 * s),
            plant + "_foot": mirror_x((0.40, -0.06, ANKLE)), plant + "_foot_rot": (0, 18 * s),
            plant + "_knee": mirror_x((0.6, -1, 0)),
            other + "_foot": mirror_x((-0.02, 0.04, 0.26)), other + "_foot_rot": (-15, 0),
            other + "_knee": mirror_x((-0.4, -1, 0))}
    deep = dict(load)
    deep.update({"hips": (0.08 * s, 0.04, 0.75), "hips_rot": (16, 22 * s, 10 * s),
                 "chest": (6, 6 * s, 10 * s),
                 other + "_foot": mirror_x((-0.18, -0.02, 0.22))})
    push = {"hips": (0.06 * s, 0.03, 0.84), "hips_rot": (14, 14 * s, 14 * s),
            "chest": (4, 2 * s, 6 * s), "head": (-12, -6 * s, 6 * s),
            plant + "_foot": mirror_x((0.30, 0.10, 0.16)), plant + "_foot_rot": (-30, 10 * s),
            plant + "_knee": mirror_x((0.4, -1, 0)),
            other + "_foot": mirror_x((-0.36, -0.10, ANKLE + 0.01)), other + "_foot_rot": (0, 12 * s),
            other + "_knee": mirror_x((-0.5, -1, 0))}
    end = run_pose(lead=other)
    end[other + "_foot"] = mirror_x((-0.12, -0.12, ANKLE))
    # free arm flies out to the cut side for balance
    free_load = (0.42, -0.10, 1.12) if s > 0 else (0.02, -0.34, 1.02)
    for p, free in ((load, free_load), (deep, free_load), (push, (0.30, -0.25, 1.05))):
        carry(p, free, (0.6, 0.8, -0.3))
    keys = [(0.0, start, "smooth"), (0.10, load, "out"), (0.167, deep, "smooth"),
            (0.267, push, "in"), (0.40, end, "smooth")]
    return dict(action="JukeLeft" if s > 0 else "JukeRight", duration=0.40, loop=False, keys=keys,
                marks={"plant (foot down)": 3, "plant (deepest load)": 5, "push-off": 8,
                       "new line, back to run": 12})


# ---------------------------------------------------------------- spin
def spin_move():
    """Tight 360 to the left (counter-clockwise from above, same way as
    CarrierMoves.spin_angle()), pivoting on the left foot, ball tucked in the
    right arm. The full 360 is on the Hips: see the clip notes."""
    marks = {"plant": 2, "contact pivot (back to defender)": 7, "right foot lands": 10,
             "exit facing upfield": 15}

    def pivot_pose(yaw, hips_z, lean, r_local, r_lift, head_lead, l_heel=-25):
        p = {"hips": (0, 0.0, hips_z), "hips_rot": (lean, 0, yaw),
             "chest": (6, 0, 6), "neck": (-8, 0, head_lead * 0.4), "head": (-10, 0, head_lead * 0.6),
             "l_foot": yaw_pt(yaw * 0.15, (0.07, -0.06, heel(-l_heel) if l_heel < 0 else ANKLE)), "l_foot_rot": (l_heel, yaw),
             "l_knee": body_dir({"hips_rot": (0, 0, yaw)}, (0.2, -1, 0)),
             "r_foot": yaw_pt(yaw, (r_local[0], r_local[1], ANKLE + r_lift)),
             "r_foot_rot": (-20 if r_lift > 0.03 else 0, yaw),
             "r_knee": body_dir({"hips_rot": (0, 0, yaw)}, (-0.3, -1, 0))}
        return carry(p, (0.30, -0.05, 1.22), (1.0, 0.3, 0.2))

    start = run_pose(lead="l")
    plant = pivot_pose(25, 0.82, 16, (-0.20, 0.22), 0.18, 30, l_heel=0)
    quarter = pivot_pose(110, 0.80, 14, (-0.34, 0.10), 0.14, 40)
    back = pivot_pose(185, 0.80, 12, (-0.30, -0.06), 0.10, 40)
    land = pivot_pose(275, 0.81, 12, (-0.22, -0.12), 0.0, 30)
    exit_ = pivot_pose(330, 0.85, 12, (-0.14, -0.10), 0.0, 12)
    exit_["l_foot"] = yaw_pt(330, (0.10, 0.20, 0.20))
    exit_["l_foot_rot"] = (-25, 330)
    end = run_pose(lead="r", yaw=360)
    keys = [(0.0, start, "smooth"), (0.067, plant, "out"), (0.15, quarter, "linear"),
            (0.233, back, "linear"), (0.333, land, "linear"), (0.40, exit_, "out"),
            (0.50, end, "smooth")]
    return dict(action="SpinMove", duration=0.50, loop=False, keys=keys, marks=marks)


# ---------------------------------------------------------------- catch
def catch_hands():
    """Feet set, hands out in a diamond at chest height, ball meets the hands,
    give, then pull it into the right-arm tuck."""
    feet = {"l_foot": (0.15, -0.10, ANKLE), "r_foot": (-0.15, 0.10, ANKLE),
            "l_foot_rot": (0, 6), "r_foot_rot": (0, -6),
            "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}

    def p(hips_z, lean, extra):
        d = dict(feet)
        d.update({"hips": (0, 0.04, hips_z), "hips_rot": (lean, 0, 0), "head": (-8, 0, 0)})
        d.update(extra)
        return d

    ready = p(0.88, 8, {"r_hand": (-0.22, -0.18, 1.00), "r_elbow": (-0.6, 1, -0.8),
                        "l_hand": (0.22, -0.18, 1.00), "l_elbow": (0.6, 1, -0.8),
                        "r_fingers": 1.0, "l_fingers": 1.0})
    reach = p(0.87, 10, {"r_hand": (-0.13, -0.48, 1.25), "r_elbow": (-0.7, 0.3, -1),
                         "l_hand": (0.13, -0.48, 1.25), "l_elbow": (0.7, 0.3, -1),
                         "r_wrist": (-55, 0, 0), "l_wrist": (-55, 0, 0), "r_fingers": 0.0, "l_fingers": 0.0,
                         "neck": (-4, 0, 0), "head": (4, 0, 0)})
    contact = p(0.86, 9, {"r_hand": (-0.12, -0.45, 1.24), "r_elbow": (-0.7, 0.3, -1),
                          "l_hand": (0.12, -0.45, 1.24), "l_elbow": (0.7, 0.3, -1),
                          "r_wrist": (-50, 0, 0), "l_wrist": (-50, 0, 0),
                          "r_fingers": 0.6, "l_fingers": 0.6, "neck": (-2, 0, 0), "head": (8, 0, 0)})
    give = p(0.85, 6, {"r_hand": (-0.06, -0.28, 1.20), "r_elbow": (-0.8, 0.6, -1),
                       "l_hand": (0.06, -0.30, 1.19), "l_elbow": (0.8, 0.6, -1),
                       "r_fingers": 1.6, "l_fingers": 1.6, "head": (10, 0, 0), "chest": (4, 0, 0)})
    tuck = p(0.86, 10, {"r_hand": BALL_HAND, "r_elbow": BALL_ELBOW, "r_fingers": 2.0,
                        "l_hand": (-0.02, -0.20, 1.14), "l_elbow": (0.9, 0.2, -1), "l_fingers": 1.2,
                        "chest": (6, 0, 8), "head": (-6, 0, 0)})
    keys = [(0.0, ready, "smooth"), (0.133, reach, "out"), (0.20, contact, "linear"),
            (0.30, give, "smooth"), (0.45, tuck, "smooth")]
    return dict(action="CatchHands", duration=0.45, loop=False, keys=keys,
                marks={"hands out": 4, "ball contact": 6, "give / secure": 9, "tucked": 13})


# ---------------------------------------------------------------- stiff arm (#577)
def stiff_arm():
    """Upper-body stiff-arm: free left arm punches straight out with open palm,
    ball arm tucks tight against the ribs, torso leans away."""
    feet = {"l_foot": (0.15, -0.10, ANKLE), "r_foot": (-0.15, 0.10, ANKLE),
            "l_foot_rot": (0, 6), "r_foot_rot": (0, -6),
            "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}

    def p(hips_z, lean, extra):
        d = dict(feet)
        d.update({"hips": (0, 0.04, hips_z), "hips_rot": (lean, 0, 0), "head": (-6, 0, 0)})
        d.update(extra)
        return d

    cock = p(0.87, 10, {"r_hand": BALL_HAND, "r_elbow": BALL_ELBOW, "r_fingers": 2.0,
                        "l_hand": (0.24, -0.22, 1.12), "l_elbow": (0.7, 0.6, -0.9),
                        "l_fingers": 0.4, "chest": (6, 0, 6)})
    extend = p(0.87, 12, {"r_hand": BALL_HAND, "r_elbow": BALL_ELBOW, "r_fingers": 2.0,
                          "l_hand": (0.34, -0.58, 1.24), "l_elbow": (0.3, 0.2, -0.4),
                          "l_wrist": (-45, 0, 0), "l_fingers": 0.0,
                          "chest": (8, -14, -10), "head": (-4, 12, 0)})
    hold = p(0.87, 12, {"r_hand": BALL_HAND, "r_elbow": BALL_ELBOW, "r_fingers": 2.0,
                        "l_hand": (0.35, -0.60, 1.24), "l_elbow": (0.3, 0.2, -0.4),
                        "l_wrist": (-45, 0, 0), "l_fingers": 0.0,
                        "chest": (8, -14, -10), "head": (-4, 12, 0)})
    return_tuck = p(0.88, 10, {"r_hand": BALL_HAND, "r_elbow": BALL_ELBOW, "r_fingers": 2.0,
                               "l_hand": (0.22, -0.18, 1.05), "l_elbow": (0.8, 0.4, -0.8),
                               "l_fingers": 1.2, "chest": (6, 0, 0)})
    keys = [(0.0, cock, "smooth"), (0.10, extend, "out"),
            (0.233, hold, "linear"), (0.367, return_tuck, "smooth")]
    return dict(action="StiffArm", duration=0.367, loop=False, keys=keys,
                marks={"cock": 0, "extend": 3, "hold": 7, "return": 11})


# ---------------------------------------------------------------- ball switch hands (#577)
def ball_switch_hands():
    """Upper-body hand swap: sweeps the ball across the chest from the right
    arm to a tight tuck in the left arm while the legs keep churning."""
    feet = {"l_foot": (0.15, -0.10, ANKLE), "r_foot": (-0.15, 0.10, ANKLE),
            "l_foot_rot": (0, 6), "r_foot_rot": (0, -6),
            "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}

    def p(hips_z, lean, extra):
        d = dict(feet)
        d.update({"hips": (0, 0.04, hips_z), "hips_rot": (lean, 0, 0), "head": (-6, 0, 0)})
        d.update(extra)
        return d

    start_r = p(0.87, 10, {"r_hand": BALL_HAND, "r_elbow": BALL_ELBOW, "r_fingers": 2.0,
                           "l_hand": (0.14, -0.22, 1.08), "l_elbow": (0.7, 0.5, -0.9),
                           "l_fingers": 1.0, "chest": (6, 0, 6)})
    cross = p(0.86, 11, {"r_hand": (-0.04, -0.26, 1.16), "r_elbow": (-0.8, 0.5, -1.0),
                         "l_hand": (0.04, -0.26, 1.16), "l_elbow": (0.8, 0.5, -1.0),
                         "r_fingers": 1.4, "l_fingers": 1.4, "chest": (8, 0, 0)})
    tuck_l = p(0.87, 10, {"l_hand": (-BALL_HAND[0], BALL_HAND[1], BALL_HAND[2]),
                          "l_elbow": (-BALL_ELBOW[0], BALL_ELBOW[1], BALL_ELBOW[2]),
                          "l_fingers": 2.0,
                          "r_hand": (-0.18, -0.20, 1.05), "r_elbow": (-0.8, 0.4, -0.8),
                          "r_fingers": 1.0, "chest": (6, 0, -6)})
    keys = [(0.0, start_r, "smooth"), (0.133, cross, "linear"), (0.30, tuck_l, "smooth")]
    return dict(action="BallSwitchHands", duration=0.30, loop=False, keys=keys,
                marks={"start": 0, "cross": 4, "tucked": 9})


CLIPS = {
    "stance_three_point": stance_three_point,
    "qb_dropback": qb_dropback,
    "juke_left": lambda: juke(+1),
    "juke_right": lambda: juke(-1),
    "spin_move": spin_move,
    "catch_hands": catch_hands,
    "stiff_arm": stiff_arm,
    "ball_switch_hands": ball_switch_hands,
}
