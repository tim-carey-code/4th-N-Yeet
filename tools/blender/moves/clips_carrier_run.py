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

# Tucked right elbow closer to the ribs than clips_qb.TUCK_R_ELBOW so it does not flare out.
CARRY_R_ELBOW = (-0.38, 0.85, -0.75)

# Shared staggered ready stance for carrier_idle and the start/end of turn_in_place.
IDLE_L_BALL = (0.14, -0.10)
IDLE_L_YAW = 8.0
IDLE_R_BALL = (-0.15, 0.12)
IDLE_R_YAW = -10.0
IDLE_GUARD_L = (0.24, -0.24, 1.14)
IDLE_GUARD_L_ELBOW = (0.45, 0.9, -0.6)


# Free (left) arm swing for the carrier jog and sprint (Tim's playtest, 2026-12-15:
# the old pump, clips_qb.PUMP_*, reached almost straight out in front at chest
# height and hung by the side at the back, so the off arm punched forward).
# A runner's arm swings from the shoulder with the elbow held near 90 degrees:
# the hand comes up in front of the chest close to the body, and goes back past
# the hip with the elbow pointing up behind. Wrists in the upper chest's rest
# frame (shoulder at about (0.185, 0.056, 1.447), arm 0.50 m long).
# (back of the swing, front of the swing, elbow at the back, elbow at the front)
JOG_FREE_ARM = ((0.22, 0.15, 1.09), (0.16, -0.12, 1.27), (0.30, 1.0, 0.25), (0.40, 0.45, -1.0))
SPRINT_FREE_ARM = ((0.22, 0.21, 1.07), (0.14, -0.17, 1.32), (0.25, 1.0, 0.35), (0.35, 0.40, -1.0))
# The hand dips this much as it passes the hip in mid swing (an arc, not a line).
FREE_ARM_SAG = 0.05


def free_arm(swing_cos, arm):
    """Free hand and elbow direction for swing_cos (+1 back of the swing, -1 front)."""
    back, front, el_back, el_front = arm
    u = 0.5 * (1.0 + swing_cos)  # 1 at the back, 0 at the front
    hand = tuple(f + (b - f) * u for b, f in zip(back, front))
    hand = (hand[0], hand[1], hand[2] - FREE_ARM_SAG * (1.0 - swing_cos * swing_cos))
    elbow = tuple(f + (b - f) * u for b, f in zip(el_back, el_front))
    return hand, elbow


def _tucked_arms(p, swing_cos, arm):
    """Right arm keeps the ball tucked along the forearm; left arm swings."""
    pump, pump_elbow = free_arm(swing_cos, arm)
    tuck = (
        clips_qb.TUCK_R[0],
        clips_qb.TUCK_R[1] - 0.02 * swing_cos,
        clips_qb.TUCK_R[2] - 0.015 * abs(swing_cos),
    )
    clips_qb.hands(
        p,
        tuck,
        CARRY_R_ELBOW,
        clips_qb.TUCK_R_AIM,
        pump,
        pump_elbow,
    )
    p["r_fingers"] = clips_qb.TUCK_FINGERS
    p["l_fingers"] = 1.0


def _carrier_run_legs(p, t, period, speed, lift, contact):
    """In-place carrier stride with natural lower ankle lift and trailing swing toe angle."""
    g = (0.0, speed)
    lf = clips_qb.stride_foot(
        t, period, 0.0, contact, g, (0.10, 0.02), 4, (0, 5, 30), lift,
        (0.02, 0.0), -16.0, carry_v=0.35,
    )
    rf = clips_qb.stride_foot(
        t, period, period / 2.0, contact, g, (-0.10, 0.02), -4, (0, 5, 30), lift,
        (-0.02, 0.0), -16.0, carry_v=0.35,
    )
    clips_qb.put_foot(p, "l", lf, (0.1, -1, 0.0) if lf["down"] else (0.1, -1, 0.35))
    clips_qb.put_foot(p, "r", rf, (-0.1, -1, 0.0) if rf["down"] else (-0.1, -1, 0.35))


