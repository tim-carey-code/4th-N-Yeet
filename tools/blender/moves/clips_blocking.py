"""Blocking clips (animation pass, PR 717): the engaged blocker and the defender
he holds up. Same conventions as clips_qb.py: forward -Y, left +X, up +Z, in
place, hands empty. Both loop while Blocking holds the pair; the game stands
them face to face, so each clip only has to reach the other man's chest.
"""
import math

from clips_qb import FPS, eyes, hands, on_ball, yaw_dir

BLOCK_FRAMES = 20         # one loop: each foot chops once, the hands punch twice
# Lanes for the arms in the lockup (half widths): the blocker's hands are inside
# and low, on the defender's chest; the defender's are outside and high, on the
# blocker's shoulder pads.
BLOCKER_HAND_X = 0.09
DEFENDER_HAND_X = 0.30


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


def world_hands(p, left, left_elbow, left_aim, lead=0.0):
    """Both wrists, elbow directions and hand aims in character space (not the
    chest's frame, so a lean does not move them): the left hand's values, mirrored
    for the right. lead pushes the right hand forward and pulls the left back."""
    for side, sign in (("l", 1.0), ("r", -1.0)):
        p[side + "_hand"] = (sign * left[0], left[1] + sign * lead, left[2])
        p[side + "_elbow"] = (sign * left_elbow[0], left_elbow[1], left_elbow[2])
        p[side + "_hand_aim"] = (sign * left_aim[0], left_aim[1], left_aim[2],
                                 sign * left_aim[3], left_aim[4], left_aim[5])
    return p


