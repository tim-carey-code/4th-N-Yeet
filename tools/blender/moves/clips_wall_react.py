"""Wall and chain-link fence bounce reactions (issue #756, batch 11).

Same conventions as clips.py and clips_batch1.py: forward -Y, left +X, up +Z,
30 fps, in place. Each clip is authored for a wall on the character's left
(the front-left hit); the `_right` copy has the same body motion for a wall on
the right with the ball still tucked in the right arm. PlayerVisual mirrors
the clip for left-handed carriers at load, so all four side/hand combinations
keep the ball in the carrier's own arm.

The reaction starts and ends on the same planted ready stance. Both feet stay
put through the whole clip (the knees absorb the hit), so neither a planted
nor a swinging foot can slide or fold back toward the shin. Length comes from
wall_react_tuning.tres through tuning.py.
"""
from clips import ANKLE, BALL_ELBOW, BALL_HAND, body, body_dir, carry
import tuning

FPS = 30
WALL_REACT_TUNING = "data/players/wall_react_tuning.tres"
DURATION_S = tuning.value(WALL_REACT_TUNING, "duration_s")

# Feet fixed for every key: a staggered ready stance with both soles flat.
L_FOOT = (0.16, -0.08, ANKLE)
R_FOOT = (-0.16, 0.10, ANKLE)
L_FOOT_ROT = (0, 6)
R_FOOT_ROT = (0, -8)


def _mark(fraction):
    return int(round(fraction * DURATION_S * FPS))


def _stance():
    p = {
        "hips": (0.0, 0.04, 0.88), "hips_rot": (8, 0, 0),
        "spine": (2, 0, 0), "chest": (3, 0, 0), "upper": (1, 0, 0),
        "neck": (-4, 0, 0), "head": (-8, 0, 0),
        "l_foot": L_FOOT, "r_foot": R_FOOT,
        "l_foot_rot": L_FOOT_ROT, "r_foot_rot": R_FOOT_ROT,
        "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0),
    }
    carry(p, _free_guard(), (0.6, 0.8, -0.4))
    p["l_fingers"] = 0.8
    return p


def _free_guard():
    return (0.28, -0.22, 1.04)


def _tuck(p, free, elbow, fingers=0.8):
    """Ball tight in the right arm; the left arm takes the free position."""
    carry(p, free, elbow)
    p["l_fingers"] = fingers
    return p


def _feet(p):
    p["l_foot"], p["r_foot"] = L_FOOT, R_FOOT
    p["l_foot_rot"], p["r_foot_rot"] = L_FOOT_ROT, R_FOOT_ROT
    p["l_knee"], p["r_knee"] = (0.2, -1, 0), (-0.2, -1, 0)
    return p


def _wall_pose(side, depth):
    """Pads folded into the wall: roll toward it (side +1 = wall on the left),
    hips drop, knees give and the free arm braces or balances."""
    p = _stance()
    _feet(p)
    p.update({
        "hips": (0.045 * side * depth, 0.045, 0.88 - 0.085 * depth),
        "hips_rot": (8 + 10 * depth, 9 * side * depth, -3 * side * depth),
        "spine": (2 + 3 * depth, 3 * side * depth, 0),
        "chest": (3 + 6 * depth, 4 * side * depth, 0),
        "upper": (1 + 2 * depth, 2 * side * depth, 0),
        "neck": (-4 - 2 * depth, 2 * side * depth, 0),
        "head": (-8 - 3 * depth, 4 * side * depth, 0),
    })
    if side > 0:  # wall on the left: the free left hand braces on it
        free, elbow, fingers = (0.34, -0.14, 1.13 - 0.05 * depth), (0.05, 0.55, 0.35), 0.0
    else:  # ball arm is wall-side; the free left arm balances away from it
        free, elbow, fingers = (0.34, -0.12, 1.06 - 0.04 * depth), (0.65, 0.45, -0.25), 0.6
    _tuck(p, free, elbow, fingers)
    # The ball arm stays tucked against the ribs through the fold.
    p["r_hand"] = body(p, BALL_HAND)
    p["r_elbow"] = body_dir(p, BALL_ELBOW)
    p["r_fingers"] = 2.0
    return p


