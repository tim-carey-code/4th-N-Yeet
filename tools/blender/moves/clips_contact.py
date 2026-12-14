"""Batch 2 contact clips (issue #737): the carrier's dive, the strip swipe, the
two hit reactions, the hurdled tackler's fall and get-up, and the three line
sheds. Same conventions as clips.py: forward -Y, left +X, up +Z, ball in the
right hand (a left-handed carrier is mirrored at runtime, #632).

Lengths and key times come from the game's data through tuning.py, so changing
the .tres and rebuilding keeps each clip in step. The two upper-layer clips
(strip_swipe, hit_react) key the spine and everything above it only and keep
the same hips lean as stiff_arm, so they sit on top of the running legs.

shed_swim and shed_rip are authored past the blocker's LEFT shoulder, i.e. to
the defender's right (-X) with the blocker standing PAIR_GAP_M in front of him
(y = -0.7) facing him; the game mirrors them for the other side. All three
sheds start on block_engage_defender's first frame.
"""
import math

from clips import ANKLE, BALL_ELBOW, BALL_HAND, body, body_dir, carry, run_pose
from clips_batch1 import athletic, ball_arm
from clips_blocking import block_engage_defender
from clips_tackles import arms, dive_pose
import keyrig
import tuning

FPS = 30
VISUAL = "data/players/player_visual_tuning.tres"
CARRIER = "data/players/carrier_move_tuning.tres"
TACKLE = "data/rules/tackle_tuning.tres"
MOTION = "data/players/tackle_motion_tuning.tres"
MOVEMENT = "data/players/movement_tuning.tres"

DIVE_S = tuning.value(CARRIER, "dive_duration_s")            # chest down
DIVE_SLIDE_S = tuning.value(VISUAL, "dive_slide_s")          # slide stops this long after
STRIP_S = tuning.value(VISUAL, "strip_swipe_s")
HIT_REACT_S = tuning.value(VISUAL, "hit_react_s")
TOSS_AIR_S = 2.0 * tuning.value(CARRIER, "style_stiff_arm_toss_pop_mps") / tuning.value(MOVEMENT, "gravity_mps2")
LANDING_S = 0.2                                              # soaking the landing and two back steps
HURDLE_GETUP_S = tuning.value(TACKLE, "hurdle_getup_s")
SWIM_S = tuning.value(VISUAL, "swim_s")
RIP_S = tuning.value(VISUAL, "rip_s")
POWER_S = tuning.value(VISUAL, "power_s")
PAIR_GAP_M = 0.7                                             # lockup gap (#733)


def f(n):
    """Seconds of frame n."""
    return n / FPS


def mark_at(seconds):
    return int(round(seconds * FPS))


def feet_flat(p, lx=0.17, ly=-0.10, rx=-0.17, ry=0.12):
    p.update(l_foot=(lx, ly, ANKLE), r_foot=(rx, ry, ANKLE), l_foot_rot=(0, 8), r_foot_rot=(0, -8),
             l_knee=(0.2, -1, 0), r_knee=(-0.2, -1, 0))
    return p


def prone_legs(p, z=0.25, y=0.90):
    """Both legs trailing straight behind, toes pointing back and clear of the turf."""
    p.update(l_foot=(0.17, y, z), r_foot=(-0.17, y - 0.04, z), l_foot_rot=(-100, 12), r_foot_rot=(-100, -12),
             l_toes_free=1, r_toes_free=1, l_knee=(0.2, 0, -1), r_knee=(-0.2, 0, -1))
    return p


def planted_hand(p, side, pos, elbow, aim=(0.2, -1, 0)):
    """A hand flat on the turf, fingers pointing along aim."""
    sign = 1 if side == "l" else -1
    p[side + "_hand"] = pos
    p[side + "_elbow"] = elbow
    p[side + "_hand_dir"] = (sign * aim[0], aim[1], aim[2])
    p[side + "_fingers"] = 0.0
    return p


