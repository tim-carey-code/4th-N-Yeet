"""The snap and the air (issue #739, batch 4): the center's stance and snap, the
QB's shotgun stance and catch, a jump, a swat, and the running and standing
landings. Same conventions as clips.py: forward -Y, left +X, up +Z, in place,
ball in the right hand.

The air clips are keyed at shares of a plain jump's airtime, which comes from
the game's data; the game stretches them to the airtime it predicts.
"""
import math

from mathutils import Vector

import clips
import clips_batch1
import clips_batch3
import clips_blocking
import clips_qb
import keyrig
import tuning
from clips import ANKLE, FPS, carry, run_pose

PLAYER = "data/players/player_visual_tuning.tres"
MOVEMENT = "data/players/movement_tuning.tres"
WALL = "data/players/wall_move_tuning.tres"

# A plain jump's airtime (also the swat leap's): up and down under gravity.
AIRTIME_S = 2.0 * math.sqrt(2.0 * tuning.value(MOVEMENT, "gravity_mps2")
                            * tuning.value(WALL, "standing_jump_height_m")) \
    / tuning.value(MOVEMENT, "gravity_mps2")
# Ground speed the running landing's planted feet sweep at.
LAND_SPEED = tuning.value(PLAYER, "sprint_speed_mps")
STANCE_S = 1.5
# The ball of a flat foot sits this far in front of its ankle.
BALL_AHEAD = clips_qb.FOOT_LEN * math.cos(math.radians(clips_qb.FOOT_REST_PITCH))


def _loop(action, pose):
    keys = [(0.0, pose(0), "smooth"), (STANCE_S / 2, pose(1), "smooth"), (STANCE_S, pose(0), "smooth")]
    return dict(action=action, duration=STANCE_S, loop=True, keys=keys,
                marks={"breath in peak": round(STANCE_S / 2 * FPS)})


# ---------------------------------------------------------------- the snap
def center_stance():
    """Three-point snapper's base: feet even and wide, right hand on the ball
    out in front under the face, left forearm across the thigh, eyes up."""
    def pose(b):
        return {
            "hips": (0.0, 0.20, 0.62 + 0.006 * b), "hips_rot": (80, 0, 0),
            "spine": (8 - 1.5 * b, 0, 0), "chest": (8 - 1.5 * b, 0, 0),
            "upper": (6 - 1.0 * b, 0, 0),
            "neck": (-45, 0, 0), "head": (-40, 0, 0),
            "l_foot": (0.26, -0.02, ANKLE), "l_foot_rot": (0, 10), "l_knee": (0.35, -1, 0),
            "r_foot": (-0.26, 0.02, ANKLE), "r_foot_rot": (0, -10), "r_knee": (-0.35, -1, 0),
            "r_hand": (-0.06, -0.48, 0.20), "r_elbow": (-0.7, 0.6, 0.0),
            "r_hand_aim": (0.15, -0.75, -0.65, 0.35, 0.60, -0.72),
            "l_hand": (0.22, -0.26, 0.50), "l_elbow": (0.9, 0.3, 0.2),
            "l_hand_aim": (-0.45, -0.60, -0.66, -0.25, 0.75, -0.60),
            "r_fingers": 0.8, "l_fingers": 1.2,
        }
    return _loop("CenterStance", pose)


SNAP_FRAMES = 10
RELEASE_FRAME = 3


def _lifted_step(keys, side, first, last, to, lift):
    """Moves one foot between frames first and last on a low hop, so it is off
    the turf whenever it travels."""
    a = keys[first][1][side + "_foot"]
    for f in range(first + 1, len(keys)):
        u = min(1.0, (f - first) / (last - first))
        s = u * u * (3 - 2 * u)
        keys[f][1][side + "_foot"] = (a[0] + (to[0] - a[0]) * s, a[1] + (to[1] - a[1]) * s,
                                      ANKLE + lift * math.sin(math.pi * u))