def _fence_give(side, depth):
    """The chain-link gives a little: a short lean into it before the whip."""
    p = _stance()
    _feet(p)
    p.update({
        "hips": (0.015 * side * depth, 0.045, 0.88 - 0.015 * depth),
        "hips_rot": (8 + 3 * depth, 4 * side * depth, -2 * side * depth),
        "spine": (2 + 1 * depth, 2 * side * depth, 0),
        "chest": (3 + 2 * depth, 2 * side * depth, 0),
        "upper": (1, 1 * side * depth, 0),
        "neck": (-4, 1 * side * depth, 0),
        "head": (-8, 2 * side * depth, 0),
    })
    _tuck(p, (0.30, -0.18, 1.08 - 0.02 * depth), (0.55, 0.65, -0.35), 0.6)
    return p


def _fence_whip(side, amount):
    """Rattled back off the fence: the torso whips away from it, hips shift
    away, the free arm flings out and the ball stays clamped in the right arm."""
    p = _stance()
    _feet(p)
    p.update({
        "hips": (-0.06 * side * amount, 0.035, 0.89 - 0.015 * amount),
        "hips_rot": (5, -13 * side * amount, 4 * side * amount),
        "spine": (1, -4 * side * amount, 2 * side * amount),
        "chest": (1, -7 * side * amount, 3 * side * amount),
        "upper": (0, -3 * side * amount, 2 * side * amount),
        "neck": (-5, 4 * side * amount, -2 * side * amount),
        "head": (-8, 7 * side * amount, -3 * side * amount),
    })
    if side > 0:
        free, elbow = (0.34, -0.10, 1.20), (0.55, 0.35, -0.15)
    else:
        free, elbow = (0.38, -0.05, 1.16), (0.65, 0.25, -0.10)
    _tuck(p, free, elbow, 0.5)
    p["r_hand"] = body(p, BALL_HAND)
    p["r_elbow"] = body_dir(p, BALL_ELBOW)
    p["r_fingers"] = 2.0
    return p


def _bounce(surface, side, action):
    start = _stance()
    if surface == "wall":
        hit = _wall_pose(side, 0.65)
        deep = _wall_pose(side, 1.0)
        push = _wall_pose(side, 0.25)
        keys = [
            (0.0, start, "smooth"),
            (0.22 * DURATION_S, hit, "out"),
            (0.42 * DURATION_S, deep, "in"),
            (0.68 * DURATION_S, push, "out"),
            (0.86 * DURATION_S, start, "smooth"),
            (DURATION_S, start, "smooth"),
        ]
        marks = {"hit": _mark(0.22), "deepest": _mark(0.42), "push-off": _mark(0.68)}
    else:
        give = _fence_give(side, 1.0)
        whip = _fence_whip(side, 1.0)
        back = _fence_whip(side, 0.25)
        keys = [
            (0.0, start, "smooth"),
            (0.18 * DURATION_S, give, "out"),
            (0.42 * DURATION_S, whip, "out"),
            (0.64 * DURATION_S, back, "in"),
            (0.84 * DURATION_S, start, "smooth"),
            (DURATION_S, start, "smooth"),
        ]
        marks = {"contact": _mark(0.18), "whips away": _mark(0.42), "settles": _mark(0.84)}
    return dict(action=action, duration=DURATION_S, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True), marks=marks)


def wall_bounce_react():
    return _bounce("wall", 1, "WallBounceReact")


def wall_bounce_react_right():
    return _bounce("wall", -1, "WallBounceReactRight")


def fence_bounce_react():
    return _bounce("fence", 1, "FenceBounceReact")


def fence_bounce_react_right():
    return _bounce("fence", -1, "FenceBounceReactRight")


CLIPS = {
    "wall_bounce_react": wall_bounce_react,
    "wall_bounce_react_right": wall_bounce_react_right,
    "fence_bounce_react": fence_bounce_react,
    "fence_bounce_react_right": fence_bounce_react_right,
}
