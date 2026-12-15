"""Dead-ball and match-end clips (issue #758), animation batch 13: whistle
tired, game win cheer, game loss dejected. Same conventions as clips.py (see
keyrig.py): forward -Y, left +X, up +Z, hips_rot (pitch, roll, yaw) degrees
with +pitch leaning forward, hands and feet as positions (IK solves the
limbs), fingers 0 open / 1 relaxed / 2 fist, clips authored in place.

The ball is carried through the shared carry() helpers (BALL_HAND), never
copied numbers, and every clip is registered with "ball_hand": true in
PlayerVisual, so a left-handed carrier plays the mirrored copy and keeps the
ball in the correct arm (#632).

Every clip here is a 2 s loop whose length comes from the game data through
tuning.py (FlairTuning.celebration_s, the game's 2 s dead-ball figure), never
copied. Every foot stays planted: each key carries the exact same foot
positions, so there is no foot slide, and no foot swings through the air at
all, so a swing foot can never fold toward the shin.

The last key of each loop equals its first, so the loop seam is exact. The
coded Idle_A stays the fallback when a clip file is missing (PlayerVisual).
"""
import math

import tuning

from clips import ANKLE, carry

FPS = 30

FLAIR = "data/players/flair_tuning.tres"


def _loop_length_s() -> float:
    return tuning.value(FLAIR, "celebration_s")


def _stand(hips_z, pitch, chest_pitch, head_pitch):
    """The planted base all three clips share: feet flat, knees soft, ball in
    the carry tuck."""
    p = {"hips": (0, 0.03, hips_z), "hips_rot": (pitch, 0, 0),
         "chest": (chest_pitch, 0, 0),
         "l_foot": (0.15, 0.0, ANKLE), "r_foot": (-0.15, 0.05, ANKLE),
         "l_foot_rot": (0, 4), "r_foot_rot": (0, -4),
         "l_knee": (0.25, -1, 0), "r_knee": (-0.25, -1, 0)}
    return carry(p)


def _keys(pairs, length_s):
    """Loop keys from (frame, pose) pairs; the last key repeats the first
    pose so the loop seam is exact."""
    out = [(f / FPS, pose, "smooth") for f, pose in pairs[:-1]]
    out.append((length_s, pairs[0][1], "smooth"))
    return out


# ---------------------------------------------------------------- whistle tired
def whistle_tired():
    """Hands-on-thighs dead tired after the whistle (issue #758): pads low,
    one breath cycle per second, the free left hand wiping the brow and
    falling back to the thigh while the ball arm stays in the carry tuck
    (correct for a lefty through the runtime mirror)."""
    length_s = _loop_length_s()
    # the wipe: one cycle every 30 frames (two over the loop). Piecewise
    # waypoints on the thigh -> mid -> brow -> thigh path; every key in
    # between is a straight lerp, so no frame swings the arm past the QA
    # limit. Breath rides the same cycle: hips and chest rise and fall twice.
    thigh_hand, thigh_elbow = (0.30, 0.08, 0.82), (0.8, 0.4, 0.0)
    mid_hand, mid_elbow = (0.30, -0.06, 1.22), (0.7, 0.7, 0.1)
    brow_hand, brow_elbow = (0.24, -0.18, 1.58), (0.5, 0.9, 0.25)
    legs = [(0, thigh_hand, thigh_elbow), (7, mid_hand, mid_elbow),
            (15, brow_hand, brow_elbow), (22, brow_hand, brow_elbow),
            (30, thigh_hand, thigh_elbow)]
    low, high = 0.835, 0.865

    def pose(f):
        leg = (f % 60) % 30
        i = 0
        while legs[i + 1][0] < leg or (legs[i + 1][0] == leg and i + 1 < len(legs) - 1 and legs[i + 2][0] <= leg):
            i += 1
        lo, hi = legs[i], legs[i + 1]
        u = (leg - lo[0]) / max(hi[0] - lo[0], 1)
        hand = tuple(a + (b - a) * u for a, b in zip(lo[1], hi[1]))
        elbow = tuple(a + (b - a) * u for a, b in zip(lo[2], hi[2]))
        up = 0.5 - 0.5 * math.cos(math.tau * leg / 15.0)  # 0 at thigh, ~1 at brow
        p = _stand(low + (high - low) * up, 10 + 4 * up, 6 + 4 * up, 8)
        p["l_hand"], p["l_elbow"], p["l_fingers"] = hand, elbow, 1.2
        return p

    pairs = [(f, pose(f)) for f in range(0, 60, 3)]
    return dict(action="WhistleTired", duration=length_s, loop=True,
                keys=_keys(pairs, length_s),
                marks={"wipe": 15, "hands down": 30, "wipe 2": 45})


# ---------------------------------------------------------------- game win cheer
def game_win_cheer():
    """Winning at GAME_END (issue #758): both feet planted, hips bounce with
    each left-fist pump to the sky, chest open, head up; the ball arm stays
    in the carry tuck so a carrier cheers without dropping the ball."""
    length_s = _loop_length_s()
    period = 20.0  # frames per pump: up mid-pump, three pumps fit a 60-frame loop

    def pose(f):
        u = (f % 60) % period / period  # 0..1 within one pump
        up = max(0.0, 1.0 - abs(u * 2.0 - 1.0) * 2.0) ** 0.7  # triangle lift
        p = _stand(0.885 + 0.035 * up, -2 - 4 * up, -4 - 6 * up, -14 - 8 * up)
        p["l_hand"] = (0.29 - 0.05 * up, -0.05 - 0.22 * up, 1.08 + 0.80 * up)
        p["l_elbow"] = (0.5 - 0.15 * up, 0.7, 0.1 + 0.1 * up)
        p["l_fingers"] = 2.0
        return p

    pairs = [(f, pose(f)) for f in (0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44, 48, 54, 58, 60)]
    return dict(action="GameWinCheer", duration=length_s, loop=True,
                keys=_keys(pairs, length_s),
                marks={"pump up": 8, "pump down": 16})


# ---------------------------------------------------------------- game loss dejected
def game_loss_dejected():
    """Losing at GAME_END (issue #758): slumped shoulders, head down, the free
    hand resting on the helmet, one long breath cycle; feet planted, ball arm
    in the carry tuck."""
    length_s = _loop_length_s()
    low, high = 0.825, 0.850  # one slow breath over the whole loop

    def pose(f):
        up = 0.5 - 0.5 * math.cos(math.tau * (f % 60) / 60.0)  # 0 at f0, 1 at f30, 0 at f60
        p = _stand(low + (high - low) * up, 9 + 3 * up, 10 + 4 * up, 16 + 4 * up)
        p["l_hand"] = (0.20, -0.14, 1.60 + 0.04 * up)
        p["l_elbow"] = (0.7, 0.6, 0.35)
        p["l_fingers"] = 1.4
        return p

    pairs = [(f, pose(f)) for f in (0, 8, 15, 22, 30, 38, 45, 52, 60)]
    return dict(action="GameLossDejected", duration=length_s, loop=True,
                keys=_keys(pairs, length_s),
                marks={"lowest": 0, "breath peak": 30})


CLIPS = {
    "whistle_tired": whistle_tired,
    "game_win_cheer": game_win_cheer,
    "game_loss_dejected": game_loss_dejected,
}