def center_snap():
    """The snap: the right arm whips the ball back between the legs (it leaves
    the hand on frame 3), then both hands come up and the feet reset into the
    pass-block base. Frame 0 is the stance, the last frame the lockup."""
    start = center_stance()["keys"][0][1]
    block = clips_blocking.block_engage_blocker()["keys"][0][1]
    swing = dict(start, hips=(0.0, 0.20, 0.63), hips_rot=(75, 0, 0))
    swing.update({"r_hand": (-0.04, -0.14, 0.28), "r_elbow": (-0.9, 0.4, 0.4),
                  "r_hand_aim": (0.05, 0.10, -0.99, 0.2, 0.98, 0.10)})
    release = dict(start, hips=(0.0, 0.20, 0.64), hips_rot=(70, 0, 0))
    release.update({"r_hand": (-0.01, 0.12, 0.36), "r_elbow": (-0.9, 0.1, 0.5),
                    "r_hand_aim": (0.0, 0.75, -0.66, 0.0, 0.66, 0.75), "r_fingers": 0.3,
                    "neck": (-44, 0, 0), "head": (-36, 0, 0)})
    rise = keyrig.sample([(0.0, release, "linear"), (1.0, block, "linear")], 0.45)
    rise.update({"hips": (0.0, 0.18, 0.70), "hips_rot": (42, 0, 0),
                 "r_hand": (-0.20, -0.22, 0.66), "r_elbow": (-0.7, 0.6, -0.5),
                 "r_hand_aim": (0.1, -0.7, -0.7, 0.3, 0.6, -0.7),
                 "l_hand": (0.18, -0.34, 0.80), "l_elbow": (0.6, 0.6, -0.7),
                 "l_hand_aim": (-0.1, -0.8, 0.55, -0.1, -0.6, -0.8),
                 "r_fingers": 0.6, "l_fingers": 0.8})
    keys = [(0.0, start, "linear"), (2 / FPS, swing, "in"),
            (RELEASE_FRAME / FPS, release, "linear"), (6 / FPS, rise, "smooth"),
            (SNAP_FRAMES / FPS, block, "smooth")]
    keys = [(f / FPS, keyrig.sample(keys, f / FPS), "linear") for f in range(SNAP_FRAMES + 1)]
    # Both feet stay put through the release, then one short step each.
    for f in range(SNAP_FRAMES + 1):
        for side in ("l", "r"):
            for key in ("_foot", "_foot_rot"):
                keys[f][1][side + key] = start[side + key]
    for f in range(RELEASE_FRAME + 1, SNAP_FRAMES + 1):
        u = (f - RELEASE_FRAME) / (SNAP_FRAMES - RELEASE_FRAME)
        for side in ("l", "r"):
            a, b = start[side + "_foot_rot"], block[side + "_foot_rot"]
            keys[f][1][side + "_foot_rot"] = tuple(x + (y - x) * u for x, y in zip(a, b))
    _lifted_step(keys, "r", RELEASE_FRAME, 7, block["r_foot"], 0.08)
    _lifted_step(keys, "l", 6, SNAP_FRAMES - 1, block["l_foot"], 0.06)
    keys[SNAP_FRAMES] = (SNAP_FRAMES / FPS, block, "linear")
    return dict(action="CenterSnap", duration=SNAP_FRAMES / FPS, loop=False, keys=keys,
                marks={"release": RELEASE_FRAME, "right foot down": 7, "lockup": SNAP_FRAMES})


def _shotgun_pose(b):
    return {
        "hips": (0.0, 0.06, 0.82 + 0.004 * b), "hips_rot": (16, 0, 0),
        "chest": (6 - 1.0 * b, 0, 0), "head": (-12, 0, 0),
        "l_foot": (0.20, -0.02, ANKLE), "l_foot_rot": (0, 8), "l_knee": (0.25, -1, 0),
        "r_foot": (-0.20, 0.08, ANKLE), "r_foot_rot": (0, -10), "r_knee": (-0.25, -1, 0),
        "r_hand": (-0.08, -0.34, 0.98), "r_elbow": (-0.6, 0.6, -0.6),
        "r_hand_aim": (-0.15, -0.25, 0.95, 0.1, -0.95, -0.25),
        "l_hand": (0.08, -0.34, 0.98), "l_elbow": (0.6, 0.6, -0.6),
        "l_hand_aim": (0.15, -0.25, 0.95, -0.1, -0.95, -0.25),
        "r_fingers": 0.6, "l_fingers": 0.6,
    }


