"""Ball plays pack (issue #755, batch 10): handoff (QB and back), pump fake,
over-the-shoulder and high catches, dropped pass, and the two fumble recoveries.

Same conventions as clips_qb.py: forward -Y, left +X, up +Z, ball in the right
hand (a left-handed player is mirrored at runtime, #632). The upper-layer clips
give their hands in the upper chest's frame, so they ride whatever legs the game
is playing under them; the recoveries are full body.

The frames the game reads (ball release, ball grab) are constants in
scripts/player/ball_play_clips.gd; keep them in step with the marks here.
"""
import math

from mathutils import Vector

import clips
import clips_batch1
import clips_contact
import clips_qb
import keyrig
import tuning
from clips_qb import Track, at, tracks

FPS = clips_qb.FPS
PUMP_S = tuning.value("data/rules/ball_tuning.tres", "pump_fake_s")

HANDOFF_N, HANDOFF_RELEASE = 12, 4
TAKE_N, TAKE_CONTACT = 12, 4
CATCH_S, CATCH_CONTACT = 0.45, 6      # the same lead time as catch_hands
DROP_N = 15
SCOOP_N, SCOOP_GRAB = 12, 5
FALL_ON_N, FALL_ON_GRAB = 24, 10


def _upper(action, n, k, marks, look_yaw=0.0):
    """An upper-layer clip from tracks k: torso, hands and eyes per frame. The
    hips only place the arms while solving; the layer keys the spine and up."""
    keys = []
    for f in range(n + 1):
        c = at(k, f)
        p = {"hips": (0.0, 0.03, 0.88), "hips_rot": (10, 0, 0),
             "spine": c["spine"], "chest": c["chest"], "upper": c["upper"]}
        clips_qb.eyes(p, c.get("look_yaw", look_yaw), c.get("look_pitch", 0.0))
        clips_qb.hands(p, c["r"], c["r_elbow"], c["r_aim"], c["l"], c["l_elbow"], c["l_aim"])
        p["r_fingers"], p["l_fingers"] = c["r_fingers"], c["l_fingers"]
        keys.append((f / FPS, p, "linear"))
    return dict(action=action, duration=n / FPS, loop=False, keys=keys, marks=marks, layer="upper",
                fix=dict(soften=30.0))


def _r(ball, aim):
    return clips_qb.wrist_for(ball, aim, "r")


def _l(ball, aim):
    return clips_qb.wrist_for(ball, aim, "l")


# ---------------------------------------------------------------- handoff
def qb_handoff():
    """The QB gathers the ball at his belt, pushes it into the back's stomach
    with the right hand (release at frame 4) and pulls his empty hand back. The
    game turns his chest toward the back over this."""
    r_hold = (0.1, -1.0, -0.05, 1.0, 0.1, 0.0)      # fingers forward, palm in
    r_give = (0.15, -1.0, -0.25, 0.9, 0.0, 0.45)
    l_under = (-0.75, -0.65, 0.0, 0.0, 0.0, 1.0)    # off hand under the ball
    gather = (-0.08, -0.33, 1.14)
    reach = (-0.12, -0.46, 1.07)
    give = (-0.12, -0.50, 1.05)
    k = tracks(
        spine={0: (4, 0, 0), 4: (9, 0, 0), 12: (3, 0, 0)},
        chest={0: (5, 0, -4), 4: (10, 0, 6), 7: (8, 0, 4), 12: (2, 0, 0)},
        upper={0: (2, 0, 0), 4: (4, 0, 3), 12: (0, 0, 0)},
        look_pitch={0: -14.0, 5: -18.0, 9: -6.0, 12: 0.0},
        r={0: _r(gather, r_hold), 2: _r(reach, r_give), 4: _r(give, r_give), 6: (-0.22, -0.34, 1.06),
           12: (-0.27, -0.14, 1.02)},
        r_elbow={0: (-0.9, 0.6, -0.6), 4: (-0.8, 0.3, -0.8), 12: (-0.5, 0.8, -0.7)},
        r_aim={0: r_hold, 2: r_give, 4: r_give, 7: (0.0, -0.9, -0.45, 1.0, 0.0, 0.0),
               12: (0.0, -0.5, -0.85, 1.0, 0.0, 0.0)},
        l={0: _l(gather, l_under), 2: _l(reach, l_under), 4: (0.10, -0.32, 1.05), 8: (0.22, -0.18, 1.04),
           12: (0.27, -0.12, 1.02)},
        l_elbow={0: (0.9, 0.4, -0.8), 4: (0.8, 0.6, -0.7), 12: (0.5, 0.8, -0.7)},
        l_aim={0: l_under, 3: l_under, 6: (-0.2, -0.9, -0.4, -1.0, 0.0, 0.0),
               12: (0.0, -0.5, -0.85, -1.0, 0.0, 0.0)},
        r_fingers={0: clips_qb.CARRY_FINGERS, 4: clips_qb.CARRY_FINGERS, 6: 0.3, 12: 1.0},
        l_fingers={0: 1.0, 4: 0.6, 12: 1.0},
    )
    return _upper("QBHandoff", HANDOFF_N, k,
                  {"gathered": 0, "release": HANDOFF_RELEASE, "hands back": HANDOFF_N})


