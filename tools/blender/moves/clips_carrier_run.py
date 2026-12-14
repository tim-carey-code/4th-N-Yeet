"""Ball carrier locomotion and turn-in-place clips (issue #752, batch 7).

Same conventions as clips.py and clips_qb.py: forward -Y, left +X, up +Z,
30 fps, in place (hips stay over the origin; the game moves the capsule).
Ball-carrying clips tuck the ball high and tight in the right arm using
clips_qb's shared forearm-tuck pose (a left-handed carrier is mirrored at
runtime, #632). turn_in_place_right_90 is built via build-time mirroring
(keyrig.mirror_clip, #724).
"""
import math

import clips_qb
import keyrig
import tuning

PLAYER_TUNING = "data/players/player_visual_tuning.tres"
FPS = clips_qb.FPS

JOG_SPEED = tuning.value(PLAYER_TUNING, "jog_speed_mps")
SPRINT_SPEED = tuning.value(PLAYER_TUNING, "sprint_speed_mps")

IDLE_S = 1.5
JOG_T = 22 / FPS
SPRINT_T = 20 / FPS
TURN_T = 12 / FPS


def _tucked_arms(p, swing_cos):
    """Right arm keeps the ball tucked along the forearm; left arm pumps."""
    pump = tuple(m + s * swing_cos for m, s in zip(clips_qb.PUMP_MID, clips_qb.PUMP_SWING))
    tuck = (
        clips_qb.TUCK_R[0],
        clips_qb.TUCK_R[1] - 0.02 * swing_cos,
        clips_qb.TUCK_R[2] - 0.015 * abs(swing_cos),
    )
    clips_qb.hands(
        p,
        tuck,
        clips_qb.TUCK_R_ELBOW,
        clips_qb.TUCK_R_AIM,
        pump,
        clips_qb.PUMP_ELBOW,
    )
    p["r_fingers"] = clips_qb.TUCK_FINGERS
    p["l_fingers"] = 0.8


