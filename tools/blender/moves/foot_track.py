"""Feet that stay put on the turf while the game slides the body (issue #762).

Clips are in place: the game moves the capsule and the clip only poses the
body over it. For a run that is easy (stride_foot sweeps a planted foot back
at the run speed), but a juke also throws the body sideways at
juke_distance_m / juke_duration_s (6.4 m/s) on top of the run, for
juke_duration_s. A foot that sits still in the clip while that happens skates
across the turf at up to 8 m/s (Tim's playtest, 2026-12-15).

BodyPath is the body's motion over a clip, in the clip's own space and time
(forward -Y, left +X): the juke's side-step plus the run it keeps. track()
turns a plan of foot contacts into foot positions whose planted balls move
exactly against that motion, so they hold still in the world, and swing
between contacts on a smooth arc.

The run speed under a juke is not fixed. The clips are built for
(1 - juke_speed_cost) * sprint_speed_mps; a slower juke leaves the planted
feet drifting back by the difference (about 10 cm a plant at a jog), against
the 0.3 m to 2.6 m they skated before.
"""
import math

import clips_qb
import tuning

MOVE_TUNING = "data/players/carrier_move_tuning.tres"
VISUAL_TUNING = "data/players/player_visual_tuning.tres"

JUKE_SIDE_S = tuning.value(MOVE_TUNING, "juke_duration_s")
JUKE_SIDE_MPS = tuning.value(MOVE_TUNING, "juke_distance_m") / JUKE_SIDE_S
JUKE_RUN_MPS = (1.0 - tuning.value(MOVE_TUNING, "juke_speed_cost")) * tuning.value(VISUAL_TUNING, "sprint_speed_mps")


class BodyPath:
    """The body's motion over a clip played at `scale` (clip seconds per game
    second): side (+1 left, -1 right) at JUKE_SIDE_MPS for JUKE_SIDE_S game
    seconds, and forward at run_mps the whole clip."""

    def __init__(self, scale, side, run_mps=JUKE_RUN_MPS, side_mps=JUKE_SIDE_MPS, side_s=JUKE_SIDE_S):
        self.scale, self.side = scale, side
        self.run_mps, self.side_mps, self.side_s = run_mps, side_mps, side_s

    def disp(self, t):
        """Body offset (x, y) at clip time t."""
        g = t / self.scale
        return (self.side * self.side_mps * min(max(g, 0.0), self.side_s), -self.run_mps * g)

    def vel(self, t):
        """Body velocity (x, y) in metres per clip second at clip time t."""
        g = t / self.scale
        side = self.side * self.side_mps if 0.0 <= g < self.side_s else 0.0
        return (side / self.scale, -self.run_mps / self.scale)


def _smooth(u):
    return u * u * (3.0 - 2.0 * u)


def foot_at(t, contacts, body, fps):
    """One foot at clip time t: (ankle position, (pitch, yaw), down).

    contacts: the foot's plants in order, each a dict with
      land, lift   frames it touches down and leaves the turf (either may be
                   outside the clip: a plant before frame 0 is only the run's,
                   no side-step)
      ball         (x, y) of the ball of the foot on its land frame (or on
                   frame `at`, if given)
      yaw          toes turned this many degrees (+ left)
      raise        (at land, at lift) heel raise in degrees
    and, between two plants, the foot swings: lifted `swing_h` m (the next
    plant's, default 0.14) and carried along with the turf's speed at both ends
    so it does not stop dead in the air.
    """
    f = t * fps
    for c in contacts:
        if c["land"] <= f <= c["lift"]:
            d0, d = body.disp(c.get("at", c["land"]) / fps), body.disp(t)
            ball = (c["ball"][0] - (d[0] - d0[0]), c["ball"][1] - (d[1] - d0[1]))
            span = max(c["lift"] - c["land"], 1e-6)
            u = (f - c["land"]) / span
            r0, r1 = c["raise"]
            # Linear in time: Godot's import drops keys that lie on a straight
            # line between their neighbours, and on a curve that dropped key
            # would tip the toes into the turf (#762, head fake f11).
            ank, rot = clips_qb.on_ball(ball, c["yaw"], r0 + (r1 - r0) * u)
            return ank, rot, True
    # in the air: between the plant before and the plant after
    before = [c for c in contacts if c["lift"] < f]
    after = [c for c in contacts if c["land"] > f]
    if not before or not after:
        raise ValueError("foot has no plant on both sides of frame %.1f" % f)
    a, b = before[-1], after[0]
    pa, ra = foot_at(a["lift"] / fps, [a], body, fps)[:2]
    pb, rb = foot_at(b["land"] / fps, [b], body, fps)[:2]
    span_s = (b["land"] - a["lift"]) / fps
    u = (f - a["lift"]) / (b["land"] - a["lift"])
    va, vb = body.vel(a["lift"] / fps), body.vel(b["land"] / fps)
    carry = 0.4  # share of the turf's speed kept at lift-off and touchdown
    x = clips_qb.hermite(pa[0], pb[0], -va[0] * span_s * carry, -vb[0] * span_s * carry, u)
    y = clips_qb.hermite(pa[1], pb[1], -va[1] * span_s * carry, -vb[1] * span_s * carry, u)
    h = b.get("swing_h", 0.14)
    z = pa[2] + (pb[2] - pa[2]) * u + h * math.sin(math.pi * u) ** 1.2
    # toes point down out of the push-off, level in mid swing, flat to land
    pitch = ra[0] + (rb[0] - ra[0]) * _smooth(u) - 10.0 * math.sin(math.pi * u)
    yaw = ra[1] + (rb[1] - ra[1]) * _smooth(u)
    return (x, y, z), (pitch, yaw), False


def track(p, t, plan, body, fps=clips_qb.FPS):
    """Sets p's l_foot/r_foot (and their rotations) from plan {"l": [...], "r": [...]}."""
    down = {}
    for side, contacts in plan.items():
        pos, rot, down[side] = foot_at(t, contacts, body, fps)
        p[side + "_foot"] = pos
        p[side + "_foot_rot"] = rot
    return down