def rb_take_handoff():
    """The back opens a pocket at his belly (left forearm over, right hand
    under), closes it on the ball and brings it up into the right-arm tuck."""
    r_under = (0.9, -0.45, 0.0, 0.0, 0.0, 1.0)
    l_over = (-0.9, -0.45, 0.0, 0.0, 0.0, -1.0)
    ball = (-0.06, -0.31, 1.13)
    clamp = (-0.10, -0.29, 1.15)
    k = tracks(
        spine={0: (4, 0, 0), 4: (9, 0, 0), 12: (5, 0, 0)},
        chest={0: (3, 0, 0), 4: (9, 0, 0), 7: (10, 0, -3), 12: (4, 0, 0)},
        upper={0: (0, 0, 0), 4: (3, 0, 0), 12: (1, 0, 0)},
        look_pitch={0: -4.0, 4: -16.0, 8: -8.0, 12: 0.0},
        r={0: (-0.26, -0.20, 1.04), 3: _r((ball[0], ball[1], ball[2] - 0.02), r_under), 4: _r(ball, r_under),
           7: _r(clamp, r_under), 12: clips_qb.TUCK_R},
        r_elbow={0: (-0.6, 0.8, -0.6), 3: (-1.0, 0.4, -0.5), 7: (-1.0, 0.5, -0.5), 12: clips_qb.TUCK_R_ELBOW},
        r_aim={0: (0.2, -0.9, 0.2, 0.8, 0.0, 0.6), 3: r_under, 7: r_under, 12: clips_qb.TUCK_R_AIM},
        l={0: (0.24, -0.20, 1.14), 3: _l((ball[0], ball[1], ball[2] + 0.05), l_over), 4: _l(ball, l_over),
           7: _l(clamp, l_over), 9: _l(clamp, l_over), 12: (0.25, -0.20, 1.10)},
        l_elbow={0: (0.8, 0.6, -0.4), 3: (1.0, 0.2, -0.1), 9: (1.0, 0.2, -0.2), 12: (0.5, 0.9, -0.6)},
        l_aim={0: (-0.2, -0.9, 0.0, -0.8, 0.0, -0.6), 3: l_over, 9: l_over,
               12: (-0.2, -0.9, -0.3, -1.0, 0.0, 0.0)},
        r_fingers={0: 0.5, 4: 0.6, 7: clips_qb.CARRY_FINGERS, 12: clips_qb.TUCK_FINGERS},
        l_fingers={0: 0.5, 4: 0.6, 7: 1.5, 12: 0.9},
    )
    return _upper("RBTakeHandoff", TAKE_N, k, {"pocket": 3, "ball in": TAKE_CONTACT, "clamp": 7, "tucked": TAKE_N})