def qb_shotgun_stance():
    """Waiting for the snap: feet shoulder wide, right foot a little back,
    knees bent, both hands out at belly height as a target."""
    return _loop("QBShotgunStance", _shotgun_pose)


def _turn(a, b, u):
    """A hand aim (fingers, palm) a share u of the way from aim a to aim b,
    turning the shortest way."""
    def quat(aim):
        return keyrig.frame(Vector(aim[:3]), Vector(aim[3:])).to_quaternion()

    m = quat(a).slerp(quat(b), u).to_matrix()
    return tuple(m.col[1]) + tuple(m.col[2])


def _same_upper(source, onto):
    """`onto` with the upper body of `source`: the torso turns are copied and
    the arms are carried over in the upper chest's frame, so every upper-layer
    bone comes out as in `source` whatever the hips under it do."""
    out = dict(onto)
    for key in ("spine", "chest", "upper", "neck", "head"):
        out[key] = source.get(key, (0, 0, 0))
    r, t = clips_qb.torso(source)
    back = r.inverted()

    def point(w):
        return clips_qb.chest(out, back @ (Vector(w) - t))

    def direction(w):
        return clips_qb.chest_dir(out, back @ Vector(w))

    for side in ("l", "r"):
        out[side + "_hand"] = point(source[side + "_hand"])
        out[side + "_elbow"] = direction(source[side + "_elbow"])
        aim = source[side + "_hand_aim"]
        out[side + "_hand_aim"] = direction(aim[:3]) + direction(aim[3:])
        out[side + "_fingers"] = source[side + "_fingers"]
    return out


CATCH_FRAMES = 15
CATCH_FRAME = 9


def qb_catch_snap():
    """Upper body only: the hands reach to meet the snap, close on it on frame
    9, give a little and pull it up into the pocket carry. The last frame is
    the dropback's first, so the hand-back to the full-body QB clips is clean."""
    start = _shotgun_pose(0)

    def hands(y, z, x, fingers, head, chest_pitch=6):
        p = dict(start, chest=(chest_pitch, 0, 0), head=(head, 0, 0))
        p.update({"r_hand": (-x, y, z), "l_hand": (x, y, z),
                  "r_fingers": fingers, "l_fingers": fingers})
        return p

    reach = hands(-0.42, 1.01, 0.085, 0.5, -4, 8)
    close = hands(-0.40, 1.03, 0.07, 1.3, 2, 8)
    give = hands(-0.36, 1.04, 0.07, 1.3, 4, 7)
    carried = _same_upper(clips_qb.qb_dropback()["keys"][0][1], start)
    mid = keyrig.sample([(0.0, give, "linear"), (1.0, carried, "linear")], 0.7)
    mid.update({"neck": carried["neck"], "head": carried["head"]})
    keys = [(0.0, start, "smooth"), (5 / FPS, reach, "out"), (CATCH_FRAME / FPS, close, "smooth"),
            (11 / FPS, give, "out"), (13 / FPS, mid, "smooth"),
            (CATCH_FRAMES / FPS, carried, "smooth")]
    # The hands turn from the target into the carry grip. Blending the aim
    # vectors straight would roll a wrist over in one frame, so turn them as
    # rotations, evenly from the give to the carry.
    keys = [(f / FPS, keyrig.sample(keys, f / FPS), "linear") for f in range(CATCH_FRAMES + 1)]
    for f in range(12, CATCH_FRAMES):
        u = (f - 11) / (CATCH_FRAMES - 11)
        for side in ("l_hand_aim", "r_hand_aim"):
            keys[f][1][side] = _turn(give[side], carried[side], u)
    return dict(action="QBCatchSnap", duration=CATCH_FRAMES / FPS, loop=False, keys=keys,
                marks={"reach": 5, "catch": CATCH_FRAME, "give": 11, "carry": CATCH_FRAMES},
                layer="upper")