def block_engage_blocker():
    """Pass-block lockup: a wide, bent-knee base, leaning into the rusher with a
    flat back, both hands inside on his chest and the elbows in tight under them.
    He punches twice a loop, sits back between punches and chops his feet to stay
    in front, and his shoulders give a little to each side as the defender works.
    His arms keep the inside lane: the defender's hands go outside, on his
    shoulder pads (block_engage_defender), so the two pairs of arms never cross."""
    keys = []
    for f in range(BLOCK_FRAMES + 1):
        w = 2 * math.pi * f / BLOCK_FRAMES
        punch = (1 - math.cos(2 * w)) / 2          # 0 sat back, 1 arms punched out
        sway = math.sin(w)
        p = {"hips": (0.02 * sway, 0.15 - 0.04 * punch, 0.735 + 0.02 * punch),
             "hips_rot": (20 + 4 * punch, -2 * sway, 3 * sway),
             "spine": (6, 1.5 * sway, -2 * sway), "chest": (5 - 2 * punch, 1.0 * sway, -3 * sway),
             "upper": (2, 0, -1 * sway)}
        chop_feet(p, w, 0.27, 0.07, 0.045, 12.0, 0.25)
        eyes(p, 0.0, 10.0)
        reach = -0.33 - 0.06 * punch
        world_hands(p, (BLOCKER_HAND_X, reach, 1.00 + 0.03 * punch), (0.25, 0.35, -1.0),
                    (-0.1, -0.45, 0.89, 0.0, -0.9, -0.45))
        p["r_fingers"] = p["l_fingers"] = 0.5
        keys.append((f / FPS, p, "linear"))
    return dict(action="BlockEngageBlocker", duration=BLOCK_FRAMES / FPS, loop=True, keys=keys,
                marks={"punch": BLOCK_FRAMES // 4, "second punch": 3 * BLOCK_FRAMES // 4})


def block_engage_defender():
    """The rusher held up in the lockup: lower than the blocker, driving with
    short hard steps, hands outside on the blocker's shoulder pads with the
    elbows flared, shoulders ripping from side to side as he fights to get an
    edge. His arms keep the outside lane, round the blocker's inside hands."""
    keys = []
    for f in range(BLOCK_FRAMES + 1):
        w = 2 * math.pi * f / BLOCK_FRAMES
        drive = (1 - math.cos(2 * w - 0.8)) / 2    # surges into the blocker twice a loop
        rip = math.sin(w + 0.5)
        p = {"hips": (0.03 * rip, 0.24 - 0.05 * drive, 0.69 + 0.025 * drive),
             "hips_rot": (26 + 6 * drive, -4 * rip, 7 * rip),
             "spine": (6, 2 * rip, 3 * rip), "chest": (5, 2 * rip, 4 * rip),
             "upper": (2, 1 * rip, 2 * rip)}
        chop_feet(p, w, 0.24, 0.16, 0.075, 8.0, 0.2)
        eyes(p, 0.0, 6.0)
        lead = 0.03 * rip                         # the shoulder that is ripping reaches further
        reach = -0.45 - 0.05 * drive
        world_hands(p, (DEFENDER_HAND_X, reach, 1.22), (1.0, 0.1, 0.1),
                    (-0.3, -0.5, 0.81, -0.55, -0.8, -0.25), lead)
        p["r_fingers"] = p["l_fingers"] = 0.7
        keys.append((f / FPS, p, "linear"))
    return dict(action="BlockEngageDefender", duration=BLOCK_FRAMES / FPS, loop=True, keys=keys,
                marks={"surge": BLOCK_FRAMES // 4})


PANCAKE_FRAMES = 16


def block_pancake_finish():
    """The blocker finishing a pancake: from the lockup he sinks and loads, then
    drives forward and down through the defender. Both arms punch out (frame 6)
    as the right foot steps through, then keep pushing down after him as the
    chest follows over the front knee, and he ends bent over the man he put on
    his back, hips still low. He never stands up out of it. The defender plays
    knockdown_fall under it."""
    from clips_qb import at, tracks
    k = tracks(
        hips={0: (0.0, 0.15, 0.735), 3: (0.0, 0.19, 0.69), 6: (0.0, -0.04, 0.74), 9: (0.0, -0.14, 0.70),
              12: (0.0, -0.16, 0.68), 16: (0.0, -0.13, 0.70)},
        hips_rot={0: (20, 0, 0), 3: (26, 0, 0), 6: (32, 0, 4), 9: (46, 0, 2), 12: (52, 0, 0), 16: (48, 0, 0)},
        spine={0: (6, 0, 0), 3: (8, 0, 0), 6: (4, 0, 2), 9: (8, 0, 0), 16: (8, 0, 0)},
        chest={0: (5, 0, 0), 3: (8, 0, 0), 6: (2, 0, 2), 9: (8, 0, 0), 16: (8, 0, 0)},
        reach={0: -0.33, 3: -0.24, 6: -0.66, 9: -0.72, 12: -0.70, 16: -0.64},
        hand_z={0: 1.00, 3: 0.96, 6: 1.02, 9: 0.72, 12: 0.52, 16: 0.56},
        hand_x={0: 0.09, 6: 0.12, 12: 0.17, 16: 0.18},
        palm_down={0: 0.0, 6: 0.0, 9: 0.6, 12: 1.0, 16: 1.0},
        r_ball={0: (-0.27, 0.02), 3: (-0.27, 0.02), 4: (-0.25, -0.08), 6: (-0.21, -0.38), 16: (-0.21, -0.38)},
        r_lift={0: 0.0, 3: 0.0, 4: 0.08, 5: 0.06, 6: 0.0, 16: 0.0},
        r_raise={0: 0.0, 3: 12.0, 4: 10.0, 6: 0.0, 16: 0.0},
        l_ball={0: (0.27, -0.12), 16: (0.27, -0.12)},
        l_raise={0: 0.0, 6: 16.0, 9: 34.0, 12: 40.0, 16: 36.0},
        fingers={0: 0.5, 6: 0.2, 12: 0.4, 16: 0.5},
    )
    keys = []
    for f in range(PANCAKE_FRAMES + 1):
        c = at(k, f)
        p = {"hips": c["hips"], "hips_rot": c["hips_rot"], "spine": c["spine"], "chest": c["chest"],
             "upper": (2, 0, 0)}
        for side, sign in (("l", 1.0), ("r", -1.0)):
            lift = c["r_lift"] if side == "r" else 0.0
            ank, frot = on_ball(c[side + "_ball"], sign * 10.0, c[side + "_raise"])
            p[side + "_foot"] = (ank[0], ank[1], ank[2] + lift)
            p[side + "_foot_rot"] = frot
            p[side + "_toes_free"] = 1.0 if lift > 0.005 else 0.0
            p[side + "_knee"] = yaw_dir(sign * 14.0, 0.25)
        eyes(p, 0.0, -10.0 * c["palm_down"] + 10.0)
        d = c["palm_down"]                      # 0 palms forward on his chest, 1 palms down on him
        world_hands(p, (c["hand_x"], c["reach"], c["hand_z"]), (0.5, 0.35, -1.0 + 0.6 * d),
                    (-0.1, -0.45 - 0.45 * d, 0.89 - 0.6 * d, 0.0, -0.9 + 0.5 * d, -0.45 - 0.45 * d))
        p["r_fingers"] = p["l_fingers"] = c["fingers"]
        keys.append((f / FPS, p, "linear"))
    return dict(action="BlockPancakeFinish", duration=PANCAKE_FRAMES / FPS, loop=False, keys=keys,
                marks={"arms punch out": 6, "over him": 12})


CLIPS = {
    "block_pancake_finish": block_pancake_finish,
    "block_engage_blocker": block_engage_blocker,
    "block_engage_defender": block_engage_defender,
}