# ---------------------------------------------------------------- carrier dive
def carrier_dive():
    """Plants and pushes off the left foot, launches flat with the ball arm
    reaching out front and the off arm coming under the chest to brace, lands
    on the chest and forearm and slides to a stop with the ball held off the
    turf. Chest touches at dive_duration_s, the slide stops dive_slide_s later;
    every key time is computed from those two numbers."""
    T1, S = DIVE_S, DIVE_SLIDE_S
    start = ball_arm(run_pose(lead="r", hips_z=0.88, lean=14), (0, 0, 0))
    start["l_hand"] = body(start, (0.24, -0.30, 1.04))

    push = {"hips": (0, -0.04, 0.80), "hips_rot": (40, 0, 0), "chest": (6, 0, 0), "head": (-26, 0, 0),
            "l_foot": (0.11, 0.32, 0.17), "l_foot_rot": (-40, 0), "l_knee": (0.1, -1, 0),
            "r_foot": (-0.13, -0.30, 0.46), "r_foot_rot": (-10, 0), "r_knee": (-0.2, -1, 0.8)}
    carry(push, (0.28, -0.34, 1.12), (0.9, 0.3, -0.3))
    ball_arm(push, (0.02, -0.14, 0.14), (-0.3, -0.4, 0))
    push["l_hand_dir"] = (0.2, -1, -0.3)

    def flight(hips, pitch, z_feet, reach_z):
        p = {"hips": hips, "hips_rot": (pitch, 0, 0), "spine": (-3, 0, 0), "chest": (-5, 0, 0),
             "upper": (-4, 0, 0), "neck": (-22, 0, 0), "head": (-30, 0, 0),
             "l_foot": (0.15, 0.78, z_feet), "r_foot": (-0.15, 0.74, z_feet + 0.04),
             "l_foot_rot": (-80, 6), "r_foot_rot": (-90, -6), "l_toes_free": 1, "r_toes_free": 1,
             "l_knee": (0.15, 0.1, -1), "r_knee": (-0.15, 0.1, -1)}
        arms(p, left=(0.24, -0.46, 1.30), l_elbow=(1, 0.3, -0.1), fingers=0.0)  # off arm under the chest
        p["l_hand_dir"] = (0.3, -1, -0.2)
        p["r_hand"] = body(p, (-0.13, -0.10, reach_z))                           # ball arm reaching out front
        p["r_elbow"] = body_dir(p, (-1, 0.3, 0.2))
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0, 0, 0)
        return p

    reach = flight((0, 0.06, 0.86), 72, 0.60, 1.86)
    fall = flight((0, 0.10, 0.56), 80, 0.48, 1.88)

    def ground(hips_z, pitch, hand_y, hips_y=0.06):
        p = {"hips": (0, hips_y, hips_z), "hips_rot": (pitch, 0, 0), "spine": (-2, 0, 0),
             "chest": (-6, 0, 0), "upper": (-5, 0, 0), "neck": (-22, 0, 0), "head": (-26, 0, 0)}
        prone_legs(p, 0.30, 0.90)
        planted_hand(p, "l", (0.34, hand_y, 0.08), (1, 0.4, 0.3))
        p["r_hand"] = (-0.14, hand_y - 0.30, 0.19)                  # ball out front, clear of the turf
        p["r_elbow"] = (-0.6, 0.3, 0.5)
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0, 0, 0)
        return p

    touch = ground(0.17, 87, -0.62)
    slide = ground(0.165, 88, -0.66, 0.03)
    slide["l_hand"] = (0.34, -0.68, 0.08)
    settle = ground(0.17, 87, -0.66, 0.02)
    settle.update(neck=(-14, 0, 0), head=(-14, 0, 6))
    settle["r_hand"] = (-0.14, -0.88, 0.15)

    keys = [(0.0, start, "smooth"), (0.15 * T1, push, "out"), (0.45 * T1, reach, "out"),
            (0.80 * T1, fall, "smooth"), (T1, touch, "smooth"),
            (T1 + 0.45 * S, slide, "out"), (T1 + S, settle, "smooth")]
    return dict(action="CarrierDive", duration=T1 + S, loop=False, keys=keys,
                marks={"push off": mark_at(0.15 * T1), "reach": mark_at(0.45 * T1),
                       "chest touches": mark_at(T1), "slide stops": mark_at(T1 + S)})


# ---------------------------------------------------------------- upper-body hips
def upper_hips(lean=12):
    return {"hips": (0, 0.04, 0.87), "hips_rot": (lean, 0, 0)}


def run_arms(p, lead_right):
    """Running arm swing for the free hands (upper layer clips)."""
    if lead_right:
        arms(p, left=(0.24, 0.22, 0.92), l_elbow=(0.3, 1, -0.6), right=(-0.22, -0.30, 1.05),
             r_elbow=(-0.3, 1, -0.6), fingers=1.0)
    else:
        arms(p, left=(0.22, -0.30, 1.05), l_elbow=(0.3, 1, -0.6), right=(-0.24, 0.22, 0.92),
             r_elbow=(-0.3, 1, -0.6), fingers=1.0)
    return p


# ---------------------------------------------------------------- strip swipe
def strip_swipe():
    """Defender's right arm chops down through the ball's height. The strip roll
    and the loose ball happen the moment the swipe starts, so contact is on
    frame 2: a short lift, the hand coming down through the ball, follow-through
    across the body, and the arm back into the run swing."""
    def p(chest, head, right, r_elbow, left=(0.24, 0.20, 0.92), fingers=0.6):
        d = dict(upper_hips(12), chest=chest, head=head)
        arms(d, left=left, l_elbow=(0.3, 1, -0.6), right=right, r_elbow=r_elbow, fingers=fingers)
        d["l_fingers"] = 1.0
        return d

    # Starts cocked (the hand already high by the shoulder), so the chop is one
    # clean stroke down through the ball with no lift-and-reverse in 2 frames.
    start = p((6, 0, -12), (-12, 0, 8), (-0.30, -0.24, 1.44), (-0.9, 0.5, 0.2), (0.18, 0.0, 0.98))
    hit = p((12, 0, 24), (-14, 0, -12), (-0.12, -0.42, 1.24), (-0.7, 0.7, 0.2), (0.16, 0.10, 0.96))
    through = p((14, 2, 32), (-12, 0, -18), (0.10, -0.38, 0.98), (-0.6, 0.7, 0.3), (0.14, 0.12, 0.96))
    follow = p((10, 4, 24), (-10, 0, -12), (0.26, -0.22, 0.86), (-0.5, 0.7, 0.3), (0.16, 0.14, 0.94), fingers=0.8)
    back = p((6, 2, 8), (-12, 0, -4), (-0.22, 0.02, 0.96), (-0.5, 0.8, -0.1), (0.22, 0.14, 0.96), fingers=1.0)
    end = p((4, 0, 0), (-12, 0, 0), (-0.22, 0.22, 0.92), (-0.4, 1, -0.4), (0.22, -0.30, 1.05), fingers=1.0)
    keys = [(0.0, start, "smooth"), (f(2), hit, "smooth", {"arc": {"r_hand": (0.0, -0.04, 0.0)}}),
            (f(3), through, "smooth"), (f(5), follow, "smooth"), (f(6), back, "smooth"), (f(8), end, "smooth")]
    return keyrig.retime(dict(action="StripSwipe", duration=f(8), loop=False, keys=keys, layer="upper",
                              marks={"cocked": 0, "contact": 2, "through the ball": 3, "follow-through": 5,
                                     "arm back": 8}), STRIP_S)