# ---------------------------------------------------------------- pump fake
def qb_pump_fake():
    """Both hands lift the ball, the throwing arm comes over the top and stops
    short with the ball still in it, then draws back to the pocket carriage. As
    long as the game's pump_fake_s."""
    n = int(round(PUMP_S * FPS))

    def f(share):
        return int(round(share * n))

    high_r, high_l = clips_qb.POCKET_HIGH
    lift_r, lift_l = clips_qb.LIFT_1
    k = tracks(
        spine={0: (0, 0, 0), f(0.25): (1, 0, -4), f(0.55): (4, 1, 6), f(0.8): (1, 0, -2), n: (0, 0, 0)},
        chest={0: (2, 2, 0), f(0.25): (1, -2, -10), f(0.55): (8, 4, 12), f(0.8): (2, 1, -4), n: (2, 2, 0)},
        upper={0: (0, 0, 0), f(0.25): (0, -1, -7), f(0.55): (5, 3, 10), f(0.8): (1, 0, -3), n: (0, 0, 0)},
        r={0: high_r, f(0.25): lift_r, f(0.4): (-0.38, 0.03, 1.76), f(0.55): (-0.24, -0.22, 1.78),
           f(0.65): (-0.23, -0.23, 1.76), f(0.8): (-0.36, -0.02, 1.68), n: high_r},
        r_elbow={0: clips_qb.POCKET_R_ELBOW, f(0.25): (-1.0, 0.1, -0.35), f(0.55): (-1.0, -0.1, -0.35),
                 f(0.8): (-1.0, 0.2, -0.4), n: clips_qb.POCKET_R_ELBOW},
        r_aim={0: clips_qb.POCKET_R_AIM, f(0.25): clips_qb.AIM_COCK, f(0.4): clips_qb.AIM_LAYBACK,
               f(0.55): clips_qb.AIM_RELEASE, f(0.65): clips_qb.AIM_RELEASE, f(0.8): clips_qb.AIM_COCK,
               n: clips_qb.POCKET_R_AIM},
        l={0: high_l, f(0.25): lift_l, f(0.55): (0.34, -0.26, 1.30), f(0.8): (0.08, -0.34, 1.40), n: high_l},
        l_elbow={0: clips_qb.POCKET_L_ELBOW, f(0.25): clips_qb.LIFT_L_ELBOW, f(0.55): (0.5, 0.8, -0.8),
                 f(0.8): clips_qb.LIFT_L_ELBOW, n: clips_qb.POCKET_L_ELBOW},
        l_aim={0: clips_qb.POCKET_L_AIM, f(0.25): clips_qb.POCKET_L_AIM, f(0.55): clips_qb.L_TUCK,
               f(0.8): clips_qb.POCKET_L_AIM, n: clips_qb.POCKET_L_AIM},
        r_fingers={0: clips_qb.CARRY_FINGERS, n: clips_qb.CARRY_FINGERS},
        l_fingers={0: clips_qb.CARRY_FINGERS, f(0.55): 1.0, n: clips_qb.CARRY_FINGERS},
    )
    return _upper("QBPumpFake", n, k, {"loaded": f(0.4), "stop": f(0.55), "back": n})


# ---------------------------------------------------------------- catches
def _catch(action, n, k, marks, look_yaw=0.0):
    spec = _upper(action, n, k, marks, look_yaw)
    spec["duration"] = CATCH_S
    return spec