def carrier_idle():
    """Athletic ready stance with the ball tucked in the right arm, staggered
    planted feet, and a slow breathing cycle."""
    frames = int(round(IDLE_S * FPS))
    keys = []
    l_pos, l_rot = clips_qb.on_ball(IDLE_L_BALL, IDLE_L_YAW, 0.0)
    r_pos, r_rot = clips_qb.on_ball(IDLE_R_BALL, IDLE_R_YAW, 0.0)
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
        guard_l = (IDLE_GUARD_L[0], IDLE_GUARD_L[1], IDLE_GUARD_L[2] - 0.01 * b)
        clips_qb.hands(
            p,
            tuck,
            CARRY_R_ELBOW,
            clips_qb.TUCK_R_AIM,
            guard_l,
            IDLE_GUARD_L_ELBOW,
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
            "hips": (0.018 * swing, 0.03, 0.885 - 0.030 * bob),
            "hips_rot": (10.0, -2.5 * swing, 6.0 * swing),
            "spine": (3.0 + 1.5 * bob, 2.0 * sway, -4.5 * swing),
            "chest": (2.5 + 1.0 * bob, 1.5 * sway, -4.0 * swing),
            "upper": (1.0, 0.5 * sway, -2.5 * swing),
        }
        _carrier_run_legs(p, t, JOG_T, JOG_SPEED, lift=0.16, contact=0.15)
        clips_qb.eyes(p, 0.0, -2.0)
        _tucked_arms(p, math.cos(w - 0.25), JOG_FREE_ARM)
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
            "hips": (0.024 * swing, 0.03, 0.870 - 0.044 * bob),
            "hips_rot": (17.0, -3.5 * swing, 8.5 * swing),
            "spine": (4.0 + 2.0 * bob, 2.5 * sway, -6.5 * swing),
            "chest": (3.0 + 1.5 * bob, 2.0 * sway, -5.0 * swing),
            "upper": (1.0, 0.5 * sway, -3.0 * swing),
        }
        _carrier_run_legs(p, t, SPRINT_T, SPRINT_SPEED, lift=0.24, contact=0.11)
        clips_qb.eyes(p, 0.0, -2.0)
        _tucked_arms(p, math.cos(w - 0.25), SPRINT_FREE_ARM)
        keys.append((t, p, "linear"))
    return dict(
        action="CarrierSprint",
        duration=SPRINT_T,
        loop=True,
        keys=keys,
        marks={"left foot lands": 0, "right foot lands": frames // 2},
    )


def turn_in_place_left_90():
    """In-place left pivot step starting and ending on carrier_idle's staggered
    stance with the ball tucked in the right forearm. Whenever a foot is planted,
    its ball stays strictly fixed on the turf (zero slide)."""
    frames = int(round(TURN_T * FPS))
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        u = f / frames
        # f0..f5: right foot stays fixed at IDLE_R_BALL while left steps in the air and lands back at IDLE_L_BALL.
        # f5..f11: left foot stays fixed at IDLE_L_BALL while right gathers in the air and lands back at IDLE_R_BALL.
        # f11..f12: both feet fixed at IDLE_L_BALL / IDLE_R_BALL.
        if f <= 5:
            s = f / 5.0
            arc = math.sin(math.pi * s)
            lx = IDLE_L_BALL[0] + 0.08 * arc
            ly = IDLE_L_BALL[1] - 0.04 * arc
            l_raise = 14.0 * arc
            l_yaw = IDLE_L_YAW + 18.0 * (0.5 * (1.0 - math.cos(math.pi * s)))
            l_lift_z = 0.07 * arc

            rx, ry = IDLE_R_BALL
            r_raise = 0.0
            r_yaw = IDLE_R_YAW - 8.0 * (0.5 * (1.0 - math.cos(math.pi * s)))
            r_lift_z = 0.0
        elif f <= 11:
            s = (f - 5) / 6.0
            arc = math.sin(math.pi * s)
            lx, ly = IDLE_L_BALL
            l_raise = 0.0
            l_yaw = IDLE_L_YAW + 18.0 * (1.0 - 0.5 * (1.0 - math.cos(math.pi * s)))
            l_lift_z = 0.0

            rx = IDLE_R_BALL[0] - 0.05 * arc
            ry = IDLE_R_BALL[1] - 0.03 * arc
            r_raise = 16.0 * arc
            r_yaw = IDLE_R_YAW - 8.0 * (1.0 - 0.5 * (1.0 - math.cos(math.pi * s)))
            r_lift_z = 0.07 * arc
        else:
            lx, ly = IDLE_L_BALL
            l_raise = 0.0
            l_yaw = IDLE_L_YAW
            l_lift_z = 0.0
            rx, ry = IDLE_R_BALL
            r_raise = 0.0
            r_yaw = IDLE_R_YAW
            r_lift_z = 0.0

        l_pos, l_rot = clips_qb.on_ball((lx, ly), l_yaw, l_raise)
        r_pos, r_rot = clips_qb.on_ball((rx, ry), r_yaw, r_raise)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + l_lift_z)
        r_pos = (r_pos[0], r_pos[1], r_pos[2] + r_lift_z)

        turn_pulse = math.sin(math.pi * u)
        p = {
            "hips": (0.015 * turn_pulse, 0.03, 0.885 - 0.020 * turn_pulse),
            "hips_rot": (7.0, -2.5 * turn_pulse, -8.0 + 18.0 * turn_pulse),
            "spine": (3.0, 1.0 * turn_pulse, 3.0 + 5.0 * turn_pulse),
            "chest": (2.0, 0.8 * turn_pulse, 3.0 + 5.0 * turn_pulse),
            "upper": (1.0, 0.0, 2.0 + 3.0 * turn_pulse),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.18 + 0.04 * turn_pulse, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.18, -1.0, 0.0),
        }
        clips_qb.eyes(p, 10.0 * turn_pulse, -2.0)
        tuck = (clips_qb.TUCK_R[0], clips_qb.TUCK_R[1], clips_qb.TUCK_R[2] - 0.01 * turn_pulse)
        guard_l = (
            IDLE_GUARD_L[0],
            IDLE_GUARD_L[1] - 0.02 * turn_pulse,
            IDLE_GUARD_L[2] - 0.01 * turn_pulse,
        )
        clips_qb.hands(
            p,
            tuck,
            CARRY_R_ELBOW,
            clips_qb.TUCK_R_AIM,
            guard_l,
            IDLE_GUARD_L_ELBOW,
        )
        p["r_fingers"] = clips_qb.TUCK_FINGERS
        p["l_fingers"] = 0.6
        keys.append((t, p, "linear"))

    return dict(
        action="TurnInPlaceLeft90",
        duration=TURN_T,
        loop=False,
        keys=keys,
        marks={"left step": 3, "left plant": 5, "right gather": 8},
    )