# ---------------------------------------------------------------- hit react
def hit_react():
    """Carrier running through a tackle: the near (left) shoulder is knocked back
    and the whole torso twists away from it, the free arm flies out, the ball arm
    clamps tighter with the ball staying in the hand, the head snaps, then he
    squares up into the run carry. Upper layer: the legs keep running."""
    def p(chest, upper, neck, head, left, l_elbow, ball_off, ball_elbow, wrist=(0, 0, 0), hips_roll=0):
        d = dict(upper_hips(12), chest=chest, upper=upper, neck=neck, head=head)
        d["hips_rot"] = (12, hips_roll, 0)
        carry(d, left, l_elbow)
        ball_arm(d, ball_off, ball_elbow, wrist)
        d["l_fingers"] = 0.5
        return d

    start = p((3, 0, 0), (0, 0, 0), (0, 0, 0), (-12, 0, 0), (0.24, -0.30, 1.05), (0.3, 1, -0.6),
              (0, 0, 0), (0, 0, 0))
    hit = p((-4, 2, -20), (-2, 0, -10), (8, 0, 14), (6, 0, 10), (0.44, -0.10, 1.12), (1, 0.4, 0.1),
            (0.03, 0.04, 0.03), (0.3, -0.2, 0), (0, 0, 14), hips_roll=2)
    snap = p((-6, 4, -26), (-3, 0, -12), (16, 0, 20), (14, 0, 14), (0.50, -0.02, 1.16), (1, 0.4, 0.2),
             (0.03, 0.05, 0.04), (0.4, -0.3, 0), (0, 0, 18), hips_roll=3)
    recover = p((2, 2, -10), (0, 0, -4), (4, 0, 6), (-4, 0, 4), (0.40, -0.08, 1.12), (0.8, 0.6, -0.3),
                (0.01, 0.02, 0.01), (0.1, -0.1, 0))
    end = p((3, 0, 0), (0, 0, 0), (0, 0, 0), (-12, 0, 0), (0.22, 0.22, 0.92), (0.3, 1, -0.6),
            (0, 0, 0), (0, 0, 0))
    keys = [(0.0, start, "smooth"), (f(2), hit, "out"), (f(3), snap, "out"), (f(5), recover, "smooth"),
            (f(8), end, "smooth")]
    return keyrig.retime(dict(action="HitReact", duration=f(8), loop=False, keys=keys, layer="upper",
                              marks={"shoulder knocked back": 2, "head snaps": 3, "squared up": 5,
                                     "back to run carry": 8}), HIT_REACT_S)