def catch_over_shoulder():
    """A ball dropping in from behind: he looks back over his right shoulder,
    reaches up and ahead with the little fingers together, takes it over the
    shoulder (frame 6) and brings it down into the tuck."""
    n = int(round(CATCH_S * FPS))
    r_basket = (0.1, -0.85, 0.5, 0.35, 0.5, 0.8)
    l_basket = (-0.25, -0.82, 0.5, -0.35, 0.5, 0.8)
    meet = (-0.22, -0.34, 1.70)
    give = (-0.20, -0.26, 1.46)

    def pair(ball, dx=0.07):
        return (_r((ball[0] - dx, ball[1], ball[2]), r_basket), _l((ball[0] + dx, ball[1], ball[2]), l_basket))

    k = tracks(
        spine={0: (2, 0, 0), 4: (-1, -2, -9), 6: (-1, -2, -9), 9: (3, 0, -5), n: (5, 0, 0)},
        chest={0: (2, 0, 0), 4: (-4, -4, -16), 6: (-4, -4, -16), 9: (3, -2, -8), n: (5, 0, 4)},
        upper={0: (0, 0, 0), 4: (-4, -3, -10), 6: (-4, -3, -10), 9: (1, -1, -5), n: (1, 0, 2)},
        look_yaw={0: -30.0, 4: -90.0, 6: -90.0, 9: -40.0, n: 0.0},
        look_pitch={0: 8.0, 4: 24.0, 6: 20.0, 9: -12.0, n: 0.0},
        r={0: (-0.26, -0.22, 1.08), 4: pair(meet)[0], 6: pair(meet)[0], 9: pair(give)[0], n: clips_qb.TUCK_R},
        r_elbow={0: (-0.5, 0.8, -0.6), 4: (-1.0, 0.0, -0.6), 9: (-1.0, 0.4, -0.8), n: clips_qb.TUCK_R_ELBOW},
        r_aim={0: (0.0, -0.8, -0.6, 1.0, 0.0, 0.0), 4: r_basket, 9: r_basket, n: clips_qb.TUCK_R_AIM},
        l={0: (0.24, 0.12, 1.04), 4: pair(meet)[1], 6: pair(meet)[1], 9: pair(give)[1], n: (0.02, -0.34, 1.20)},
        l_elbow={0: (0.4, 1.0, -0.5), 4: (0.4, -0.3, -1.0), 9: (0.7, 0.0, -1.0), n: (0.9, 0.2, -1.0)},
        l_aim={0: (0.0, -0.8, -0.6, -1.0, 0.0, 0.0), 4: l_basket, 9: l_basket,
               n: (-0.9, -0.4, 0.2, -0.2, 0.2, -1.0)},
        r_fingers={0: 1.0, 4: 0.0, 6: 0.5, 9: 1.5, n: clips_qb.TUCK_FINGERS},
        l_fingers={0: 1.0, 4: 0.0, 6: 0.5, 9: 1.5, n: 1.0},
    )
    return _catch("CatchOverShoulder", n, k,
                  {"look back": 2, "hands up": 4, "ball contact": CATCH_CONTACT, "secure": 9, "tucked": n})


def catch_high():
    """A ball dropping on him from above his head: both arms go up with the
    thumbs together, he takes it high (frame 6) and pulls it down into the tuck."""
    n = int(round(CATCH_S * FPS))
    r_up = (0.35, -0.15, 0.92, 0.55, -0.83, -0.1)
    l_up = (-0.35, -0.15, 0.92, -0.55, -0.83, -0.1)
    r_hi, l_hi = (-0.17, -0.20, 1.86), (0.17, -0.20, 1.86)
    down_r, down_l = _r((-0.08, -0.32, 1.42), r_up), _l((-0.02, -0.32, 1.42), l_up)
    k = tracks(
        spine={0: (2, 0, 0), 4: (-5, 0, 0), 6: (-5, 0, 0), 9: (5, 0, 0), n: (5, 0, 0)},
        chest={0: (2, 0, 0), 4: (-8, 0, 0), 6: (-7, 0, 0), 9: (6, 0, 2), n: (5, 0, 4)},
        upper={0: (0, 0, 0), 4: (-6, 0, 0), 6: (-5, 0, 0), 9: (3, 0, 0), n: (1, 0, 2)},
        look_pitch={0: 10.0, 4: 30.0, 6: 26.0, 9: -14.0, n: 0.0},
        r={0: (-0.26, -0.22, 1.14), 2: (-0.30, -0.30, 1.52), 4: r_hi, 6: r_hi, 9: down_r, n: clips_qb.TUCK_R},
        r_elbow={0: (-0.6, 0.8, -0.6), 4: (-1.0, -0.2, -0.2), 9: (-1.0, 0.2, -0.8), n: clips_qb.TUCK_R_ELBOW},
        r_aim={0: (0.0, -0.9, -0.2, 1.0, 0.0, 0.0), 4: r_up, 9: r_up, n: clips_qb.TUCK_R_AIM},
        l={0: (0.26, -0.18, 1.12), 2: (0.30, -0.30, 1.52), 4: l_hi, 6: l_hi, 9: down_l, n: (0.02, -0.34, 1.20)},
        l_elbow={0: (0.6, 0.8, -0.6), 4: (1.0, -0.2, -0.2), 9: (1.0, 0.0, -0.8), n: (0.9, 0.2, -1.0)},
        l_aim={0: (0.0, -0.9, -0.2, -1.0, 0.0, 0.0), 4: l_up, 9: l_up, n: (-0.9, -0.4, 0.2, -0.2, 0.2, -1.0)},
        r_fingers={0: 1.0, 4: 0.0, 6: 0.5, 9: 1.5, n: clips_qb.TUCK_FINGERS},
        l_fingers={0: 1.0, 4: 0.0, 6: 0.5, 9: 1.5, n: 1.0},
    )
    return _catch("CatchHigh", n, k, {"hands up": 4, "ball contact": CATCH_CONTACT, "pull down": 9, "tucked": n})


