"""Batch 1 clip definitions (issue #517): hurdle, wall run, wall kick-off,
knockdown fall and get-up. Same conventions as clips.py: forward -Y, left +X,
up +Z, ball in the right arm.

The wall clips put the wall on the character's left (the free arm braces on
it, the ball stays in the outside arm). The wall is a vertical plane at
x = WALL_X, the feet plant on it and the body tips away from it, the same way
round as PlayerVisual's procedural wall run.
"""
from clips import ANKLE, BALL_ELBOW, BALL_HAND, body, body_dir, carry, run_pose, yaw_pt
import keyrig
import tuning

WALL_X = 0.45
# The style hurdle's tuck: how far forward and how high the ankles hang (apex_in, apex_out), which way
# the knees point (up is +) and how far the toes point down (negative degrees).
STYLE_TUCK = dict(fwd_in=0.86, z_in=0.92, fwd_out=0.84, z_out=0.94, pole_z=1.0, toe=20, lean_in=48, lean_out=44)
# How far the ankle and wrist joints sit short of the wall surface, so the
# mesh touches it instead of passing through.
ANKLE_OFF = 0.09
# Body roll on the wall, degrees (negative tips the head right, away from it).
WALL_ROLL = -45


def ball_arm(p, offset, elbow=(0, 0, 0), wrist=(0, 0, 0)):
    """Moves the ball arm off the fixed tuck so it follows the body: offset is
    added to the tucked wrist and elbow is added to the elbow direction, both in
    the hips' frame. The fingers stay closed on the ball."""
    hand = tuple(a + b for a, b in zip(BALL_HAND, offset))
    p["r_hand"] = body(p, hand)
    p["r_elbow"] = body_dir(p, tuple(a + b for a, b in zip(BALL_ELBOW, elbow)))
    p["r_wrist"] = wrist
    p["r_fingers"] = 2.0
    return p