def turn_in_place_right_90():
    """In-place right pivot step starting and ending on carrier_idle's staggered
    stance while keeping the ball tucked in the right forearm (no arm mirror).
    Whenever a foot is planted, its ball stays strictly fixed on the turf."""
    frames = int(round(TURN_T * FPS))
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        u = f / frames
        # f0..f5: left foot stays fixed at IDLE_L_BALL while right steps in the air and lands back at IDLE_R_BALL.
        # f5..f11: right foot stays fixed at IDLE_R_BALL while left gathers in the air and lands back at IDLE_L_BALL.
        # f11..f12: both feet fixed at IDLE_L_BALL / IDLE_R_BALL.
        if f <= 5:
            s = f / 5.0
            arc = math.sin(math.pi * s)
            lx, ly = IDLE_L_BALL
            l_raise = 0.0
            l_yaw = IDLE_L_YAW + 8.0 * (0.5 * (1.0 - math.cos(math.pi * s)))
            l_lift_z = 0.0

            rx = IDLE_R_BALL[0] - 0.08 * arc
            ry = IDLE_R_BALL[1] - 0.04 * arc
            r_raise = 14.0 * arc
            r_yaw = IDLE_R_YAW - 18.0 * (0.5 * (1.0 - math.cos(math.pi * s)))
            r_lift_z = 0.07 * arc
        elif f <= 11:
            s = (f - 5) / 6.0
            arc = math.sin(math.pi * s)
            lx = IDLE_L_BALL[0] + 0.05 * arc
            ly = IDLE_L_BALL[1] - 0.03 * arc
            l_raise = 16.0 * arc
            l_yaw = IDLE_L_YAW + 8.0 * (1.0 - 0.5 * (1.0 - math.cos(math.pi * s)))
            l_lift_z = 0.07 * arc

            rx, ry = IDLE_R_BALL
            r_raise = 0.0
            r_yaw = IDLE_R_YAW - 18.0 * (1.0 - 0.5 * (1.0 - math.cos(math.pi * s)))
            r_lift_z = 0.0
        else:
            lx, ly = IDLE_L_BALL
            l_raise = 0.0
            l_yaw = IDLE_L_YAW
            l_lift_z = 0.0
            rx, ry = IDLE_R_BALL
            r_raise = 0.0
            r_yaw = IDLE_R_YAW
            r_lift_z = 0.0

        l_pos, l_rot = clips_qb.on_ball((lx, ly), l_yaw, l_raise)
        r_pos, r_rot = clips_qb.on_ball((rx, ry), r_yaw, r_raise)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + l_lift_z)
        r_pos = (r_pos[0], r_pos[1], r_pos[2] + r_lift_z)

        turn_pulse = math.sin(math.pi * u)
        p = {
            "hips": (-0.015 * turn_pulse, 0.03, 0.885 - 0.020 * turn_pulse),
            "hips_rot": (7.0, 2.5 * turn_pulse, -8.0 - 18.0 * turn_pulse),
            "spine": (3.0, -1.0 * turn_pulse, 3.0 - 5.0 * turn_pulse),
            "chest": (2.0, -0.8 * turn_pulse, 3.0 - 5.0 * turn_pulse),
            "upper": (1.0, 0.0, 2.0 - 3.0 * turn_pulse),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.18, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.18 - 0.04 * turn_pulse, -1.0, 0.0),
        }
        clips_qb.eyes(p, -10.0 * turn_pulse, -2.0)
        tuck = (clips_qb.TUCK_R[0], clips_qb.TUCK_R[1], clips_qb.TUCK_R[2] - 0.01 * turn_pulse)
        guard_l = (
            IDLE_GUARD_L[0],
            IDLE_GUARD_L[1] - 0.02 * turn_pulse,
            IDLE_GUARD_L[2] - 0.01 * turn_pulse,
        )
        clips_qb.hands(
            p,
            tuck,
            CARRY_R_ELBOW,
            clips_qb.TUCK_R_AIM,
            guard_l,
            IDLE_GUARD_L_ELBOW,
        )
        p["r_fingers"] = clips_qb.TUCK_FINGERS
        p["l_fingers"] = 0.6
        keys.append((t, p, "linear"))

    return dict(
        action="TurnInPlaceRight90",
        duration=TURN_T,
        loop=False,
        keys=keys,
        marks={"right step": 3, "right plant": 5, "left gather": 8},
    )


CLIPS = {
    "carrier_idle": carrier_idle,
    "carrier_jog": carrier_jog,
    "carrier_sprint": carrier_sprint,
    "turn_in_place_left_90": turn_in_place_left_90,
    "turn_in_place_right_90": turn_in_place_right_90,
}
