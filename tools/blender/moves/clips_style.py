"""Batch 5 style clips (issue #745): the three style runs, the two trick throws,
the style stiff arm and the jarred fumble. Same conventions as
clips.py: forward -Y, left +X, up +Z, ball in the right hand (a left-handed
player is mirrored at runtime, #632).

Lengths and timings come from the game's data through tuning.py or from the
clip the new one stands in for: the run loops last one stride cycle of the run
(two steps at stride_hz), the stiff arm is as long as stiff_arm, the fumble lasts about
FUMBLE_S.

style_run_backwards is authored FACING BACK (hips turned 180 degrees about the
vertical) and moving toward -Y, so the clip carries the half-turn the coded pose
adds today. qb_throw_through_legs ends with the QB facing back (he throws the
ball between his legs toward -Y, behind him).
"""
import math

from clips import ANKLE, BALL_ELBOW, BALL_HAND, body, body_dir, carry, run_pose, yaw_pt
from clips_batch1 import ball_arm
from clips_qb import (AIM_FINISH, AIM_RELEASE, CARRY_BALL, CARRY_FINGERS, CARRY_L, CARRY_L_AIM,
                      CARRY_L_ELBOW, CARRY_R, CARRY_R_AIM, CARRY_R_ELBOW, L_TUCK, SET_L_BALL,
                      SET_L_YAW, SET_R_BALL, SET_R_YAW, DROP_YAW, at, chest, chest_dir, eyes,
                      hands, on_ball, plant_feet, put_foot, run_hips, run_legs, stride_foot,
                      torso, tracks, yaw_dir)
from clips_tackles import arms
import keyrig
import tuning

FPS = 30
VISUAL = "data/players/player_visual_tuning.tres"

# One stride cycle (two steps) of the run, from the stride rate the game matches
# the run clip's time scale to.
CYCLE_FRAMES = 2 * int(round(1.0 / tuning.value(VISUAL, "stride_hz") * FPS))  # 21.4, made even so both feet land on a frame
CYCLE_S = CYCLE_FRAMES / FPS
RUN_SPEED = 5.0                 # m/s the run loops' feet are made for (qb_scramble_run uses its own)
FUMBLE_S = 0.5


def f(n):
    return n / FPS


def lerp3(a, b, u):
    return tuple(x + (y - x) * u for x, y in zip(a, b))


def smooth(u):
    u = max(0.0, min(1.0, u))
    return u * u * (3 - 2 * u)


def loop_clip(action, frames, make, marks):
    """A loop keyed on every frame from make(t, w), w = phase 0..2pi over the cycle."""
    keys = []
    for n in range(frames + 1):
        t = n / FPS
        keys.append((t, make(t, 2 * math.pi * t / (frames / FPS)), "linear"))
    return dict(action=action, duration=frames / FPS, loop=True, keys=keys, marks=marks)


# ---------------------------------------------------------------- through the legs
TL_HIPS = (0.62, 0.06)  # hips height while running squatted, and how much lower at each pass
TL_PITCH = (8, 6, 6, 2)          # hips, spine, chest, upper-chest pitch: a steady forward lean, no pecking
TL_FOLD = 35  # a little more lean (degrees at the hips) while the hands reach down for the pass
TL_FOOT_X = 0.20  # feet wide apart so the knees clear the arms
TL_KNEE_OUT = 0.25  # knees point out this much (x per unit forward)
TL_WIDE = 0.06  # how far out the receiving hand wraps round the outside of the leg
TL_FRONT = -0.40  # how far in front of the knees the ball hand swings before it goes through
TL_OUT = 0.14  # how far outside the thigh it goes on the way down
TL_LIFT = 0.26  # how high the swing foot rises
TL_RPOLE = (-1.0, 0.2, -0.4)  
TL_LPOLE = (1.0, -0.3, 0.5)  
TL_RX = 0.10  # sideways spread of the two hands at the pass
TL_BACK = -0.06  # the receiving hand swings this far back round the thigh
TL_LOW = 0.0  # and this much lower
TL_GAP = (-0.34, 0.64)  


TL_RUNV = 8.0                    # turf speed the feet are made for: a longer stride, so the lead leg lunges well forward
TL_BALL = (-0.26, 0.50)  # where the ball hand takes the ball under the lead thigh (y, z)
TL_RECV = (-0.14, 0.50)  
TL_ARC = (0.1, 0.2, 0.0)  # mid-pass the hands swing out (x), up (z) and forward (y) so they clear the thighs
TL_RP = ((-0.7, -0.3, -1.0), (-1.0, 0.2, -0.4))  # right elbow pole at the left-lead and right-lead passes
TL_RXS = (-0.26, 0.08)  # ball hand x at the pass: centre and swing with the lead side
TL_LXS = (0.22, 0.1)  # receiving hand x          # where the receiving hand takes it, behind the lead thigh (y, z)


