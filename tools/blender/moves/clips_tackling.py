"""Tackling pack (issue #754, batch 9): wrap and big-hit lunges, standing whiff
stumble, paired wrap-from-behind takedown, and pump-fake bite.

Same conventions as clips.py, clips_qb.py, and clips_tackles.py: forward -Y,
left +X, up +Z, 30 fps, in place (hips stay over the origin; the game moves
the capsule). Every lifted/planted foot uses clips_qb.on_ball() + vertical lift
on pos[2] so ankles never pop on lift-off or landing.
"""
import math

import clips_carrier_run
import clips_qb
import clips_tackles
import tuning

VISUAL_TUNING = "data/players/player_visual_tuning.tres"
DEFENSE_TUNING = "data/difficulty/defense_ai_default.tres"
TACKLE_TUNING = "data/players/tackle_motion_tuning.tres"
FPS = clips_qb.FPS

LUNGE_S = tuning.value(VISUAL_TUNING, "tackle_lunge_s")
WHIFF_S = tuning.value(DEFENSE_TUNING, "missed_tackle_recover_s")
BITE_S = tuning.value(DEFENSE_TUNING, "pump_fake_bite_s")
WRAP_S = tuning.value(TACKLE_TUNING, "wrap_clip_s")


def _tuck_carrier_arms(p, free_pos, free_elbow, fingers=0.8):
    clips_qb.hands(
        p,
        clips_qb.TUCK_R,
        clips_carrier_run.CARRY_R_ELBOW,
        clips_qb.TUCK_R_AIM,
        free_pos,
        free_elbow,
    )
    p["r_fingers"] = clips_qb.TUCK_FINGERS
    p["l_fingers"] = fingers


def tackle_lunge_wrap():
    """Wrap lunge: defender gathers low and drives forward with arms opening
    wide to wrap, ending in the ready wrap-entry pose."""
    frames = max(1, int(round(LUNGE_S * FPS)))
    keys = []
    l_ball = (0.17, -0.14)
    r_ball = (-0.17, 0.14)
    for f in range(frames + 1):
        u = f / frames
        t = u * LUNGE_S
        gather = math.sin(math.pi * min(1.0, u / 0.7))
        reach = math.sin(math.pi * 0.5 * u)
        l_pos, l_rot = clips_qb.on_ball(l_ball, 8.0 * (1.0 - u) + 5.0 * u, 6.0 * gather)
        r_pos, r_rot = clips_qb.on_ball(r_ball, -8.0 * (1.0 - u) - 5.0 * u, 16.0 * reach)
        p = {
            "hips": (0.0, 0.04 - 0.06 * reach, 0.87 - 0.08 * gather),
            "hips_rot": (12.0 + 14.0 * gather, 0.0, 0.0),
            "spine": (4.0 + 6.0 * reach, 0.0, 0.0),
            "chest": (4.0 + 6.0 * reach, 0.0, 0.0),
            "upper": (2.0 + 4.0 * reach, 0.0, 0.0),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.20, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.20, -1.0, 0.0),
        }
        clips_qb.eyes(p, 0.0, 2.0)
        clips_tackles.arms(
            p,
            left=(0.28 + 0.18 * reach, -0.16 - 0.18 * reach, 1.02 - 0.06 * gather),
            l_elbow=(0.8, 0.5, -0.4),
            right=(-0.28 - 0.18 * reach, -0.16 - 0.18 * reach, 1.02 - 0.06 * gather),
            r_elbow=(-0.8, 0.5, -0.4),
            fingers=0.4,
        )
        keys.append((t, p, "linear"))
    return dict(
        action="TackleLungeWrap",
        duration=LUNGE_S,
        loop=False,
        keys=keys,
        marks={"gather": 3, "reach": frames},
    )


