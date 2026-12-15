"""Ball carrier moves pack (issue #753, batch 8): truck shoulder, juke hop L/R,
head fake L/R, and trucked fall.

Same conventions as clips.py, clips_qb.py, and clips_carrier_run.py: forward -Y,
left +X, up +Z, 30 fps, in place (hips stay over the origin; the game moves the
capsule). Carrier clips keep the ball tucked in the right arm (left-handed
carriers are mirrored at runtime, #632).
"""
import math

import clips_batch1
import clips_carrier_run
import clips_qb
import foot_track
import tuning

MOVE_TUNING = "data/players/carrier_move_tuning.tres"
MOTION_TUNING = "data/players/carrier_motion_tuning.tres"
FPS = clips_qb.FPS

TRUCK_S = tuning.value(MOVE_TUNING, "truck_duration_s")
JUKE_HOP_S = tuning.value(MOTION_TUNING, "juke_hop_s")
HEAD_FAKE_S = tuning.value(MOTION_TUNING, "head_fake_s")
HEAD_FAKE_SHARE = tuning.value(MOTION_TUNING, "head_fake_share")
TRUCKED_FALL_S = 0.6


def _tuck_carrier_arms(p, free_pos, free_elbow, tuck_offset=(0.0, 0.0, 0.0)):
    """Right arm keeps the forearm ball tuck; left arm takes `free_pos`."""
    tuck = tuple(a + b for a, b in zip(clips_qb.TUCK_R, tuck_offset))
    clips_qb.hands(
        p,
        tuck,
        clips_carrier_run.CARRY_R_ELBOW,
        clips_qb.TUCK_R_AIM,
        free_pos,
        free_elbow,
    )
    p["r_fingers"] = clips_qb.TUCK_FINGERS
    p["l_fingers"] = 0.8


def _raise_key(plan):
    """Plans spell the heel raise raise_ (raise is a keyword); foot_track reads "raise"."""
    for contacts in plan.values():
        for c in contacts:
            c["raise"] = c.pop("raise_")


def truck_shoulder():
    """Carrier drops pads low and drives the left (lead) shoulder through
    contact while keeping the ball clamped tightly in the right forearm."""
    frames = max(1, int(round(TRUCK_S * FPS)))
    keys = []
    l_ball = (0.16, -0.18)
    r_ball = (-0.18, 0.22)
    for f in range(frames + 1):
        u = f / frames
        t = u * TRUCK_S
        # Peak pad-drop and shoulder drive around u = 0.45.
        drive = math.sin(math.pi * min(1.0, u / 0.85)) ** 1.1
        l_pos, l_rot = clips_qb.on_ball(l_ball, 8.0, 4.0 * drive)
        r_pos, r_rot = clips_qb.on_ball(r_ball, -10.0, 14.0 * drive)
        p = {
            "hips": (0.02 * drive, -0.04 * drive, 0.87 - 0.11 * drive),
            "hips_rot": (12.0 + 18.0 * drive, -4.0 * drive, -12.0 * drive),
            "spine": (4.0 + 6.0 * drive, 2.0 * drive, -5.0 * drive),
            "chest": (3.0 + 5.0 * drive, 2.0 * drive, -8.0 * drive),
            "upper": (2.0 + 3.0 * drive, 0.0, -5.0 * drive),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.24, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.24, -1.0, 0.0),
        }
        clips_qb.eyes(p, 0.0, 4.0 * drive)
        # Left forearm braces across the lead shoulder/chest; right clamps the ball.
        free_brace = (
            0.24 - 0.16 * drive,
            -0.22 - 0.14 * drive,
            1.14 + 0.06 * drive,
        )
        free_elbow = (0.55 + 0.35 * drive, 0.65 - 0.25 * drive, -0.55)
        _tuck_carrier_arms(p, free_brace, free_elbow, (0.02 * drive, -0.02 * drive, -0.02 * drive))
        keys.append((t, p, "linear"))
    return dict(
        action="TruckShoulder",
        duration=TRUCK_S,
        loop=False,
        keys=keys,
        marks={"drop pads": 3, "impact": 7, "recover": frames - 2},
    )