# ---------------------------------------------------------------- drop
def drop_react():
    """The ball bounces off his hands: they spring apart, he looks down after it,
    then both hands go to his helmet."""
    palm_up_r = (0.2, -0.95, 0.1, 0.0, 0.0, 1.0)
    palm_up_l = (-0.2, -0.95, 0.1, 0.0, 0.0, 1.0)
    k = tracks(
        spine={0: (3, 0, 0), 4: (8, 0, 0), 10: (-2, 0, 0), DROP_N: (0, 0, 0)},
        chest={0: (4, 0, 0), 4: (10, 0, 0), 10: (-4, 0, 0), DROP_N: (-1, 0, 0)},
        upper={0: (1, 0, 0), 4: (5, 0, 0), 10: (-3, 0, 0), DROP_N: (0, 0, 0)},
        look_pitch={0: -10.0, 4: -34.0, 7: -30.0, 10: 6.0, DROP_N: -6.0},
        r={0: (-0.13, -0.40, 1.24), 3: (-0.30, -0.34, 1.10), 6: (-0.31, -0.32, 1.12), 10: (-0.24, -0.08, 1.74),
           DROP_N: (-0.23, -0.07, 1.72)},
        r_elbow={0: (-0.7, 0.3, -1.0), 6: (-0.9, 0.4, -0.7), 10: (-1.0, -0.4, 0.1), DROP_N: (-1.0, -0.4, 0.0)},
        r_aim={0: (0.1, -0.7, 0.7, 0.8, -0.6, 0.0), 3: palm_up_r, 6: palm_up_r,
               10: (0.35, 0.4, 0.85, 1.0, 0.0, -0.3), DROP_N: (0.35, 0.4, 0.85, 1.0, 0.0, -0.3)},
        l={0: (0.13, -0.40, 1.24), 3: (0.30, -0.34, 1.10), 6: (0.31, -0.32, 1.12), 10: (0.24, -0.08, 1.74),
           DROP_N: (0.23, -0.07, 1.72)},
        l_elbow={0: (0.7, 0.3, -1.0), 6: (0.9, 0.4, -0.7), 10: (1.0, -0.4, 0.1), DROP_N: (1.0, -0.4, 0.0)},
        l_aim={0: (-0.1, -0.7, 0.7, -0.8, -0.6, 0.0), 3: palm_up_l, 6: palm_up_l,
               10: (-0.35, 0.4, 0.85, -1.0, 0.0, -0.3), DROP_N: (-0.35, 0.4, 0.85, -1.0, 0.0, -0.3)},
        r_fingers={0: 0.5, 3: 0.0, 10: 0.8, DROP_N: 1.0},
        l_fingers={0: 0.5, 3: 0.0, 10: 0.8, DROP_N: 1.0},
    )
    return _upper("DropReact", DROP_N, k, {"off the hands": 0, "apart": 3, "helmet": 10, "end": DROP_N})


# ---------------------------------------------------------------- recoveries
# Thigh and shin lengths of the base_player rig, only to find the knee for a swing foot.
THIGH_M, SHIN_M = 0.42, 0.42