def tackle_lunge_big_hit():
    """Big-hit lunge: defender coils low and drives forward, ending on the exact
    tackle_big_hit_defender frame-0 pose."""
    end = {
        "hips": (0.0, 0.06, 0.87),
        "hips_rot": (18.0, 0.0, 0.0),
        "chest": (4.0, 0.0, 0.0),
        "head": (-16.0, 0.0, 0.0),
        "l_foot": (0.13, -0.16, clips_tackles.ANKLE),
        "r_foot": (-0.13, 0.32, 0.24),
        "r_foot_rot": (-35.0, 0.0),
        "l_knee": (0.1, -1.0, 0.0),
        "r_knee": (-0.1, -1.0, 0.0),
    }
    clips_tackles.arms(
        end,
        left=(0.30, 0.16, 0.98),
        l_elbow=(0.6, 1.0, -0.4),
        right=(-0.32, -0.02, 1.02),
        r_elbow=(-0.8, 0.8, -0.4),
        fingers=1.2,
    )

    coil = {
        "hips": (0.0, 0.04, 0.78),
        "hips_rot": (24.0, 0.0, -6.0),
        "chest": (8.0, 0.0, -4.0),
        "head": (-22.0, 0.0, 4.0),
        "l_foot": (0.16, -0.12, clips_tackles.ANKLE),
        "r_foot": (-0.15, 0.22, 0.22),
        "r_foot_rot": (-22.0, 0.0),
        "l_knee": (0.18, -1.0, 0.0),
        "r_knee": (-0.18, -1.0, 0.0),
    }
    clips_tackles.arms(
        coil,
        left=(0.34, 0.18, 0.92),
        l_elbow=(0.6, 1.0, -0.4),
        right=(-0.34, 0.10, 0.94),
        r_elbow=(-0.8, 0.8, -0.4),
        fingers=0.8,
    )

    start = {
        "hips": (0.0, 0.03, 0.88),
        "hips_rot": (12.0, 0.0, 0.0),
        "chest": (3.0, 0.0, 0.0),
        "head": (-12.0, 0.0, 0.0),
        "l_foot": (0.15, -0.08, clips_tackles.ANKLE),
        "r_foot": (-0.15, 0.10, clips_tackles.ANKLE),
        "l_knee": (0.15, -1.0, 0.0),
        "r_knee": (-0.15, -1.0, 0.0),
    }
    clips_tackles.arms(
        start,
        left=(0.28, 0.06, 0.98),
        l_elbow=(0.6, 1.0, -0.4),
        right=(-0.28, 0.06, 0.98),
        r_elbow=(-0.8, 0.8, -0.4),
        fingers=0.8,
    )

    keys = [
        (0.0, start, "smooth"),
        (LUNGE_S * 0.45, coil, "smooth"),
        (LUNGE_S, end, "smooth"),
    ]
    return dict(
        action="TackleLungeBigHit",
        duration=LUNGE_S,
        loop=False,
        keys=keys,
        marks={"coil": 4, "hit entry": int(round(LUNGE_S * FPS))},
    )


def tackle_whiff_stumble():
    """Standing whiff stumble: defender over-extends forward past a missed
    lunge, catches his balance with a recovery step, and returns to ready."""
    frames = max(1, int(round(WHIFF_S * FPS)))
    keys = []
    l_base = (0.16, -0.06)
    r_base = (-0.16, 0.08)
    for f in range(frames + 1):
        u = f / frames
        t = u * WHIFF_S
        pitch = math.sin(math.pi * min(1.0, u / 0.85))
        step = math.sin(math.pi * max(0.0, min(1.0, (u - 0.15) / 0.65)))
        l_ball = (l_base[0] + 0.04 * step, l_base[1] - 0.14 * step)
        l_pos, l_rot = clips_qb.on_ball(l_ball, 8.0, 12.0 * step)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + 0.08 * step)
        r_pos, r_rot = clips_qb.on_ball(r_base, -8.0, 14.0 * pitch)
        p = {
            "hips": (0.03 * pitch, -0.04 * pitch, 0.86 - 0.10 * pitch),
            "hips_rot": (12.0 + 22.0 * pitch, -4.0 * pitch, 6.0 * pitch),
            "spine": (4.0 + 10.0 * pitch, 0.0, -4.0 * pitch),
            "chest": (3.0 + 8.0 * pitch, 0.0, -4.0 * pitch),
            "upper": (2.0 + 4.0 * pitch, 0.0, 0.0),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.22, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.22, -1.0, 0.0),
        }
        clips_qb.eyes(p, 0.0, 4.0 * pitch)
        clips_tackles.arms(
            p,
            left=(0.30 + 0.14 * pitch, -0.22 - 0.14 * pitch, 0.96 - 0.14 * pitch),
            l_elbow=(0.9, 0.3, -0.4),
            right=(-0.30 - 0.14 * pitch, -0.22 - 0.14 * pitch, 0.96 - 0.14 * pitch),
            r_elbow=(-0.9, 0.3, -0.4),
            fingers=0.3,
        )
        keys.append((t, p, "linear"))
    return dict(
        action="TackleWhiffStumble",
        duration=WHIFF_S,
        loop=False,
        keys=keys,
        marks={"overextend": 4, "catch step": 8, "recover": frames},
    )


