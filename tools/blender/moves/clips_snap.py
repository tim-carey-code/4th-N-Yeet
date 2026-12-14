"""Every-snap clips (issue #730): the two-point and under-center stances, the
first steps out of a stance, and the short plant from the dropback into the set.
Same conventions as clips.py: forward -Y, left +X, up +Z, in place.
"""
import clips
import clips_batch3
import keyrig
import clips_qb
from clips import ANKLE, FPS, body, body_dir, heel

# Share of the stance's chest and head pitch each breath takes back.
BREATH_S = 1.5


def _loop(action, pose):
    keys = [(0.0, pose(0), "smooth"), (BREATH_S / 2, pose(1), "smooth"), (BREATH_S, pose(0), "smooth")]
    return dict(action=action, duration=BREATH_S, loop=True, keys=keys,
                marks={"breath in peak": round(BREATH_S / 2 * FPS)})


# ---------------------------------------------------------------- stances
def stance_two_point():
    """Skill players and defensive backs: left foot up, weight on the balls of
    the feet, flat-ish back, hands loose in front of the thighs, eyes up."""
    def pose(b):
        return {
            "hips": (0.0, 0.10, 0.785 + 0.006 * b), "hips_rot": (26, 0, 0),
            "spine": (7 - b, 0, 0), "chest": (7 - b, 0, 0), "upper": (3, 0, 0),
            "neck": (-16, 0, 0), "head": (-18, 0, 0),
            "l_foot": (0.19, -0.05, ANKLE), "l_foot_rot": (0, 8), "l_knee": (0.25, -1, 0),
            "r_foot": (-0.19, 0.29, heel(20)), "r_foot_rot": (-20, -10), "r_knee": (-0.25, -1, 0),
            "l_hand": (0.14, -0.36, 0.80 + 0.006 * b), "l_elbow": (0.35, 1.0, 0.0),
            "r_hand": (-0.14, -0.30, 0.79 + 0.006 * b), "r_elbow": (-0.35, 1.0, 0.0),
            "l_fingers": 1.0, "r_fingers": 1.0,
        }
    return _loop("StanceTwoPoint", pose)


def stance_under_center():
    """The QB under center: feet even and shoulder wide, knees bent, both hands
    reaching out together, the right one on top (palm down), the left under it
    with the palm up, waiting for the ball. Eyes on the defense."""
    def pose(b):
        return {
            "hips": (0.0, 0.12, 0.72 + 0.005 * b), "hips_rot": (30, 0, 0),
            "spine": (7 - b, 0, 0), "chest": (8 - b, 0, 0), "upper": (4, 0, 0),
            "neck": (-18, 0, 0), "head": (-20, 0, 0),
            "l_foot": (0.23, 0.0, ANKLE), "l_foot_rot": (0, 10), "l_knee": (0.3, -1, 0),
            "r_foot": (-0.23, 0.04, ANKLE), "r_foot_rot": (0, -10), "r_knee": (-0.3, -1, 0),
            # Heels of the hands together, under where the center's ball is.
            "r_hand": (-0.05, -0.36, 0.73 + 0.004 * b), "r_elbow": (-0.9, 0.5, -0.1),
            "r_hand_aim": (0.25, -0.9, -0.35, 0.0, -0.35, -0.94),
            "l_hand": (0.06, -0.34, 0.66 + 0.004 * b), "l_elbow": (0.9, 0.5, -0.3),
            "l_hand_aim": (-0.55, -0.83, -0.08, 0.0, -0.1, 1.0),
            "l_fingers": 0.4, "r_fingers": 0.4,
        }
    return _loop("StanceUnderCenter", pose)


# ---------------------------------------------------------------- stance starts
START_FRAMES = 12
# The front foot stays planted to this frame, sweeping back under a body that is
# speeding up: SWEEP_A * frame^2 metres, so its speed only ever rises.
LIFT_OFF = 5
SWEEP_A = 0.0016


