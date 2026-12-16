"""Haymaker clips: the grab fight, the pitch while grabbed, the player toss, the
swat, the juggled catch, the lateral catch, and the press at the line.

Same conventions as clips_tackles.py: forward -Y, left +X, up +Z, 30 fps, in
place (the hips stay over the origin; the game moves the capsule). Pair clips
are authored with each player at his own origin facing -Y; in game the defender
stands PAIR_GAP_M in front of the carrier, facing him. Every planted foot is
pinned by the ball of the foot with clips_qb.on_ball() so nothing slides.
"""
import math

from clips import ANKLE, FPS, body, body_dir
from clips_batch1 import athletic, ball_arm, down_pose
from clips_blocking import chop_feet
from clips_qb import eyes, on_ball, yaw_dir
from clips_tackles import PAIR_GAP_M, arms
import keyrig


# ---------------------------------------------------------------- helpers
def stance(hips_z=0.82, lean=18, yaw=0.0, spread=0.19, stagger=0.14):
    """Ready stance with no ball, hands loose in front of the belt."""
    p = {"hips": (0, 0.05, hips_z), "hips_rot": (lean, 0, yaw), "chest": (4, 0, 0),
         "head": (-14, 0, 0),
         "l_foot": (spread, -stagger / 2, ANKLE), "r_foot": (-spread, stagger / 2, ANKLE),
         "l_foot_rot": (0, 8), "r_foot_rot": (0, -10),
         "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    arms(p, left=(0.30, -0.26, 1.00), l_elbow=(0.8, 0.6, -0.4),
         right=(-0.30, -0.26, 1.00), r_elbow=(-0.8, 0.6, -0.4), fingers=0.7)
    return p


def dangle(p, spread=0.0, bend=0.0, kick=0.0):
    """Both feet hanging off the hips (for a body that is off the ground): the
    legs stay under the hips' own frame, so a tipped body carries them."""
    for side, sign in (("l", 1.0), ("r", -1.0)):
        k = kick * sign
        p[side + "_foot"] = body(p, (sign * (0.12 + spread), 0.05 + k, 0.20 + bend))
        p[side + "_foot_rot"] = (20, 8 * sign)
        p[side + "_knee"] = body_dir(p, (sign * 0.2, -1.0, 0.0))
    return p


# ---------------------------------------------------------------- the grab fight
FIGHT_FRAMES = 16