# ---------------------------------------------------------------- big hit react
def big_hit_react():
    """Defender tossed or bounced back: thrown off his feet, arms flung forward
    and up, a low hop of toss_air_s, lands on both feet with the knees soaking
    it, slides a little on the landing and takes two back steps that slow with
    the knockback, then stands ready. Pure animation, on his feet, ends under
    about 0.4 s."""
    air = TOSS_AIR_S
    n_land = mark_at(air)
    total = air + LANDING_S
    n_end = mark_at(total)

    start = {"hips": (0, 0.03, 0.88), "hips_rot": (16, 0, 0), "chest": (3, 0, 0), "head": (-12, 0, 0),
             "l_foot": (0.12, -0.20, ANKLE), "l_foot_rot": (0, 0), "r_foot": (-0.12, 0.28, 0.22),
             "r_foot_rot": (-35, 0), "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0)}
    arms(start, left=(0.32, -0.32, 1.14), l_elbow=(0.8, 0.8, -0.2), right=(-0.30, -0.28, 1.10),
         r_elbow=(-0.8, 0.8, -0.2), fingers=0.5)  # arms out front, closing on the carrier

    hit = {"hips": (0, 0.10, 0.90), "hips_rot": (-4, 0, 0), "spine": (-2, 0, 0), "chest": (-14, 0, -8),
           "neck": (18, 0, 0), "head": (24, 0, 6),
           "l_foot": (0.16, -0.18, 0.22), "r_foot": (-0.14, 0.02, 0.19), "l_foot_rot": (14, 0),
           "r_foot_rot": (10, 0), "l_toes_free": 1, "r_toes_free": 1,
           "l_knee": (0.2, -1, 0.2), "r_knee": (-0.2, -1, 0.2)}
    # One arm flung high and back, the other low and forward: no T-pose from the front.
    arms(hit, left=(0.56, 0.00, 1.56), l_elbow=(0.9, 0.9, 0.2), right=(-0.28, -0.30, 1.14),
         r_elbow=(-0.8, 0.6, -0.2), fingers=0.0)

    apex = {"hips": (0, 0.20, 0.91), "hips_rot": (-12, 0, 0), "spine": (-2, 0, 0), "chest": (-12, 0, -6),
            "neck": (20, 0, 0), "head": (26, 0, 8),
            "l_foot": (0.17, -0.28, 0.24), "r_foot": (-0.15, -0.18, 0.22), "l_foot_rot": (18, 0),
            "r_foot_rot": (16, 0), "l_toes_free": 1, "r_toes_free": 1,
            "l_knee": (0.2, -1, 0.1), "r_knee": (-0.2, -1, 0.1)}
    arms(apex, left=(0.54, 0.06, 1.58), l_elbow=(0.9, 0.9, 0.2), right=(-0.30, -0.30, 1.18),
         r_elbow=(-0.8, 0.6, -0.2), fingers=0.0)

    # Landing: both feet flat ahead of the hips, the knees take it. The body is
    # still sliding back at the knockback speed, which the planted feet skid
    # through; each foot holds its spot until it steps.
    LY, RY = -0.30, -0.18          # where the feet land
    STEP_RY = 0.15                 # the right foot's back step, the left lands on the ready stance

    def planted(hips_y, hips_z, pitch, ly, lz, ry, rz, arms_z, arm_x=0.50):
        p = {"hips": (0, hips_y, hips_z), "hips_rot": (pitch, 0, 0), "spine": (2, 0, 0), "chest": (2, 0, 0),
             "neck": (4, 0, 0), "head": (2, 0, 0),
             "l_foot": (0.19, ly, lz), "r_foot": (-0.19, ry, rz),
             "l_foot_rot": (0, 8) if lz < 0.12 else (-12, 8), "r_foot_rot": (0, -8) if rz < 0.12 else (-12, -8),
             "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
        arms(p, left=(arm_x, -0.20, arms_z), l_elbow=(1, 0.3, 0.1), right=(-arm_x, -0.20, arms_z),
             r_elbow=(-1, 0.3, 0.1), fingers=0.3)
        return p

    land = planted(0.14, 0.74, 8, LY, ANKLE, RY, ANKLE, 1.38)
    # Still unwinding from the hit: the right arm has not come far from where it was thrown.
    arms(land, right=(-0.36, -0.26, 1.20), r_elbow=(-0.9, 0.7, 0.0), fingers=0.3)
    soak = planted(0.12, 0.66, 14, LY, ANKLE, RY, ANKLE, 1.24)
    step_r = planted(0.10, 0.68, 14, LY, ANKLE, -0.02, 0.20, 1.14, 0.44)      # right foot swinging back
    plant_r = planted(0.08, 0.72, 14, LY, ANKLE, STEP_RY, ANKLE, 1.08, 0.40)  # and down
    step_l = planted(0.06, 0.76, 14, -0.22, 0.18, STEP_RY, ANKLE, 1.02, 0.38)  # left foot swinging back

    ready = athletic(lean=14, hips_z=0.80)
    for k in ("r_hand", "r_elbow", "r_fingers", "r_wrist"):
        ready.pop(k, None)
    ready["l_foot"] = (0.19, -0.13, ANKLE)
    ready["r_foot"] = (-0.19, STEP_RY, ANKLE)
    ready["hips"] = (0, 0.05, 0.80)
    arms(ready, left=(0.30, -0.28, 0.98), l_elbow=(0.8, 0.6, -0.4), right=(-0.30, -0.28, 0.98),
         r_elbow=(-0.8, 0.6, -0.4), fingers=0.8)

    keys = [(0.0, start, "smooth"), (f(2), hit, "linear", {"arc": {"l_hand": (0.08, -0.06, 0.0)}}),
            (f(4), apex, "smooth", {"arc": {"l_hand": (0.06, -0.06, 0.0)}}),
            (f(n_land), land, "in"), (f(n_land + 2), soak, "smooth"), (f(n_land + 3), step_r, "smooth"),
            (f(n_land + 4), plant_r, "smooth"), (f(n_land + 5), step_l, "smooth"), (total, ready, "smooth")]
    return dict(action="BigHitReact", duration=total, loop=False, keys=keys,
                marks={"thrown": 2, "apex": 4, "lands (toss air time)": n_land, "knees soak": n_land + 2,
                       "back step": n_land + 3, "ready": n_end})


# ---------------------------------------------------------------- prone poses
def prone_pose(ball=True, head_turn=8):
    """Settled flat on the chest. The carrier (ball=True) holds the ball out in
    front of him just off the turf in the right hand, the beaten tackler has
    both hands out on the turf."""
    p = {"hips": (0, 0.02, 0.17), "hips_rot": (87, 0, 0), "spine": (-2, 0, 0), "chest": (-6, 0, 0),
         "upper": (-5, 0, 0), "neck": (-14, 0, 0), "head": (-14, 0, head_turn)}
    prone_legs(p, 0.30, 0.90)
    planted_hand(p, "l", (0.34, -0.66, 0.08), (1, 0.4, 0.3))
    if ball:
        p["r_hand"] = (-0.14, -0.88, 0.15)
        p["r_elbow"] = (-0.6, 0.3, 0.5)
        p["r_fingers"] = 2.0
        p["r_wrist"] = (0, 0, 0)
    else:
        planted_hand(p, "r", (-0.40, -0.70, 0.08), (-1, 0.4, 0.3), (0.3, -1, 0))
    return p


# ---------------------------------------------------------------- hurdled fall
def hurdled_fall():
    """The tackler a hurdle beat. Clipped over his shoulder he pitches forward
    with his hands out, goes horizontal (frame 5 is the dive-air pose, so a
    tackler who dived enters here), lands on his chest and forearms and settles
    prone with his head turned. The last frame is held while he lies there."""
    start = {"hips": (0, 0.03, 0.88), "hips_rot": (16, 0, 0), "chest": (3, 0, 0), "head": (-12, 0, 0),
             "l_foot": (0.12, -0.20, ANKLE), "l_foot_rot": (0, 0), "r_foot": (-0.12, 0.28, 0.22),
             "r_foot_rot": (-35, 0), "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0)}
    arms(start, left=(0.32, -0.32, 1.14), l_elbow=(0.8, 0.8, -0.2), right=(-0.32, -0.32, 1.14),
         r_elbow=(-0.8, 0.8, -0.2), fingers=0.5)  # arms out front, ready to wrap

    clipped = {"hips": (0, 0.05, 0.84), "hips_rot": (46, 0, 0), "spine": (6, 0, 0), "chest": (8, 0, 0),
               "neck": (-18, 0, 0), "head": (-26, 0, 0),
               "l_foot": (0.13, 0.50, 0.36), "r_foot": (-0.14, 0.36, 0.30),
               "l_foot_rot": (-60, 0), "r_foot_rot": (-45, 0), "l_toes_free": 1, "r_toes_free": 1,
               "l_knee": (0.1, -0.5, -1), "r_knee": (-0.2, -1, 0.3)}
    arms(clipped, left=(0.28, -0.50, 1.46), l_elbow=(1, 0.5, 0), right=(-0.28, -0.50, 1.46),
         r_elbow=(-1, 0.5, 0), fingers=0.2)  # hands forward and down, breaking the fall

    entry = dive_pose(0.0)  # what tackle_dive_air ends on, so a diver blends straight in

    reach = {"hips": (0.0, 0.10, 0.34), "hips_rot": (84, 0, 0), "spine": (-2, 0, 0), "chest": (-6, 0, 0),
             "upper": (-5, 0, 0), "neck": (-24, 0, 0), "head": (-28, 0, 4)}
    prone_legs(reach, 0.42, 0.90)
    planted_hand(reach, "l", (0.30, -0.76, 0.15), (1, 0.3, 0.0))
    planted_hand(reach, "r", (-0.30, -0.76, 0.15), (-1, 0.3, 0.0))

    chest = prone_pose(False, 4)
    chest.update(hips=(0, 0.05, 0.17), neck=(-22, 0, 0), head=(-26, 0, 4))
    chest["l_foot"] = (0.17, 0.90, 0.36)
    chest["r_foot"] = (-0.17, 0.86, 0.36)
    planted_hand(chest, "l", (0.40, -0.74, 0.08), (1, 0.4, 0.3))
    planted_hand(chest, "r", (-0.40, -0.74, 0.08), (-1, 0.4, 0.3))

    settle = prone_pose(False, 10)
    keys = [(0.0, start, "in"), (f(3), clipped, "smooth"), (f(5), entry, "out"),
            (f(7), reach, "linear"), (f(8), chest, "linear"), (f(10), settle, "out")]
    return dict(action="HurdledFall", duration=f(10), loop=False, keys=keys,
                marks={"clipped": 3, "dive entry": 5, "hands reach": 7, "chest down": 8, "settled": 10})


# ---------------------------------------------------------------- get up from prone
def get_up_prone():
    """From flat on the chest: pulls the ball (if any) under him, pushes up on the
    off hand, the right knee comes under, the foot plants, drives up into the
    athletic stance. Fitted to hurdle_getup_s."""
    start = prone_pose(False, 10)  # hurdled_fall's last frame: both hands planted, head turned

    plant = {"hips": (0, 0.06, 0.26), "hips_rot": (80, 0, 0), "spine": (-2, 0, 0), "chest": (-6, 0, 0),
             "upper": (-5, 0, 0), "neck": (-22, 0, 0), "head": (-26, 0, 0)}
    prone_legs(plant, 0.30, 0.86)
    plant["r_foot_rot"] = (-80, -12)
    planted_hand(plant, "l", (0.32, -0.50, 0.08), (0.8, 0.6, 0.4))
    planted_hand(plant, "r", (-0.32, -0.50, 0.08), (-0.8, 0.6, 0.4))

    push = {"hips": (0.0, 0.10, 0.40), "hips_rot": (66, 0, -4), "spine": (-4, 0, 0), "chest": (-4, 0, 0),
            "neck": (-22, 0, 0), "head": (-24, 0, 0),
            "l_foot": (0.19, 0.74, 0.30), "r_foot": (-0.19, 0.15, ANKLE),
            "l_foot_rot": (-80, 8), "r_foot_rot": (0, -10), "l_toes_free": 1,
            "l_knee": (0.2, -0.3, -1), "r_knee": (-0.6, -1, -0.3)}
    planted_hand(push, "l", (0.30, -0.42, 0.09), (0.6, 0.8, 0.2))
    planted_hand(push, "r", (-0.30, -0.42, 0.09), (-0.6, 0.8, 0.2))

    # The right foot plants once, where the athletic stance wants it, and stays
    # put while the hips come up over it; the left foot swings through and
    # lands last, on the stance.
    under = {"hips": (0.0, 0.05, 0.60), "hips_rot": (48, 2, 4), "chest": (8, 0, -4), "head": (-28, 0, 0),
             "l_foot": (0.18, 0.30, 0.30), "r_foot": (-0.19, 0.15, ANKLE),
             "l_foot_rot": (-45, 8), "r_foot_rot": (0, -10), "l_knee": (0.3, -1, -0.4),
             "r_knee": (-0.3, -1, 0.2)}
    planted_hand(under, "l", (0.34, -0.30, 0.20), (0.8, 0.5, 0.1))
    planted_hand(under, "r", (-0.34, -0.30, 0.20), (-0.8, 0.5, 0.1))
    under["r_fingers"] = 1.0  # starts closing on the ball as the hand comes off the turf

    drive = {"hips": (0.02, 0.07, 0.70), "hips_rot": (32, 2, 2), "chest": (6, 0, 0), "head": (-26, 0, 0),
             "l_foot": (0.20, 0.0, 0.20), "l_foot_rot": (-20, 8), "l_knee": (0.3, -1, 0),
             "r_foot": (-0.19, 0.15, ANKLE), "r_foot_rot": (0, -10), "r_knee": (-0.3, -1, 0)}
    carry(drive, (0.30, -0.26, 0.90), (0.8, 0.6, -0.2))
    ball_arm(drive, (-0.06, 0.10, -0.14), (-0.2, 0.5, 0.2))
    drive["r_hand_dir"] = (-0.2, -1, -0.6)  # the ball hand keeps the same mode, too
    drive["l_hand_dir"] = (0.3, -1, -0.7)  # the free hand keeps one orientation mode from the turf to the stance

    end = athletic()
    end["r_foot"] = (-0.19, 0.15, ANKLE)
    end["l_hand_dir"] = (0.3, -1, -0.5)
    end["r_hand_dir"] = (-0.2, -1, -0.5)
    keys = [(0.0, start, "smooth"), (f(3), plant, "smooth"),
            (f(6), push, "smooth", {"arc": {"r_foot": (0, 0, 0.16)}}), (f(8), under, "smooth"), (f(10), drive, "linear"), (f(12), end, "out")]
    return keyrig.retime(dict(action="GetUpProne", duration=f(12), loop=False, keys=keys,
                              marks={"hands planted": 3, "chest up": 6, "knee under": 8, "drive": 10,
                                     "athletic stance": 12}), HURDLE_GETUP_S)


# ---------------------------------------------------------------- sheds
def lockup_start():
    """block_engage_defender's first frame: the pose the sheds start from."""
    return dict(block_engage_defender()["keys"][0][1])


def defender_run(lead, hips_z=0.88, lean=16):
    """A running pose for an empty-handed defender. lead 'l' or 'r' is the foot ahead."""
    p = run_pose(lead=lead, hips_z=hips_z, lean=lean)
    for k in ("r_wrist", "r_fingers", "r_hand_dir", "r_hand_aim"):
        p.pop(k, None)
    if lead == "l":
        arms(p, left=(0.22, 0.22, 0.92), l_elbow=(0.3, 1, -0.6), right=(-0.22, -0.30, 1.05),
             r_elbow=(-0.3, 1, -0.6), fingers=1.0)
    else:
        arms(p, left=(0.22, -0.30, 1.05), l_elbow=(0.3, 1, -0.6), right=(-0.24, 0.22, 0.92),
             r_elbow=(-0.3, 1, -0.6), fingers=1.0)
    return p


def aim(p, side, pos, elbow, fingers, palm, curl=0.6):
    """One hand in character space (the lockup's way): wrist, elbow direction, the
    way the fingers point and the way the palm faces."""
    p[side + "_hand"] = pos
    p[side + "_elbow"] = elbow
    p[side + "_hand_aim"] = tuple(fingers) + tuple(palm)
    p[side + "_fingers"] = curl
    return p


def body_aim(p, side, local, elbow, fingers, palm, curl=1.0):
    """A hand given in the hips' frame (it turns with the body), in hand_aim mode."""
    p[side + "_hand"] = body(p, local)
    p[side + "_elbow"] = body_dir(p, elbow)
    p[side + "_hand_aim"] = body_dir(p, fingers) + body_dir(p, palm)
    p[side + "_fingers"] = curl
    return p


def shed_run_arms(p, lead):
    """Running arm swing in the lockup's hand mode (hand_aim), so the arms never
    switch orientation mode on the way out of the lockup. lead: foot ahead. The
    hands ride the hips, so the body's turn does not stretch the arms."""
    fwd, back = (0.22, -0.30, 1.05), (0.24, 0.12, 1.00)
    if lead == "l":    # left foot ahead, right arm ahead
        body_aim(p, "l", back, (0.3, 1, -0.6), (0, 0.4, -0.9), (-1, 0, 0))
        body_aim(p, "r", (-fwd[0], fwd[1], fwd[2]), (-0.3, 1, -0.6), (0, -0.9, -0.4), (1, 0, 0))
    else:
        body_aim(p, "l", fwd, (0.3, 1, -0.6), (0, -0.9, -0.4), (-1, 0, 0))
        body_aim(p, "r", (-back[0], back[1], back[2]), (-0.3, 1, -0.6), (0, 0.4, -0.9), (1, 0, 0))
    return p


def shed_end(r_foot, l_foot, lead):
    """The run the shed hands over to, authored on the lockup's mode."""
    p = {"hips": (0, 0.03, 0.88), "hips_rot": (16, 0, 0), "spine": (0, 0, 0), "chest": (3, 0, 0),
         "upper": (0, 0, 0), "neck": (-4, 0, 0), "head": (-10, 0, 0),
         "l_foot": l_foot, "r_foot": r_foot, "l_toes_free": 0, "r_toes_free": 0,
         "l_knee": (0.1, -1, 0), "r_knee": (-0.1, -1, 0)}
    p["l_foot_rot"] = (-35, 0) if l_foot[2] > 0.15 else (0, 0)
    p["r_foot_rot"] = (-35, 0) if r_foot[2] > 0.15 else (0, 0)
    return shed_run_arms(p, lead)


def pin_hips(keys, frame, yaw=3.0):
    """Adds a key on one in-between frame, the eased pose with the hips yawed
    a few degrees more. Godot's import optimizer drops a key that sits on the
    straight line between its neighbours; the legs then drift off the planted
    foot (the hips turn by Euler angles, Godot blends by quaternion). A hips
    turn that is a little off that line keeps the frame."""
    mid = dict(keyrig.sample(keys, f(frame)))
    pitch, roll, turn = mid["hips_rot"]
    mid["hips_rot"] = (pitch, roll, turn + yaw)
    out = [k for k in keys if k[0] < f(frame) - 1e-6]
    out.append((f(frame), mid, "linear"))
    out.extend(k for k in keys if k[0] > f(frame) + 1e-6)
    return out


HIPS_BOB = {"arc": {"hips": (0, 0, 0.015)}}


def shed_swim():
    """Swim past the blocker's left shoulder (to the defender's right): the off
    (left) arm clubs the blocker's arm down, the right arm swims up and over his
    shoulder, the hips turn past him, two steps (right out wide, then left), into
    the run. The right foot plants once and holds, the left lands on the run."""
    lock = lockup_start()
    club = dict(lock, hips=(0.0, 0.20, 0.70), hips_rot=(28, -2, 0), chest=(5, 0, -8), upper=(2, 0, -6),
                head=(-22, 0, 8), neck=(-15, 0, 6))
    aim(club, "l", (0.10, -0.40, 1.00), (1, 0.2, 0.2), (-0.3, -0.7, -0.1), (-1, 0, 0), 0.3)
    aim(club, "r", (-0.32, -0.44, 1.36), (-0.9, 0.6, 0.1), (0, -0.4, 0.9), (0.5, -0.6, 0.3), 0.4)
    club.update(r_foot=(-0.217, 0.25, 0.106))

    over = dict(club, hips=(-0.05, 0.08, 0.74), hips_rot=(34, 2, 14), chest=(4, 0, 6), upper=(2, 0, 4),
                neck=(-14, 0, -6), head=(-22, 0, -8))
    aim(over, "l", (0.28, -0.12, 0.98), (1, 0.5, -0.4), (0, 0.2, -0.9), (-1, 0, 0), 0.8)
    aim(over, "r", (-0.36, -0.56, 1.18), (-1.0, 0.7, 0.0), (0, -0.7, 0.3), (0.7, -0.2, 0.5), 0.5)
    over.update(r_foot=(-0.30, -0.10, 0.22), r_foot_rot=(-15, -8), r_knee=(-0.4, -1, 0.2))

    past = dict(over, hips=(-0.12, 0.0, 0.76), hips_rot=(30, -4, -24), chest=(4, 0, -6), upper=(2, 0, -4),
                neck=(-10, 0, 10), head=(-14, 0, 10))
    shed_run_arms(past, "l")
    body_aim(past, "r", (-0.30, -0.30, 1.20), (-0.9, 0.5, 0.1), (0, -0.7, -0.7), (1, 0, 0), 0.8)  # coming down off his shoulder
    past.update(r_foot=(-0.26, -0.30, ANKLE), r_foot_rot=(0, -8))

    step = dict(past, hips=(-0.10, 0.04, 0.82), hips_rot=(22, 0, -10), chest=(3, 0, -2), upper=(0, 0, 0),
                neck=(-8, 0, 4), head=(-12, 0, 4))
    shed_run_arms(step, "l")
    step.update(l_foot=(0.12, -0.22, ANKLE), l_foot_rot=(0, 0), l_knee=(0.1, -1, 0), r_foot=(-0.26, -0.30, ANKLE))

    end = shed_end((-0.12, 0.28, 0.24), (0.12, -0.22, ANKLE), "l")
    keys = [(0.0, lock, "smooth"), (f(2), club, "smooth", HIPS_BOB), (f(4), over, "smooth", HIPS_BOB),
            (f(6), past, "smooth", HIPS_BOB), (f(9), step, "smooth", {"arc": {"l_foot": (0, 0, 0.14)}}),
            (f(12), end, "smooth", {"arc": {"r_foot": (0, 0, 0.08)}})]
    keys = pin_hips(keys, 5)
    return keyrig.retime(dict(action="ShedSwim", duration=f(12), loop=False, keys=keys,
                              marks={"club": 2, "swim over": 4, "hips turn past": 6, "left foot lands": 9,
                                     "run": 12}), SWIM_S)


def shed_rip():
    """Dips low, rips the right arm up under the blocker's left arm, the shoulder
    turned and low past him, two steps, up into the run."""
    lock = lockup_start()
    dip = dict(lock, hips=(0.0, 0.22, 0.58), hips_rot=(36, 0, 0), chest=(6, 0, 4), upper=(2, 0, 2),
               neck=(-18, 0, 0), head=(-24, 0, 0))
    body_aim(dip, "l", (0.30, -0.32, 1.20), (1, 0.1, 0.1), (-0.3, -0.5, 0.8), (-0.55, -0.8, -0.25), 0.7)
    body_aim(dip, "r", (-0.26, -0.28, 1.16), (-1, 0.5, -0.2), (0.2, -0.6, 0.5), (0.6, -0.7, -0.2), 0.5)
    dip.update(l_foot=(0.217, -0.05, 0.106), r_foot=(-0.217, 0.25, 0.106))

    rip = dict(dip, hips=(-0.04, 0.10, 0.64), hips_rot=(38, -4, 14), chest=(6, 0, 10), upper=(2, 0, 6),
               neck=(-18, 0, -6), head=(-22, 0, -8))
    body_aim(rip, "r", (-0.30, -0.30, 1.40), (-1.0, 0.5, 0.3), (0, -0.6, 0.8), (1, 0, 0), 0.5)
    body_aim(rip, "l", (0.28, -0.20, 1.06), (1, 0.4, -0.3), (0, -0.8, -0.5), (-1, 0, 0), 0.5)
    rip.update(r_foot=(-0.30, -0.14, 0.22), r_foot_rot=(-15, -8), r_knee=(-0.4, -1, 0.2))

    through = dict(rip, hips=(-0.08, 0.02, 0.68), hips_rot=(34, -2, 6), chest=(4, 0, 2), upper=(2, 0, 0),
                   neck=(-14, 0, 4), head=(-16, 0, 4))
    body_aim(through, "r", (-0.34, -0.22, 1.18), (-0.9, 0.5, 0.1), (0, -0.7, -0.5), (1, 0, 0), 0.8)
    body_aim(through, "l", (0.26, -0.20, 1.02), (1, 0.5, -0.3), (0, -0.9, -0.4), (-1, 0, 0), 0.8)
    through.update(r_foot=(-0.26, -0.26, ANKLE), r_foot_rot=(0, -8))

    rise = dict(through, hips=(-0.04, 0.05, 0.80), hips_rot=(24, 0, -4), chest=(3, 0, -2),
                neck=(-8, 0, 2), head=(-12, 0, 2))
    shed_run_arms(rise, "l")
    rise.update(l_foot=(0.12, -0.22, ANKLE), l_foot_rot=(0, 0), l_knee=(0.1, -1, 0), r_foot=(-0.26, -0.26, ANKLE))

    end = shed_end((-0.12, 0.28, 0.24), (0.12, -0.22, ANKLE), "l")
    keys = [(0.0, lock, "smooth"), (f(3), dip, "smooth"), (f(5), rip, "smooth"),
            (f(7), through, "smooth"), (f(8), rise, "smooth", {"arc": {"l_foot": (0, 0, 0.12)}}),
            (f(10), end, "smooth", {"arc": {"r_foot": (0, 0, 0.08)}})]
    return keyrig.retime(dict(action="ShedRip", duration=f(10), loop=False, keys=keys,
                              marks={"dip": 3, "rip": 5, "past him": 7, "left foot lands": 8, "run": 10}), RIP_S)


def shed_power():
    """Both hands punch into the blocker's chest, the legs drive through him, and
    he comes up out of it into the run. The blocker falls (knockdown_fall)."""
    lock = lockup_start()
    punch = dict(lock, hips=(0.0, 0.14, 0.66), hips_rot=(32, 0, 0), chest=(6, 0, 0), upper=(2, 0, 0),
                 neck=(-18, 0, 0), head=(-24, 0, 0))
    aim(punch, "l", (0.13, -0.50, 1.14), (1, 0.4, 0.1), (-0.1, -0.9, 0.3), (-0.5, -0.4, -0.7), 0.3)
    aim(punch, "r", (-0.13, -0.50, 1.14), (-1, 0.4, 0.1), (0.1, -0.9, 0.3), (0.5, -0.4, -0.7), 0.3)
    punch.update(l_foot=(0.217, -0.05, 0.106), r_foot=(-0.217, 0.25, 0.106))

    drive = dict(punch, hips=(0.0, 0.0, 0.70), hips_rot=(30, 0, 0))
    aim(drive, "l", (0.15, -0.54, 1.10), (1, 0.4, 0.1), (-0.1, -0.9, 0.3), (-0.5, -0.4, -0.7), 0.3)
    aim(drive, "r", (-0.15, -0.54, 1.10), (-1, 0.4, 0.1), (0.1, -0.9, 0.3), (0.5, -0.4, -0.7), 0.3)
    drive.update(r_foot=(-0.20, -0.14, 0.22), r_foot_rot=(-15, -8), r_knee=(-0.3, -1, 0.2))

    through = dict(drive, hips=(0.0, -0.04, 0.74), hips_rot=(28, 0, 0), chest=(4, 0, 0))
    aim(through, "l", (0.20, -0.52, 1.00), (1, 0.4, 0.1), (-0.1, -0.9, 0.2), (-0.5, -0.4, -0.7), 0.5)
    aim(through, "r", (-0.20, -0.52, 1.00), (-1, 0.4, 0.1), (0.1, -0.9, 0.2), (0.5, -0.4, -0.7), 0.5)
    through.update(r_foot=(-0.20, -0.30, ANKLE), r_foot_rot=(0, -8))

    rise = dict(through, hips=(0.0, 0.02, 0.82), hips_rot=(22, 0, 0), chest=(3, 0, 0),
                neck=(-8, 0, 0), head=(-12, 0, 0))
    shed_run_arms(rise, "l")
    rise["l_hand_aim"] = body_dir(rise, (0, -0.3, -0.9)) + body_dir(rise, (-1, 0, 0))  # hand turns over in stages
    rise.update(l_foot=(0.12, -0.24, ANKLE), l_foot_rot=(0, 0), l_knee=(0.1, -1, 0), r_foot=(-0.20, -0.30, ANKLE))

    end = shed_end((-0.12, 0.28, 0.24), (0.12, -0.24, ANKLE), "l")
    keys = [(0.0, lock, "smooth"), (f(2), punch, "smooth", HIPS_BOB), (f(4), drive, "smooth"),
            (f(5), through, "smooth"), (f(8), rise, "smooth", {"arc": {"l_foot": (0, 0, 0.12)}}),
            (f(10), end, "smooth", {"arc": {"r_foot": (0, 0, 0.14)}})]
    return keyrig.retime(dict(action="ShedPower", duration=f(10), loop=False, keys=keys,
                              marks={"punch": 2, "drive": 4, "through him": 5, "left foot lands": 8,
                                     "run": 10}), POWER_S)


CLIPS = {
    "carrier_dive": carrier_dive,
    "strip_swipe": strip_swipe,
    "hit_react": hit_react,
    "big_hit_react": big_hit_react,
    "hurdled_fall": hurdled_fall,
    "get_up_prone": get_up_prone,
    "shed_swim": shed_swim,
    "shed_rip": shed_rip,
    "shed_power": shed_power,
}