def pump_fake_bite():
    """Defender bites on a pump fake: sharp lunge/head-snap toward the fake,
    then snaps back into ready coverage stance."""
    frames = max(1, int(round(BITE_S * FPS)))
    keys = []
    l_base = (0.16, -0.06)
    r_base = (-0.16, 0.08)
    for f in range(frames + 1):
        u = f / frames
        t = u * BITE_S
        bite = math.sin(math.pi * min(1.0, u / 0.75)) ** 1.2
        step = math.sin(math.pi * max(0.0, min(1.0, (u - 0.08) / 0.55)))
        l_ball = (l_base[0] + 0.08 * step, l_base[1] - 0.10 * step)
        l_pos, l_rot = clips_qb.on_ball(l_ball, 12.0 * bite, 10.0 * step)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + 0.06 * step)
        r_pos, r_rot = clips_qb.on_ball(r_base, -8.0, 8.0 * bite)
        p = {
            "hips": (0.04 * bite, -0.03 * bite, 0.87 - 0.07 * bite),
            "hips_rot": (10.0 + 10.0 * bite, -3.0 * bite, 12.0 * bite),
            "spine": (3.0 + 4.0 * bite, 0.0, 6.0 * bite),
            "chest": (2.0 + 4.0 * bite, 0.0, 8.0 * bite),
            "upper": (1.0 + 3.0 * bite, 0.0, 6.0 * bite),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.20, -1.0, 0.0),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.20, -1.0, 0.0),
        }
        clips_qb.eyes(p, 18.0 * bite, -4.0)
        clips_tackles.arms(
            p,
            left=(0.28 + 0.12 * bite, -0.22 - 0.10 * bite, 1.06 + 0.12 * bite),
            l_elbow=(0.7, 0.6, -0.4),
            right=(-0.28 - 0.08 * bite, -0.22 - 0.10 * bite, 1.06 + 0.08 * bite),
            r_elbow=(-0.7, 0.6, -0.4),
            fingers=0.5,
        )
        keys.append((t, p, "linear"))
    return dict(
        action="PumpFakeBite",
        duration=BITE_S,
        loop=False,
        keys=keys,
        marks={"bite": 5, "realize": 9, "recover": frames},
    )


def tackle_wrap_behind_defender():
    """Wrap from behind (defender): lunges from behind, wraps arms around the
    carrier's waist, and rides him forward/down onto the turf."""
    frames = max(1, int(round(WRAP_S * FPS)))
    keys = []
    l_ball = (0.16, -0.10)
    r_ball = (-0.16, 0.10)
    for f in range(frames + 1):
        u = f / frames
        t = u * WRAP_S
        # 0..0.30 lunge & clasp, 0.30..0.80 drive forward/down, 0.80..1.0 settle prone.
        clasp = min(1.0, u / 0.30)
        down = max(0.0, min(1.0, (u - 0.25) / 0.55))
        smooth_down = down * down * (3.0 - 2.0 * down)
        hips_z = 0.86 - 0.56 * smooth_down
        hips_y = 0.03 - 0.14 * smooth_down
        pitch = 16.0 + 58.0 * smooth_down

        l_y = l_ball[1] + 0.22 * smooth_down
        r_y = r_ball[1] + 0.22 * smooth_down
        l_pos, l_rot = clips_qb.on_ball((l_ball[0], l_y), 6.0, 20.0 * smooth_down)
        r_pos, r_rot = clips_qb.on_ball((r_ball[0], r_y), -6.0, 20.0 * smooth_down)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + 0.08 * smooth_down)
        r_pos = (r_pos[0], r_pos[1], r_pos[2] + 0.08 * smooth_down)

        p = {
            "hips": (0.0, hips_y, hips_z),
            "hips_rot": (pitch, 0.0, 0.0),
            "spine": (6.0 * (1.0 - smooth_down), 0.0, 0.0),
            "chest": (6.0 * (1.0 - smooth_down), 0.0, 0.0),
            "upper": (4.0 * (1.0 - smooth_down), 0.0, 0.0),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.18, -1.0, -0.4 * smooth_down),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.18, -1.0, -0.4 * smooth_down),
        }
        clips_qb.eyes(p, 0.0, -10.0 * (1.0 - smooth_down))
        arm_spread = 0.34 - 0.14 * clasp
        clips_tackles.arms(
            p,
            left=(arm_spread, -0.26 - 0.10 * clasp, 1.00 - 0.08 * clasp),
            l_elbow=(0.8, 0.4, -0.3),
            right=(-arm_spread, -0.26 - 0.10 * clasp, 1.00 - 0.08 * clasp),
            r_elbow=(-0.8, 0.4, -0.3),
            fingers=1.0,
        )
        keys.append((t, p, "linear"))
    return dict(
        action="TackleWrapBehindDefender",
        duration=WRAP_S,
        loop=False,
        keys=keys,
        marks={"clasp": 9, "drive": 18, "down": frames},
    )


