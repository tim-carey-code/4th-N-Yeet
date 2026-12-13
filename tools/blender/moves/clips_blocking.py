"""Blocking clips (animation pass, PR 717): the engaged blocker and the defender
he holds up. Same conventions as clips_qb.py: forward -Y, left +X, up +Z, in
place, hands empty. Both loop while Blocking holds the pair; the game stands
them face to face, so each clip only has to reach the other man's chest.
"""
import math

from clips_qb import FPS, eyes, hands, on_ball, yaw_dir

BLOCK_FRAMES = 20         # one loop: each foot chops once, the hands punch twice


def chop_feet(p, w, half_width, stagger, lift, toe_out, knee_z):
    """Feet under a wide base, each one lifting once a loop in turn (left on the
    first half, right on the second) and landing where it left, so nothing
    slides. stagger puts the left foot ahead (+) of the right."""
    for side, sign, phase in (("l", 1.0, 0.0), ("r", -1.0, math.pi)):
        up = max(0.0, math.sin(w - phase)) ** 1.5
        ball = (sign * half_width, -0.05 - sign * stagger)
        ank, frot = on_ball(ball, sign * toe_out, 10.0 * up)
        p[side + "_foot"] = (ank[0], ank[1], ank[2] + lift * up)
        p[side + "_foot_rot"] = frot
        p[side + "_toes_free"] = 1.0 if up > 0.3 else 0.0
        p[side + "_knee"] = yaw_dir(sign * (toe_out + 4.0), knee_z)
    return p