# ---------------------------------------------------------------- the air
def _air_legs(hips_z, lean, left, right, l_pitch=-25, r_pitch=-35, l_knee=0.2, r_knee=-0.2):
    return {"hips": (0.0, 0.04, hips_z), "hips_rot": (lean, 0, 0), "chest": (4, 0, 0),
            "head": (-12, 0, 0),
            "l_foot": left, "l_foot_rot": (l_pitch, 6), "r_foot": right, "r_foot_rot": (r_pitch, -6),
            "l_knee": (l_knee, -1, 0), "r_knee": (r_knee, -1, 0),
            "l_toes_free": 1.0, "r_toes_free": 1.0}


# Take-off, apex, reaching down and touchdown, as shares of the airtime.
def _air_legs_keys():
    takeoff = _air_legs(0.93, 10, (0.12, -0.20, 0.45), (-0.12, 0.30, 0.28), -10, -50)
    apex = _air_legs(0.97, 14, (0.14, -0.10, 0.42), (-0.14, 0.14, 0.38), -20, -40)
    down = _air_legs(0.95, 10, (0.16, -0.18, 0.20), (-0.16, 0.02, 0.23), 0, -25)
    land = _air_legs(0.92, 10, (0.15, -0.24, 0.14), (-0.15, 0.10, 0.22), 8, -25)
    return takeoff, apex, down, land


def jump_air():
    """A plain jump with the ball: lead knee up, push leg trailing, a little
    tuck at the apex, then both legs reaching for the turf."""
    takeoff, apex, down, land = _air_legs_keys()
    for p, free, elbow, ball in (
            (takeoff, (0.30, -0.30, 1.25), (0.9, 0.3, -0.3), (0.0, -0.02, 0.04)),
            (apex, (0.42, -0.10, 1.17), (0.7, 0.6, -0.2), (0.0, 0.0, 0.02)),
            (down, (0.40, -0.16, 1.10), (0.8, 0.6, -0.3), (-0.02, 0.0, -0.04)),
            (land, (0.34, -0.24, 1.02), (0.8, 0.6, -0.4), (-0.02, 0.0, -0.06))):
        carry(p, free, elbow)
        clips_batch1.ball_arm(p, ball)
    keys = [(0.0, takeoff, "smooth"), (0.5 * AIRTIME_S, apex, "out"),
            (0.8 * AIRTIME_S, down, "smooth"), (AIRTIME_S, land, "linear")]
    n = round(AIRTIME_S * FPS)
    return dict(action="JumpAir", duration=AIRTIME_S, loop=False, keys=keys,
                marks={"take-off": 0, "apex": round(0.5 * n), "reach down": round(0.8 * n),
                       "touchdown": n})