def tackle_wrap_behind_carrier():
    """Wrap from behind (carrier): grabbed around the waist from behind, keeps
    ball tucked in the right forearm, stumbles and falls forward onto the turf."""
    frames = max(1, int(round(WRAP_S * FPS)))
    keys = []
    l_ball = (0.15, -0.08)
    r_ball = (-0.15, 0.08)
    for f in range(frames + 1):
        u = f / frames
        t = u * WRAP_S
        jolt = math.sin(math.pi * min(1.0, u / 0.35))
        down = max(0.0, min(1.0, (u - 0.25) / 0.55))
        smooth_down = down * down * (3.0 - 2.0 * down)
        hips_z = 0.87 - 0.60 * smooth_down
        hips_y = 0.03 - 0.12 * smooth_down
        pitch = 10.0 - 12.0 * jolt + 66.0 * smooth_down

        l_y = l_ball[1] + 0.22 * smooth_down
        r_y = r_ball[1] + 0.22 * smooth_down
        l_pos, l_rot = clips_qb.on_ball((l_ball[0], l_y), 6.0, 18.0 * smooth_down)
        r_pos, r_rot = clips_qb.on_ball((r_ball[0], r_y), -6.0, 18.0 * smooth_down)
        l_pos = (l_pos[0], l_pos[1], l_pos[2] + 0.07 * smooth_down)
        r_pos = (r_pos[0], r_pos[1], r_pos[2] + 0.07 * smooth_down)

        p = {
            "hips": (0.0, hips_y, hips_z),
            "hips_rot": (pitch, 0.0, 0.0),
            "spine": (4.0, 0.0, 0.0),
            "chest": (4.0, 0.0, 0.0),
            "upper": (2.0, 0.0, 0.0),
            "l_foot": l_pos,
            "l_foot_rot": l_rot,
            "l_knee": (0.18, -1.0, -0.4 * smooth_down),
            "r_foot": r_pos,
            "r_foot_rot": r_rot,
            "r_knee": (-0.18, -1.0, -0.4 * smooth_down),
        }
        clips_qb.eyes(p, 0.0, -6.0)
        free_brace = (0.30 + 0.06 * smooth_down, -0.24 - 0.14 * smooth_down, 1.12 - 0.08 * smooth_down)
        _tuck_carrier_arms(p, free_brace, (0.6, 0.7, -0.4))
        keys.append((t, p, "linear"))
    return dict(
        action="TackleWrapBehindCarrier",
        duration=WRAP_S,
        loop=False,
        keys=keys,
        marks={"grabbed": 6, "stumble": 16, "down": frames},
    )


CLIPS = {
    "tackle_lunge_wrap": tackle_lunge_wrap,
    "tackle_lunge_big_hit": tackle_lunge_big_hit,
    "tackle_whiff_stumble": tackle_whiff_stumble,
    "tackle_wrap_behind_defender": tackle_wrap_behind_defender,
    "tackle_wrap_behind_carrier": tackle_wrap_behind_carrier,
    "pump_fake_bite": pump_fake_bite,
}