def tl_legs(p, t):
    """Squat-run stride: feet wide, toes turned out, knees only a little out."""
    g = (0.0, TL_RUNV)
    lf = stride_foot(t, CYCLE_S, 0.0, 0.11, g, (TL_FOOT_X, 0.02), 12, (2, 6, 38), TL_LIFT, (0.04, 0.0), 15, carry_v=0.3)
    rf = stride_foot(t, CYCLE_S, CYCLE_S / 2, 0.11, g, (-TL_FOOT_X, 0.02), -12, (2, 6, 38), TL_LIFT, (-0.04, 0.0), 15, carry_v=0.3)
    put_foot(p, "l", lf, (TL_KNEE_OUT, -1, 0.0) if lf["down"] else (TL_KNEE_OUT, -1, 0.5))
    put_foot(p, "r", rf, (-TL_KNEE_OUT, -1, 0.0) if rf["down"] else (-TL_KNEE_OUT, -1, 0.5))


def style_run_through_legs():
    """A squatted run with the basketball through-the-legs on every stride. He
    stays low at a steady lean (the head does not bob) and lunges: each foot
    lands well out in front, and as it does the lead thigh is out in front of
    the hips. The ball hand takes the ball under that thigh from the outside;
    the receiving hand comes in behind the thigh (between the hips and the
    thigh, low) and takes it. The lead leg alternates, so the hands swap roles.
    The right hand keeps the ball (the game's ball is attached to it), so on
    the left-lead pass it carries the ball across between the legs and the
    left hand reaches round behind the left thigh to take it."""
    def make(t, w):
        # the lead foot lands at 0 (left) and 0.5 (right) of the cycle
        peak = 0.5 + 0.5 * math.cos(2 * w)
        dip = peak ** 1.4
        s = math.cos(w)                                  # +1 left leg leads, -1 right
        sway = math.sin(w)
        hips = (0.012 * sway, 0.05, TL_HIPS[0] - TL_HIPS[1] * dip)
        p = {"hips": hips, "hips_rot": (TL_PITCH[0] + TL_FOLD * dip, -2 * sway, 3 * sway),
             "spine": (TL_PITCH[1], 0, -2 * sway), "chest": (TL_PITCH[2], 0, -3 * sway),
             "upper": (TL_PITCH[3], 0, 0)}
        tl_legs(p, t)
        eyes(p, 0.0, 4.0)
        e = smooth(dip)
        tuck = chest(p, (-0.24, -0.26, 1.28))
        rx = TL_RXS[0] + TL_RXS[1] * s                          # under the lead thigh: outside on a right lead, across on a left
        r = lerp3(tuck, (rx, TL_BALL[0], TL_BALL[1]), e)
        arc = math.sin(math.pi * e)
        p["r_hand"] = (r[0] - TL_ARC[0] * arc, r[1] + TL_ARC[2] * arc, r[2] + TL_ARC[1] * arc)
        p["r_elbow"] = chest_dir(p, lerp3((-0.6, 0.6, -1.0), TL_RP[0] if s > 0 else TL_RP[1], e))
        p["r_fingers"] = 2.0
        p["r_wrist"] = (-30 * e, 0, 0)
        swing = math.cos(w - 0.25)
        pump = chest(p, (0.24 - 0.02 * swing, -0.10 + 0.20 * swing, 1.24 - 0.06 * swing))
        lx = TL_LXS[0] + TL_LXS[1] * s                           # behind the lead thigh: inside on a right lead, round the outside on a left
        l = lerp3(pump, (lx, TL_RECV[0], TL_RECV[1]), e)
        p["l_hand"] = (l[0] + TL_ARC[0] * arc, l[1] + TL_ARC[2] * arc, l[2] + TL_ARC[1] * arc)
        p["l_elbow"] = chest_dir(p, TL_LPOLE)
        p["l_fingers"] = 0.8 - 0.3 * dip
        return p
    return loop_clip("StyleRunThroughLegs", CYCLE_FRAMES, make,
                     {"ball passed behind left lead leg": 0,
                      "ball passed behind right lead leg": CYCLE_FRAMES // 2})


# ---------------------------------------------------------------- backwards
BACK_SPEED = 2.3
BACK_CONTACT = 0.17


def back_foot(t, start, center_x, ground):
    s = stride_foot(t, CYCLE_S, start, BACK_CONTACT, (0.0, ground), (center_x, 0.02), 180, (2, 4, 25), 0.16,
                    (0.0, 0.0), 8, carry_v=0.3)
    return s


def style_run_backwards():
    """Backpedalling upfield facing back: short, loose steps with the heels
    kicking up behind him, torso upright and tipped back a little, the ball held
    out at arm's length at his right in showboat style, the off hand waving the
    chasing defenders on. Authored facing +Y (hips turned 180)."""
    def make(t, w):
        swing = math.sin(w)
        bob = math.cos(2 * w - 1.0)
        hips = (0.015 * swing, 0.03, 0.89 - 0.025 * bob)
        # facing back: body-left is world -X
        p = {"hips": hips, "hips_rot": (-4, -2.0 * swing, 180 + 4 * swing),
             "spine": (1, 0, -3 * swing), "chest": (-2, 0, -4 * swing), "upper": (-2, 0, 0)}
        lf = back_foot(t, 0.0, -0.10, BACK_SPEED)
        rf = back_foot(t, CYCLE_S / 2, 0.10, BACK_SPEED)
        put_foot(p, "l", lf, (0.1, 1, 0.0) if lf["down"] else (0.1, 1, 0.5))
        put_foot(p, "r", rf, (-0.1, 1, 0.0) if rf["down"] else (-0.1, 1, 0.5))
        # looks over the chasing pack: head straight at the camera, a loose nod
        p["neck"] = (2, 0, 0)
        p["head"] = (2 - 3 * bob, 0, 4 * swing)
        # ball arm out wide and low like a trophy, bobbing a little with the steps
        p["r_hand"] = body(p, (-0.58, -0.22 + 0.02 * bob, 1.30 + 0.03 * bob))
        p["r_elbow"] = body_dir(p, (-0.6, 0.6, -0.2))
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0, 0, 0)
        # off arm beckons: forearm up and waving
        wave = math.sin(2 * w)
        p["l_hand"] = body(p, (0.42 + 0.06 * wave, -0.18, 1.62 + 0.06 * math.cos(2 * w)))
        p["l_elbow"] = body_dir(p, (1.0, 0.4, -0.1))
        p["l_fingers"] = 0.6
        return p
    return loop_clip("StyleRunBackwards", CYCLE_FRAMES, make,
                     {"left foot lands": 0, "right foot lands": CYCLE_FRAMES // 2})


# ---------------------------------------------------------------- dance
def style_run_dance():
    """A high-energy dancing run: the hips swing side to side one way per step
    cycle, the chest turns against them, the knees pump, the off arm pumps a
    fist overhead on the beat while the ball arm swings out wide. Bouncier
    than the run and a touch looser. The feet stay flat and point where the
    knees point (the pelvis swings over a planted foot, the foot does not roll
    or twist with it), so the ankles stay in their natural range."""
    def make(t, w):
        swing = math.sin(w)
        bounce = 0.5 + 0.5 * math.cos(2 * w - 1.0)   # up on each landing
        hips = (0.06 * swing, 0.03, 0.83 + 0.08 * bounce)
        p = {"hips": hips, "hips_rot": (8, 5 * swing, 13 * swing),
             "spine": (3, -2 * swing, -8 * swing), "chest": (2, -2 * swing, -10 * swing),
             "upper": (0, -2 * swing, -4 * swing)}
        run_legs(p, t, CYCLE_S, RUN_SPEED, lift=0.36)
        # knees point the way the feet point, not the way the swaying pelvis does
        for side, sign in (("l", 1), ("r", -1)):
            yaw = p[side + "_foot_rot"][1]
            p[side + "_knee"] = (p[side + "_knee"][0] * 0 + yaw_dir(yaw, 0.0)[0] + 0.10 * sign,
                                 yaw_dir(yaw, 0.0)[1], p[side + "_knee"][2])
        eyes(p, 0.0, 4.0)
        p["head"] = (p["head"][0], 8 * swing, p["head"][2])
        # one fist up while the ball arm swings out wide, then they trade
        up = smooth(0.5 + 0.5 * math.sin(w + 0.5))
        out = 1.0 - up
        p["r_hand"] = chest(p, lerp3((-0.24, -0.26, 1.28), (-0.62, -0.30, 1.40), out))
        p["r_elbow"] = chest_dir(p, lerp3((-0.6, 0.6, -1.0), (-1.0, 0.3, -0.3), out))
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0, 0, 0)
        p["l_hand"] = chest(p, lerp3((0.30, -0.12, 1.05), (0.40, -0.12, 1.72), up))
        p["l_elbow"] = chest_dir(p, lerp3((0.5, 1.0, -0.6), (1.0, 0.4, 0.0), up))
        p["l_fingers"] = 1.8
        return p
    return loop_clip("StyleRunDance", CYCLE_FRAMES, make,
                     {"left foot lands": 0, "right foot lands": CYCLE_FRAMES // 2})


# ---------------------------------------------------------------- trick throws
def trick_throw(name, action, n, release, k):
    """Like clips_qb.standing_throw but each track may carry the feet's own balls
    (r_ball, r_yaw, r_raise) and a world-space hand mix. k holds the tracks."""
    keys = []
    for fr in range(n + 1):
        c = at(k, fr)
        p = {"hips": c["hips"], "hips_rot": c["hips_rot"], "spine": c["spine"],
             "chest": c["chest"], "upper": c["upper"]}
        plant_feet(p, c["l_ball"], c["l_yaw"], c["l_raise"], c["l_lift"],
                   c["r_ball"], c["r_yaw"], c["r_raise"], c["l_knee"], c["r_knee"])
        eyes(p, c["look_yaw"], c["look_pitch"])
        if "r_lift" in c:
            x, y, z = p["r_foot"]
            p["r_foot"] = (x, y, z + c["r_lift"])
            p["r_toes_free"] = 1.0 if c["r_lift"] > 0.005 else 0.0
        for side in ("r", "l"):
            local = chest(p, c[side])
            if side + "_w" in c:                       # world-space hand, mixed in by side_mix
                local = lerp3(local, c[side + "_w"], c[side + "_mix"])
            p[side + "_hand"] = local
            p[side + "_elbow"] = chest_dir(p, c[side + "_elbow"])
            aim = c[side + "_aim"]
            p[side + "_hand_aim"] = chest_dir(p, aim[:3]) + chest_dir(p, aim[3:])
        p["r_fingers"], p["l_fingers"] = c["r_fingers"], c["l_fingers"]
        keys.append((fr / FPS, p, "linear"))
    return dict(action=action, duration=n / FPS, loop=False, keys=keys,
                marks={"release": release})


BB_Y = 0.31                     # how far behind the spine the ball hand swings (chest frame)
BB_ELB = (-1.0, 0.8, -0.2)       # elbow pole while the arm is round the back: out to the right and back


def qb_throw_behind_back():
    """The ball goes round the back. From the set stance the right hand takes the
    ball down off the chest, the off hand lets go, the arm swings back behind the
    spine at the waist while the shoulders turn away, then the hips come round and
    the hand flicks the ball out past the left hip toward -Y (release at frame 10)
    and finishes pointing across the body."""
    n, rel = 17, 10
    k = tracks(
        hips={0: (0.0, 0.03, 0.80), 4: (-0.02, 0.07, 0.785), 7: (-0.03, 0.10, 0.78), 9: (0.0, 0.0, 0.78),
              10: (0.02, -0.05, 0.78), 13: (0.05, -0.13, 0.78), 17: (0.05, -0.13, 0.79)},
        hips_rot={0: (10, -4, DROP_YAW), 4: (12, -6, -72), 7: (14, -8, -78), 9: (6, 0, -56),
                  10: (2, 4, -44), 11: (2, 4, -32), 13: (12, 6, -8), 17: (13, 4, 0)},
        spine={0: (2, 0, 0), 4: (4, -2, -6), 7: (6, -4, -12), 9: (0, 2, 0), 10: (-2, 4, 2), 11: (-2, 4, 4), 13: (3, 3, 6),
               17: (3, 2, 4)},
        chest={0: (3, 2, 5), 4: (6, -2, -12), 7: (8, -6, -20), 9: (0, 4, 2), 10: (-2, 6, 6), 11: (-2, 6, 10), 13: (5, 4, 12),
               17: (5, 3, 8)},
        upper={0: (1, 0, 0), 4: (3, -2, -8), 7: (5, -4, -16), 9: (0, 3, 2), 10: (-2, 4, 6), 11: (-2, 4, 8), 13: (3, 2, 10),
               17: (3, 1, 6)},
        look_yaw={0: 0.0, 17: 0.0}, look_pitch={0: 0.0, 17: 0.0},
        l_ball={0: SET_L_BALL, 1: SET_L_BALL, 7: (0.04, -0.52), 17: (0.04, -0.52)},
        l_yaw={0: SET_L_YAW, 7: -26.0, 17: -24.0},
        l_raise={0: 0.0, 1: 8.0, 4: 6.0, 7: 0.0, 17: 0.0},
        l_lift={0: 0.0, 1: 0.0, 4: 0.07, 6: 0.05, 7: 0.0, 17: 0.0},
        r_ball={0: SET_R_BALL, 17: SET_R_BALL},
        r_yaw={0: SET_R_YAW, 10: SET_R_YAW, 13: -42.0, 17: -40.0},
        r_raise={0: 0.0, 10: 0.0, 11: 8.0, 13: 30.0, 14: 36.0, 17: 36.0},
        l_knee={0: yaw_dir(-30, 0.1), 4: yaw_dir(-30, 0.4), 7: yaw_dir(-25, 0.1), 17: yaw_dir(-25, 0.1)},
        r_knee={0: yaw_dir(-76, 0.1), 7: yaw_dir(-72, 0.0), 13: yaw_dir(-35, -0.3), 17: yaw_dir(-35, -0.3)},
        # right hand, chest frame: tuck, drop to the hip, behind the spine, out past the left hip
        # The shoulder sits at (-0.185, 0.05, 1.447) in this frame and the whole arm is only 0.5 m
        # long, so the hand stays within that of it: round the back to the middle of the lower back.
        r={0: CARRY_R, 1: (-0.30, -0.22, 1.30), 3: (-0.40, -0.08, 1.20), 5: (-0.42, 0.20, 1.14),
           7: (-0.24, BB_Y, 1.10), 9: (-0.16, BB_Y, 1.10), 10: (0.02, BB_Y, 1.12),
           11: (0.08, BB_Y - 0.02, 1.14), 13: (-0.10, 0.30, 1.06), 15: (-0.30, 0.18, 0.98), 17: (-0.30, 0.02, 1.00)},
        r_elbow={0: CARRY_R_ELBOW, 3: (-0.8, 0.4, -0.8), 5: BB_ELB, 7: BB_ELB, 9: BB_ELB, 11: BB_ELB,
                 13: BB_ELB, 17: (-0.8, 0.6, -0.8)},
        r_aim={0: CARRY_R_AIM, 1: CARRY_R_AIM, 2: (0.2, -0.8, 0.5, 0.9, -0.1, 0.0),
               3: (0.2, -0.95, -0.2, 0.95, 0.0, 0.2), 4: (0.2, -0.4, -0.9, 0.95, -0.2, 0.0),
               5: (0.2, 0.3, -0.9, 0.8, -0.6, 0.0), 7: (0.7, 0.2, -0.7, 0.2, -0.95, 0.0),
               9: (0.9, 0.1, -0.4, 0.1, -0.9, 0.4), 10: (0.8, -0.5, -0.2, -0.1, -0.7, 0.7),
               11: (0.5, -0.9, 0.0, -0.3, -0.2, 0.9), 13: (0.35, -0.65, -0.5, -0.6, 0.3, 0.5),
               17: AIM_FINISH},
        l={0: CARRY_L, 3: (0.30, -0.30, 1.30), 5: (0.58, -0.22, 1.34), 7: (0.60, -0.20, 1.30),
           10: (0.40, -0.10, 1.16), 13: (0.30, -0.04, 1.10), 17: (0.29, -0.06, 1.12)},
        l_elbow={0: CARRY_L_ELBOW, 3: (0.6, 0.0, -0.6), 5: (0.5, 0.2, -1), 7: (0.5, 0.2, -1),
                 10: (0.7, 0.8, -0.6), 17: (0.6, 0.8, -0.7)},
        l_aim={0: CARRY_L_AIM, 2: (0.0, -0.65, 0.4, -0.57, 0.6, -0.2), 4: (0.5, -0.6, 0.3, -0.5, 0.5, -0.7),
               5: (1.0, -0.15, -0.05, 0.0, 0.3, -1.0), 7: (1.0, -0.15, -0.05, 0.0, 0.3, -1.0),
               10: L_TUCK, 17: L_TUCK},
        r_fingers={0: CARRY_FINGERS, 3: 1.6, 9: 1.6, 10: 0.8, 11: 0.4, 17: 0.9},
        l_fingers={0: CARRY_FINGERS, 1: CARRY_FINGERS, 3: 0.4, 7: 0.4, 10: 1.4, 17: 1.4},
    )
    return trick_throw("qb_throw_behind_back", "QBThrowBehindBack", n, rel, k)


# Feet for the through-the-legs throw: both feet hop round with him and land wide.
TL_L_BALL = (-0.30, 0.10)
TL_R_BALL = (0.30, 0.10)


def qb_throw_through_legs():
    """The QB hops round to turn his back on the target, spreads his feet, folds
    right over and swings the ball back between his knees in both hands, releases
    it out behind him toward -Y (frame 9), then pops back up with his head turned
    to watch it. He ends facing +Y."""
    n, rel = 20, 9
    HIPS_FOLD = 72
    k = tracks(
        hips={0: (0.0, 0.03, 0.80), 2: (0.0, 0.03, 0.86), 4: (0.0, 0.05, 0.84), 5: (0.0, 0.07, 0.76),
              8: (0.0, 0.10, 0.70), 9: (0.0, 0.09, 0.70), 13: (0.0, 0.06, 0.80), 20: (0.0, 0.04, 0.84)},
        hips_rot={0: (10, -4, DROP_YAW), 2: (8, 0, -110), 4: (10, 0, -170), 5: (30, 0, -180), 7: (HIPS_FOLD, 0, -180),
                  8: (HIPS_FOLD + 6, 0, -180), 9: (HIPS_FOLD + 4, 0, -180), 12: (40, 0, -180), 14: (22, 0, -180),
                  20: (12, 0, -180)},
        spine={0: (2, 0, 0), 5: (6, 0, 0), 8: (8, 0, 0), 12: (6, 0, 0), 20: (3, 0, 0)},
        chest={0: (3, 2, 5), 5: (6, 0, 0), 8: (10, 0, 0), 12: (6, 0, 0), 20: (3, 0, 0)},
        upper={0: (1, 0, 0), 5: (4, 0, 0), 8: (6, 0, 0), 12: (3, 0, 0), 20: (2, 0, 0)},
        look_yaw={0: 0.0, 5: -180.0, 9: -180.0, 12: -135.0, 20: -120.0},
        look_pitch={0: 0.0, 5: 10.0, 9: 20.0, 20: 0.0},
        l_ball={0: SET_L_BALL, 2: (-0.10, -0.10), 4: (-0.18, 0.00), 5: TL_L_BALL, 20: TL_L_BALL},
        l_yaw={0: SET_L_YAW, 4: -130.0, 5: -160.0, 20: -160.0},
        l_raise={0: 0.0, 1: 8.0, 2: 30.0, 4: 20.0, 5: 0.0, 20: 0.0},
        l_lift={0: 0.0, 1: 0.0, 2: 0.28, 3: 0.30, 4: 0.12, 5: 0.0, 20: 0.0},
        r_ball={0: SET_R_BALL, 2: (-0.05, 0.20), 4: (0.20, 0.14), 5: TL_R_BALL, 20: TL_R_BALL},
        r_yaw={0: SET_R_YAW, 4: -180.0, 5: -200.0, 20: -200.0},
        r_raise={0: 0.0, 1: 6.0, 2: 30.0, 4: 20.0, 5: 0.0, 20: 0.0},
        r_lift={0: 0.0, 1: 0.0, 2: 0.30, 3: 0.32, 4: 0.12, 5: 0.0, 20: 0.0},
        l_knee={0: yaw_dir(-30, 0.1), 4: yaw_dir(-150, 0.3), 5: yaw_dir(-160, 0.1), 20: yaw_dir(-160, 0.0)},
        r_knee={0: yaw_dir(-76, 0.1), 4: yaw_dir(-190, 0.3), 5: yaw_dir(-200, 0.1), 20: yaw_dir(-200, 0.0)},
        # both hands on the ball: carriage, then in world space low and back through the legs
        r={0: CARRY_R, 3: CARRY_R},
        l={0: CARRY_L, 3: CARRY_L},
        r_mix={0: 0.0, 3: 0.0, 5: 1.0, 20: 1.0},
        l_mix={0: 0.0, 3: 0.0, 5: 1.0, 20: 1.0},
        r_w={0: (0, 0, 1), 5: (0.07, 0.34, 0.74), 7: (0.07, 0.10, 0.50), 8: (0.07, -0.18, 0.48),
             9: (0.07, -0.40, 0.56), 11: (0.12, -0.46, 0.80), 13: (0.20, -0.30, 0.96), 20: (0.26, 0.06, 0.92)},
        l_w={0: (0, 0, 1), 5: (-0.09, 0.34, 0.74), 7: (-0.09, 0.10, 0.50), 8: (-0.09, -0.18, 0.48),
             9: (-0.10, -0.36, 0.52), 11: (-0.14, -0.40, 0.68), 13: (-0.24, -0.24, 0.92),
             20: (-0.26, 0.06, 0.92)},
        r_elbow={0: CARRY_R_ELBOW, 3: CARRY_R_ELBOW, 5: (0.5, 0.3, -1), 20: (0.6, 0.4, -1)},
        l_elbow={0: CARRY_L_ELBOW, 3: CARRY_L_ELBOW, 5: (-0.5, 0.3, -1), 20: (-0.6, 0.4, -1)},
        r_aim={0: CARRY_R_AIM, 3: CARRY_R_AIM, 5: (0.0, -0.6, 0.0, 1.0, 0.0, 0.0), 9: (0.0, -0.6, 0.1, 1.0, 0.0, 0.0),
               13: (0.1, -0.3, -0.95, 0.95, 0.0, 0.1), 20: (0.1, -0.3, -0.95, 0.95, 0.0, 0.1)},
        l_aim={0: CARRY_L_AIM, 3: CARRY_L_AIM, 5: (0.0, -0.6, 0.0, -1.0, 0.0, 0.0), 9: (0.0, -0.6, 0.1, -1.0, 0.0, 0.0),
               13: (-0.1, -0.3, -0.95, -0.95, 0.0, 0.1), 20: (-0.1, -0.3, -0.95, -0.95, 0.0, 0.1)},
        r_fingers={0: CARRY_FINGERS, 8: CARRY_FINGERS, 9: 0.6, 20: 0.9},
        l_fingers={0: CARRY_FINGERS, 8: CARRY_FINGERS, 9: 0.6, 20: 1.2},
    )
    return trick_throw("qb_throw_through_legs", "QBThrowThroughLegs", n, rel, k)


# ---------------------------------------------------------------- foot helper
def toe(ball, raise_deg=0.0, yaw=0.0):
    """Ankle and foot rotation for a foot whose ball stays on turf point ball while its heel rises."""
    return on_ball(ball, yaw, raise_deg)


# ---------------------------------------------------------------- style stiff arm
STIFF_ARM_N = 11         # stiff_arm.glb's length in frames


def style_stiff_arm():
    """The showboat stiff arm (upper layer, as long as stiff_arm): the off arm
    winds back with the shoulders turned the other way, then the whole torso
    whips round and the straight arm slams out at the defender, and he is shoved
    away: the arm sweeps on across to the side and the torso follows it through
    before everything settles back into the run carry. The ball stays tucked
    against the ribs and turns with the chest."""
    def p(chest_e, upper, head, hand, elbow, wrist=(0, 0, 0), fingers=0.3, lean=12, roll=0):
        d = {"hips": (0, 0.04, 0.87), "hips_rot": (lean, roll, 0), "spine": (2, 0, chest_e[2] * 0.3),
             "chest": chest_e, "upper": upper, "head": head}
        d["r_hand"] = chest(d, BALL_HAND)
        d["r_elbow"] = chest_dir(d, BALL_ELBOW)
        d["r_fingers"] = 2.0
        d["l_hand"] = hand if hand is None else chest(d, hand)
        d["l_elbow"] = chest_dir(d, elbow)
        d["l_wrist"] = wrist
        d["l_fingers"] = fingers
        return d

    start = p((3, 0, 0), (0, 0, 0), (-12, 0, 0), (0.24, -0.30, 1.05), (0.3, 1, -0.6), fingers=1.0)
    wind = p((8, 4, 24), (2, 0, 14), (-8, 0, -12), (0.34, 0.02, 1.18), (0.5, 0.8, -0.5), (0, 0, 0), 0.6, 14)
    shove = p((12, -6, -28), (3, 0, -14), (-6, 0, 18), (0.46, -0.32, 1.30), (0.4, 0.6, -0.8),
              (-50, 0, 0), 0.0, 14)
    push = p((12, -8, -42), (3, 0, -20), (-4, 0, 26), (0.62, -0.22, 1.30), (0.4, 0.5, -0.8),
             (-50, 0, 0), 0.0, 14)
    follow = p((10, -4, -32), (2, 0, -14), (-6, 0, 18), (0.62, -0.08, 1.18), (0.5, 0.5, -0.8),
               (-30, 0, 0), 0.3, 13)
    back = p((5, 0, -8), (1, 0, -3), (-10, 0, 6), (0.40, -0.22, 1.08), (0.5, 0.8, -0.6), (0, 0, 0), 0.7, 12)
    end = p((3, 0, 0), (0, 0, 0), (-12, 0, 0), (0.24, -0.30, 1.05), (0.3, 1, -0.6), fingers=1.0)
    keys = [(0.0, start, "smooth"), (f(4), wind, "smooth"), (f(7), shove, "linear"), (f(8), push, "linear"),
            (f(9), follow, "smooth"), (f(10), back, "smooth"), (f(11), end, "smooth")]
    return dict(action="StyleStiffArm", duration=f(STIFF_ARM_N), loop=False, keys=keys, layer="upper",
                marks={"wind-up": 4, "arm slams out": 7, "shove": 8, "follow-through": 9, "back to carry": 11})


# ---------------------------------------------------------------- fumble
def fumble_jarred():
    """The ball knocked loose by a hit, full body, about FUMBLE_S long. He is
    running with it tucked when the hit lands on the ball side (frame 2): the
    torso jolts round, the ball arm is knocked open and the hand springs wide and
    empty, the off arm flings out the other way, the head snaps. He stumbles
    (the back foot catches up on frame 3), the arms hang out wide off balance,
    then swing in low and forward grabbing at where the ball went, and he comes
    up into a ready stance with both hands open in front."""
    LF = (0.14, -0.18, ANKLE)        # the left foot is planted through the whole clip
    RF = (-0.19, 0.06, ANKLE)        # the right comes down on frame 4 and stays

    def pose(hips, rot, chest_e, upper, head, ball_hand, ball_elbow, free_hand, free_elbow, rf=RF,
             rf_rot=(0, -8), fingers=(0.0, 0.3), neck=(0, 0, 0), spine=(0, 0, 0)):
        d = {"hips": hips, "hips_rot": rot, "spine": spine, "chest": chest_e, "upper": upper,
             "neck": neck, "head": head, "l_foot": LF, "l_foot_rot": (0, 8), "r_foot": rf, "r_foot_rot": rf_rot,
             "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
        d["r_hand"] = chest(d, ball_hand)
        d["r_elbow"] = chest_dir(d, ball_elbow)
        d["r_fingers"] = fingers[0]
        d["r_wrist"] = (0, 0, 0)
        d["l_hand"] = chest(d, free_hand)
        d["l_elbow"] = chest_dir(d, free_elbow)
        d["l_fingers"] = fingers[1]
        return d

    start = run_pose(lead="l", hips_z=0.89, lean=12)
    start["l_foot"], start["l_foot_rot"] = LF, (0, 8)
    ball_arm(start, (0, 0, 0))
    jolt = pose((0, 0.04, 0.87), (6, 2, 0), (-4, 4, -26), (-2, 0, -12), (8, 0, 16), (-0.42, -0.22, 1.20),
                (-0.9, 0.4, -0.5), (0.40, -0.04, 1.20), (0.5, 0.9, -0.4), rf=(-0.14, 0.14, 0.34), rf_rot=(-15, 0),
                fingers=(0.4, 0.4), neck=(10, 0, 12))
    open_ = pose((0, 0.04, 0.85), (4, 3, 0), (-8, 6, -34), (-3, 0, -16), (12, 0, 22), (-0.74, -0.14, 1.30),
                 (-1, 0.1, 0.0), (0.66, -0.02, 1.32), (1, 0.3, 0.2), rf=RF, rf_rot=(0, -8),
                 fingers=(0.0, 0.0), neck=(14, 0, 14))
    stagger = pose((0, 0.02, 0.82), (16, 3, 0), (2, 4, -18), (0, 0, -8), (4, 0, 14), (-0.62, -0.30, 1.22),
                   (-1, 0.3, -0.1), (0.60, -0.26, 1.24), (1, 0.3, 0.1), fingers=(0.0, 0.0), neck=(8, 0, 8))
    grab = pose((0, 0.0, 0.78), (24, 0, 0), (8, 0, -6), (4, 0, 0), (-4, 0, 8), (-0.30, -0.66, 1.00),
                (-0.8, 0.6, -0.2), (0.30, -0.66, 1.00), (0.8, 0.6, -0.2), fingers=(0.1, 0.1))
    ready = pose((0, 0.04, 0.80), (16, 0, 0), (5, 0, 0), (2, 0, 0), (-10, 0, 0), (-0.30, -0.40, 0.90),
                 (-0.8, 0.6, -0.4), (0.30, -0.40, 0.90), (0.8, 0.6, -0.4), fingers=(0.5, 0.5))
    keys = [(0.0, start, "smooth"), (f(2), jolt, "linear"),
            (f(5), open_, "smooth"), (f(7), stagger, "smooth"), (f(10), grab, "smooth"),
            (f(15), ready, "smooth")]
    return dict(action="FumbleJarred", duration=f(15), loop=False, keys=keys,
                marks={"hit": 2, "ball out, hands empty": 5, "grabbing at it": 10, "ready": 15})


CLIPS = {
    "style_run_through_legs": style_run_through_legs,
    "style_run_backwards": style_run_backwards,
    "style_run_dance": style_run_dance,
    "qb_throw_behind_back": qb_throw_behind_back,
    "qb_throw_through_legs": qb_throw_through_legs,
    "style_stiff_arm": style_stiff_arm,
    "fumble_jarred": fumble_jarred,
}