def _foot_follows_shin(p, side):
    """A raised swing foot points along from its shin. run_legs pitches it against
    the turf, which folds it up toward a shin that has swung back (PR 766)."""
    weight = p.get(side + "_toes_free", 0.0)
    if weight <= 0.0:
        return
    root = Vector(p["hips"]) + clips.rot(p["hips_rot"]) @ Vector((0.09 if side == "l" else -0.09, 0.0, -0.02))
    ankle = Vector(p[side + "_foot"])
    knee = keyrig.ik(root, ankle, THIGH_M, SHIN_M, Vector(p[side + "_knee"]))
    shin = ankle - knee
    # shin swung back: toes down, but never past pointing nearly along the ground
    follow = max(-35.0, min(30.0, -math.degrees(math.atan2(shin.y, -shin.z))))
    pitch, yaw = p[side + "_foot_rot"]
    p[side + "_foot_rot"] = (pitch + (follow - pitch) * weight, yaw)


def recover_scoop():
    """On the run: two strides, dropping low to sweep the ball off the turf with
    the right hand (frame 5), coming up with it into the tuck."""
    duration = SCOOP_N / FPS
    period = duration
    low = Track({0: 0.0, 3: 0.75, SCOOP_GRAB: 1.0, 7: 0.75, SCOOP_N: 0.0})
    curl = Track({0: 1.0, 3: 0.5, SCOOP_GRAB: 0.8, 8: clips_qb.CARRY_FINGERS, SCOOP_N: clips_qb.CARRY_FINGERS})
    grab_aim = (0.15, -0.75, -0.65, 0.55, -0.45, 0.7)
    grab = _r((-0.20, -0.52, 0.11), grab_aim)
    keys = []
    for f in range(SCOOP_N + 1):
        t = f / FPS
        u = low(f)
        p = {"hips": (-0.02 * u, 0.06 - 0.05 * u, 0.86 - 0.40 * u),
             "hips_rot": (16 + 56 * u, 0, -10 * u),
             "spine": (3 + 8 * u, 0, -4 * u), "chest": (3 + 6 * u, 0, -8 * u), "upper": (1 + 2 * u, 0, -4 * u)}
        clips_qb.run_legs(p, t, period, lift=0.22, contact=0.12)
        for side in ("l", "r"):
            p[side + "_knee"] = (0.35 if side == "l" else -0.35, -1, p[side + "_knee"][2])
            _foot_follows_shin(p, side)
        clips_qb.eyes(p, -10.0 * u, -30.0 * u)
        # the right hand goes from the run carry down to the ball and back up to the tuck
        tuck = clips_qb.chest(p, clips_qb.TUCK_R)
        carry_start = clips_qb.chest(p, (-0.30, -0.22, 1.10))
        base = carry_start if f <= SCOOP_GRAB else tuck
        p["r_hand"] = tuple(a + (b - a) * u for a, b in zip(base, grab))
        p["r_elbow"] = clips_qb.chest_dir(p, (-1.0, 0.5, -0.4))
        aim = grab_aim if u > 0.6 else clips_qb.TUCK_R_AIM
        if u > 0.6:
            p["r_hand_aim"] = aim
        else:
            p["r_hand_aim"] = clips_qb.chest_dir(p, aim[:3]) + clips_qb.chest_dir(p, aim[3:])
        p["l_hand"] = clips_qb.chest(p, (0.30 + 0.06 * u, 0.02 + 0.10 * u, 1.10 + 0.06 * u))
        p["l_elbow"] = clips_qb.chest_dir(p, (0.6, 1.0, -0.3))
        p["r_fingers"] = curl(f)
        p["l_fingers"] = 0.6
        keys.append((t, p, "linear"))
    return dict(action="RecoverScoop", duration=duration, loop=False, keys=keys,
                marks={"drop": 3, "grab": SCOOP_GRAB, "rise": 7, "tucked": SCOOP_N}, fix=dict(soften=30.0))