def swat_leap():
    """A defender up for the ball: both arms swing up, the right hand chops
    forward and down through it at the top, then the legs reach for the turf."""
    takeoff, apex, down, land = _air_legs_keys()

    def arms(p, left, right, l_aim=None, r_aim=None, fingers=0.0, elbow=(1.0, 0.1, 0.0)):
        p["l_hand"], p["r_hand"] = left, right
        p["l_elbow"], p["r_elbow"] = elbow, (-elbow[0], elbow[1], elbow[2])
        p["l_hand_aim"] = l_aim or (0.0, 0.0, 1.0, 0.0, -1.0, 0.0)
        p["r_hand_aim"] = r_aim or (0.0, 0.0, 1.0, 0.0, -1.0, 0.0)
        p["l_fingers"] = p["r_fingers"] = fingers
        return p

    arms(takeoff, (0.26, -0.34, 1.50), (-0.26, -0.34, 1.52), fingers=0.3)
    up = keyrig.sample([(0.0, takeoff, "linear"), (1.0, apex, "linear")], 0.6)
    arms(up, (0.14, -0.10, 1.98), (-0.13, -0.08, 2.02))
    up["head"] = (-16, 0, 0)
    swat = dict(apex, chest=(8, 0, 6), head=(-8, 0, -6))
    arms(swat, (0.24, -0.08, 1.84), (-0.10, -0.38, 1.84), r_aim=(0.0, -0.75, 0.66, 0.0, -0.66, -0.75))
    # the hand carries on down through the ball while the chest crunches after it
    through = dict(apex, chest=(16, 0, 12), head=(-4, 0, -8))
    arms(through, (0.36, -0.14, 1.66), (-0.08, -0.52, 1.52), r_aim=(0.0, -0.95, -0.30, 0.0, 0.30, -0.95),
         elbow=(0.9, 0.3, -0.3))
    fall = dict(down)
    arms(fall, (0.48, -0.22, 1.36), (-0.44, -0.24, 1.32), (0.2, -0.7, 0.3, 0.0, -0.4, -0.9),
         (-0.2, -0.7, 0.3, 0.0, -0.4, -0.9), 0.8, elbow=(0.7, 0.3, -0.7))
    arms(land, (0.34, -0.18, 1.14), (-0.32, -0.20, 1.12), (0.2, -0.6, -0.3, 0.0, 0.4, -0.9),
         (-0.2, -0.6, -0.3, 0.0, 0.4, -0.9), 1.0, elbow=(0.7, 0.4, -0.7))
    keys = [(0.0, takeoff, "smooth"), (4 / FPS, up, "out"), (7 / FPS, swat, "linear"),
            (9 / FPS, through, "linear"), (11 / FPS, fall, "smooth"), (AIRTIME_S, land, "linear")]
    return dict(action="SwatLeap", duration=AIRTIME_S, loop=False, keys=keys,
                marks={"take-off": 0, "arms up": 4, "swat": 7, "follow through": 9, "arms down": 11,
                       "touchdown": round(AIRTIME_S * FPS)})


# ---------------------------------------------------------------- landings
def _swept(x, ankle_y, frames_down, raise_deg, yaw=0.0):
    """A planted foot under a body running at LAND_SPEED: the ball of the foot
    travels back at exactly that speed, whatever the heel does."""
    ball = (x, ankle_y - BALL_AHEAD + LAND_SPEED * frames_down / FPS)
    return clips_qb.on_ball(ball, yaw, raise_deg)


LAND_RUN_FRAMES = 8


def land_run():
    """Touching down at speed: left foot lands and rides back under him, the
    hips dip, the right knee drives through and lands, and he is running."""
    def torso(hips_z, lean, chest_pitch, free, ball=(0.0, 0.0, 0.0)):
        p = {"hips": (0.0, 0.03, hips_z), "hips_rot": (lean, 0, 0), "chest": (chest_pitch, 0, 0),
             "head": (-12, 0, 0), "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0),
             "l_toes_free": 0.0, "r_toes_free": 0.0}
        carry(p, free)
        return clips_batch1.ball_arm(p, ball)

    end = run_pose(lead="l")
    bodies = [
        (0, torso(0.89, 14, 4, clips.FREE_HAND_FWD)),
        (1, torso(0.83, 16, 6, (0.30, -0.24, 1.00), (0.0, -0.02, -0.04))),
        (3, torso(0.86, 14, 5, (0.30, -0.02, 0.96), (0.0, 0.0, -0.02))),
        (5, torso(0.85, 14, 4, clips.FREE_HAND_BACK)),
        (LAND_RUN_FRAMES, torso(0.89, 12, 3, clips.FREE_HAND_FWD)),
    ]
    body_keys = [(f / FPS, p, "smooth") for f, p in bodies]
    # Left foot: down on frames 0-3, then up and forward again.
    left_down = [(0, 0), (1, 0), (2, 14), (3, 38)]
    left = {f: _swept(0.13, -0.22, f, r) for f, r in left_down}
    left[4] = ((0.12, 0.44, 0.32), (-55, 0))
    left[5] = ((0.11, 0.36, 0.34), (-45, 0))
    left[6] = ((0.11, 0.18, 0.33), (-30, 0))
    left[7] = ((0.10, -0.03, 0.27), (-15, 0))
    left[8] = ((end["l_foot"][0], end["l_foot"][1], 0.17), (0, 0))
    # Right foot: trailing in the air, through, down on frames 5-8.
    right = {0: ((-0.11, 0.30, 0.32), (-45, 0)), 1: ((-0.11, 0.24, 0.38), (-40, 0)),
             2: ((-0.11, 0.10, 0.40), (-30, 0)), 3: ((-0.11, -0.08, 0.36), (-15, 0)),
             4: ((-0.12, -0.22, 0.23), (0, 0))}
    for f, r in ((5, 0), (6, 0), (7, 14), (8, 38)):
        right[f] = _swept(-0.12, -0.20, f - 5, r)
    keys = []
    for f in range(LAND_RUN_FRAMES + 1):
        p = keyrig.sample(body_keys, f / FPS)
        clips_batch3.put(p, "l", left[f])
        clips_batch3.put(p, "r", right[f])
        p["l_toes_free"] = 1.0 if f >= 4 else 0.0
        p["r_toes_free"] = 1.0 if f < 5 else 0.0
        keys.append((f / FPS, p, "linear"))
    return dict(action="LandRun", duration=LAND_RUN_FRAMES / FPS, loop=False, keys=keys,
                marks={"left foot down": 0, "deepest": 1, "left toe-off": 3,
                       "right foot down": 5, "running": LAND_RUN_FRAMES})


