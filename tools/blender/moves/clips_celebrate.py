"""Touchdown celebrations and open-field taunts (issue #738), animation batch 3.

Hand-keyed on the base_player rig with the same conventions as clips.py (see
keyrig.py): forward -Y, left +X, up +Z, hips_rot (pitch, roll, yaw) degrees
with +pitch leaning forward, hands and feet as positions (IK solves the
limbs), fingers 0 open / 1 relaxed / 2 fist, clips authored in place.

The ball is in the right hand in every clip through the shared carry helpers
(BALL_HAND, carry(), run_pose()), never copied numbers, so the #734 grip fix
reaches these clips on a rebuild. A left-handed carrier is mirrored at
runtime, like the other batches.

Timing the game also uses is read from data with tuning.py, never copied:
celebration_s (clip length), spike_pitch_deg / spike_drop_m (the slam),
spike_release_s (when the ball leaves the hand; ball.gd reads the same number
in Phase B), backflip_hop_m + gravity_mps2 (air time), high_step_bob_m,
chest_thump_pitch_deg, ball_spin_turns, arcade_pose_lean_deg / roll_deg,
taunt_duration_s (upper taunt length), top_speed_mps and taunt_speed_cost
(the high step's authored speed). The celebrations and the upper taunts end
where the game stops playing them, so a changed data number only stretches
the ending hold.

The two upper taunts are layer="upper" clips (legs keep running) that start
and end in the run carry, so the upper-body layer fades in and out cleanly.
"""
import math

import tuning

from mathutils import Vector

from clips import (ANKLE, FREE_ELBOW, FREE_HAND_FWD, HIPS_REST, body, body_dir,
                   carry, rot, run_pose)
from clips_batch3 import foot, put

FPS = 30

FLAIR = "data/players/flair_tuning.tres"
MOVEMENT = "data/players/movement_tuning.tres"
CARRIER = "data/players/carrier_move_tuning.tres"


def _stand():
    """The celebration start: square stand, ball in the carry tuck."""
    p = {"hips": (0, 0.03, 0.90), "hips_rot": (0, 0, 0),
         "l_foot": (0.14, 0.0, ANKLE), "r_foot": (-0.14, 0.05, ANKLE),
         "l_foot_rot": (0, 4), "r_foot_rot": (0, -4),
         "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0),
         "head": (-4, 0, 0)}
    return carry(p, free=(0.26, 0.02, 0.92))