def athletic(yaw=0.0, lean=18, hips_z=0.82):
    """Ready stance: feet staggered, knees bent, ball tucked, off hand forward."""
    p = {"hips": (0, 0.05, hips_z), "hips_rot": (lean, 0, yaw), "chest": (4, 0, 0),
         "head": (-14, 0, 0),
         "l_foot": (0.19, -0.13, ANKLE), "r_foot": (-0.19, 0.15, ANKLE),
         "l_foot_rot": (0, 8), "r_foot_rot": (0, -10),
         "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    carry(p, (0.30, -0.28, 0.98), (0.8, 0.6, -0.4))
    return ball_arm(p, (-0.02, 0.02, -0.08), (0, 0.2, 0))


# ---------------------------------------------------------------- hurdle
def hurdle():
    """Short crouch, both knees high over the tackler, two-foot landing."""
    start = ball_arm(run_pose(lead="r", hips_z=0.87, lean=14), (-0.03, -0.06, 0.0), (0, -0.3, 0))

    crouch = {"hips": (0, 0.05, 0.74), "hips_rot": (24, 0, 0), "chest": (6, 0, 0),
              "head": (-20, 0, 0),
              "l_foot": (0.13, -0.08, ANKLE), "r_foot": (-0.13, 0.10, ANKLE),
              "l_knee": (0.15, -1, 0), "r_knee": (-0.15, -1, 0)}
    carry(crouch, (0.30, 0.16, 0.95), (0.6, 0.8, -0.2))
    ball_arm(crouch, (-0.06, 0.12, -0.16), (0, 0.6, 0.2))  # both arms load back

    takeoff = {"hips": (0, 0.0, 0.93), "hips_rot": (10, 0, 0), "chest": (2, 0, 0),
               "head": (-10, 0, 0),
               "l_foot": (0.13, -0.26, 0.42), "r_foot": (-0.12, 0.20, 0.17),
               "l_foot_rot": (-10, 0), "r_foot_rot": (-40, 0),
               "l_knee": (0.15, -1, 0.4), "r_knee": (-0.15, -1, 0)}
    carry(takeoff, (0.34, -0.26, 1.24), (0.9, 0.3, -0.2))
    ball_arm(takeoff, (0.0, -0.08, 0.06), (0, -0.3, 0), (-15, 0, 0))  # drives up with the jump

    def tuck(hips_z, lean, foot_y, foot_z):
        # lead (left) knee a little higher, heels folded under, chest over the knees
        p = {"hips": (0, 0.06, hips_z), "hips_rot": (lean, 0, 0), "spine": (8, 0, 0),
             "chest": (10, 0, 0), "head": (-30, 0, 0),
             "l_foot": (0.18, foot_y - 0.06, foot_z + 0.04), "r_foot": (-0.18, foot_y + 0.14, foot_z - 0.04),
             "l_foot_rot": (-15, 8), "r_foot_rot": (-35, -8),
             "l_knee": (0.45, -1, 0.9), "r_knee": (-0.45, -1, 0.4)}
        carry(p, (0.48, -0.06, 1.22), (1.0, 0.2, 0.1))
        return ball_arm(p, (0.04, 0.0, 0.02), (0.2, 0, 0))  # squeezed tight over the tackler

    apex_in = tuck(1.02, 24, -0.14, 0.70)
    apex_out = tuck(1.04, 28, -0.18, 0.70)

    reach = {"hips": (0, 0.04, 0.93), "hips_rot": (8, 0, 0), "chest": (4, 0, 0),
             "head": (-8, 0, 0),
             "l_foot": (0.17, -0.24, 0.24), "r_foot": (-0.17, -0.18, 0.23),
             "l_foot_rot": (12, 6), "r_foot_rot": (12, -6),
             "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    carry(reach, (0.42, -0.20, 1.12), (0.9, 0.5, -0.3))
    ball_arm(reach, (-0.08, -0.06, -0.08), (-0.4, 0, 0))  # elbow out for balance

    feet = {"l_foot": (0.18, -0.14, ANKLE), "r_foot": (-0.18, -0.08, ANKLE),
            "l_foot_rot": (0, 8), "r_foot_rot": (0, -8),
            "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    land = dict(feet, hips=(0, 0.06, 0.82), hips_rot=(18, 0, 0), chest=(5, 0, 0),
                head=(-14, 0, 0))
    carry(land, (0.38, -0.24, 0.98), (0.8, 0.6, -0.3))
    ball_arm(land, (-0.10, -0.02, -0.14), (-0.5, 0.2, 0))
    absorb = dict(feet, hips=(0, 0.09, 0.72), hips_rot=(28, 0, 0), chest=(6, 0, 0),
                  head=(-22, 0, 0))
    carry(absorb, (0.34, -0.26, 0.86), (0.8, 0.6, -0.3))
    ball_arm(absorb, (-0.08, -0.06, -0.20), (-0.4, 0.2, 0))

    end = ball_arm(run_pose(lead="l", hips_z=0.86, lean=16), (-0.04, 0.08, -0.10), (0, 0.5, 0.1))

    keys = [(0.0, start, "smooth"), (2 / 30, crouch, "out"), (4 / 30, takeoff, "in"),
            (6 / 30, apex_in, "out"), (8 / 30, apex_out, "linear"), (10 / 30, reach, "in"),
            (11 / 30, land, "linear"), (12 / 30, absorb, "out"), (15 / 30, end, "smooth")]
    return dict(action="Hurdle", duration=0.5, loop=False, keys=keys, fix=dict(soften=30.0, plant=True),
                marks={"crouch": 2, "take-off": 4, "knees tucked": 7, "both feet land": 11,
                       "deepest": 12})


# ---------------------------------------------------------------- style hurdle
def style_hurdle():
    """The style (Ctrl + jump) reverse hurdle: plant, turn the back to the
    tackler, go over folded forward with the knees up, then keep turning the
    same way (left) so the landing faces upfield. The jump takes up the first 26 of 34 frames:
    the game's jump lasts about 0.86 s, so the feet come down on frame 26 and the clip plays at
    about real time. The full 360 is on the Hips
    yaw, like spin_move; the game's own turn is off while this plays.

    keyrig blends hand and foot targets in world space, so a long blend across
    a fast turn cuts through the body and flips the elbows. Each pose here is
    therefore written for a body facing forward, blended in that frame frame by
    frame, and only then carried round by the yaw."""

    def lerp(a, b, u):
        if isinstance(a, tuple):
            return tuple(lerp(x, y, u) for x, y in zip(a, b))
        return a + (b - a) * u

    def spec(local, arm, yaw, hip_yaw=None):
        return dict(local=local, arm=arm, yaw=yaw, hip_yaw=yaw if hip_yaw is None else hip_yaw)

    def mix(a, b, u):
        return dict(local={k: lerp(a["local"][k], b["local"][k], u) for k in a["local"]},
                    arm=lerp(a["arm"], b["arm"], u), yaw=lerp(a["yaw"], b["yaw"], u),
                    hip_yaw=lerp(a["hip_yaw"], b["hip_yaw"], u))

    def build(sp):
        yaw = sp["yaw"]
        p = dict(sp["local"])
        for k in ("l_foot", "r_foot", "l_knee", "r_knee"):
            p[k] = yaw_pt(yaw, p[k])
        for k in ("l_foot_rot", "r_foot_rot"):
            p[k] = (p[k][0], p[k][1] + yaw)
        p["hips_rot"] = (p["hips_rot"][0], 0, sp["hip_yaw"])
        free, elbow, ball, ball_elbow = sp["arm"]
        carry(p, free, elbow)
        return ball_arm(p, ball, ball_elbow)

    def pose(hips, lean, chest, head, l_foot, r_foot, l_rot, r_rot, l_knee, r_knee, spine=0):
        return {"hips": hips, "hips_rot": (lean, 0, 0), "spine": (spine, 0, 0),
                "chest": (chest, 0, 0), "head": (head, 0, 0),
                "l_foot": l_foot, "r_foot": r_foot, "l_foot_rot": l_rot, "r_foot_rot": r_rot,
                "l_knee": l_knee, "r_knee": r_knee}

    # the run-up, written as a spec so the turn that follows is blended in the body's own frame
    start = spec(pose((0, 0.03, 0.87), 14, 3, -12, (0.10, 0.30, 0.24), (-0.10, -0.18, ANKLE),
                      (-35, 0), (0, 0), (0.1, -1, 0), (-0.1, -1, 0)),
                 ((0.22, -0.30, 1.05), (0.3, 1.0, -0.6), (-0.03, -0.06, 0.0), (0, -0.3, 0)), 0)

    # as in the reference: he turns about 90 degrees to face the tackler in a wide, deep
    # crouch, chest up, ball on the hip and the free hand up at the chest, before the feet
    # leave the turf. (The game's jump starts on frame 0, so he is already rising here.)
    load = spec(pose((0, 0.05, 0.74), 18, 4, -6, (0.27, -0.02, ANKLE), (-0.21, -0.10, ANKLE),
                     (0, 18), (0, -8), (0.5, -1, 0), (-0.4, -1, 0)),
                ((0.32, -0.28, 1.16), (0.7, 0.5, -0.2), (-0.04, 0.08, -0.12), (0, 0.4, 0)), 88)
    takeoff = spec(pose((0, 0.02, 0.95), 24, 4, -14, (0.15, -0.26, 0.70), (-0.15, -0.10, 0.60),
                        (10, 0), (5, 0), (0.15, -0.8, 0.7), (-0.15, -0.8, 0.6)),
                   ((0.58, -0.16, 1.12), (0.4, 0.8, -0.5), (0.02, -0.03, 0.03), (0.1, -0.1, 0)), 100)

    def over(yaw, hips_z, lean, fwd_m, foot_z, arm_down=1.0):
        # as in the reference: a tight tuck, knees pulled up under the chest and the feet hanging
        # just forward of them, the back near flat with the head down, the ball held forward
        # at head height, the free arm reaching down toward the tackler
        reach_down = ((0.26, -0.50, 1.15), (0.6, 0.3, -0.4), (0.02, -0.12, 0.06), (0.2, 0, 0))
        rest = ((0.34, -0.24, 1.05), (0.7, 0.5, -0.3), (0.04, 0.0, 0.02), (0.2, 0, 0))
        arm = tuple(lerp(r, d, arm_down) for r, d in zip(rest, reach_down))
        return spec(pose((0, 0.06, hips_z), lean, 8, -12, (0.12, 0.06 - fwd_m, foot_z),
                         (-0.14, 0.14 - fwd_m, foot_z - 0.06), (STYLE_TUCK["toe"], 4), (STYLE_TUCK["toe"] - 2, -4),
                         (0.1, -1, STYLE_TUCK["pole_z"]), (-0.1, -1, STYLE_TUCK["pole_z"]), spine=6), arm, yaw)

    apex_in = over(175, 1.08, STYLE_TUCK["lean_in"], STYLE_TUCK["fwd_in"], STYLE_TUCK["z_in"])
    apex_out = over(185, 1.08, STYLE_TUCK["lean_out"], STYLE_TUCK["fwd_out"], STYLE_TUCK["z_out"])
    descend = over(190, 1.04, 38, 0.60, 0.80, arm_down=0.6)  # unfolding on the way down
    reach = spec(pose((0, 0.04, 0.93), 10, 4, -8, (0.18, -0.24, 0.24), (-0.17, -0.16, 0.22),
                      (12, 6), (12, -6), (0.2, -1, 0), (-0.2, -1, 0)),
                 ((0.48, -0.22, 1.10), (0.9, 0.5, -0.3), (-0.08, -0.06, -0.08), (-0.4, 0, 0)), 190)
    # the spin carries on at a steady rate through the landing (frame 26), pivoting over the left foot, which stays planted under his hips
    # while the right foot swings round
    piv_l = (0.06, -0.04, ANKLE)
    land_feet = [piv_l, (-0.42, 0.08, ANKLE), (0, 8), (0, -8), (0.25, -1, 0), (-0.25, -1, 0)]
    land_arm = ((0.40, -0.24, 0.98), (0.8, 0.6, -0.3), (-0.10, -0.02, -0.14), (-0.5, 0.2, 0))
    land = spec(pose((0, 0.06, 0.82), 18, 5, -12, *land_feet), land_arm, 225)
    absorb = spec(pose((0, 0.09, 0.73), 26, 6, -20, piv_l, (-0.52, 0.10, ANKLE + 0.03), (0, 8), (0, -8), (0.25, -1, 0), (-0.25, -1, 0)),
                  ((0.36, -0.26, 0.88), (0.8, 0.6, -0.3), (-0.08, -0.06, -0.20), (-0.4, 0.2, 0)), 255)
    around = spec(pose((0, 0.07, 0.80), 18, 4, -10, piv_l, (-0.54, -0.16, ANKLE + 0.07), (0, 8), (0, -8),
                       (0.25, -1, 0), (-0.25, -1, 0)), land_arm, 315)
    land2 = spec(pose((0, 0.07, 0.80), 16, 4, -10, (0.10, -0.24, ANKLE + 0.10), (-0.34, -0.02, ANKLE),
                      (0, 8), (0, -8), (0.2, -1, 0), (-0.2, -1, 0)),
                 ((0.34, -0.24, 0.92), (0.8, 0.6, -0.3), (-0.06, -0.02, -0.12), (-0.4, 0.2, 0)), 360)
    # one continuous spin: after the crouch turn (frame 6) the yaw rises every frame, at about
    # 10 degrees a frame, and eases out into the run (no hold at 180 degrees)
    spin = [(6, 100), (14, 182), (19, 232), (24, 282), (26, 302), (28, 322), (30, 340), (32, 354),
            (34, 360)]
    yaws = {}
    for (f0, y0), (f1, y1) in zip(spin, spin[1:]):
        for f in range(f0, f1):
            yaws[f] = y0 + (y1 - y0) * (f - f0) / (f1 - f0)
    yaws[34] = 360.0
    for _ in range(3):  # round the corners of the curve
        old = dict(yaws)
        for f in range(7, 34):
            yaws[f] = 0.25 * old[f - 1] + 0.5 * old[f] + 0.25 * old[f + 1]
    TOE_REACH = 0.16  # ankle to toes, along the foot
    t0 = yaw_pt(yaws[26], (0, -TOE_REACH, 0))
    w0 = yaw_pt(yaws[26], piv_l)
    pivot_toes = (w0[0] + t0[0], w0[1] + t0[1])  # the toes' spot on the turf from touchdown (frame 26)

    # one key a frame from the plant to the landing
    marks = [(0, start), (3, load), (6, takeoff), (14, apex_in), (19, apex_out), (22, descend), (24, reach), (26, land),
             (27, absorb), (29, around), (31, land2)]
    frames = {}
    for (f0, a), (f1, b) in zip(marks, marks[1:]):
        for f in range(f0, f1):
            frames[f] = a if f == f0 else mix(a, b, (f - f0) / (f1 - f0))
    frames[31] = land2
    # round the corners at the keys while airborne (a 1-2-1 blend of the neighbours), so the
    # knees do not kink; the plant, take-off and landing stay as keyed
    smooth = dict(frames)
    for _ in range(2):  # two passes: the fold into the pike eases in and out
        frames = dict(smooth)
        for f in range(7, 25):
            smooth[f] = mix(mix(frames[f - 1], frames[f + 1], 0.5), frames[f], 0.5)
    # the legs' bend eases from the straight kick into the landing: a few extra passes over just the
    # feet and knees between frames 10 and 24, so the knee does not snap from straight to bent
    leg_keys = ("l_foot", "r_foot", "l_knee", "r_knee", "l_foot_rot", "r_foot_rot")
    for _ in range(3):
        old = {f: dict(smooth[f]["local"]) for f in range(9, 26)}
        for f in range(10, 25):
            for k in leg_keys:
                smooth[f]["local"][k] = lerp(lerp(old[f - 1][k], old[f + 1][k], 0.5), old[f][k], 0.5)
    for f in range(7, 32):
        smooth[f] = dict(smooth[f], yaw=yaws[f], hip_yaw=yaws[f])
    keys = []
    pin = (-0.10, -0.18, ANKLE)  # the run-up's right foot: planted while the body turns above it
    for f in range(0, 32):
        p = build(smooth[f])
        if f <= 5:  # pinned through the turn, then it lifts off with the jump
            hold = 1.0 if f <= 3 else (6 - f) / 3.0
            p["r_foot"] = tuple(lerp(p["r_foot"], pin, hold))
            p["r_foot_rot"] = tuple(lerp(p["r_foot_rot"], (0, 0), hold))
        if 26 <= f <= 29:  # pivot on the ball of the left foot: the toes stay where they landed while
            # the heel and ankle swing round them with the body
            fwd = yaw_pt(smooth[f]["yaw"], (0, -TOE_REACH, 0))
            p["l_foot"] = (pivot_toes[0] - fwd[0], pivot_toes[1] - fwd[1], ANKLE)
        keys.append((f / 30, p, "linear"))
    end = ball_arm(run_pose(lead="l", hips_z=0.86, lean=16, yaw=360), (-0.04, 0.08, -0.10), (0, 0.5, 0.1))
    keys.append((34 / 30, end, "out"))
    return dict(action="StyleHurdle", duration=34 / 30, loop=False, keys=keys,
                marks={"crouched, turned 90 degrees": 3, "take-off, back to the tackler": 6, "over, legs out": 14,
                       "still over, turning": 19, "unfolding": 22, "feet reaching down": 24, "both feet land, about 300 degrees round": 26,
                       "deepest": 27, "turning back over the left foot": 29, "turned round, feet down": 31,
                       "running upfield": 34})


# ---------------------------------------------------------------- wall run
def wall_body(p):
    """Ball arm in the outside (right) arm, left hand braced on the wall."""
    ball_arm(p, (0, 0, 0))
    p.setdefault("l_hand", (WALL_X - 0.11, -0.16, 0.93))
    p["l_elbow"] = (-0.1, 0.7, 0.7)
    p["l_fingers"] = 0.0
    return p


def wall_run():
    """Loop of two steps (inside foot lands at frame 0, outside at 6)."""
    T = 0.4
    frames = 12
    # One foot over one loop, sampled every 3 frames of its own cycle:
    # (y along the wall, height, distance short of the wall, pitch)
    inner = [(-0.30, 0.34, 0.00, 8), (0.02, 0.19, 0.00, 0), (0.30, 0.22, 0.04, -25),
             (-0.20, 0.64, 0.22, 4)]
    keys = []
    for f in range(0, frames + 1, 3):
        i = (f // 3) % 4
        j = (i + 2) % 4
        ly, lz, lgap, lpitch = inner[i]
        ry, rz, rgap, rpitch = inner[j]
        down = 1 if f % 6 == 3 else 0  # mid-stance: hips lowest, drive knee highest
        p = {"hips": (0.0 - 0.02 * (1 - down), 0.02, 0.80 - 0.03 * down),
             "hips_rot": (10, WALL_ROLL, 6 if i in (0, 1) else -6),
             "chest": (4, 10, -6 if i in (0, 1) else 6), "upper": (2, 4, 0),
             "neck": (-6, 8, 0), "head": (-10, 16, 0),
             "l_foot": (WALL_X - ANKLE_OFF - lgap, ly, lz), "r_foot": (WALL_X - ANKLE_OFF - 0.02 - rgap, ry, rz + 0.08),
             "l_foot_rot": (lpitch, 0), "r_foot_rot": (rpitch, 0),
             "l_foot_roll": -55, "r_foot_roll": -55,
             "l_knee": (-0.2, -1, 0.6), "r_knee": (-0.2, -1, 0.6)}
        wall_body(p)
        # outside arm pumps against the outside leg: forward and up while the
        # outside foot swings back, back and down while it drives up
        pump = (0.0, 0.30, -0.30, 0.0)[i]
        ball_arm(p, (-0.03 * abs(pump) / 0.3, 0.10 * pump / 0.3 + 0.02, -0.07 * abs(pump) / 0.3 + 0.06 * (pump < 0)),
                 (0, 0.5 * pump / 0.3, 0.2 * abs(pump) / 0.3))
        keys.append((f / 30, p, "linear"))
    return dict(action="WallRun", duration=T, loop=True, keys=keys, fix=dict(soften=30.0),
                marks={"inside foot lands": 0, "outside foot lands": 6})


# ---------------------------------------------------------------- wall kick-off
def wall_kick_off():
    """Hard plant of the inside foot, then drive off and twist back to the field."""
    # enters from the wall run: inside foot reaching for the wall
    approach = {"hips": (0.0, 0.02, 0.80), "hips_rot": (10, WALL_ROLL, 6),
                "chest": (4, 10, -6), "neck": (-6, 8, 0), "head": (-10, 16, 0),
                "l_foot": (WALL_X - ANKLE_OFF - 0.04, -0.24, 0.36), "r_foot": (0.08, 0.20, 0.34),
                "l_foot_roll": -55, "r_foot_roll": -35, "r_foot_rot": (-25, 0),
                "l_knee": (-0.2, -1, 0.35), "r_knee": (-0.2, -1, 0.1)}
    wall_body(approach)

    load = {"hips": (0.10, 0.02, 0.69), "hips_rot": (16, -40, 8), "spine": (6, 0, 0),
            "chest": (10, 8, 0), "neck": (-8, 8, -10), "head": (-12, 14, -20),
            "l_foot": (WALL_X - ANKLE_OFF, 0.02, 0.27), "l_foot_roll": -65,
            "r_foot": (0.05, -0.12, 0.42), "r_foot_roll": -20, "r_foot_rot": (-10, 0),
            "l_knee": (-0.15, -1, 0.5), "r_knee": (-0.5, -1, 0.3),
            "l_hand": (WALL_X - 0.11, -0.16, 0.80)}
    wall_body(load)
    ball_arm(load, (0.04, 0.06, -0.06), (0.2, 0.3, 0))  # pulled in close for the plant

    push = {"hips": (-0.10, -0.01, 0.88), "hips_rot": (8, -30, -24),
            "chest": (4, 0, -16), "upper": (0, 0, -6), "neck": (-4, 4, -8), "head": (-8, 8, -14),
            "l_foot": (WALL_X - ANKLE_OFF, 0.10, 0.28), "l_foot_roll": -60, "l_foot_rot": (-25, -10),
            "r_foot": (-0.30, -0.30, 0.52), "r_foot_rot": (0, -30),
            "l_knee": (0.1, -1, 0.2), "r_knee": (-0.6, -1, 0.3)}
    carry(push, (0.34, -0.20, 1.16), (0.9, 0.3, -0.2))
    ball_arm(push, (-0.06, 0.14, -0.14), (-0.3, 0.6, 0))  # swings back as the body twists

    air = {"hips": (-0.13, -0.02, 0.93), "hips_rot": (10, -16, -30),
           "chest": (4, 4, -6), "neck": (-4, 4, 0), "head": (-10, 6, 0),
           "l_foot": (0.18, 0.24, 0.36), "l_foot_rot": (-30, -15), "l_foot_roll": -20,
           "r_foot": (-0.40, -0.34, 0.30), "r_foot_rot": (8, -30),
           "l_knee": (0.2, -1, 0), "r_knee": (-0.5, -1, 0.2)}
    carry(air, (0.40, -0.10, 1.14), (1.0, 0.4, -0.2))
    ball_arm(air, (-0.04, -0.06, -0.04), (-0.2, -0.2, 0))

    out = ball_arm(run_pose(lead="r", hips_z=0.86, lean=16), (-0.03, -0.06, 0.0), (0, -0.3, 0))

    keys = [(0.0, approach, "smooth"), (2 / 30, load, "out"), (3 / 30, load, "linear"),
            (5 / 30, push, "in"), (7 / 30, air, "out"), (10 / 30, out, "smooth")]
    return dict(action="WallKickOff", duration=10 / 30, loop=False, keys=keys,
                marks={"foot plant": 2, "push-off": 5, "airborne": 7, "facing the field": 10})


# ---------------------------------------------------------------- knockdown
def down_pose():
    """Flat on the back, a little on the left side so the ball arm stays on top.
    The knockdown ends here and the get-up starts here."""
    p = {"hips": (0.0, 0.10, 0.17), "hips_rot": (-84, 22, 0), "spine": (6, 0, 0),
         "chest": (10, 0, 0), "upper": (8, 0, 0), "neck": (20, 0, 0), "head": (16, 0, 0),
         "l_foot": (0.22, -0.55, 0.11), "r_foot": (-0.16, -0.36, 0.11),
         "l_knee": (0.5, -0.2, 1), "r_knee": (-0.15, -0.3, 1),
         "l_foot_rot": (0, 14), "r_foot_rot": (0, -8),
         "l_hand": (0.52, 0.34, 0.09), "l_elbow": (0.6, 0.0, -0.3), "l_fingers": 0.3}
    p["r_hand"] = body(p, (-0.02, -0.21, 1.18))
    p["r_elbow"] = (-1.0, -0.2, 0.2)
    p["r_fingers"] = 2.0
    return p


def knockdown_fall():
    """Folds at the hit, knees go, lands on the backside and rolls flat."""
    start = athletic()

    fold = {"hips": (0, 0.09, 0.76), "hips_rot": (20, 4, 0), "spine": (16, 0, 0),
            "chest": (20, 0, 0), "upper": (10, 0, 0), "head": (10, 0, 0),
            "l_foot": (0.19, -0.16, ANKLE), "r_foot": (-0.19, 0.08, ANKLE),
            "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    carry(fold, (0.36, -0.34, 0.90), (0.9, 0.4, -0.3))
    ball_arm(fold, (0.10, -0.06, -0.12), (-0.3, 0.2, 0.3), (0, 0, 25))  # clutches it to the belly

    buckle = {"hips": (0, 0.16, 0.54), "hips_rot": (-14, 10, 0), "spine": (16, 0, 0),
              "chest": (16, 0, 0), "upper": (8, 0, 0), "neck": (10, 0, 0), "head": (8, 0, 0),
              "l_foot": (0.22, -0.30, 0.14), "r_foot": (-0.18, -0.08, ANKLE),
              "l_foot_rot": (18, 10), "l_knee": (0.4, -1, 0.3), "r_knee": (-0.25, -1, 0.2)}
    carry(buckle, (0.48, -0.20, 0.82), (0.9, 0.4, 0.2))
    ball_arm(buckle, (0.12, -0.06, -0.10), (-0.3, 0.2, 0.3), (0, 0, 25))

    seat = {"hips": (0, 0.19, 0.22), "hips_rot": (-44, 18, 0), "spine": (14, 0, 0),
            "chest": (14, 0, 0), "upper": (8, 0, 0), "neck": (16, 0, 0), "head": (10, 0, 0),
            "l_foot": (0.24, -0.50, 0.24), "r_foot": (-0.17, -0.32, 0.12),
            "l_foot_rot": (25, 14), "l_knee": (0.45, -0.3, 1), "r_knee": (-0.2, -0.4, 1),
            "l_hand": (0.44, 0.34, 0.24), "l_elbow": (0.6, 0.6, 0.2), "l_fingers": 0.2}
    seat["r_hand"] = body(seat, (0.06, -0.24, 1.10))
    seat["r_elbow"] = (-1.0, 0.2, -0.4)
    seat["r_wrist"] = (0, 0, 25)
    seat["r_fingers"] = 2.0

    flat = down_pose()
    # the back hits and the legs and free arm jolt up before settling
    bounce = dict(down_pose(), hips=(0.0, 0.11, 0.22), neck=(26, 0, 0), head=(24, 0, 0),
                  l_foot=(0.24, -0.52, 0.40), r_foot=(-0.16, -0.38, 0.27),
                  l_hand=(0.56, 0.24, 0.30))
    end = down_pose()

    keys = [(0.0, start, "smooth"), (3 / 30, fold, "out"), (6 / 30, buckle, "linear"),
            (9 / 30, seat, "in"), (11 / 30, flat, "in"), (13 / 30, bounce, "out"),
            (16 / 30, end, "smooth")]
    return dict(action="KnockdownFall", duration=16 / 30, loop=False, keys=keys, fix=dict(soften=30.0, plant=True),
                marks={"hit / fold": 3, "knees buckle": 6, "seat hits": 9, "back hits": 11,
                       "settled": 16})


# ---------------------------------------------------------------- get up
def get_up():
    """Rolls onto the off hand, plants the right foot and drives up."""
    start = down_pose()

    roll = {"hips": (0.02, 0.12, 0.23), "hips_rot": (-40, 24, 10), "spine": (14, 0, 0),
            "chest": (16, 0, -8), "upper": (8, 0, -6), "neck": (10, 0, 0), "head": (0, 0, 0),
            "l_foot": (0.30, -0.42, 0.11), "r_foot": (-0.20, -0.20, 0.11),
            "l_knee": (0.7, -0.4, 0.8), "r_knee": (-0.2, -0.5, 1), "l_foot_rot": (0, 25),
            "l_hand": (0.42, 0.20, 0.20), "l_elbow": (0.6, 0.6, 0.2), "l_fingers": 0.0,
            "l_wrist": (20, 0, 0)}
    roll["r_hand"] = body(roll, (-0.02, -0.22, 1.10))
    roll["r_elbow"] = (-1.0, 0.4, -0.4)
    roll["r_fingers"] = 2.0

    post = {"hips": (0.06, 0.02, 0.38), "hips_rot": (46, 16, 12), "spine": (8, 0, 0),
            "chest": (8, 0, -6), "head": (-22, 0, -6),
            "l_foot": (0.26, 0.14, 0.21), "l_foot_rot": (-50, 10), "l_knee": (0.6, -0.8, 0.8),
            "r_foot": (-0.19, 0.12, ANKLE), "r_foot_rot": (0, -10), "r_knee": (-0.3, -1, 0.2),
            "l_hand": (0.36, -0.30, 0.15), "l_elbow": (0.8, 0.5, 0.1), "l_fingers": 0.0,
            "l_wrist": (50, 0, 0)}
    ball_arm(post, (0.02, 0.02, -0.04), (0.2, 0, 0))

    drive = {"hips": (0.02, 0.07, 0.64), "hips_rot": (36, 4, 4), "chest": (6, 0, 0),
             "head": (-28, 0, 0),
             "l_foot": (0.20, 0.10, 0.19), "l_foot_rot": (-30, 8), "l_knee": (0.3, -1, 0),
             "r_foot": (-0.19, 0.13, ANKLE), "r_foot_rot": (0, -10), "r_knee": (-0.3, -1, 0)}
    carry(drive, (0.34, -0.32, 0.72), (0.8, 0.6, -0.2))
    ball_arm(drive, (-0.06, 0.12, -0.16), (-0.2, 0.6, 0.2))  # swings back as he drives up

    end = athletic()
    keys = [(0.0, start, "smooth"), (4 / 30, roll, "smooth"), (7 / 30, post, "smooth", {"arc": {"l_foot": (0, 0, 0.22), "r_foot": (0, 0, 0.18)}}),
            (10 / 30, drive, "linear"), (15 / 30, end, "out", {"arc": {"l_foot": (0, 0, 0.14)}})]
    # Authored over 0.5 s, played over the game's carrier_getup_s (TackleMotion's
    # GETUP phase), so the athletic stance lands when the phase ends (#719 item 7).
    # Planted windows are spelled out: the left foot swings under him on 4 and 5,
    # and a window found by height would pin it to the turf on the way.
    feet = {"l": [(0, 3), (6, 7)], "r": [(0, 3), (6, 12)]}
    spec = dict(action="GetUp", duration=0.5, loop=False, keys=keys, fix=dict(soften=30.0, plant=feet),
                marks={"off hand down": 4, "foot planted": 7, "drive": 10, "athletic stance": 15})
    return keyrig.retime(spec, tuning.value("data/players/tackle_motion_tuning.tres", "carrier_getup_s"))


CLIPS = {
    "hurdle": hurdle,
    "style_hurdle": style_hurdle,
    "wall_run": wall_run,
    "wall_kick_off": wall_kick_off,
    "knockdown_fall": knockdown_fall,
    "get_up": get_up,
}