def _start(action, stance):
    """First two steps out of a stance: push off the back (right) foot while the
    left stays planted, step right, then left, rising into the run. Frame 0 is
    the stance's own first pose, so no blend is needed and nothing slides."""
    def torso(hy, hz, pitch, yaw):
        return {"hips": (0.0, hy, hz), "hips_rot": (pitch, 0, yaw),
                "chest": (5, 0, -yaw * 1.6), "upper": (2, 0, -yaw * 0.6),
                "neck": (-pitch * 0.35, 0, 0), "head": (-pitch * 0.45, 0, 0),
                "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}

    def feet(p, left, right):
        clips_batch3.put(p, "l", left)
        clips_batch3.put(p, "r", right)
        return p

    def arms(p, l, l_el, r, r_el):
        """Free pumping arms (nobody has the ball as he leaves a stance), given
        in the hips' frame."""
        p["l_hand"], p["l_elbow"] = body(p, l), body_dir(p, l_el)
        p["r_hand"], p["r_elbow"] = body(p, r), body_dir(p, r_el)
        p["l_fingers"] = p["r_fingers"] = 1.0
        return p

    foot = clips_batch3.foot
    set_pose = stance()["keys"][0][1]
    lx, ly = set_pose["l_foot"][0], set_pose["l_foot"][1]
    # 2: push. Weight goes over the front foot, back heel drives up. The arms
    # are only half way out of the stance, so they swing and do not snap.
    push = feet(torso(0.03, (set_pose["hips"][2] + 0.72) / 2, (set_pose["hips_rot"][0] + 48) / 2, -3),
                foot(lx, ly, 6, 8), foot(set_pose["r_foot"][0], set_pose["r_foot"][1] + 0.02, 44, -8))
    # 4: right knee drives through, left pushes.
    drive1 = feet(torso(-0.06, 0.74, 44, 5),
                  foot(0.19, 0.08, 30, 8), ((-0.12, -0.08, 0.34), (-25, 0)))
    arms(drive1, (0.20, -0.40, 1.24), (0.8, 0.5, -0.7), (-0.26, 0.24, 1.02), (-0.3, 1, -0.3))
    for key in ("l_hand", "l_elbow", "r_hand", "r_elbow"):
        push[key] = tuple((a + b) / 2 for a, b in zip(set_pose[key], drive1[key]))
    push["l_fingers"] = push["r_fingers"] = 1.0
    # 6: right lands under the pads.
    step1 = feet(torso(-0.07, 0.76, 40, 5),
                 ((0.16, -0.08, 0.22), (-55, 0)), foot(-0.12, -0.20))
    arms(step1, (0.22, -0.30, 1.18), (0.8, 0.6, -0.6), (-0.26, 0.14, 1.04), (-0.3, 1, -0.3))
    # 8: left knee drives through.
    drive2 = feet(torso(-0.07, 0.79, 35, -5),
                  ((0.12, -0.03, 0.35), (-30, 0)), foot(-0.11, 0.06, 18))
    arms(drive2, (0.28, 0.18, 1.02), (0.3, 1, -0.3), (-0.22, -0.32, 1.20), (-0.8, 0.5, -0.7))
    # 10: left lands.
    step2 = feet(torso(-0.05, 0.81, 30, -5),
                 foot(0.11, -0.22), foot(-0.11, 0.33, 44))
    arms(step2, (0.30, 0.26, 1.00), (0.3, 1, -0.3), (-0.22, -0.34, 1.20), (-0.8, 0.5, -0.7))
    # 12: into the run.
    run = feet(torso(-0.04, 0.84, 24, -3),
               foot(0.11, -0.06), ((-0.11, 0.42, 0.28), (-45, 0)))
    arms(run, (0.29, 0.20, 1.02), (0.3, 1, -0.4), (-0.22, -0.30, 1.18), (-0.8, 0.5, -0.7))

    keys = [(0.0, set_pose, "smooth"), (2 / FPS, push, "in"), (4 / FPS, drive1, "linear"),
            (6 / FPS, step1, "in"), (8 / FPS, drive2, "linear"), (10 / FPS, step2, "linear"),
            (START_FRAMES / FPS, run, "linear")]
    keys = [(f / FPS, keyrig.sample(keys, f / FPS), "linear") for f in range(START_FRAMES + 1)]
    for f in range(1, LIFT_OFF + 1):
        raise_deg = 50.0 * (f / LIFT_OFF) ** 2
        clips_batch3.put(keys[f][1], "l", foot(lx, ly + SWEEP_A * f * f, raise_deg, 8))
    return dict(action=action, duration=START_FRAMES / FPS, loop=False, keys=keys,
                marks={"push": 2, "first step (right)": 6, "second step (left)": 10})


def stance_start_three_point():
    return _start("StanceStartThreePoint", clips.stance_three_point)


def stance_start_two_point():
    return _start("StanceStartTwoPoint", stance_two_point)


# ---------------------------------------------------------------- drop plant
SET_FRAMES = 6


def qb_drop_set():
    """The last skip of the drop: from the dropback's first pose the back foot
    plants, the front foot steps down into the set stance and the hips sink over
    them. Ends on qb_pocket_set's first pose, so a throw starts from it."""
    drop = clips_qb.qb_dropback()["keys"][0][1]
    set_pose = clips_qb.qb_pocket_set()["keys"][0][1]

    def mix(a, b, t):
        out = dict(a)
        for k in set(a) | set(b):
            x, y = a.get(k), b.get(k)
            if x is None or y is None:
                out[k] = y if t >= 0.5 else x
            elif isinstance(x, (int, float)):
                out[k] = x + (y - x) * t
            else:
                out[k] = tuple(i + (j - i) * t for i, j in zip(x, y))
        return out

    keys = [(0.0, drop, "linear")]
    for f in range(1, SET_FRAMES + 1):
        u = f / SET_FRAMES
        p = mix(drop, set_pose, u * u * (3 - 2 * u))
        # The hips sink over the plant, then settle into the set height.
        hx, hy, hz = p["hips"]
        p["hips"] = (hx, hy, hz - {3: 0.015, 4: 0.025, 5: 0.02}.get(f, 0.0))
        # The back (right) foot is planted by frame 2, the front one by frame 4.
        for side, down in (("r", 2), ("l", 4)):
            t = min(1.0, f / down)
            for key in (side + "_foot", side + "_foot_rot", side + "_knee"):
                p[key] = mix({key: drop[key]}, {key: set_pose[key]}, t)[key]
            if t >= 1.0:
                p[side + "_toes_free"] = set_pose[side + "_toes_free"]
            else:
                p[side + "_foot"] = (p[side + "_foot"][0], p[side + "_foot"][1],
                                     p[side + "_foot"][2] + 0.04 * 4 * t * (1 - t))
        # Both hands stay on the ball the whole way.
        keys.append((f / FPS, p, "linear"))
    return dict(action="QBDropSet", duration=SET_FRAMES / FPS, loop=False, keys=keys,
                marks={"back foot down": 2, "front foot down": 4, "set": SET_FRAMES})


CLIPS = {
    "stance_two_point": stance_two_point,
    "stance_under_center": stance_under_center,
    "stance_start_three_point": stance_start_three_point,
    "stance_start_two_point": stance_start_two_point,
    "qb_drop_set": qb_drop_set,
}