# ---------------------------------------------------------------- spike
def celebrate_spike():
    """Spike: left step, wind the ball high behind the head, slam it down in
    front, then recoil into a two-fist flex and hold (issue #738).

    The slam's pitch and drop come from FlairTuning. The ball leaves the open
    hand at spike_release_s -- the same number ball.gd reads in Phase B to
    draw the bounce -- so the release mark is placed from data, not copied.
    The back heel rises on the spot through the lunge (foot() pivots about
    the ball, so the toes never travel on the turf) and comes back down for
    the flex."""
    celebration_s = tuning.value(FLAIR, "celebration_s")
    pitch = tuning.value(FLAIR, "spike_pitch_deg")
    drop = tuning.value(FLAIR, "spike_drop_m")
    release_s = tuning.value(FLAIR, "spike_release_s")
    # every key after the windup hangs off release_s, so a designer can move
    # the ball-leave time and the clip stays in order
    assert 0.7 < release_s < 1.0, "spike_release_s must sit between the windup (0.7) and the follow-through (release_s + 0.1)"
    windup_t = celebration_s * 0.35  # the coded pose's wind-up share
    follow_t = release_s + 0.1
    recoil_t = release_s + 0.4
    past_t = release_s + 0.6
    flex_t = release_s + 0.7

    stand = _stand()

    # f4: the left heel rolls up on the spot, the ball of the foot stays put
    heel_up = dict(stand)
    put(heel_up, "l", foot(0.14, 0.0, 25, 4))

    # f8: the left foot swings through the air toward the step; the ball arm
    # cocks out to the right side (never through the shoulder, which the IK
    # cannot solve through)
    swing = dict(stand)
    swing.update({"hips": (0, 0.02, 0.90), "hips_rot": (2, 0, 0),
                  "l_foot": (0.155, -0.20, 0.28), "l_foot_rot": (-25, 4),
                  "l_toes_free": 1, "l_knee": (0.2, -1, 0.1),
                  "r_hand": (-0.36, -0.07, 1.46), "r_elbow": (-0.6, 0.3, 0.0),
                  "l_hand": body(swing, FREE_HAND_FWD),
                  "l_elbow": body_dir(swing, FREE_ELBOW)})

    # f12: the step lands ahead; the ball arm keeps rising
    step = dict(stand)
    step.update({"hips": (0, 0.02, 0.90), "hips_rot": (4, 0, 0),
                 "l_foot": (0.16, -0.45, ANKLE), "l_foot_rot": (0, 6),
                 "r_hand": (-0.32, 0.02, 1.72), "r_elbow": (-0.5, 0.25, 0.3),
                 "l_hand": body(step, FREE_HAND_FWD),
                 "l_elbow": body_dir(step, FREE_ELBOW)})

    # f21: windup, leaning back 40% of the slam pitch (the coded pose's wind
    # share), ball arm folded high behind the head
    # the balance arm is authored in the body's frame and carried by body(),
    # so it rides the torso through the slam instead of fighting it
    balance_hand, balance_elbow = (0.25, -0.35, 1.25), (0.5, 0.2, -0.5)
    windup = {"hips": (0, 0.0, 0.93), "hips_rot": (-0.4 * pitch, 0, 0),
              "chest": (-8, 0, 0), "head": (-10, 0, 0),
              "l_foot": (0.16, -0.45, ANKLE), "l_foot_rot": (0, 6),
              "r_foot": (-0.14, 0.05, ANKLE), "r_foot_rot": (0, -4),
              "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0),
              "r_hand": (-0.22, 0.25, 2.10), "r_elbow": (-0.3, 0.3, 1.0),
              "r_fingers": 2.0, "l_fingers": 1.5}
    windup["l_hand"] = body(windup, balance_hand)
    windup["l_elbow"] = body_dir(windup, balance_elbow)

    # f27: the lunge and the slam; the hand opens, the ball leaves here
    release = {"hips": (0, -0.25, 0.93 - drop), "hips_rot": (pitch, 0, 0),
               "chest": (6, 0, 0), "head": (12, 0, 0),
               "l_foot": (0.16, -0.45, ANKLE), "l_foot_rot": (0, 6),
               "l_knee": (0.35, -1, 0), "r_knee": (-0.25, -1, 0),
               "r_hand": (-0.15, -0.70, 0.35), "r_elbow": (-0.4, -0.2, -0.7),
               "r_fingers": 0.3, "l_fingers": 1.5}
    # the balance arm rides the torso through the slam
    release["l_hand"] = body(release, balance_hand)
    release["l_elbow"] = body_dir(release, balance_elbow)
    put(release, "r", foot(-0.14, 0.05, 30, -4))

    # f30: follow-through, the lowest point of the slam
    follow = dict(release)
    follow.update({"r_hand": (-0.12, -0.45, 0.25), "r_elbow": (-0.35, -0.1, -0.8)})

    # f48: the flex, fists up and out; holds to the end of the celebration
    flex = {"hips": (0, -0.15, 0.88), "hips_rot": (5, 0, 0),
            "chest": (-10, 0, 0), "head": (-15, 0, 0),
            "l_foot": (0.16, -0.45, ANKLE), "l_foot_rot": (0, 6),
            "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0),
            "r_hand": (-0.42, -0.12, 1.62), "r_elbow": (-1.0, 0.0, 0.0),
            "r_fingers": 2.0,
            "l_hand": (0.42, -0.15, 1.66), "l_elbow": (1.0, 0.0, 0.0),
            "l_fingers": 2.0}
    put(flex, "r", foot(-0.14, 0.05, 0, -4))

    # the recoil out of the slam gets a halfway key so the unfolding arm
    # never swings more per frame than the QA allows
    recoil = _lerp_pose(follow, flex, 0.5)
    recoil["l_hand"] = (0.40, -0.60, 1.15)
    recoil["l_elbow"] = (1.0, 0.0, 0.0)
    recoil["r_hand"] = (-0.52, -0.10, 1.02)
    recoil["r_elbow"] = (-1.0, 0.0, 0.0)

    # the slam: the hand sweeps a bowed arc from behind the head to the turf.
    # The arc is resampled by arc length into even steps, because motion QA
    # measures how far a bone swings per frame, and a whip -- however real --
    # puts whole swings into single frames.
    bend = (-0.20, -0.10, 0.45)
    a, b = windup["r_hand"], release["r_hand"]
    mid = tuple((i + j) / 2 for i, j in zip(a, b))
    c = tuple(m + 2 * d for m, d in zip(mid, bend))
    pts = [a]
    for k in (1, 2, 3):
        u = k / 4.0
        pts.append(tuple((1 - u) ** 2 * i + 2 * u * (1 - u) * ci + u * u * j
                         for i, ci, j in zip(a, c, b)))
    pts.append(b)
    # resample the arc evenly by length: walk a dense polyline and take the
    # points at 25, 50 and 75 percent of the total travel
    dense = []
    for k in range(101):
        u = k / 100.0
        dense.append(tuple((1 - u) ** 2 * i + 2 * u * (1 - u) * ci + u * u * j
                           for i, ci, j in zip(a, c, b)))
    cum = [0.0]
    for p0, p1 in zip(dense, dense[1:]):
        cum.append(cum[-1] + sum((y - x) ** 2 for x, y in zip(p0, p1)) ** 0.5)
    total = cum[-1]
    slam_pts = [a]
    for share in (0.25, 0.5, 0.75):
        s, idx = share * total, 1
        while cum[idx] < s:
            idx += 1
        u = (s - cum[idx - 1]) / (cum[idx] - cum[idx - 1]) if cum[idx] > cum[idx - 1] else 0.0
        slam_pts.append(tuple(i + (j - i) * u for i, j in zip(dense[idx - 1], dense[idx])))
    slam_pts.append(b)

    keys = [(0.0, stand, "smooth"),
            (4 / FPS, heel_up, "smooth"),
            (8 / FPS, swing, "out"),
            (12 / FPS, step, "out"),
            (windup_t, windup, "linear")]
    slam_t0, slam_t1 = windup_t, release_s
    n = len(slam_pts) - 1
    for k, pt in enumerate(slam_pts[1:-1], start=1):
        u = k / float(n)
        t = slam_t0 + (slam_t1 - slam_t0) * u
        sk = _lerp_pose(windup, release, u)
        sk["r_hand"] = pt
        keys.append((t, sk, "linear"))
    # the overshoot is authored as its own key (fists 10 percent past the
    # flex) so the bounce keeps its snap without one fast frame
    past = _lerp_pose(follow, flex, 1.12)
    past["r_hand"] = (-0.46, -0.16, 1.72)
    past["l_hand"] = (0.46, -0.18, 1.74)
    past["r_elbow"] = (-1.0, 0.0, 0.0)
    past["l_elbow"] = (1.0, 0.0, 0.0)

    keys += [(release_s, release, "linear"),
             (follow_t, follow, "linear"),
             (recoil_t, recoil, "linear"),
             (past_t, past, "linear"),
             (flex_t, flex, "out", {"hold": celebration_s - flex_t}),
             (celebration_s, flex, "smooth")]
    return dict(action="CelebrateSpike", duration=celebration_s, loop=False,
                keys=keys,
                marks={"windup": 21, "release": int(round(release_s * FPS)),
                       "flex": 48})