def grab_struggle_carrier():
    """Held from the front and fighting it: hunched over the ball with it
    clamped to the right ribs, the free arm shoving down on the tackler's head
    and shoulders, the hips snapping side to side and the feet chopping to keep
    driving. Loops while the grab window is open (mash to escape)."""
    keys = []
    for f in range(FIGHT_FRAMES + 1):
        w = 2 * math.pi * f / FIGHT_FRAMES
        sway = math.sin(w)
        yank = (1 - math.cos(2 * w)) / 2           # twice a loop he heaves against the hold
        p = {"hips": (0.04 * sway, 0.12 - 0.04 * yank, 0.74 + 0.02 * yank),
             "hips_rot": (30 - 4 * yank, 3 * sway, 11 * sway),
             "spine": (6, 0, -3 * sway), "chest": (6, 0, -8 * sway), "upper": (2, 0, -3 * sway)}
        chop_feet(p, w, 0.25, 0.09, 0.05, 10.0, 0.22)
        eyes(p, 0.0, 6.0)
        arms(p, left=(0.30 + 0.05 * sway, -0.46, 1.04 + 0.08 * (1 - yank)),
             l_elbow=(0.9, 0.6, -0.3), fingers=0.5)
        ball_arm(p, (-0.01, 0.03, -0.05), (0, 0.3, 0))
        keys.append((f / FPS, p, "linear"))
    return dict(action="GrabStruggleCarrier", duration=FIGHT_FRAMES / FPS, loop=True, keys=keys,
                marks={"heave": FIGHT_FRAMES // 4, "second heave": 3 * FIGHT_FRAMES // 4})


def grab_hold_defender():
    """The tackler holding on: low and driving, both arms locked round the
    carrier's waist with the hands clasped behind him, head tucked beside the
    ribs, the whole body leaning into him and the feet chopping. His grip
    tightens on each heave. Loops with the carrier's grab_struggle_carrier."""
    keys = []
    for f in range(FIGHT_FRAMES + 1):
        w = 2 * math.pi * f / FIGHT_FRAMES
        sway = math.sin(w + 0.4)
        squeeze = (1 - math.cos(2 * w)) / 2
        p = {"hips": (0.03 * sway, 0.20 - 0.04 * squeeze, 0.68 + 0.02 * squeeze),
             "hips_rot": (38 - 4 * squeeze, 2 * sway, 7 * sway),
             "spine": (6, 0, 3 * sway), "chest": (6, 0, 5 * sway), "upper": (2, 0, 2 * sway)}
        chop_feet(p, w, 0.24, 0.14, 0.06, 8.0, 0.2)
        eyes(p, 0.0, 14.0)
        p["neck"] = tuple(a + b for a, b in zip(p["neck"], (0, 0, 14)))   # cheek on the carrier's ribs
        reach = -0.78 - 0.03 * squeeze
        arms(p, left=(0.22 - 0.05 * squeeze, reach, 0.98), l_elbow=(1.0, 0.0, 0.1),
             right=(-0.22 + 0.05 * squeeze, reach, 0.98), r_elbow=(-1.0, 0.0, 0.1), fingers=1.5)
        keys.append((f / FPS, p, "linear"))
    return dict(action="GrabHoldDefender", duration=FIGHT_FRAMES / FPS, loop=True, keys=keys,
                marks={"squeeze": FIGHT_FRAMES // 4, "second squeeze": 3 * FIGHT_FRAMES // 4})


def break_free_carrier():
    """Rips out of the hold: sinks and coils the shoulders away from the free
    arm (frame 3), then explodes the other way, free arm sweeping wide to knock
    the hands off (frame 6), hips driving forward and the body rising into a
    sprint lean. The ball stays clamped. Ends on a run start so the carrier
    keeps going."""
    coil = {"hips": (0.0, 0.14, 0.70), "hips_rot": (34, 0, -26), "spine": (6, 0, -8),
            "chest": (8, 0, -16), "upper": (2, 0, -6), "neck": (-10, 0, 14), "head": (-16, 0, 16),
            "l_foot": (0.22, -0.16, ANKLE), "r_foot": (-0.22, 0.14, ANKLE),
            "l_foot_rot": (0, 8), "r_foot_rot": (0, -12),
            "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    arms(coil, left=(0.20, -0.20, 1.16), l_elbow=(0.6, 0.8, -0.2), fingers=0.5)
    ball_arm(coil, (-0.01, 0.04, -0.06), (0, 0.3, 0))
    burst = {"hips": (0.0, 0.00, 0.80), "hips_rot": (24, 0, 32), "spine": (4, 0, 12),
             "chest": (4, 0, 18), "upper": (2, 0, 6), "neck": (-6, 0, -18), "head": (-12, 0, -22),
             "l_foot": (0.26, -0.34, ANKLE), "r_foot": (-0.20, 0.20, 0.10),
             "l_foot_rot": (0, 18), "r_foot_rot": (-30, -8),
             "l_knee": (0.3, -1, 0), "r_knee": (-0.15, -1, 0)}
    arms(burst, left=(0.78, -0.36, 1.16), l_elbow=(1.0, 0.1, -0.2), fingers=0.6)   # arm swept wide
    ball_arm(burst, (0.0, 0.02, -0.03), (0, 0.2, 0))
    drive = {"hips": (0.0, 0.00, 0.88), "hips_rot": (20, 0, 10), "spine": (3, 0, 4), "chest": (3, 0, 6),
             "head": (-14, 0, -6),
             "l_foot": (0.12, -0.20, ANKLE), "r_foot": (-0.10, 0.28, 0.20),
             "l_foot_rot": (0, 4), "r_foot_rot": (-32, -4),
             "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0)}
    arms(drive, left=(0.40, -0.40, 1.10), l_elbow=(0.9, 0.5, -0.4), fingers=0.5)
    ball_arm(drive, (0.0, 0.0, 0.0), (0, 0, 0))
    run = athletic(lean=16, hips_z=0.86)
    keys = [(0.0, grab_struggle_carrier()["keys"][0][1], "smooth"), (3 / FPS, coil, "out"),
            (6 / FPS, burst, "in"), (9 / FPS, drive, "out"), (12 / FPS, run, "smooth")]
    return dict(action="BreakFreeCarrier", duration=12 / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"coil": 3, "burst, hands knocked off": 6, "driving": 9})


def break_free_defender():
    """Thrown off the carrier: the grip is ripped open and both arms fly out
    and up (frame 3), the torso whips round and the hips are knocked back
    (frame 6), he staggers on his heels with a foot kicked back, then
    folds forward catching himself with a hand near the turf (frame 11) and
    gathers back into a crouch."""
    hold = grab_hold_defender()["keys"][0][1]
    jolt = {"hips": (0.0, 0.20, 0.76), "hips_rot": (16, 0, -18), "spine": (-2, 0, -4),
            "chest": (-4, 0, -10), "upper": (-2, 0, -4), "neck": (-6, 0, 10), "head": (-10, 0, 14),
            "l_foot": (0.24, -0.18, ANKLE), "r_foot": (-0.24, 0.24, ANKLE),
            "l_foot_rot": (0, 10), "r_foot_rot": (0, -16),
            "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(jolt, left=(0.62, -0.46, 1.50), l_elbow=(1.0, 0.2, 0.2),
         right=(-0.62, -0.46, 1.50), r_elbow=(-1.0, 0.2, 0.2), fingers=0.2)
    back = {"hips": (0.0, 0.22, 0.80), "hips_rot": (6, 0, -34), "spine": (-6, 0, -6),
            "chest": (-8, 0, -14), "upper": (-4, 0, -6), "neck": (6, 0, 14), "head": (4, 0, 16),
            "l_foot": (0.22, -0.08, ANKLE), "r_foot": (-0.20, 0.34, 0.14),
            "l_foot_rot": (0, 10), "r_foot_rot": (-24, -14),
            "l_knee": (0.3, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(back, left=(0.70, 0.00, 1.40), l_elbow=(1.0, 0.4, 0.3),
         right=(-0.56, -0.28, 1.10), r_elbow=(-1.0, 0.6, 0.0), fingers=0.4)
    stumble = {"hips": (0.0, 0.22, 0.72), "hips_rot": (34, 0, -24), "spine": (4, 0, -4),
               "chest": (8, 0, -8), "neck": (-14, 0, 10), "head": (-20, 0, 10),
               "l_foot": (0.30, -0.08, ANKLE), "r_foot": (-0.22, 0.30, ANKLE),
               "l_foot_rot": (0, 18), "r_foot_rot": (0, -10),
               "l_knee": (0.4, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(stumble, left=(0.52, -0.40, 0.42), l_elbow=(0.9, 0.2, -0.5),     # hand down to catch himself
         right=(-0.42, -0.30, 1.00), r_elbow=(-1.0, 0.6, -0.3), fingers=0.5)
    gather = stance(hips_z=0.80, lean=22, yaw=-10)
    keys = [(0.0, hold, "smooth"), (3 / FPS, jolt, "out"), (6 / FPS, back, "smooth"),
            (11 / FPS, stumble, "smooth"), (15 / FPS, gather, "smooth")]
    return dict(action="BreakFreeDefender", duration=15 / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"grip ripped open": 3, "knocked back": 6, "catches himself": 11})


# ---------------------------------------------------------------- the pitch while grabbed
def pitch_lateral_grabbed():
    """Upper body only, over the grab fight's legs: the ball hand drops and
    swings across low (frame 3), then whips out to the right in an underhand
    flick, fingers opening to let the ball go (frame 5, release), and follows
    through wide while the eyes stay on the teammate. The off hand keeps
    shoving the tackler. Mirror it for a pitch to the left (pitch_lateral_grabbed_left)."""
    def up(hips_rot, chest, neck, head, r, r_el, r_aim, rf, l, l_el):
        p = {"hips": (0.02, 0.12, 0.74), "hips_rot": hips_rot, "spine": (6, 0, 0), "chest": chest,
             "upper": (2, 0, 0), "neck": neck, "head": head, "r_hand": r, "r_elbow": r_el,
             "r_hand_aim": r_aim, "r_fingers": rf, "l_hand": l, "l_elbow": l_el, "l_fingers": 0.5}
        return p
    tuck = up((30, 0, 0), (6, 0, 0), (-4, 0, 0), (-10, 0, 0),
              body({"hips": (0.02, 0.12, 0.74), "hips_rot": (30, 0, 0)}, (-0.10, -0.16, 1.19)),
              (-0.5, 0.6, -1.0), (0.0, -0.4, -0.9, -0.7, 0.0, -0.7), 2.0,
              (0.30, -0.46, 1.04), (0.9, 0.6, -0.3))
    cock = up((32, 0, 16), (8, 0, 14), (-4, 0, -14), (-10, 0, -16),
              (-0.14, -0.24, 0.80), (-0.4, 0.6, -1.0), (0.0, -0.3, -0.95, -0.6, 0.2, -0.75), 1.6,
              (0.34, -0.40, 1.08), (0.9, 0.6, -0.3))
    flick = up((30, 0, -10), (6, 0, -14), (-4, 0, 12), (-10, 0, 20),
               (-0.66, -0.46, 0.84), (-1.0, 0.1, -0.3), (-0.2, -0.7, 0.6, 0.0, -0.9, -0.4), 0.2,
               (0.34, -0.44, 1.12), (0.9, 0.6, -0.3))
    follow = up((30, 0, -14), (6, 0, -18), (-4, 0, 14), (-10, 0, 24),
                (-0.78, -0.30, 1.02), (-1.0, 0.3, 0.0), (-0.1, -0.8, 0.5, 0.0, -0.8, -0.6), 0.3,
                (0.32, -0.46, 1.06), (0.9, 0.6, -0.3))
    settle = up((30, 0, -4), (6, 0, -6), (-4, 0, 6), (-10, 0, 10),
                (-0.50, -0.20, 0.96), (-1.0, 0.5, -0.2), (-0.1, -0.7, 0.6, 0.0, -0.8, -0.5), 0.6,
                (0.30, -0.46, 1.04), (0.9, 0.6, -0.3))
    keys = [(0.0, tuck, "smooth"), (3 / FPS, cock, "out"), (7 / FPS, flick, "in"),
            (10 / FPS, follow, "out"), (14 / FPS, settle, "smooth")]
    return dict(action="PitchLateralGrabbed", duration=14 / FPS, loop=False, keys=keys, layer="upper",
                marks={"cocked": 3, "release": 7, "follow through": 10})


def pitch_lateral_grabbed_left():
    spec = pitch_lateral_grabbed()
    return dict(spec, action="PitchLateralGrabbedLeft", mirror=True)


# ---------------------------------------------------------------- catches
def catch_lateral():
    """Upper body only: the receiver of a pitch, on the move. Hands drop to a
    low cup at the belt, palms up and open (frame 4), the ball lands in them
    (frame 6, contact), the arms give and the ball is pulled into the right-arm
    tuck (frame 10), a quick look upfield."""
    def up(hips_rot, r, r_el, l, l_el, rf, lf, wr=(0, 0, 0), head=(-8, 0, 0)):
        return {"hips": (0, 0.04, 0.86), "hips_rot": hips_rot, "head": head,
                "r_hand": r, "r_elbow": r_el, "l_hand": l, "l_elbow": l_el,
                "r_fingers": rf, "l_fingers": lf, "r_wrist": wr, "l_wrist": (wr[0], -wr[1], wr[2])}
    ready = up((14, 0, 0), (-0.28, -0.20, 1.00), (-0.8, 0.6, -0.5), (0.28, -0.20, 1.00), (0.8, 0.6, -0.5),
               0.7, 0.7)
    cup = up((18, 0, 0), (-0.16, -0.50, 0.84), (-0.6, 0.4, -1.0), (0.16, -0.50, 0.84), (0.6, 0.4, -1.0),
             0.0, 0.0, wr=(-40, 0, 0), head=(6, 0, 0))
    take = up((18, 0, 0), (-0.14, -0.44, 0.86), (-0.6, 0.4, -1.0), (0.14, -0.44, 0.86), (0.6, 0.4, -1.0),
              0.9, 0.9, wr=(-30, 0, 0), head=(12, 0, 0))
    give = up((20, 0, 0), (-0.10, -0.28, 0.98), (-0.7, 0.6, -1.0), (0.10, -0.28, 0.98), (0.7, 0.6, -1.0),
              1.6, 1.6, head=(8, 0, 0))
    tuck = {"hips": (0, 0.04, 0.86), "hips_rot": (14, 0, 0), "head": (-12, 0, 0),
            "r_hand": body({"hips": (0, 0.04, 0.86), "hips_rot": (14, 0, 0)}, (-0.10, -0.16, 1.19)),
            "r_elbow": (-0.5, 0.6, -1.0), "r_fingers": 2.0,
            "l_hand": (0.22, -0.26, 1.06), "l_elbow": (0.8, 0.6, -0.5), "l_fingers": 0.8}
    keys = [(0.0, ready, "smooth"), (4 / FPS, cup, "out"), (8 / FPS, take, "linear"),
            (10 / FPS, give, "smooth"), (14 / FPS, tuck, "smooth")]
    return dict(action="CatchLateral", duration=14 / FPS, loop=False, keys=keys, layer="upper",
                marks={"hands cupped": 4, "ball contact": 8, "tucked": 14})


def catch_juggle():
    """Upper body only: a deflected ball. Both hands reach and it hits the
    fingertips (frame 4) and pops up and away, the hands claw up after it
    (frame 8), slap it again as it drops (frame 12), then fight it down and
    clamp it to the chest (frame 18) with the shoulders hunching round it."""
    def up(hips_rot, r, r_el, l, l_el, rf, lf, head=(-8, 0, 0), chest=(0, 0, 0), wr=(0, 0, 0)):
        return {"hips": (0, 0.04, 0.86), "hips_rot": hips_rot, "head": head, "chest": chest,
                "r_hand": r, "r_elbow": r_el, "l_hand": l, "l_elbow": l_el,
                "r_fingers": rf, "l_fingers": lf, "r_wrist": wr, "l_wrist": (wr[0], -wr[1], wr[2])}
    ready = up((10, 0, 0), (-0.26, -0.22, 1.02), (-0.8, 0.6, -0.6), (0.26, -0.22, 1.02), (0.8, 0.6, -0.6),
               0.8, 0.8)
    reach = up((12, 0, 0), (-0.14, -0.56, 1.32), (-0.7, 0.3, -1.0), (0.14, -0.56, 1.32), (0.7, 0.3, -1.0),
               0.0, 0.0, wr=(-50, 0, 0))
    pop = up((6, 0, 0), (-0.22, -0.50, 1.46), (-0.8, 0.2, -0.6), (0.20, -0.46, 1.44), (0.8, 0.2, -0.6),
             0.0, 0.1, head=(-14, 0, 0), wr=(-60, 0, 0))
    claw = up((8, 0, 8), (-0.30, -0.46, 1.62), (-0.9, 0.0, -0.3), (0.18, -0.54, 1.66), (0.7, 0.2, -0.5),
              0.2, 0.2, head=(-16, 0, 10), chest=(0, 0, 6), wr=(-70, 0, 0))
    slap = up((14, 0, 4), (-0.18, -0.44, 1.12), (-0.7, 0.4, -1.0), (0.22, -0.40, 1.18), (0.8, 0.3, -1.0),
              0.5, 0.5, head=(6, 0, 4), wr=(-30, 0, 0))
    hug = up((24, 0, 0), (-0.10, -0.22, 1.20), (-0.8, 0.7, -1.0), (0.10, -0.24, 1.20), (0.8, 0.7, -1.0),
             1.8, 1.8, head=(14, 0, 0), chest=(10, 0, 0))
    keys = [(0.0, ready, "smooth"), (3 / FPS, reach, "out"), (4 / FPS, pop, "in"), (8 / FPS, claw, "out"),
            (14 / FPS, slap, "in"), (17 / FPS, hug, "smooth"), (20 / FPS, hug, "smooth")]
    return dict(action="CatchJuggle", duration=20 / FPS, loop=False, keys=keys, layer="upper",
                marks={"tips off fingers": 4, "clawing": 8, "second slap": 14, "clamped": 20})


# ---------------------------------------------------------------- the toss
TOSS_FRAMES = 25
TOSS_RELEASE = 18


def throw_player_defender():
    """Throws the carrier: from the hold he sinks deep and loads (frame 4),
    drives up through the legs hoisting the carrier overhead with straight
    arms (frame 9), turns the shoulders back to wind it up (frame 13), then
    whips round and heaves, arms swinging through and letting go (frame 17,
    release), and follows through with the arms thrown wide, standing tall,
    chest heaving. The carrier plays thrown_player_carrier."""
    hold = grab_hold_defender()["keys"][0][1]
    load = {"hips": (0.0, 0.20, 0.54), "hips_rot": (44, 0, 6), "spine": (6, 0, 0), "chest": (6, 0, 0),
            "head": (-26, 0, 0),
            "l_foot": (0.30, -0.10, ANKLE), "r_foot": (-0.30, 0.10, ANKLE),
            "l_foot_rot": (0, 14), "r_foot_rot": (0, -14),
            "l_knee": (0.5, -1, 0), "r_knee": (-0.5, -1, 0)}
    arms(load, left=(0.22, -0.72, 0.58), l_elbow=(1.0, 0.0, -0.4),
         right=(-0.22, -0.72, 0.58), r_elbow=(-1.0, 0.0, -0.4), fingers=1.6)
    hoist = {"hips": (0.0, 0.00, 0.92), "hips_rot": (-6, 0, 0), "spine": (-4, 0, 0), "chest": (-6, 0, 0),
             "upper": (-4, 0, 0), "neck": (-24, 0, 0), "head": (-22, 0, 0),
             "l_foot": (0.26, -0.04, ANKLE), "r_foot": (-0.26, 0.04, ANKLE),
             "l_foot_rot": (0, 12), "r_foot_rot": (0, -12),
             "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(hoist, left=(0.24, -0.34, 1.86), l_elbow=(0.4, 0.0, 1.0),
         right=(-0.24, -0.34, 1.86), r_elbow=(-0.4, 0.0, 1.0), fingers=1.6)
    wind = {"hips": (0.0, 0.02, 0.90), "hips_rot": (-8, 0, 52), "spine": (-4, 0, 18), "chest": (-4, 0, 22),
            "upper": (-2, 0, 10), "neck": (-18, 0, -34), "head": (-18, 0, -40),
            "l_foot": (0.30, -0.10, ANKLE), "r_foot": (-0.30, 0.18, ANKLE),
            "l_foot_rot": (0, 40), "r_foot_rot": (0, 24),
            "l_knee": (0.5, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(wind, left=(0.50, -0.20, 1.80), l_elbow=(0.6, 0.2, 1.0),
         right=(-0.06, -0.50, 1.72), r_elbow=(-0.3, 0.2, 1.0), fingers=1.6)
    heave = {"hips": (0.0, -0.10, 0.84), "hips_rot": (22, 0, -62), "spine": (6, 0, -20), "chest": (8, 0, -24),
             "upper": (4, 0, -12), "neck": (-8, 0, 36), "head": (-10, 0, 40),
             "l_foot": (0.28, 0.12, ANKLE), "r_foot": (-0.30, -0.30, ANKLE),
             "l_foot_rot": (0, -30), "r_foot_rot": (0, -34),
             "l_knee": (0.1, -1, 0), "r_knee": (-0.5, -1, 0)}
    arms(heave, left=(0.06, -0.78, 1.34), l_elbow=(0.3, 0.2, -0.6),
         right=(-0.44, -0.74, 1.38), r_elbow=(-0.9, 0.2, -0.4), fingers=0.0)
    follow = {"hips": (0.0, -0.12, 0.84), "hips_rot": (18, 0, -80), "spine": (6, 0, -22), "chest": (8, 0, -26),
              "upper": (4, 0, -14), "neck": (-8, 0, 44), "head": (-8, 0, 48),
              "l_foot": (0.28, 0.12, ANKLE), "r_foot": (-0.30, -0.32, ANKLE),
              "l_foot_rot": (0, -36), "r_foot_rot": (0, -40),
              "l_knee": (0.1, -1, 0), "r_knee": (-0.5, -1, 0)}
    arms(follow, left=(0.20, -0.60, 1.20), l_elbow=(0.5, 0.2, -0.6),
         right=(-0.66, -0.62, 1.40), r_elbow=(-1.0, 0.1, -0.2), fingers=0.2)
    stand = stance(hips_z=0.86, lean=10, yaw=-40)
    arms(stand, left=(0.40, -0.04, 1.70), l_elbow=(1, 0.0, -0.45),
         right=(-0.40, -0.04, 1.70), r_elbow=(-1, 0.0, -0.45), fingers=2.0)       # flexes over him
    stand["head"] = (-6, 0, 14)
    settle = stance(hips_z=0.86, lean=8, yaw=-30)
    arms(settle, left=(0.34, -0.10, 1.40), l_elbow=(1, 0.2, -0.3),
         right=(-0.34, -0.10, 1.40), r_elbow=(-1, 0.2, -0.3), fingers=1.2)
    keys = [(0.0, hold, "smooth"), (4 / FPS, load, "out"), (9 / FPS, hoist, "smooth"),
            (12 / FPS, wind, "smooth"), (16 / FPS, heave, "in"), (TOSS_RELEASE / FPS, follow, "out"),
            (22 / FPS, stand, "smooth"), (TOSS_FRAMES / FPS, settle, "smooth")]
    return dict(action="ThrowPlayerDefender", duration=TOSS_FRAMES / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"loaded": 4, "hoisted": 9, "wound up": 12, "heave": 16, "release": TOSS_RELEASE,
                       "flexes": 22})


THROWN_FRAMES = 34


def thrown_player_carrier():
    """Thrown by throw_player_defender: grabbed (frame 0), hoisted flat on his
    back above the tackler's head with the ball clutched (frame 9), swung round
    and let go (frame 17), then a full back flip, arms and legs flung out, down
    to the turf on his back (frame 34). It ends on the down pose, where get_up
    starts. The hoist and the release line up with throw_player_defender."""
    def tipped(hips, pitch, roll=0.0, yaw=0.0, kick=0.0, spread=0.0, bend=0.0, flail=0.0):
        p = {"hips": hips, "hips_rot": (pitch, roll, yaw), "spine": (4, 0, 0), "chest": (4, 0, 0),
             "neck": (24, 0, 0), "head": (20, 0, 0)}
        dangle(p, spread, bend, kick)
        arms(p, left=(0.62 + 0.1 * flail, 0.0 + 0.2 * flail, 1.40 + 0.3 * flail), l_elbow=(0.8, 0.3, 0.3),
             fingers=0.3)
        ball_arm(p, (-0.04, 0.0, 0.04), (-0.4, -0.2, 0.2))
        return p
    grabbed = grab_struggle_carrier()["keys"][0][1]
    lift = tipped((0.0, 0.10, 1.10), -50, kick=0.10, bend=0.10, flail=0.3)
    hoist = tipped((0.0, 0.12, 1.84), -84, kick=0.12, spread=0.06, bend=0.04, flail=0.8)
    swing = tipped((0.1, 0.14, 1.94), -120, roll=10, yaw=30, kick=0.16, spread=0.10, flail=1.0)
    peak = tipped((0.1, 0.22, 2.06), -200, roll=14, yaw=70, kick=0.20, spread=0.12, bend=0.14, flail=1.0)
    fall = tipped((0.0, 0.26, 1.34), -300, roll=18, yaw=50, kick=0.18, spread=0.10, bend=0.10, flail=0.9)
    low = tipped((0.0, 0.14, 0.62), -400, roll=22, yaw=10, kick=0.10, spread=0.06, bend=0.0, flail=0.6)
    slam = down_pose()
    slam["hips_rot"] = (-444, 22, 0)
    slam.update(l_foot=(0.34, -0.46, 0.44), r_foot=(-0.28, -0.36, 0.30), neck=(30, 0, 0), head=(22, 0, 0),
                l_hand=(0.62, 0.02, 0.34))
    end = down_pose()
    end["hips_rot"] = (-444, 22, 0)
    keys = [(0.0, grabbed, "smooth"), (4 / FPS, lift, "smooth"), (9 / FPS, hoist, "out"),
            (13 / FPS, swing, "smooth"), (TOSS_RELEASE / FPS, peak, "linear"), (24 / FPS, fall, "linear"),
            (29 / FPS, low, "linear"), (32 / FPS, slam, "in"), (THROWN_FRAMES / FPS, end, "in")]
    return dict(action="ThrownPlayerCarrier", duration=THROWN_FRAMES / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0),
                marks={"hoisted": 9, "released": TOSS_RELEASE, "peak": TOSS_RELEASE, "back hits": 32, "settled": THROWN_FRAMES})


# ---------------------------------------------------------------- the swat
def swat_one_hand():
    """A defender's swat from the ground: sinks and sets (frame 3), then hops
    off the inside foot as the right arm shoots up and across the lane in a
    flat slap (frame 6, contact), the off arm swinging out for balance, carries
    the arm over the body (frame 9), and lands back in the ready stance."""
    ready = stance(hips_z=0.82, lean=14)
    set_ = stance(hips_z=0.74, lean=18, yaw=-8)
    arms(set_, left=(0.34, -0.20, 0.96), l_elbow=(0.9, 0.5, -0.4),
         right=(-0.24, -0.34, 1.12), r_elbow=(-0.7, 0.4, -0.6), fingers=0.5)
    hit = {"hips": (0.0, 0.00, 0.98), "hips_rot": (4, 0, -22), "spine": (-4, 0, -6), "chest": (-4, 0, -10),
           "upper": (-2, 0, -4), "neck": (4, 0, 8), "head": (0, 0, 10),
           "l_foot": (0.18, -0.02, 0.26), "r_foot": (-0.20, 0.14, 0.17),
           "l_foot_rot": (14, 8), "r_foot_rot": (30, -10),
           "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(hit, left=(0.62, -0.10, 1.28), l_elbow=(1.0, 0.4, 0.0),
         right=(-0.42, -0.62, 1.86), r_elbow=(-0.8, 0.0, 0.8), fingers=0.1)
    carry_ = {"hips": (0.0, 0.00, 0.94), "hips_rot": (8, 0, -34), "spine": (-2, 0, -8), "chest": (-2, 0, -12),
              "upper": (-2, 0, -6), "neck": (6, 0, 12), "head": (2, 0, 14),
              "l_foot": (0.18, -0.02, 0.20), "r_foot": (-0.20, 0.12, 0.14),
              "l_foot_rot": (8, 8), "r_foot_rot": (20, -10),
              "l_knee": (0.3, -1, 0), "r_knee": (-0.3, -1, 0)}
    arms(carry_, left=(0.58, -0.04, 1.20), l_elbow=(1.0, 0.4, 0.0),
         right=(0.02, -0.52, 1.56), r_elbow=(-0.5, 0.2, 0.6), fingers=0.2)
    land = stance(hips_z=0.78, lean=18, yaw=-14)
    keys = [(0.0, ready, "smooth"), (3 / FPS, set_, "out"), (6 / FPS, hit, "in"),
            (9 / FPS, carry_, "out"), (12 / FPS, land, "smooth")]
    return dict(action="SwatOneHand", duration=12 / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"set": 3, "slap": 6, "across": 9, "landed": 12})


# ---------------------------------------------------------------- the press
PRESS_FRAMES = 15


def press_jam_defender():
    """The press at the line: a low staggered stance, hands up (frame 0), then
    the lead foot jabs in and both hands shoot out to the receiver's chest
    (frame 5, jam), arms locking straight as the whole body drives in (frame
    7), a short hold, and the hands pulled back as he resets (frame 15)."""
    ready = stance(hips_z=0.76, lean=14, stagger=0.30)
    arms(ready, left=(0.28, -0.34, 1.26), l_elbow=(0.8, 0.5, -0.5),
         right=(-0.28, -0.34, 1.26), r_elbow=(-0.8, 0.5, -0.5), fingers=0.6)
    load = stance(hips_z=0.70, lean=20, stagger=0.30)
    arms(load, left=(0.30, -0.22, 1.20), l_elbow=(0.8, 0.8, -0.3),
         right=(-0.30, -0.22, 1.20), r_elbow=(-0.8, 0.8, -0.3), fingers=0.8)
    jam = {"hips": (0.0, -0.10, 0.80), "hips_rot": (24, 0, 0), "spine": (4, 0, 0), "chest": (6, 0, 0),
           "head": (-24, 0, 0),
           "l_foot": (0.19, -0.42, ANKLE), "r_foot": (-0.19, 0.12, ANKLE),
           "l_foot_rot": (0, 8), "r_foot_rot": (0, -10),
           "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(jam, left=(0.18, -0.66, 1.34), l_elbow=(0.5, 0.0, -0.4),
         right=(-0.18, -0.66, 1.34), r_elbow=(-0.5, 0.0, -0.4), fingers=0.1)
    drive = dict(jam, hips=(0.0, -0.16, 0.82), hips_rot=(28, 0, 0))
    arms(drive, left=(0.20, -0.74, 1.38), l_elbow=(0.5, 0.0, -0.3),
         right=(-0.20, -0.74, 1.38), r_elbow=(-0.5, 0.0, -0.3), fingers=0.0)
    recoil = stance(hips_z=0.78, lean=16, stagger=0.26)
    arms(recoil, left=(0.26, -0.40, 1.28), l_elbow=(0.8, 0.5, -0.5),
         right=(-0.26, -0.40, 1.28), r_elbow=(-0.8, 0.5, -0.5), fingers=0.6)
    keys = [(0.0, ready, "smooth"), (3 / FPS, load, "out"), (5 / FPS, jam, "in"),
            (7 / FPS, drive, "out"), (10 / FPS, drive, "smooth"), (PRESS_FRAMES / FPS, recoil, "smooth")]
    return dict(action="PressJamDefender", duration=PRESS_FRAMES / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"loaded": 3, "jam": 5, "driving": 7, "reset": PRESS_FRAMES})


def press_jam_receiver():
    """The receiver caught at the line: ready in his stance (frame 0), the jam
    knocks his chest back and snaps his head up (frame 5), his arms flail and
    the hips are pushed back off line (frame 7), then he chops his feet to
    stay up, swims the right arm over the defender's hands to clear them
    (frame 11), and drives off the line in a run lean (frame 16)."""
    ready = stance(hips_z=0.80, lean=16, stagger=0.30)
    hit = {"hips": (0.0, 0.20, 0.82), "hips_rot": (2, 0, 6), "spine": (-6, 0, 0), "chest": (-10, 0, 4),
           "upper": (-4, 0, 2), "neck": (14, 0, 0), "head": (20, 0, 0),
           "l_foot": (0.19, 0.18, ANKLE), "r_foot": (-0.19, 0.46, ANKLE),
           "l_foot_rot": (0, 8), "r_foot_rot": (0, -10),
           "l_knee": (0.2, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(hit, left=(0.58, -0.10, 1.50), l_elbow=(1.0, 0.4, 0.2),
         right=(-0.60, -0.10, 1.46), r_elbow=(-1.0, 0.4, 0.2), fingers=0.2)
    skid = {"hips": (0.0, 0.22, 0.78), "hips_rot": (8, 0, 14), "spine": (0, 0, 4), "chest": (-4, 0, 8),
            "upper": (-2, 0, 4), "neck": (6, 0, -8), "head": (10, 0, -10),
            "l_foot": (0.22, 0.20, ANKLE), "r_foot": (-0.20, 0.38, 0.14),
            "l_foot_rot": (0, 12), "r_foot_rot": (-24, -8),
            "l_knee": (0.3, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(skid, left=(0.66, 0.00, 1.30), l_elbow=(1.0, 0.5, 0.1),
         right=(-0.40, -0.40, 1.50), r_elbow=(-0.9, 0.2, 0.3), fingers=0.3)
    swim = {"hips": (0.0, 0.18, 0.78), "hips_rot": (20, 0, -20), "spine": (4, 0, -8), "chest": (4, 0, -14),
            "upper": (2, 0, -6), "neck": (-4, 0, 14), "head": (-10, 0, 18),
            "l_foot": (0.24, 0.14, ANKLE), "r_foot": (-0.20, 0.50, ANKLE),
            "l_foot_rot": (0, 14), "r_foot_rot": (0, -6),
            "l_knee": (0.3, -1, 0), "r_knee": (-0.2, -1, 0)}
    arms(swim, left=(0.34, -0.22, 1.10), l_elbow=(0.9, 0.6, -0.4),
         right=(-0.56, -0.64, 1.78), r_elbow=(-0.8, 0.1, 0.8), fingers=0.3)    # arm over the top
    go = {"hips": (0.0, 0.02, 0.86), "hips_rot": (22, 0, 4), "spine": (3, 0, 2), "chest": (3, 0, 4),
          "head": (-14, 0, 0),
          "l_foot": (0.14, -0.22, ANKLE), "r_foot": (-0.10, 0.34, 0.18),
          "l_foot_rot": (0, 4), "r_foot_rot": (-30, -4),
          "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0)}
    arms(go, left=(0.24, 0.20, 0.96), l_elbow=(0.5, 1.0, -0.6),
         right=(-0.26, -0.42, 1.16), r_elbow=(-0.5, 0.8, -0.6), fingers=0.6)
    keys = [(0.0, ready, "smooth"), (5 / FPS, hit, "in"), (8 / FPS, skid, "out"), (11 / FPS, swim, "smooth"),
            (16 / FPS, go, "smooth")]
    return dict(action="PressJamReceiver", duration=16 / FPS, loop=False, keys=keys,
                fix=dict(soften=30.0, plant=True),
                marks={"jammed": 5, "skids back": 8, "swims over": 11, "off the line": 16})


def _slower(fn, k):
    """A clip stretched k times: a hand or arm that swings too far in one frame."""
    def build():
        spec = fn()
        return keyrig.retime(spec, round(spec["duration"] * k * FPS) / FPS)
    return build


CLIPS = {
    "grab_struggle_carrier": grab_struggle_carrier,
    "grab_hold_defender": grab_hold_defender,
    "break_free_carrier": break_free_carrier,
    "break_free_defender": break_free_defender,
    "pitch_lateral_grabbed": _slower(pitch_lateral_grabbed, 1.3),
    "pitch_lateral_grabbed_left": _slower(pitch_lateral_grabbed_left, 1.3),
    "catch_lateral": _slower(catch_lateral, 1.3),
    "catch_juggle": _slower(catch_juggle, 1.3),
    "throw_player_defender": throw_player_defender,
    "thrown_player_carrier": thrown_player_carrier,
    "swat_one_hand": swat_one_hand,
    "press_jam_defender": press_jam_defender,
    "press_jam_receiver": press_jam_receiver,
}