def carrier_idle():
    """Athletic ready stance with the ball tucked in the right arm, staggered
    planted feet, and a slow breathing cycle."""
    frames = int(round(IDLE_S * FPS))
    keys = []
    l_pos, l_rot = clips_qb.on_ball((0.14, -0.10), 8.0, 0.0)
    r_pos, r_rot = clips_qb.on_ball((-0.15, 0.12), -10.0, 0.0)
    for f in range(frames + 1):
        t = f / FPS
        b = 0.5 * (1.0 - math.cos(2 * math.pi * t / IDLE_S))
        p = {
            "hips": (0.0, 0.03, 0.885 - 0.012 * b),
            "hips_rot": (7.0 + 1.5 * b, 0.0, -8.0),
            "spine": (3.0 + 1.0 * b, 0.0, 3.0),
            "chest": (2.0 + 0.8 * b, 0.0, 3.0),
            "upper": (1.0 + 0.5 * b, 0.0, 2.0),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.18, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.18, -1.0, 0.0),
        }
        clips_qb.eyes(p, 0.0, -2.0)
        tuck = (clips_qb.TUCK_R[0], clips_qb.TUCK_R[1], clips_qb.TUCK_R[2] - 0.008 * b)
        guard_l = (0.24, -0.24, 1.14 - 0.01 * b)
        clips_qb.hands(
            p,
            tuck,
            clips_qb.TUCK_R_ELBOW,
            clips_qb.TUCK_R_AIM,
            guard_l,
            (0.45, 0.9, -0.6),
        )
        p["r_fingers"] = clips_qb.TUCK_FINGERS
        p["l_fingers"] = 0.6
        keys.append((t, p, "linear"))
    return dict(
        action="CarrierIdle",
        duration=IDLE_S,
        loop=True,
        keys=keys,
        marks={"breath peak": frames // 2},
    )


def carrier_jog():
    """Full-body ball carrier jog at jog_speed_mps: moderate forward lean,
    clean stride, ball tucked high and tight in the right arm."""
    frames = int(round(JOG_T * FPS))
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        w = 2 * math.pi * t / JOG_T
        swing = math.sin(w)
        bob = math.cos(2 * w - 1.0)
        sway = math.sin(w - 0.5)
        p = {
            "hips": (0.018 * swing, 0.03, 0.885 - 0.032 * bob),
            "hips_rot": (10.0, -2.5 * swing, 6.0 * swing),
            "spine": (3.0 + 1.5 * bob, 2.0 * sway, -4.5 * swing),
            "chest": (2.5 + 1.0 * bob, 1.5 * sway, -4.0 * swing),
            "upper": (1.0, 0.5 * sway, -2.5 * swing),
        }
        clips_qb.run_legs(p, t, JOG_T, JOG_SPEED, lift=0.24, contact=0.14)
        clips_qb.eyes(p, 0.0, -2.0)
        _tucked_arms(p, math.cos(w - 0.25))
        keys.append((t, p, "linear"))
    return dict(
        action="CarrierJog",
        duration=JOG_T,
        loop=True,
        keys=keys,
        marks={"left foot lands": 0, "right foot lands": frames // 2},
    )


def carrier_sprint():
    """Full-body ball carrier sprint at sprint_speed_mps: deeper forward lean,
    driving stride, ball pinned high and tight, strong free-arm pump."""
    frames = int(round(SPRINT_T * FPS))
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        w = 2 * math.pi * t / SPRINT_T
        swing = math.sin(w)
        bob = math.cos(2 * w - 1.0)
        sway = math.sin(w - 0.6)
        p = {
            "hips": (0.024 * swing, 0.03, 0.870 - 0.048 * bob),
            "hips_rot": (17.0, -3.5 * swing, 8.5 * swing),
            "spine": (4.0 + 2.0 * bob, 2.5 * sway, -6.5 * swing),
            "chest": (3.0 + 1.5 * bob, 2.0 * sway, -5.0 * swing),
            "upper": (1.0, 0.5 * sway, -3.0 * swing),
        }
        clips_qb.run_legs(p, t, SPRINT_T, SPRINT_SPEED, lift=0.38, contact=0.10)
        clips_qb.eyes(p, 0.0, -2.0)
        _tucked_arms(p, math.cos(w - 0.25))
        keys.append((t, p, "linear"))
    return dict(
        action="CarrierSprint",
        duration=SPRINT_T,
        loop=True,
        keys=keys,
        marks={"left foot lands": 0, "right foot lands": frames // 2},
    )


def turn_in_place_left_90():
    """In-place left pivot step for turning while slower than RUN_START_FROM_MPS.
    Right foot holds the turf while the left opens out, then left plants while
    the right gathers back under the hips."""
    frames = int(round(TURN_T * FPS))
    keys = []
    l_rest_ball = (0.14, -0.02)
    l_open_ball = (0.24, -0.10)
    r_rest_ball = (-0.14, 0.02)
    r_gather_ball = (-0.14, 0.02)

    for f in range(frames + 1):
        t = f / FPS
        u = f / frames
        # Left foot lifts f1..f4, plants f4..f12; right foot stays planted f0..f5, gathers f5..f10.
        if f <= 4:
            s = 0.5 * (1.0 - math.cos(math.pi * f / 4.0))
            lx = l_rest_ball[0] + (l_open_ball[0] - l_rest_ball[0]) * s
            ly = l_rest_ball[1] + (l_open_ball[1] - l_rest_ball[1]) * s
            l_raise = 18.0 * math.sin(math.pi * f / 4.0)
            l_yaw = 22.0 * s
            l_lift_z = 0.06 * math.sin(math.pi * f / 4.0)
        else:
            s = 0.5 * (1.0 - math.cos(math.pi * (f - 4) / (frames - 4)))
            lx = l_open_ball[0] + (l_rest_ball[0] - l_open_ball[0]) * s
            ly = l_open_ball[1] + (l_rest_ball[1] - l_open_ball[1]) * s
            l_raise = 0.0
            l_yaw = 22.0 * (1.0 - s)
            l_lift_z = 0.0

        if f <= 5:
            rx, ry = r_rest_ball
            r_raise = 0.0
            r_yaw = -12.0 * (f / 5.0)
            r_lift_z = 0.0
        elif f <= 10:
            s = 0.5 * (1.0 - math.cos(math.pi * (f - 5) / 5.0))
            rx, ry = r_gather_ball
            r_raise = 20.0 * math.sin(math.pi * (f - 5) / 5.0)
            r_yaw = -12.0 * (1.0 - s)
            r_lift_z = 0.07 * math.sin(math.pi * (f - 5) / 5.0)
        else:
            rx, ry = r_rest_ball
            r_raise = 0.0
            r_yaw = 0.0
            r_lift_z = 0.0

        l_pos, l_rot = clips_qb.on_ball((lx, ly), l_yaw, l_raise)
        r_pos, r_rot = clips_qb.on_ball((rx, ry), r_yaw, r_raise)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + l_lift_z)
        r_pos = (r_pos[0], r_pos[1], r_pos[2] + r_lift_z)

        turn_pulse = math.sin(math.pi * u)
        p = {
            "hips": (0.02 * turn_pulse, 0.03, 0.89 - 0.025 * turn_pulse),
            "hips_rot": (7.0, -3.0 * turn_pulse, 14.0 * turn_pulse),
            "spine": (3.0, 1.5 * turn_pulse, 6.0 * turn_pulse),
            "chest": (2.0, 1.0 * turn_pulse, 6.0 * turn_pulse),
            "upper": (1.0, 0.0, 4.0 * turn_pulse),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.22, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.18, -1.0, 0.0),
        }
        clips_qb.eyes(p, 12.0 * turn_pulse, -2.0)
        clips_qb.hands(
            p,
            (-0.24, -0.22, 1.14),
            (-0.45, 0.9, -0.6),
            None,
            (0.24, -0.24, 1.16),
            (0.45, 0.9, -0.6),
        )
        p["r_fingers"] = 0.6
        p["l_fingers"] = 0.6
        keys.append((t, p, "linear"))

    return dict(
        action="TurnInPlaceLeft90",
        duration=TURN_T,
        loop=False,
        keys=keys,
        marks={"left step": 4, "right gather": 9},
    )


CLIPS = {
    "carrier_idle": carrier_idle,
    "carrier_jog": carrier_jog,
    "carrier_sprint": carrier_sprint,
    "turn_in_place_left_90": turn_in_place_left_90,
    "turn_in_place_right_90": lambda: keyrig.mirror_clip(
        turn_in_place_left_90(), "TurnInPlaceRight90"
    ),
}