# ---------------------------------------------------------------- backflip
def _lerp_pose(a, b, u):
    """Linear blend of two pose dicts (numbers and tuples), for extra keys
    that sit on a segment's straight line with one channel overridden. A
    channel one endpoint does not pose keeps the other endpoint's value: the
    per-frame sample() then blends it against that channel's default, never
    against None."""
    out = {}
    for k in set(a) | set(b):
        x, y = a.get(k), b.get(k)
        if x is None:
            out[k] = y
        elif y is None:
            out[k] = x
        elif isinstance(x, (int, float)) and isinstance(y, (int, float)):
            out[k] = x + (y - x) * u
        elif isinstance(x, tuple) and isinstance(y, tuple) and len(x) == len(y):
            out[k] = tuple(i + (j - i) * u for i, j in zip(x, y))
        else:
            out[k] = y if u >= 0.5 else x
    return out


def celebrate_backflip():
    """Backflip: dip, take off the spot, a full tuck flip, land on the same
    spot and soak, then rise with the ball held overhead (issue #738).

    Air time is 2 * sqrt(2 * backflip_hop_m / gravity_mps2), both from data,
    so the clip lands when the physics says it lands. The hips pitch runs
    down 45 degrees per air key and never wraps back inside the clip; the
    feet tuck to the chest from u = 1/8 and open from u = 5/8, both carried
    in the hips' frame with body() so they follow the flip. The foot aim
    tracks the flip (foot_rot 50 + 45 * i, one continuous run from the push
    off to the flat landing at 360 degrees) so the toes always aim with the
    body and the knees never fold backwards. The left arm throws in a
    windmill arc about the shoulder, never through it, and the pull into the
    tuck gets its own halfway key so no frame swings more than the QA
    allows."""
    celebration_s = tuning.value(FLAIR, "celebration_s")
    hop = tuning.value(FLAIR, "backflip_hop_m")
    gravity = tuning.value(MOVEMENT, "gravity_mps2")
    air = 2.0 * math.sqrt(2.0 * hop / gravity)
    takeoff_t = 0.40

    stand = _stand()

    # the crouch and the drive: hips rising 0.70 -> 0.95 with the rate
    # escalating into the launch, the left arm starting its windmill arc
    dip = dict(stand)
    dip.update({"hips": (0, 0.03, 0.70), "hips_rot": (20, 0, 0),
                "head": (-10, 0, 0),
                "l_hand": (0.28, 0.0, 0.96), "l_elbow": (0.5, 0.25, -0.15)})
    r1 = dict(dip)
    r1.update({"hips": (0, 0.03, 0.74), "hips_rot": (14, 0, 0),
               "l_hand": (0.30, -0.23, 1.10), "l_elbow": (0.5, 0.4, 0.0)})
    put(r1, "l", foot(0.14, 0.0, 10, 4))
    put(r1, "r", foot(-0.14, 0.05, 10, -4))
    r2 = dict(r1)
    r2.update({"hips": (0, 0.03, 0.78), "hips_rot": (8, 0, 0),
               "l_hand": (0.30, -0.36, 1.37), "l_elbow": (0.5, 0.4, 0.25)})
    put(r2, "l", foot(0.14, 0.0, 20, 4))
    put(r2, "r", foot(-0.14, 0.05, 20, -4))
    r3 = dict(r2)
    r3.update({"hips": (0, 0.03, 0.86), "hips_rot": (0, 0, 0),
               "l_hand": (0.30, -0.34, 1.63), "l_elbow": (0.45, 0.25, 0.45)})
    put(r3, "l", foot(0.14, 0.0, 30, 4))
    put(r3, "r", foot(-0.14, 0.05, 30, -4))
    # f12: takeoff, heels up on the spot (foot() pivots about the ball), the
    # left arm up front of the shoulder's reach so the elbow stays free
    takeoff = dict(stand)
    takeoff.update({"hips": (0, 0.03, 0.95), "hips_rot": (-10, 0, 0),
                    "head": (-6, 0, 0),
                    "l_hand": (0.30, -0.21, 1.80), "l_elbow": (0.4, 0.1, 0.5)})
    put(takeoff, "l", foot(0.14, 0.0, 40, 4))
    put(takeoff, "r", foot(-0.14, 0.05, 40, -4))

    def air_key(i):
        """One air key at u = i/8: hips pitch -10 - 45 * i (never wrapped),
        hips z on the jump parabola peaking at 0.95 + hop, the foot aim
        tracking the flip."""
        u = i / 8.0
        z = 0.95 + hop * (1.0 - (2.0 * u - 1.0) ** 2)
        pitch = -10 - 45 * i
        pf = 50.0 if i == 1 else 50.0 + 45.0 * i
        p = {"hips": (0, 0.03, z), "hips_rot": (pitch, 0, 0), "head": (-6, 0, 0)}
        carry(p)  # the ball stays tucked through the flip
        p["l_foot_rot"] = (pf, 4)
        p["r_foot_rot"] = (pf, -4)
        if i == 1:  # partial tuck: the ankles halfway in toward the butt
            p["l_foot"] = body(p, (0.105, -0.16, 0.30))
            p["r_foot"] = body(p, (-0.105, -0.16, 0.30))
            p["l_knee"] = body_dir(p, (0.05, -1, 0.2))
            p["r_knee"] = body_dir(p, (-0.05, -1, 0.2))
            p["l_hand"] = body(p, (0.28, -0.32, 1.38))
            p["l_elbow"] = body_dir(p, (0.5, 0.3, 0.2))
        elif i <= 5:  # tuck, knees to the chest, toes aim body-forward-up
            p["l_foot"] = body(p, (0.10, -0.12, 0.50))
            p["r_foot"] = body(p, (-0.10, -0.12, 0.50))
            p["l_knee"] = body_dir(p, (0.05, -1, 0.35))
            p["r_knee"] = body_dir(p, (-0.05, -1, 0.35))
            p["l_hand"] = body(p, (0.24, -0.30, 1.05))
            p["l_elbow"] = body_dir(p, (0.9, 0.3, -0.2))
        else:  # open: the feet hang 0.55 m straight below the hips in world
            # space (expressed in the body frame), so the legs pike down under
            # the body instead of trailing behind it like a plank, and the
            # descent to the landing spot stays vertical (no skid)
            for sgn, side in ((1.0, "l"), (-1.0, "r")):
                hang = HIPS_REST + rot((-pitch, 0, 0)) @ Vector((0.14 * sgn, 0.0, -0.55))
                p[side + "_foot"] = body(p, (hang.x, hang.y, hang.z))
            p["l_knee"] = body_dir(p, (0.15, -1, -0.3))
            p["r_knee"] = body_dir(p, (-0.15, -1, -0.3))
            p["l_toes_free"] = p["r_toes_free"] = 1
            p["l_hand"] = body(p, (0.30, -0.10, 1.25))
            p["l_elbow"] = body_dir(p, (0.8, 0.2, -0.4))
        return p

    keys = [(0.0, stand, "smooth"), (0.26, dip, "linear"), (0.295, r1, "linear"),
            (0.33, r2, "linear"), (0.365, r3, "linear"),
            (takeoff_t, takeoff, "linear")]
    for i in range(1, 8):
        keys.append((takeoff_t + i * air / 8.0, air_key(i), "linear"))
    # the pull into the tuck: a halfway key on the takeoff -> first air key
    # line with the arm eased down the middle of its sweep
    pull_pose = _lerp_pose(takeoff, air_key(1), air / 16.0 / (air / 8.0))
    pull_pose["l_hand"] = (0.29, 0.0, 1.85)
    pull_pose["l_elbow"] = (0.45, 0.23, 0.25)
    keys.append((takeoff_t + air / 16.0, pull_pose, "linear"))
    # and a quarter key, so the toes do not jump half a metre in one frame
    # right after the takeoff
    quarter_pose = _lerp_pose(takeoff, pull_pose, 0.5)
    keys.append((takeoff_t + air / 32.0, quarter_pose, "linear"))
    keys.sort(key=lambda k: k[0])

    # f30: the land, back on the takeoff spot, soaking
    land = {"hips": (0, 0.06, 0.72), "hips_rot": (-345, 0, 0),
            "chest": (-5, 0, 0), "head": (-8, 0, 0),
            "l_foot": (0.14, 0.0, ANKLE), "l_foot_rot": (360, 4),
            "r_foot": (-0.14, 0.05, ANKLE), "r_foot_rot": (360, -4),
            "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    carry(land, free=(0.28, -0.05, 1.15))

    # f38: rise out of the soak, the last 15 degrees of the flip unwind
    rise = dict(land)
    rise.update({"hips": (0, 0.05, 0.90), "hips_rot": (-360, 0, 0),
                 "chest": (0, 0, 0), "head": (-6, 0, 0),
                 "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0),
                 "r_hand": (-0.25, -0.06, 1.55), "r_elbow": (-0.35, 0.1, 0.5),
                 "l_hand": (0.24, -0.05, 1.60), "l_elbow": (0.4, 0.1, 0.5)})

    # f47: arms up, ball held overhead in the right hand; holds to the end
    arms_up = {"hips": (0, 0.04, 0.91), "hips_rot": (-360, 0, 0),
               "chest": (-6, 0, 0), "head": (-15, 0, 0),
               "l_foot": (0.14, 0.0, ANKLE), "l_foot_rot": (360, 4),
               "r_foot": (-0.14, 0.05, ANKLE), "r_foot_rot": (360, -4),
               "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0),
               "r_hand": (-0.15, -0.05, 2.00), "r_elbow": (-0.35, 0.1, 0.5),
               "r_fingers": 1.5,
               "l_hand": (0.20, -0.05, 2.00), "l_elbow": (0.35, 0.1, 0.5),
               "l_fingers": 2.0}
    arms_up_t = 47 / FPS
    keys += [(takeoff_t + air, land, "in"),
             (38 / FPS, rise, "smooth"),
             (arms_up_t, arms_up, "smooth", {"hold": celebration_s - arms_up_t}),
             (celebration_s, arms_up, "smooth")]
    return dict(action="CelebrateBackflip", duration=celebration_s, loop=False,
                keys=keys,
                marks={"takeoff": 12, "peak": int(round((takeoff_t + air / 2) * FPS)),
                       "land": int(round((takeoff_t + air) * FPS)),
                       "arms_up": 47})


# ---------------------------------------------------------------- arcade pose
def celebrate_arcade_pose():
    """Arcade pose: both feet hop into a wide stance while the ball arm snaps
    straight up and the left fist goes out to the crowd; a small breath, then
    back to a stand (issue #738). The lean and roll come from FlairTuning
    (hips + chest add up to arcade_pose_lean_deg)."""
    celebration_s = tuning.value(FLAIR, "celebration_s")
    lean = tuning.value(FLAIR, "arcade_pose_lean_deg")
    roll = tuning.value(FLAIR, "arcade_pose_roll_deg")

    stand = _stand()

    # f6: both feet in the air on the way into the stance, arms rising
    hop = dict(stand)
    hop.update({"hips": (0.02, 0.04, 0.88), "hips_rot": (-4, 6, 6),
                "l_foot": (0.22, -0.05, 0.22), "l_foot_rot": (-20, 4),
                "r_foot": (-0.18, 0.09, 0.20), "r_foot_rot": (-20, -4),
                "l_toes_free": 1, "r_toes_free": 1,
                "r_hand": (-0.21, -0.02, 1.80), "r_elbow": (-1, 0, 0.2),
                "l_hand": (0.50, -0.28, 1.40), "l_elbow": (0.7, 0.3, -0.5)})

    # f10: feet landed in the wide stance, arms nearly there
    land = {"hips": (0.05, 0.05, 0.86),
            "hips_rot": (-lean / 2, roll, 15),
            "chest": (-lean / 2, 0, 0), "head": (-20, 0, 15),
            "l_foot": (0.30, -0.10, ANKLE), "l_foot_rot": (0, 6),
            "l_knee": (0.5, -1, 0), "r_knee": (-0.3, -1, 0),
            "r_hand": (-0.22, 0.0, 2.05), "r_elbow": (-1, 0, 0.2),
            "r_fingers": 0.5,
            "l_hand": (0.68, -0.40, 1.52), "l_elbow": (0.7, 0.3, -0.5),
            "l_fingers": 2.0}
    put(land, "r", foot(-0.22, 0.12, 15, -4))

    # f12: the hit -- arms finish on the overshoot; the feet hold still
    hit = dict(land)
    hit.update({"r_hand": (-0.22, 0.0, 2.12), "l_hand": (0.75, -0.45, 1.55)})

    # f30: a small breath (hips +0.01), then back down by f48
    breath = dict(hit)
    breath["hips"] = (0.05, 0.05, 0.87)

    # f54: the feet lift again on the way back to the stand
    back = dict(stand)
    back.update({"hips": (0.03, 0.04, 0.88), "hips_rot": (-4, 4, 4),
                 "l_foot": (0.22, -0.06, 0.22), "l_foot_rot": (-20, 4),
                 "r_foot": (-0.18, 0.09, 0.20), "r_foot_rot": (-20, -4),
                 "l_toes_free": 1, "r_toes_free": 1,
                 "r_hand": (-0.16, -0.10, 1.50), "r_elbow": (-0.8, 0.0, -0.2),
                 "l_hand": (0.40, -0.20, 1.30), "l_elbow": (0.7, 0.3, -0.5)})

    keys = [(0.0, stand, "smooth"),
            (6 / FPS, hop, "smooth"),
            (10 / FPS, land, "out"),
            (12 / FPS, hit, "overshoot"),
            (1.0, breath, "smooth"),
            (1.6, hit, "smooth"),
            (1.8, back, "smooth"),
            (celebration_s, stand, "out")]
    return dict(action="CelebrateArcadePose", duration=celebration_s, loop=False,
                keys=keys, marks={"hit": 12, "release": 48})


# ---------------------------------------------------------------- high step
def taunt_high_step():
    """Two-step high-knee taunt loop (issue #738): the knee punches up to hip
    height, the planted foot sweeps back at the taunt's authored speed
    (top_speed_mps x (1 - taunt_speed_cost)) like the run clips, the hips bob
    high_step_bob_m over each flight, and the ball is held high in the right
    hand. Frame 12 equals frame 0, so the loop seam is exact.

    Planted feet sweep at a constant speed with linear easing (motion QA
    measures the speed change, not the distance), and every repositioning
    foot travels through the air."""
    top = tuning.value(MOVEMENT, "top_speed_mps")
    cost = tuning.value(CARRIER, "taunt_speed_cost")
    bob = tuning.value(FLAIR, "high_step_bob_m")
    v_ref = top * (1.0 - cost)
    contact_frames = 2  # guess: 0.07 s on the turf
    sweep = v_ref * contact_frames / FPS
    front = -0.50  # guess: the foot lands this far ahead of the hips
    back_y = front + sweep  # the push-off spot, under the hips
    hips_low, hips_high = 0.88, 0.88 + bob

    # the ball hand is authored in the body frame so it rides the hip bob:
    # a world-fixed hand would cover the face at the top of the bob
    ball_hand, ball_elbow = (-0.30, -0.14, 1.85), (-1.0, 0.0, -0.2)
    fwd_hand, back_hand = (0.25, -0.35, 1.35), (0.28, 0.25, 0.95)
    mid_hand = (0.26, -0.05, 1.15)
    fwd_elbow, back_elbow = (0.6, -0.2, -0.3), (0.5, 0.9, -0.3)
    mid_elbow = (0.6, 0.3, -0.3)

    def pose(hips_z, l_hand, l_elbow):
        p = {"hips": (0, 0.03, hips_z), "hips_rot": (6, 0, 0),
             "chest": (3, 0, 0), "head": (-8, 0, 0),
             "l_hand": l_hand, "l_elbow": l_elbow, "l_fingers": 2.0}
        p["r_hand"] = body(p, ball_hand)
        p["r_elbow"] = body_dir(p, ball_elbow)
        p["r_fingers"] = 2.0
        return p

    def planted(side, y):
        return {side + "_foot": (0.14 if side == "l" else -0.14, y, ANKLE),
                side + "_foot_rot": (0, 4 if side == "l" else -4)}

    def knee_up(side):
        # thigh up to horizontal, the shin hanging forward: the foot under the
        # knee, toes pointed down -- the strut, not a butt kick
        return {side + "_foot": (0.13 if side == "l" else -0.13, -0.20, 0.50),
                side + "_foot_rot": (-25, 4 if side == "l" else -4),
                side + "_toes_free": 1,
                side + "_knee": (0.15 if side == "l" else -0.15, -1, 0.4)}

    def reach(side, y, z):
        x = (0.15 if z > 0.3 else 0.16) * (1 if side == "l" else -1)
        return {side + "_foot": (x, y, z),
                side + "_foot_rot": (-30 if z > 0.3 else -20,
                                     4 if side == "l" else -4),
                side + "_toes_free": 1,
                side + "_knee": (0.15 if side == "l" else -0.15, -1, 0.1)}

    f0 = pose(hips_low, fwd_hand, fwd_elbow)
    f0.update(planted("l", front))
    f0.update(knee_up("r"))
    f2 = pose(0.94, mid_hand, mid_elbow)
    f2.update(planted("l", back_y))
    f2.update(reach("r", -0.44, 0.30))
    f4 = pose(hips_high, back_hand, back_elbow)
    f4.update(knee_up("l"))
    f4.update(reach("r", -0.48, 0.18))
    f6 = pose(hips_low, back_hand, back_elbow)
    f6.update(planted("r", front))
    f6.update(knee_up("l"))
    f8 = pose(0.94, mid_hand, mid_elbow)
    f8.update(planted("r", back_y))
    f8.update(reach("l", -0.44, 0.30))
    f10 = pose(hips_high, fwd_hand, fwd_elbow)
    f10.update(knee_up("r"))
    f10.update(reach("l", -0.48, 0.18))
    f12 = dict(f0)  # the loop seam

    keys = [(0.0, f0, "smooth"),
            (2 / FPS, f2, "linear"),   # the planted sweep: constant speed
            (4 / FPS, f4, "smooth"),
            (6 / FPS, f6, "smooth"),
            (8 / FPS, f8, "linear"),   # the planted sweep: constant speed
            (10 / FPS, f10, "smooth"),
            (12 / FPS, f12, "smooth")]
    return dict(action="TauntHighStep", duration=12 / FPS, loop=True,
                keys=keys, marks={"l_contact": 0, "r_contact": 6})


# ---------------------------------------------------------------- chest thump
def taunt_chest_thump():
    """Upper-body chest thump (issue #738): two beats of leaning back
    (chest_thump_pitch_deg split over chest and upper) with the left fist
    banging the left pec, ball arm in the run carry the whole clip, ending in
    the run carry so the upper layer fades out cleanly. The lean is authored
    in chest/upper, never hips_rot: the hips belong to the legs layer."""
    taunt_s = tuning.value(CARRIER, "taunt_duration_s")
    lean = tuning.value(FLAIR, "chest_thump_pitch_deg")

    def run_carry():
        return run_pose(lead="l")

    def lean_p():
        p = run_carry()
        p["chest"] = (-lean / 2, 0, 0)
        p["upper"] = (-lean / 2, 0, 0)
        p["head"] = (-15, 0, 0)
        p["l_hand"] = (0.26, -0.34, 1.38)
        p["l_elbow"] = (1.0, 0.0, 0.0)
        p["l_fingers"] = 2.0
        return p

    def thump_p():
        p = run_carry()
        p["chest"] = (4, 0, 0)
        p["head"] = (5, 0, 0)
        p["l_hand"] = (0.10, -0.17, 1.36)  # left fist on the left pec
        p["l_elbow"] = (1.0, 0.0, 0.0)     # elbow out
        p["l_fingers"] = 2.0
        return p

    run = run_carry()
    run["l_elbow"] = (1.0, 0.0, 0.0)  # one pole for the whole clip
    # the fist pulls out over three frames (with a halfway key so no single
    # frame swings the forearm past the QA limit) and bangs in over two; the
    # return bows back through the cock position (an arc, not a straight cut)
    # so the forearm reverses the way it came
    out_mid = _lerp_pose(run, lean_p(), 0.5)
    out_mid["l_hand"] = (0.34, -0.20, 1.10)  # arced out from the shoulder
    out_mid["l_elbow"] = (1.0, 0.0, 0.0)
    out_quarter = _lerp_pose(out_mid, lean_p(), 0.5)
    bang_mid = _lerp_pose(lean_p(), thump_p(), 0.5)
    keys = [(0.0, run, "linear"),
            (1.5 / FPS, out_mid, "linear"),
            (2.25 / FPS, out_quarter, "linear"),
            # the cock pauses for half a frame before each bang, so the
            # forearm never reverses inside one frame
            (3 / FPS, lean_p(), "linear", {"hold": 0.5 / FPS}),
            (4 / FPS, bang_mid, "linear"),
            (5 / FPS, thump_p(), "linear"),
            (8.5 / FPS, out_mid, "linear"),
            (12 / FPS, lean_p(), "linear", {"hold": 0.5 / FPS}),
            (13 / FPS, bang_mid, "linear"),
            (14 / FPS, thump_p(), "linear",
             {"arc": {"l_hand": (0.10, 0.02, 0.02)}}),
            (taunt_s, run_carry(), "smooth",
             {"arc": {"l_hand": (0.035, -0.10, 0.08)}})]
    return dict(action="TauntChestThump", duration=taunt_s, loop=False,
                keys=keys, marks={"thump_1": 5, "thump_2": 14}, layer="upper")


# ---------------------------------------------------------------- ball spin
def taunt_ball_spin():
    """Upper-body ball spin setup (issue #738): the ball rolls out of the
    carry onto an open, upturned palm at chest height and stays there while
    the game turns it ball_spin_turns times about the vertical (Phase B,
    ball.gd); the hand makes small circles under it. Legs keep running. The
    palm rolls through palm-in on the way out and back, never upside down, so
    the wrist does not flip; hand_aim is set on every key so the roll
    interpolates smoothly."""
    taunt_s = tuning.value(CARRIER, "taunt_duration_s")

    # hand_aim (fx, fy, fz, px, py, pz): fingers along f, palm faces p
    tuck_aim = (-0.10, -0.90, -0.40, 0.80, -0.15, -0.55)
    in_palm_aim = (-0.05, -0.97, -0.20, 0.90, 0.0, -0.35)
    mid_aim = (-0.03, -1.0, 0.0, 0.50, 0.0, 0.87)
    out_aim = (-0.05, -1.0, 0.05, 0.0, 0.0, 1.0)

    def run_carry():
        return run_pose(lead="l")

    def with_aim(p, aim):
        p["r_hand_aim"] = aim
        return p

    # f1, f3: the palm rolls through palm-in on the way out of the tuck
    f1 = with_aim(run_carry(), in_palm_aim)
    f1["r_hand"] = (-0.09, -0.22, 1.21)
    f1["r_fingers"] = 1.4
    f3 = with_aim(run_carry(), mid_aim)
    f3["r_hand"] = (-0.07, -0.31, 1.26)
    f3["r_fingers"] = 0.8
    # f5: out, palm up under the ball
    f5 = with_aim(run_carry(), out_aim)
    f5.update({"r_hand": (-0.05, -0.40, 1.30), "r_fingers": 0.5,
               "head": (10, 0, 0), "chest": (-4, 0, 0)})
    # f8, f11: small circles under the ball while the game spins it
    f8 = with_aim(run_carry(), (-0.05, -1.0, 0.05, 0.15, 0.0, 0.99))
    f8.update({"r_hand": (-0.02, -0.40, 1.32), "r_fingers": 0.5,
               "head": (10, 0, 0), "chest": (-4, 0, 0)})
    f11 = with_aim(run_carry(), (-0.05, -1.0, 0.05, -0.15, 0.0, 0.99))
    f11.update({"r_hand": (-0.08, -0.40, 1.28), "r_fingers": 0.5,
                "head": (10, 0, 0), "chest": (-4, 0, 0)})
    # f15: back to centre, palm still up
    f15 = with_aim(run_carry(), out_aim)
    f15.update({"r_hand": (-0.05, -0.40, 1.30), "r_fingers": 0.8,
                "head": (6, 0, 0), "chest": (-2, 0, 0)})
    # f17: the palm rolls back in
    f17 = with_aim(run_carry(), mid_aim)
    f17["r_hand"] = (-0.08, -0.28, 1.24)
    f17["r_fingers"] = 1.4
    f18 = with_aim(run_carry(), tuck_aim)

    keys = [(0.0, with_aim(run_carry(), tuck_aim), "smooth"),
            (1 / FPS, f1, "smooth"),
            (3 / FPS, f3, "smooth"),
            (5 / FPS, f5, "out"),
            (8 / FPS, f8, "smooth"),
            (11 / FPS, f11, "smooth"),
            (15 / FPS, f15, "smooth"),
            (17 / FPS, f17, "smooth"),
            (taunt_s, f18, "smooth")]
    return dict(action="TauntBallSpin", duration=taunt_s, loop=False,
                keys=keys, marks={"out": 5, "back": 15}, layer="upper")


CLIPS = {
    "celebrate_spike": celebrate_spike,
    "celebrate_backflip": celebrate_backflip,
    "celebrate_arcade_pose": celebrate_arcade_pose,
    "taunt_high_step": taunt_high_step,
    "taunt_chest_thump": taunt_chest_thump,
    "taunt_ball_spin": taunt_ball_spin,
}