LAND_STAND_FRAMES = 9


def land_stand():
    """Touching down on the spot: both feet, a soft sink, and up into the
    athletic stance. The feet stay where they land."""
    ready = clips_batch1.athletic()

    def pose(hips, lean, chest_pitch, free, ball, head=-14):
        p = {"hips": hips, "hips_rot": (lean, 0, 0), "chest": (chest_pitch, 0, 0),
             "head": (head, 0, 0), "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
        carry(p, free, (0.8, 0.6, -0.4))
        clips_batch1.ball_arm(p, ball, (0, 0.2, 0))
        for side, x, yaw in (("l", 0.17, 8), ("r", -0.17, -8)):
            clips_batch3.put(p, side, ((x, -0.06, ANKLE), (0, yaw)))
        return p

    air = pose((0.0, 0.04, 0.93), 8, 3, (0.42, -0.16, 1.10), (-0.02, 0.0, -0.04), -10)
    for side, x, yaw in (("l", 0.17, 8), ("r", -0.17, -8)):
        ankle, frot = clips_qb.on_ball((x, -0.06 - BALL_AHEAD), yaw, 20.0)
        clips_batch3.put(air, side, ((ankle[0], ankle[1], ankle[2] + 0.035), frot))
        air[side + "_toes_free"] = 1.0
    touch = pose((0.0, 0.05, 0.87), 14, 4, (0.40, -0.18, 1.06), (-0.02, 0.0, -0.06))
    deep = pose((0.0, 0.08, 0.74), 24, 7, (0.36, -0.26, 0.90), (-0.02, 0.0, -0.14), -18)
    end = pose(ready["hips"], ready["hips_rot"][0], 4, (0.30, -0.28, 0.98), (-0.02, 0.02, -0.08))
    keys = [(0.0, air, "linear"), (1 / FPS, touch, "linear"), (3 / FPS, deep, "out"),
            (LAND_STAND_FRAMES / FPS, end, "smooth")]
    return dict(action="LandStand", duration=LAND_STAND_FRAMES / FPS, loop=False, keys=keys,
                marks={"feet down": 1, "deepest": 3, "ready": LAND_STAND_FRAMES})


CLIPS = {
    "center_stance": center_stance,
    "center_snap": center_snap,
    "qb_shotgun_stance": qb_shotgun_stance,
    "qb_catch_snap": qb_catch_snap,
    "jump_air": jump_air,
    "swat_leap": swat_leap,
    "land_run": land_run,
    "land_stand": land_stand,
}