def _juke_hop(side):
    """side +1 = hop left (+X), -1 = hop right (-X). Ball stays tucked in the
    right forearm both ways. Vertical hop height comes from CarrierMotion's
    juke_hop_lift_m at runtime, so hips stay at athletic crouch height."""
    frames = max(1, int(round(JUKE_HOP_S * FPS)))
    keys = []
    # Feet (#762): the game slides the body sideways for juke_duration_s as this
    # plays, so both feet push off at once, stay up through the side-step and
    # land after it, sweeping back under the run. Hop height is the tuck here
    # plus the game's lift.
    body = foot_track.BodyPath(frames / FPS / JUKE_HOP_S, side)
    plan = {
        "l": [dict(land=-3, at=0, lift=1, ball=(0.14, -0.06), yaw=0.0, raise_=(0, 25)),
              dict(land=8, lift=14, ball=(0.14 + 0.03 * side, -0.14), yaw=4.0 * side, raise_=(0, 6),
                   swing_h=0.22)],
        "r": [dict(land=-3, at=0, lift=1, ball=(-0.14, 0.06), yaw=0.0, raise_=(0, 25)),
              dict(land=8, lift=14, ball=(-0.14 + 0.03 * side, -0.02), yaw=4.0 * side, raise_=(0, 6),
                   swing_h=0.22)],
    }
    _raise_key(plan)
    for f in range(frames + 1):
        u = f / frames
        t = f / FPS
        # Quick load (0..0.25), tucked hop (0.25..0.72), landing absorb (0.72..1.0).
        hop = math.sin(math.pi * max(0.0, min(1.0, (u - 0.15) / 0.65)))
        load = math.sin(math.pi * min(1.0, u / 0.35)) * (1.0 - hop)
        crouch = 0.05 * load + 0.03 * hop

        p = {
            "hips": (0.04 * side * hop, 0.03, 0.86 - crouch),
            "hips_rot": (12.0, -8.0 * side * hop, 12.0 * side * hop),
            "spine": (3.0, -3.0 * side * hop, 4.0 * side * hop),
            "chest": (3.0, -3.0 * side * hop, 5.0 * side * hop),
            "upper": (1.0, 0.0, 3.0 * side * hop),
            "l_knee": (0.22 + 0.06 * side * hop, -1.0, 0.2 * hop),
            "r_knee": (-0.22 + 0.06 * side * hop, -1.0, 0.2 * hop),
        }
        foot_track.track(p, t, plan, body)
        clips_qb.eyes(p, 8.0 * side * hop, -2.0)
        free_pos = (0.28 + 0.08 * side * hop, -0.22 - 0.06 * hop, 1.12 + 0.10 * hop)
        free_elbow = (0.55, 0.8, -0.45)
        _tuck_carrier_arms(p, free_pos, free_elbow)
        keys.append((t, p, "linear"))

    name = "JukeHopLeft" if side > 0 else "JukeHopRight"
    return dict(
        action=name,
        duration=JUKE_HOP_S,
        loop=False,
        keys=keys,
        marks={"push-off": 1, "tuck": frames // 2, "land": 8},
    )


def _head_fake(side):
    """side +1 = fake right (-X) then cut left (+X), -1 = fake left then cut right.
    Ball stays tucked in the right forearm both ways."""
    frames = max(1, int(round(HEAD_FAKE_S * FPS)))
    keys = []
    # Jab step foot is on the fake side (-side), plant foot is on the cut side (+side).
    jab_frames = max(2, int(round(HEAD_FAKE_SHARE * frames)))
    # Feet (#762): the game slides the body toward the cut side from the start,
    # so the jab foot lands out on the fake side and is pushed off as the body
    # leaves it; the cut foot bounds out to the cut side, then both run on.
    # x below is toward the cut side.
    body = foot_track.BodyPath(frames / FPS / HEAD_FAKE_S, side)
    jab, cut = ("r", "l") if side > 0 else ("l", "r")

    def cx(x, y):
        return (x * side, y)

    plan = {
        cut: [dict(land=-3, at=0, lift=1, ball=cx(0.12, -0.05), yaw=0.0, raise_=(0, 25)),
              dict(land=5, lift=7, ball=cx(0.36, -0.12), yaw=12.0 * side, raise_=(0, 18), swing_h=0.16),
              dict(land=11, lift=16, ball=cx(0.10, -0.26), yaw=0.0, raise_=(0, 10))],
        jab: [dict(land=-4, lift=-2, ball=cx(-0.10, 0.02), yaw=0.0, raise_=(0, 30)),
              dict(land=1, lift=3, ball=cx(-0.08, -0.20), yaw=-10.0 * side, raise_=(0, 28), swing_h=0.08),
              dict(land=10, lift=12, ball=cx(-0.12, -0.24), yaw=0.0, raise_=(0, 25)),
              dict(land=17, lift=20, ball=cx(-0.12, -0.22), yaw=0.0, raise_=(0, 0))],
    }
    _raise_key(plan)
    for f in range(frames + 1):
        u = f / frames
        t = f / FPS
        if f <= jab_frames:
            s = math.sin(math.pi * (f / jab_frames))
            sell = -side * s
            jab_lift = 0.07 * s
            cut_drive = 0.0
        else:
            s = math.sin(math.pi * ((f - jab_frames) / max(1, frames - jab_frames)))
            sell = 0.0
            jab_lift = 0.0
            cut_drive = side * s

        lean_x = sell + cut_drive
        p = {
            "hips": (0.05 * lean_x, 0.03, 0.86 - 0.05 * abs(lean_x)),
            "hips_rot": (12.0, -5.0 * lean_x, 10.0 * lean_x),
            "spine": (4.0, -3.0 * lean_x, 7.0 * lean_x),
            "chest": (3.0, -3.0 * lean_x, 9.0 * lean_x),
            "upper": (2.0, -2.0 * lean_x, 6.0 * lean_x),
            "l_knee": (0.20, -1.0, 0.0),
            "r_knee": (-0.20, -1.0, 0.0),
        }
        foot_track.track(p, t, plan, body)
        clips_qb.eyes(p, 18.0 * lean_x, -2.0)
        free_pos = (0.26 + 0.08 * lean_x, -0.24, 1.14)
        _tuck_carrier_arms(p, free_pos, (0.5, 0.85, -0.55))
        keys.append((t, p, "linear"))

    name = "HeadFakeLeft" if side > 0 else "HeadFakeRight"
    fake_f = int(round(HEAD_FAKE_SHARE * 0.65 * frames))
    cut_f = int(round((HEAD_FAKE_SHARE + 0.35 * (1.0 - HEAD_FAKE_SHARE)) * frames))
    return dict(
        action=name,
        duration=HEAD_FAKE_S,
        loop=False,
        keys=keys,
        marks={"fake sell": fake_f, "snap cut": cut_f, "exit": frames},
    )


def trucked_fall():
    """Defender knocked flat onto his back by a truck, ending on the exact
    clips_batch1.down_pose() so get_up starts seamlessly."""
    start = clips_batch1.athletic()

    impact = {
        "hips": (0.0, 0.08, 0.78),
        "hips_rot": (-6.0, 6.0, 0.0),
        "spine": (-10.0, 0.0, 0.0),
        "chest": (-14.0, 0.0, 0.0),
        "upper": (-8.0, 0.0, 0.0),
        "neck": (14.0, 0.0, 0.0),
        "head": (10.0, 0.0, 0.0),
        "l_foot": (0.20, -0.14, clips_batch1.ANKLE),
        "r_foot": (-0.20, 0.12, clips_batch1.ANKLE),
        "l_knee": (0.25, -1.0, 0.0),
        "r_knee": (-0.25, -1.0, 0.0),
    }
    clips_batch1.carry(impact, (0.38, -0.18, 1.06), (0.8, 0.3, -0.4))

    airborne = {
        "hips": (0.0, 0.14, 0.56),
        "hips_rot": (-34.0, 14.0, 0.0),
        "spine": (6.0, 0.0, 0.0),
        "chest": (8.0, 0.0, 0.0),
        "upper": (6.0, 0.0, 0.0),
        "neck": (16.0, 0.0, 0.0),
        "head": (12.0, 0.0, 0.0),
        "l_foot": (0.24, -0.34, 0.22),
        "r_foot": (-0.18, -0.12, 0.16),
        "l_foot_rot": (22.0, 10.0),
        "r_foot_rot": (16.0, -6.0),
        "l_knee": (0.4, -0.6, 0.6),
        "r_knee": (-0.25, -0.7, 0.5),
    }
    clips_batch1.carry(airborne, (0.46, 0.02, 0.72), (0.8, 0.4, 0.1))

    seat = {
        "hips": (0.0, 0.16, 0.22),
        "hips_rot": (-56.0, 18.0, 0.0),
        "spine": (10.0, 0.0, 0.0),
        "chest": (12.0, 0.0, 0.0),
        "upper": (8.0, 0.0, 0.0),
        "neck": (18.0, 0.0, 0.0),
        "head": (14.0, 0.0, 0.0),
        "l_foot": (0.23, -0.50, 0.20),
        "r_foot": (-0.17, -0.32, 0.13),
        "l_foot_rot": (20.0, 14.0),
        "r_foot_rot": (12.0, -8.0),
        "l_knee": (0.45, -0.3, 1.0),
        "r_knee": (-0.2, -0.4, 1.0),
        "l_hand": (0.46, 0.28, 0.22),
        "l_elbow": (0.6, 0.4, 0.1),
        "l_fingers": 0.2,
    }
    seat["r_hand"] = clips_batch1.body(seat, (0.02, -0.22, 1.14))
    seat["r_elbow"] = (-1.0, 0.0, -0.2)
    seat["r_fingers"] = 2.0

    flat = clips_batch1.down_pose()
    bounce = dict(
        clips_batch1.down_pose(),
        hips=(0.0, 0.11, 0.21),
        neck=(24.0, 0.0, 0.0),
        head=(20.0, 0.0, 0.0),
        l_foot=(0.23, -0.52, 0.26),
        r_foot=(-0.16, -0.36, 0.20),
        l_hand=(0.54, 0.26, 0.22),
    )
    end = clips_batch1.down_pose()

    keys = [
        (0.0, start, "smooth"),
        (3 / FPS, impact, "out"),
        (7 / FPS, airborne, "linear"),
        (10 / FPS, seat, "in"),
        (13 / FPS, flat, "in"),
        (15 / FPS, bounce, "out"),
        (TRUCKED_FALL_S, end, "smooth"),
    ]
    return dict(
        action="TruckedFall",
        duration=TRUCKED_FALL_S,
        loop=False,
        keys=keys,
        fix=dict(soften=30.0, plant=True),
        marks={"impact": 3, "airborne": 7, "back hits": 13, "settled": 18},
    )


CLIPS = {
    "truck_shoulder": truck_shoulder,
    "juke_hop_left": lambda: _juke_hop(1),
    "juke_hop_right": lambda: _juke_hop(-1),
    "head_fake_left": lambda: _head_fake(1),
    "head_fake_right": lambda: _head_fake(-1),
    "trucked_fall": trucked_fall,
}