def block_engage_blocker():
    """Pass-block lockup: a wide, bent-knee base, back flat-ish, both hands
    inside on the defender's chest. He punches twice a loop, sits back between
    punches and chops his feet to stay in front, and his shoulders give a
    little to each side as the defender works."""
    keys = []
    for f in range(BLOCK_FRAMES + 1):
        w = 2 * math.pi * f / BLOCK_FRAMES
        punch = (1 - math.cos(2 * w)) / 2          # 0 sat back, 1 arms locked out
        sway = math.sin(w)
        p = {"hips": (0.02 * sway, 0.10 - 0.04 * punch, 0.745 + 0.02 * punch),
             "hips_rot": (16 + 4 * punch, -2 * sway, 3 * sway),
             "spine": (5, 1.5 * sway, -2 * sway), "chest": (4 - 2 * punch, 1.0 * sway, -3 * sway),
             "upper": (2, 0, -1 * sway)}
        chop_feet(p, w, 0.27, 0.07, 0.045, 12.0, 0.25)
        eyes(p, 0.0, 4.0)
        reach = -0.34 - 0.20 * punch
        hands(p, (-0.15, reach, 1.50 + 0.03 * punch), (-1.0, 0.3, -0.6), (0.2, -0.35, 0.9, 0.1, -1.0, -0.2),
              (0.15, reach, 1.50 + 0.03 * punch), (1.0, 0.3, -0.6), (-0.2, -0.35, 0.9, -0.1, -1.0, -0.2))
        p["r_fingers"] = p["l_fingers"] = 0.5
        keys.append((f / FPS, p, "linear"))
    return dict(action="BlockEngageBlocker", duration=BLOCK_FRAMES / FPS, loop=True, keys=keys,
                marks={"punch": BLOCK_FRAMES // 4, "second punch": 3 * BLOCK_FRAMES // 4})


def block_engage_defender():
    """The rusher held up in the lockup: lower than the blocker, driving with
    short hard steps, hands on the blocker's chest plate, shoulders ripping
    from side to side as he fights to get an edge."""
    keys = []
    for f in range(BLOCK_FRAMES + 1):
        w = 2 * math.pi * f / BLOCK_FRAMES
        drive = (1 - math.cos(2 * w - 0.8)) / 2    # surges into the blocker twice a loop
        rip = math.sin(w + 0.5)
        p = {"hips": (0.035 * rip, 0.16 - 0.05 * drive, 0.70 + 0.025 * drive),
             "hips_rot": (26 + 6 * drive, -5 * rip, 10 * rip),
             "spine": (6, 3 * rip, 4 * rip), "chest": (5, 3 * rip, 6 * rip),
             "upper": (2, 1 * rip, 3 * rip)}
        chop_feet(p, w, 0.24, 0.16, 0.075, 8.0, 0.2)
        eyes(p, 0.0, 6.0)
        lead = 0.09 * rip                         # the shoulder that is ripping reaches further
        hands(p, (-0.16, -0.36 - 0.12 * drive + lead, 1.46), (-1.0, 0.4, -0.4), (0.2, -0.4, 0.9, 0.1, -1.0, -0.1),
              (0.16, -0.36 - 0.12 * drive - lead, 1.46), (1.0, 0.4, -0.4), (-0.2, -0.4, 0.9, -0.1, -1.0, -0.1))
        p["r_fingers"] = p["l_fingers"] = 0.7
        keys.append((f / FPS, p, "linear"))
    return dict(action="BlockEngageDefender", duration=BLOCK_FRAMES / FPS, loop=True, keys=keys,
                marks={"surge": BLOCK_FRAMES // 4})


PANCAKE_FRAMES = 16


def block_pancake_finish():
    """The blocker finishing a pancake: from the lockup he sinks and loads, then
    drives up through the defender with both arms locking out as the right foot
    steps through (frame 6), stands tall over him for a beat and settles back
    onto a balanced base. The defender plays knockdown_fall under it."""
    from clips_qb import at, tracks
    k = tracks(
        hips={0: (0.0, 0.10, 0.745), 3: (0.0, 0.14, 0.70), 6: (0.0, -0.06, 0.84), 9: (0.0, -0.10, 0.90),
              16: (0.0, 0.02, 0.88)},
        hips_rot={0: (16, 0, 0), 3: (26, 0, 0), 6: (22, 0, 4), 9: (8, 0, 2), 16: (6, 0, 0)},
        spine={0: (5, 0, 0), 3: (8, 0, 0), 6: (2, 0, 2), 9: (-2, 0, 0), 16: (2, 0, 0)},
        chest={0: (4, 0, 0), 3: (8, 0, 0), 6: (-2, 0, 2), 9: (-4, 0, 0), 16: (2, 0, 0)},
        reach={0: -0.34, 3: -0.22, 6: -0.62, 8: -0.60, 12: -0.30, 16: -0.18},
        hand_z={0: 1.50, 3: 1.40, 6: 1.58, 8: 1.50, 12: 1.25, 16: 1.10},
        hand_x={0: 0.15, 8: 0.15, 12: 0.22, 16: 0.26},
        r_ball={0: (-0.27, 0.02), 3: (-0.27, 0.02), 4: (-0.25, -0.08), 6: (-0.20, -0.34), 16: (-0.20, -0.34)},
        r_lift={0: 0.0, 3: 0.0, 4: 0.08, 5: 0.06, 6: 0.0, 16: 0.0},
        r_raise={0: 0.0, 3: 12.0, 4: 10.0, 6: 0.0, 16: 0.0},
        l_ball={0: (0.27, -0.12), 9: (0.27, -0.12), 11: (0.24, -0.22), 13: (0.22, -0.32), 16: (0.22, -0.32)},
        l_lift={0: 0.0, 9: 0.0, 11: 0.06, 13: 0.0, 16: 0.0},
        l_raise={0: 0.0, 6: 14.0, 9: 26.0, 11: 10.0, 13: 0.0, 16: 0.0},
        fingers={0: 0.5, 6: 0.2, 12: 0.9, 16: 1.0},
    )
    keys = []
    for f in range(PANCAKE_FRAMES + 1):
        c = at(k, f)
        p = {"hips": c["hips"], "hips_rot": c["hips_rot"], "spine": c["spine"], "chest": c["chest"],
             "upper": (2, 0, 0)}
        for side, sign in (("l", 1.0), ("r", -1.0)):
            ank, frot = on_ball(c[side + "_ball"], sign * 10.0, c[side + "_raise"])
            lift = c[side + "_lift"]
            p[side + "_foot"] = (ank[0], ank[1], ank[2] + lift)
            p[side + "_foot_rot"] = frot
            p[side + "_toes_free"] = 1.0 if lift > 0.005 else 0.0
            p[side + "_knee"] = yaw_dir(sign * 14.0, 0.25)
        eyes(p, 0.0, 10.0 if f >= 8 else 4.0)
        x, y, z = c["hand_x"], c["reach"], c["hand_z"]
        hands(p, (-x, y, z), (-1.0, 0.3, -0.6), (0.2, -0.35, 0.9, 0.1, -1.0, -0.2),
              (x, y, z), (1.0, 0.3, -0.6), (-0.2, -0.35, 0.9, -0.1, -1.0, -0.2))
        p["r_fingers"] = p["l_fingers"] = c["fingers"]
        keys.append((f / FPS, p, "linear"))
    return dict(action="BlockPancakeFinish", duration=PANCAKE_FRAMES / FPS, loop=False, keys=keys,
                marks={"arms lock out": 6})


CLIPS = {
    "block_pancake_finish": block_pancake_finish,
    "block_engage_blocker": block_engage_blocker,
    "block_engage_defender": block_engage_defender,
}