def recover_fall_on():
    """Standing over it: he drops to his knees and falls on the ball, curls it
    in, and ends flat with it in his right hand, where get_up_prone takes over."""
    ball = (-0.10, -0.62, 0.10)
    aim = (0.55, -0.8, -0.2, 0.1, -0.15, 0.98)
    r_on = _r((ball[0], ball[1], ball[2] + 0.02), aim)

    start = clips_batch1.athletic()
    start["r_hand"] = (-0.28, -0.28, 0.95)
    start["r_fingers"] = 1.0

    crouch = {"hips": (0, 0.06, 0.58), "hips_rot": (44, 0, 0), "chest": (10, 0, 0), "head": (-18, 0, 0),
              "l_foot": start["l_foot"], "r_foot": start["r_foot"],
              "l_foot_rot": start["l_foot_rot"], "r_foot_rot": start["r_foot_rot"],
              "l_knee": (0.35, -1, 0), "r_knee": (-0.35, -1, 0),
              "l_hand": (0.32, -0.42, 0.55), "l_elbow": (1.0, 0.4, 0.0),
              "r_hand": (-0.26, -0.48, 0.45), "r_elbow": (-1.0, 0.4, 0.0), "r_fingers": 0.6, "l_fingers": 0.6}

    knees = {"hips": (0, 0.04, 0.38), "hips_rot": (66, 0, 0), "chest": (6, 0, 0), "head": (-30, 0, 0),
             "l_foot": (0.19, 0.42, 0.16), "r_foot": (-0.19, 0.48, 0.16),
             "l_foot_rot": (-70, 8), "r_foot_rot": (-70, -8), "l_toes_free": 1, "r_toes_free": 1,
             "l_knee": (0.3, -0.6, -1), "r_knee": (-0.3, -0.6, -1),
             "r_hand": r_on, "r_hand_aim": aim, "r_elbow": (-1.0, 0.5, 0.2), "r_fingers": 2.0}
    clips_contact.planted_hand(knees, "l", (0.34, -0.56, 0.08), (1, 0.4, 0.3))

    # chest over the ball, the off forearm closed around it
    cover = clips_contact.prone_pose(True, 4)
    cover.update(hips=(0, 0.02, 0.26), hips_rot=(80, 0, 0), chest=(8, 0, 0), upper=(2, 0, 0),
                 neck=(-12, 0, 0), head=(-14, 0, 0))
    cover["r_hand"] = r_on
    cover["r_hand_aim"] = aim
    cover.pop("r_wrist", None)
    cover["r_elbow"] = (-1.0, 0.5, 0.2)
    cover["l_hand"] = (0.08, -0.62, 0.12)
    cover["l_elbow"] = (1.0, 0.2, 0.1)
    cover.pop("l_hand_aim", None)

    # knees drawn up under him, curled tight on the ball
    curl = dict(cover)
    curl.update(hips=(0, 0.04, 0.34), hips_rot=(78, 0, 0), spine=(8, 0, 0), chest=(14, 0, 0), upper=(6, 0, 0),
                neck=(-14, 0, 0), head=(-18, 0, 6),
                l_foot=(0.20, 0.44, 0.16), r_foot=(-0.20, 0.48, 0.16), l_foot_rot=(-70, 8), r_foot_rot=(-70, -8),
                l_toes_free=1, r_toes_free=1, l_knee=(0.4, -0.6, -1), r_knee=(-0.4, -0.6, -1))

    end = clips_contact.prone_pose(True, 10)

    keys = [(0.0, start, "smooth"), (5 / FPS, crouch, "in"), (FALL_ON_GRAB / FPS, knees, "smooth", {"arc": {"l_foot": (0, 0, 0.14), "r_foot": (0, 0, 0.14)}}),
            (13 / FPS, cover, "out"), (18 / FPS, curl, "smooth"), (FALL_ON_N / FPS, end, "smooth")]
    return dict(action="RecoverFallOn", duration=FALL_ON_N / FPS, loop=False, keys=keys,
                marks={"crouch": 5, "on the ball": FALL_ON_GRAB, "chest down": 13, "curl": 18,
                       "prone": FALL_ON_N}, fix=dict(soften=30.0, plant=True))


CLIPS = {
    "qb_handoff": qb_handoff,
    "rb_take_handoff": rb_take_handoff,
    "qb_pump_fake": qb_pump_fake,
    "catch_over_shoulder": catch_over_shoulder,
    "catch_high": catch_high,
    "drop_react": drop_react,
    "recover_scoop": recover_scoop,
    "recover_fall_on": recover_fall_on,
}
