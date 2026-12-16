"""QB passing pack (issue #704): the crossover dropback and four throw and pitch
clips. Same conventions as clips.py: forward -Y, left +X, up +Z, ball in the
right hand (a left-handed QB is mirrored at runtime, #632). Every throw goes
toward -Y, which is upfield for the dropping QB.

Every clip here is keyed on every frame from smooth tracks (Track), so planted
feet can be held exactly: a foot on the turf is given by the ball of the foot
(on_ball) and keeps that point fixed while its heel rises or it pivots.

Hands are given in the upper chest's frame (chest()), so the ball and the off
hand ride the torso's big turns instead of being left behind by them.

The throws and the pitch start on the dropback's ball carriage (both hands on
the ball high at the right collarbone, eyes upfield), so qb_dropback blends
straight into any of them.
"""
import math

from mathutils import Quaternion, Vector

from clips import HIPS_REST, rot
import tuning

QB_DROP = "data/players/qb_drop_tuning.tres"  # clip base speeds the game plays these at (#719 item 7)

FPS = 30
# Ankle to ball of the foot (the Toes bone's head) on the base_player rig, and
# the foot bone's rest pitch below the horizontal.
FOOT_LEN = 0.182
FOOT_REST_PITCH = 27.1
BALL_Z = 0.023
# Rest heads of the torso bones the spine chain turns about.
TORSO_HEADS = (("spine", (0.0, 0.018, 1.02)), ("chest", (0.0, 0.008, 1.143)),
               ("upper", (0.0, 0.021, 1.284)))
# Dropback hips: turned this far to the right, front (left) shoulder upfield.
DROP_YAW = -60.0
# Ball carriage, in the upper chest's rest frame: both hands on the ball at the
# upper chest, just inside the throwing shoulder and close to the body, nose up
# and a little forward. The right hand lies flat on the top and back of it,
# fingers up across it; the left hand cradles the front and lower side, fingers
# across the front. Shared by the dropback, the pocket clips and the first
# frame of every throw and the pitch. The game draws the ball rigid on the
# right hand's palm, so these numbers and Ball's carry_palm_* have to agree.
# An aim is (fingers direction, palm direction) as one 6-tuple.
def _unit(v):
    v = Vector(v)
    return v.normalized()


CARRY_BALL = (-0.07, -0.27, 1.33)
CARRY_BALL_AXIS = (0.0, -0.42, 0.91)        # the ball's long axis, nose first
# The game turns the ball's nose this far from the throwing hand's fingers,
# about the palm's normal (Ball.carry_hold_twist_deg).
HOLD_TWIST_DEG = 30.0


def grip_aim(side, roll_deg, twist_deg):
    """Hand aim (fingers, palm) for a flat hand lying on the side of the ball.
    At roll 0 the right palm is on the ball's right side and the left palm on
    its left; a positive roll turns the hand round the ball's long axis toward
    its top and back (the chest side), a negative one toward the underside and
    front. twist turns the fingers off the ball's axis, about the palm's normal,
    the same way for both hands (the game's carry_hold_twist_deg for the right)."""
    axis = _unit(CARRY_BALL_AXIS)
    back = Vector((0.0, axis.z, -axis.y)).normalized()      # square to the axis, toward the chest and up
    sign = 1.0 if side == "r" else -1.0
    roll = math.radians(roll_deg)
    palm = (Vector((sign, 0.0, 0.0)) * math.cos(roll) - back * math.sin(roll)).normalized()
    fingers = Quaternion(palm, math.radians(-twist_deg)) @ axis
    return tuple(fingers) + tuple(palm)


# Throwing hand on the top and back of the ball, off hand under its front.
CARRY_R_AIM = grip_aim("r", 45.0, HOLD_TWIST_DEG)
CARRY_L_AIM = grip_aim("l", -50.0, 40.0)
CARRY_R_ELBOW = (-0.6, 0.5, -1.0)
CARRY_L_ELBOW = (0.7, 0.4, -1.0)
CARRY_FINGERS = 1.3
# Palm centre to ball centre (right, left), and wrist to palm centre, in
# metres: measured so the hand meshes rest on the ball's surface.
PALM_TO_BALL = {"r": 0.10, "l": 0.11}
WRIST_TO_PALM = 0.095


def wrist_for(ball, aim, side="r"):
    """Wrist position that puts the palm on a ball centred at `ball`."""
    f, n = _unit(aim[:3]), _unit(aim[3:])
    return tuple(Vector(ball) - n * PALM_TO_BALL[side] - f * WRIST_TO_PALM)


CARRY_R = wrist_for(CARRY_BALL, CARRY_R_AIM)
CARRY_L = wrist_for(CARRY_BALL, CARRY_L_AIM, "l")


def lifted(dx, dy, dz):
    """Both wrists for the ball lifted off the carriage by (dx, dy, dz) in the
    chest frame: the off hand stays on the ball while it starts up to the ear."""
    ball = tuple(a + b for a, b in zip(CARRY_BALL, (dx, dy, dz)))
    return wrist_for(ball, CARRY_R_AIM), wrist_for(ball, CARRY_L_AIM, "l")


# The ball on its way from the carriage to the cock by the right ear (about
# (-0.48, 0.14, 1.77) in the chest frame), with the off hand still on it.
LIFT_1 = lifted(-0.14, 0.06, 0.18)          # bullet and on-the-run frame 1
LOB_LIFT_1 = lifted(-0.06, 0.02, 0.08)      # lob frames 1 and 2
LOB_LIFT_2 = lifted(-0.14, 0.07, 0.18)
# the off elbow swings out in front so the forearm clears the chest
LIFT_L_ELBOW = (0.6, -0.5, -0.6)


# Throwing hand aims through an overhand throw (upper chest's rest frame).
AIM_COCK = (0.0, 0.3, 1.0, -1.0, 0.1, 0.3)          # fingers up, palm out
AIM_LAYBACK = (-0.1, 0.8, 0.6, -0.4, -0.3, 0.85)    # fingers back, palm up
AIM_RELEASE = (-0.05, -0.55, 0.85, -0.15, -1.0, -0.3)  # palm at the target
AIM_LOB_RELEASE = (0.0, -0.3, 0.95, -0.1, -1.0, 0.2)
# halfway from the layback to the lob release: the arm is already coming through
AIM_LOB_COMING = (-0.05, 0.25, 0.8, -0.25, -0.65, 0.5)
AIM_SNAP = (0.0, -1.0, -0.3, -0.85, -0.1, -0.5)     # wrist turned over
AIM_FINISH = (0.2, -0.3, -1.0, -0.7, 0.5, -0.1)     # thumb down by the left hip
# Off hand: pointing at the target (+X in the chest frame at full coil), tucked.
L_POINT = (1.0, -0.15, -0.05, 0.0, 0.3, -1.0)
L_TUCK = (0.1, -0.8, -0.6, -1.0, 0.0, 0.0)


# ---------------------------------------------------------------- tracks
class Track:
    """Smooth, overshoot-free curve through {frame: value} keys (monotone cubic,
    Fritsch-Butland slopes, flat at the first and last key). Values are numbers
    or tuples of numbers."""

    def __init__(self, keys):
        self.f = sorted(keys)
        vals = [keys[k] for k in self.f]
        self.scalar = not isinstance(vals[0], (tuple, list))
        self.v = [(v,) if self.scalar else tuple(v) for v in vals]
        n = len(self.f)
        self.m = []
        for d in range(len(self.v[0])):
            ys = [v[d] for v in self.v]
            delta = [(ys[i + 1] - ys[i]) / (self.f[i + 1] - self.f[i]) for i in range(n - 1)]
            m = [0.0] * n
            for i in range(1, n - 1):
                if delta[i - 1] * delta[i] > 0:
                    m[i] = 2.0 / (1.0 / delta[i - 1] + 1.0 / delta[i])
            self.m.append(m)

    def __call__(self, x):
        f = self.f
        if x <= f[0]:
            out = self.v[0]
        elif x >= f[-1]:
            out = self.v[-1]
        else:
            i = max(j for j in range(len(f) - 1) if f[j] <= x)
            h = f[i + 1] - f[i]
            t = (x - f[i]) / h
            h00, h10 = 2 * t ** 3 - 3 * t ** 2 + 1, t ** 3 - 2 * t ** 2 + t
            h01, h11 = -2 * t ** 3 + 3 * t ** 2, t ** 3 - t ** 2
            out = tuple(h00 * self.v[i][d] + h10 * h * self.m[d][i]
                        + h01 * self.v[i + 1][d] + h11 * h * self.m[d][i + 1]
                        for d in range(len(self.v[0])))
        return out[0] if self.scalar else tuple(out)


def tracks(**keys):
    return {k: Track(v) for k, v in keys.items()}


def at(tr, f):
    return {k: t(f) for k, t in tr.items()}


# ---------------------------------------------------------------- body helpers
def torso(p):
    """(R, t) of the upper chest: a rest-space point x lands at R @ x + t. The
    same chain keyrig.Rig.solve builds (hips, then spine, chest and upper chest
    each turned about its own head, in the hips' turned frame)."""
    h = rot(p.get("hips_rot", (0, 0, 0)))
    hi = h.inverted()
    r = h.copy()
    t = Vector(p.get("hips", HIPS_REST)) - h @ HIPS_REST
    for key, head in TORSO_HEADS:
        e = p.get(key)
        if not e:
            continue
        q = h @ rot(e) @ hi
        hw = r @ Vector(head) + t
        r = q @ r
        t = hw + q @ (t - hw)
    return r, t


def chest(p, local):
    r, t = torso(p)
    return tuple(r @ Vector(local) + t)


def chest_dir(p, d):
    r, _ = torso(p)
    return tuple(r @ Vector(d))


def on_ball(ball, yaw, raise_deg=0.0):
    """Ankle position and foot rotation for a foot whose ball (toe joint) is at
    ball = (x, y) on the turf, toes turned yaw degrees (+ left) and the heel
    raised raise_deg. The ball does not move as the heel rises or the foot
    pivots, which is what holds a planted foot still."""
    a = math.radians(FOOT_REST_PITCH + raise_deg)
    y = math.radians(yaw)
    fwd = Vector((math.sin(y), -math.cos(y), 0.0))
    ank = Vector((ball[0], ball[1], BALL_Z)) - fwd * (FOOT_LEN * math.cos(a)) \
        + Vector((0, 0, FOOT_LEN * math.sin(a)))
    return tuple(ank), (-raise_deg, yaw)


def yaw_dir(yaw, z=0.0):
    y = math.radians(yaw)
    return (math.sin(y), -math.cos(y), z)


# Share of the hips and spine forward pitch the neck and head take back out to
# keep the face level (the rest head already tips a little forward).
EYES_LEVEL = 0.8


def eyes(p, target_yaw=0.0, target_pitch=0.0):
    """Neck and head turn so the face points along world yaw target_yaw (0 =
    upfield, -Y), undoing the hips and spine turns, and pitches up by
    target_pitch degrees (+ looks up; 0 keeps the face level)."""
    hp, _, hy = p.get("hips_rot", (0, 0, 0))
    yaw = hy + sum(p.get(k, (0, 0, 0))[2] for k in ("spine", "chest", "upper"))
    pitch = hp + sum(p.get(k, (0, 0, 0))[0] for k in ("spine", "chest", "upper"))
    need = max(-95.0, min(95.0, target_yaw - yaw))
    lift = -target_pitch - EYES_LEVEL * pitch
    p["neck"] = (lift * 0.4, 0, need * 0.45)
    p["head"] = (lift * 0.6, 0, need * 0.55)
    return p


def hands(p, r=None, r_elbow=None, r_aim=None, l=None, l_elbow=None, l_aim=None):
    """Wrists, elbow directions and hand aims, all in the upper chest's rest
    frame (they turn with the torso)."""
    for side, pos, elbow, aim in (("r", r, r_elbow, r_aim), ("l", l, l_elbow, l_aim)):
        if pos is None:
            continue
        p[side + "_hand"] = chest(p, pos)
        p[side + "_elbow"] = chest_dir(p, elbow)
        if aim is not None:
            p[side + "_hand_aim"] = chest_dir(p, aim[:3]) + chest_dir(p, aim[3:])
    return p


# In the pocket the ball rides a little higher and further to the throwing side
# than the carriage, just below the right shoulder (Tim's playtest note with
# photos of a real two-hand hold, #704), in the same grip: a palm on each side of the ball. The game draws the
# ball against the throwing hand's palm (Ball.carry_palm_along_m and
# carry_palm_out_m, the same numbers as WRIST_TO_PALM and PALM_TO_BALL["r"]).
POCKET_BALL = tuple(a + b for a, b in zip(CARRY_BALL, (-0.05, 0.0, 0.05)))
POCKET_R_AIM = CARRY_R_AIM
POCKET_L_AIM = CARRY_L_AIM
POCKET_HIGH = (wrist_for(POCKET_BALL, POCKET_R_AIM), wrist_for(POCKET_BALL, POCKET_L_AIM, "l"))
POCKET_R_ELBOW = (-0.8, 0.4, -0.9)
POCKET_L_ELBOW = (0.6, 0.2, -1.0)


def carriage(p, bob=(0.0, 0.0, 0.0), elbows=0.0, high=False):
    """Both hands on the ball at the upper chest (or just below the right
    shoulder when high), moved together by bob. elbows swings both elbows forward (+) or
    back (-) by that much."""
    def add(a, b):
        return tuple(x + y for x, y in zip(a, b))
    r0, l0 = POCKET_HIGH if high else (CARRY_R, CARRY_L)
    r_el = add(POCKET_R_ELBOW if high else CARRY_R_ELBOW, (0.0, -elbows, 0.0))
    l_el = add(POCKET_L_ELBOW if high else CARRY_L_ELBOW, (0.0, -elbows, 0.0))
    hands(p, add(r0, bob), r_el, POCKET_R_AIM if high else CARRY_R_AIM, add(l0, bob), l_el,
          POCKET_L_AIM if high else CARRY_L_AIM)
    p["r_fingers"] = p["l_fingers"] = CARRY_FINGERS
    return p


# ---------------------------------------------------------------- strides
def hermite(p0, p1, m0, m1, u):
    return ((2 * u ** 3 - 3 * u ** 2 + 1) * p0 + (u ** 3 - 2 * u ** 2 + u) * m0
            + (-2 * u ** 3 + 3 * u ** 2) * p1 + (u ** 3 - u ** 2) * m1)


def stride_foot(t, period, start, contact, ground, center, yaw, raises, lift, bow, swing_pitch,
                carry_v=0.4):
    """One foot of an in-place stride cycle at time t (seconds).

    The foot lands at `start` (seconds into the cycle) and is on the turf for
    `contact` seconds; there its ball moves at exactly the ground's velocity
    `ground` (m/s, the turf sliding under an in-place body), centred on
    `center` (x, y). raises = (land, mid, toe-off) heel raise in degrees. In the
    swing the ankle rises `lift` m, bows sideways `bow` (x, y) m, and the foot
    pitches through swing_pitch. carry_v keeps some of the turf's speed at
    lift-off and touchdown so the foot does not stop dead."""
    gx, gy = ground
    land = (center[0] - gx * contact / 2, center[1] - gy * contact / 2)
    off = (center[0] + gx * contact / 2, center[1] + gy * contact / 2)
    ph = ((t - start) % period)
    r_land, r_mid, r_off = raises
    if ph <= contact:
        u = ph / contact
        ball = (land[0] + gx * ph, land[1] + gy * ph)
        if u < 0.5:
            r = r_land + (r_mid - r_land) * (u / 0.5)
        else:
            w = (u - 0.5) / 0.5
            r = r_mid + (r_off - r_mid) * w * w
        ank, frot = on_ball(ball, yaw, r)
        return {"foot": ank, "rot": frot, "free": 0.0, "down": True}
    swing = period - contact
    u = (ph - contact) / swing
    a0, _ = on_ball(off, yaw, r_off)
    a1, _ = on_ball(land, yaw, r_land)
    v = carry_v * swing
    x = hermite(a0[0], a1[0], gx * v, gx * v, u) + bow[0] * math.sin(math.pi * u)
    y = hermite(a0[1], a1[1], gy * v, gy * v, u) + bow[1] * math.sin(math.pi * u)
    z = a0[2] + (a1[2] - a0[2]) * u + lift * math.sin(math.pi * u) ** 1.3
    if u < 0.5:
        pitch = -r_off + (swing_pitch + r_off) * math.sin(math.pi * u)
    else:
        pitch = -r_land + (swing_pitch + r_land) * math.sin(math.pi * u)
    # the toes straighten out of the push-off and flatten again for touchdown,
    # so the toe tips never dip under the turf
    free = max(0.0, min(1.0, u / 0.3, (1.0 - u) / 0.3))
    return {"foot": (x, y, z), "rot": (pitch, yaw), "free": free, "down": False}


def put_foot(p, side, s, knee):
    p[side + "_foot"] = s["foot"]
    p[side + "_foot_rot"] = s["rot"]
    p[side + "_toes_free"] = s["free"]
    p[side + "_knee"] = knee


# ---------------------------------------------------------------- dropback
DROP_SPEED = tuning.value(QB_DROP, "backpedal_clip_base_mps")  # m/s of backwards travel the drop's steps are made for


# Skip drop (#704 rework after Tim's playtest: the crossover read as a gallop).
# Hips open about 45 degrees to the throwing side, shoulders side-on like the
# set stance the throws start from, short choppy skip steps back that never
# cross: the back (right) foot reaches, the front (left) foot skips after it.
SKIP_T = 12 / FPS
SKIP_CONTACT = 0.42 * SKIP_T
SKIP_LEFT_AFTER = 0.32     # share of the loop the left lands after the right
SKIP_HALF = 0.29           # each foot's ball sits this far from the middle along the hips' side axis
SKIP_YAW = -65.0
SKIP_LIFT = 0.07
SKIP_HIPS_Z = 0.885      # tall (#704, by eye from REF video): only a little knee bend
SKIP_BOB = 0.016


def skip_steps(action, g, right_leads, lean=(0.0, 0.0)):
    """Side-on skip steps in the set stance's turn (hips SKIP_YAW to the throwing
    side, shoulders side-on, ball up by the ear in both hands, eyes downfield),
    for a body moving against turf velocity g. The foot on the side he moves to
    reaches first and the other skips up after it; they never cross. lean
    shifts the hips over the travel (x, y)."""
    frames = int(round(SKIP_T * FPS))
    y = math.radians(SKIP_YAW)
    side = (math.cos(y), math.sin(y))           # the hips' left, on the turf
    l_c = (SKIP_HALF * side[0], SKIP_HALF * side[1] - 0.02)
    r_c = (-SKIP_HALF * side[0], -SKIP_HALF * side[1] + 0.04)
    r_at = 0.0 if right_leads else SKIP_LEFT_AFTER * SKIP_T
    l_at = SKIP_LEFT_AFTER * SKIP_T if right_leads else 0.0
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        w = 2 * math.pi * t / SKIP_T
        bob = math.cos(w - 0.6)                 # one dip a skip, as the feet gather
        sway = math.sin(w)
        rf = stride_foot(t, SKIP_T, r_at, SKIP_CONTACT, g, r_c, SKIP_YAW - 22, (4, 10, 26),
                         SKIP_LIFT, (0.0, 0.0), 6, carry_v=0.5)
        lf = stride_foot(t, SKIP_T, l_at, SKIP_CONTACT, g, l_c, SKIP_YAW + 18,
                         (4, 10, 26), SKIP_LIFT, (0.0, 0.0), 6, carry_v=0.5)
        p = {"hips": (lean[0] + 0.01 * sway, 0.03 + lean[1], SKIP_HIPS_Z - SKIP_BOB * bob),
             "hips_rot": (6, -3 + 1.5 * sway, SKIP_YAW + 3 * sway),
             "spine": (2 + 1.0 * bob, 0.5 * sway, -5 - 1.5 * sway),
             "chest": (3 + 1.0 * bob, 2, -4 - 1.5 * sway),
             "upper": (1, 0, -2)}
        put_foot(p, "l", lf, yaw_dir(SKIP_YAW + 20, 0.2) if lf["down"] else yaw_dir(SKIP_YAW + 15, 0.6))
        put_foot(p, "r", rf, yaw_dir(SKIP_YAW - 25, 0.1) if rf["down"] else yaw_dir(SKIP_YAW - 20, 0.5))
        eyes(p, 0.0, -3.0)
        carriage(p, (0.004 * sway, 0.006 * math.cos(w - 1.0), -0.014 * math.cos(w - 1.1)), high=True)
        keys.append((t, p, "linear"))
    first, second = ("right", "left") if right_leads else ("left", "right")
    return dict(action=action, duration=SKIP_T, loop=True, keys=keys,
                marks={first + " foot lands": 0, second + " foot lands": round(SKIP_LEFT_AFTER * frames)})


def qb_dropback():
    """Skip drop: side-on skip steps straight back. 0.4 s loop, made for
    3.6 m/s of backwards speed at 1x (about 0.7 m a skip)."""
    return skip_steps("QBDropback", (0.0, -DROP_SPEED), True)


def qb_pocket_set():
    """Set in the pocket, waiting to throw: the throws' own side-on stance (same
    feet, hips and ball, so a throw starts from here without a blend), bouncing
    lightly on the balls of the feet twice a loop, eyes downfield (#704)."""
    frames = 30                  # two slow bounces a second (#704: was 16, read as frantic)
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        w = 2 * math.pi * f / frames
        bounce = math.cos(2 * w)                 # two bounces a loop
        heel = 6 + 5 * max(0.0, -math.cos(2 * w - 0.4))
        rock = math.sin(w)                       # weight front foot to back foot, once a loop
        p = {"hips": (-0.012 * rock, 0.03 + 0.022 * rock, 0.875 - 0.014 * (1 - bounce) / 2),
             "hips_rot": (5 + 1.0 * (1 - bounce) / 2, -4 - 1.5 * rock, DROP_YAW + 3.0 * rock),
             "spine": (2, 1.0 * rock, -2.0 * rock), "chest": (3, 2 + 1.0 * rock, 5 - 2.5 * rock),
             "upper": (1, 0, -1.0 * rock)}
        plant_feet(p, SET_L_BALL, SET_L_YAW, heel, 0.0, SET_R_BALL, SET_R_YAW, heel,
                   yaw_dir(-30, 0.1), yaw_dir(-76, 0.1))
        eyes(p, 0.0, -1.0)
        carriage(p, (0.0, 0.0, -0.008 * (1 - bounce) / 2 + 0.004 * math.cos(2 * w - 1.0)), high=True)
        keys.append((t, p, "linear"))
    return dict(action="QBPocketSet", duration=frames / FPS, loop=True, keys=keys, marks={})


# ---------------------------------------------------------------- pocket shuffle
SHUF_T = 10 / FPS          # one cycle: the lead foot steps out, the trail foot closes
SHUF_SPEED = tuning.value(QB_DROP, "shuffle_clip_base_mps")  # m/s of sideways travel the steps are made for
SHUF_CONTACT = 0.36 * SHUF_T  # short contacts with a low hop between: quick chop steps
SHUF_X = 0.31              # each foot's ball works this far out from the middle
SHUF_Y = -0.02
SHUF_HIPS_Z = 0.83
SHUF_BOB = 0.018
SHUF_LIFT = 0.07


def qb_pocket_shuffle(side):
    """Sideways pocket drift (side +1 = to his right, -1 = left), from Tim's
    second reference (#704): he stays side-on in the set stance with the ball
    up by his ear and skips sideways, the foot on the side he moves to first,
    never crossing; he only turns square to run once he takes off."""
    name = "QBPocketShuffleRight" if side > 0 else "QBPocketShuffleLeft"
    return skip_steps(name, (SHUF_SPEED * side, 0.0), side > 0, lean=(-0.015 * side, 0.0))


def qb_pocket_shuffle_right():
    return qb_pocket_shuffle(1)


def qb_pocket_shuffle_left():
    return qb_pocket_shuffle(-1)


# ---------------------------------------------------------------- set stance
# The throwing stance under a 60-degree turned body: balls of the feet.
SET_L_BALL = (0.08, -0.38)
SET_L_YAW = -30.0
SET_R_BALL = (-0.30, 0.22)
SET_R_YAW = -76.0


def plant_feet(p, l_ball, l_yaw, l_raise, l_lift, r_ball, r_yaw, r_raise, l_knee, r_knee):
    """Feet for the standing throws. The right (back) foot stays on its ball
    the whole clip; the left lifts l_lift m for its step."""
    ank, frot = on_ball(l_ball, l_yaw, l_raise)
    p["l_foot"] = (ank[0], ank[1], ank[2] + l_lift)
    p["l_foot_rot"] = frot
    p["l_toes_free"] = 1.0 if l_lift > 0.005 else 0.0
    p["r_foot"], p["r_foot_rot"] = on_ball(r_ball, r_yaw, r_raise)
    p["r_toes_free"] = 0.0
    p["l_knee"], p["r_knee"] = l_knee, r_knee
    return p


def standing_throw(name, action, n, release, k, hold):
    """A standing throw from the dropback set. k holds the tracks."""
    keys = []
    for f in range(n + 1):
        c = at(k, f)
        p = {"hips": c["hips"], "hips_rot": c["hips_rot"], "spine": c["spine"],
             "chest": c["chest"], "upper": c["upper"]}
        plant_feet(p, c["l_ball"], c["l_yaw"], c["l_raise"], c["l_lift"],
                   SET_R_BALL, c["r_yaw"], c["r_raise"], c["l_knee"], c["r_knee"])
        eyes(p, 0.0, c["look_pitch"])
        hands(p, c["r"], c["r_elbow"], c["r_aim"], c["l"], c["l_elbow"], c["l_aim"])
        p["r_fingers"], p["l_fingers"] = c["r_fingers"], c["l_fingers"]
        keys.append((f / FPS, p, "linear"))
    return dict(action=action, duration=n / FPS, loop=False, keys=keys,
                marks={"release": release}, fix=dict(soften=30.0, plant=True, keep=(0, hold)))


def _halfway(a, b):
    """Midpoint of two targets: the bulky body's wide shoulders make the full first-frame lift a 39 degree pop."""
    return tuple((x + y) / 2 for x, y in zip(a, b))


def qb_throw_bullet():
    """Compact overhand bullet: short cock, short left step, hips then
    shoulders whip through, release at frame 5, arm finishes across the body."""
    n, rel = 11, 5
    k = tracks(
        hips={0: (0.0, 0.03, 0.80), 2: (-0.03, 0.08, 0.805), 4: (0.0, -0.02, 0.785),
              5: (0.02, -0.08, 0.785), 7: (0.05, -0.15, 0.78), 11: (0.05, -0.15, 0.79)},
        hips_rot={0: (10, -4, DROP_YAW), 2: (6, -8, -66), 4: (8, 0, -50), 5: (10, 5, -26),
                  7: (17, 8, -6), 11: (14, 5, -2)},
        spine={0: (2, 0, 0), 2: (1, -2, -4), 4: (1, 0, -2), 5: (2, 3, 6), 7: (5, 3, 8), 11: (3, 2, 5)},
        chest={0: (3, 2, 5), 2: (0, -4, -12), 4: (0, -2, -14), 5: (4, 8, 10), 7: (10, 6, 15),
               11: (6, 4, 10)},
        upper={0: (1, 0, 0), 2: (-2, -2, -8), 4: (-2, 0, -10), 5: (2, 4, 10), 7: (7, 2, 14),
               11: (4, 1, 8)},
        look_pitch={0: 0, 11: 0},
        l_ball={0: SET_L_BALL, 1: SET_L_BALL, 4: (0.04, -0.58), 11: (0.04, -0.58)},
        l_yaw={0: SET_L_YAW, 4: -24.0, 11: -24.0},
        l_raise={0: 0.0, 1: 8.0, 2: 6.0, 4: 0.0, 11: 0.0},
        l_lift={0: 0.0, 1: 0.0, 2: 0.07, 3: 0.05, 4: 0.0, 11: 0.0},
        r_yaw={0: SET_R_YAW, 5: SET_R_YAW, 8: -42.0, 11: -40.0},
        r_raise={0: 0.0, 4: 0.0, 5: 8.0, 7: 30.0, 8: 38.0, 11: 36.0},
        l_knee={0: yaw_dir(-30, 0.1), 2: yaw_dir(-30, 0.4), 4: yaw_dir(-25, 0.1), 11: yaw_dir(-25, 0.1)},
        r_knee={0: yaw_dir(-76, 0.1), 4: yaw_dir(-70, 0.0), 8: yaw_dir(-35, -0.3), 11: yaw_dir(-35, -0.3)},
        r={0: CARRY_R, 1: LIFT_1[0], 2: (-0.40, 0.11, 1.67), 4: (-0.40, 0.14, 1.68), 5: (-0.24, -0.19, 1.82),
           6: (-0.18, -0.42, 1.50), 8: (-0.09, -0.38, 1.25), 11: (-0.12, -0.36, 1.25)},
        r_elbow={0: CARRY_R_ELBOW, 1: CARRY_R_ELBOW, 2: (-1, 0.15, -0.25), 4: (-1, -0.45, -0.1),
                 5: (-1, 0.0, -0.2), 6: (-0.8, 0.2, -0.8), 8: (-0.5, 0.4, -1), 11: (-0.6, 0.4, -1)},
        r_aim={0: CARRY_R_AIM, 1: CARRY_R_AIM, 2: AIM_COCK, 4: AIM_LAYBACK, 5: AIM_RELEASE, 6: AIM_SNAP,
               8: AIM_FINISH, 11: AIM_FINISH},
        l={0: CARRY_L, 1: _halfway(CARRY_L, LIFT_1[1]), 3: (0.57, -0.12, 1.38), 4: (0.55, -0.16, 1.34), 5: (0.36, -0.10, 1.16),
           7: (0.31, 0.02, 1.10), 11: (0.29, -0.06, 1.12)},
        l_elbow={0: CARRY_L_ELBOW, 1: _halfway(CARRY_L_ELBOW, LIFT_L_ELBOW), 3: (0.1, 0.3, -1), 4: (0.4, 0.3, -1),
                 5: (0.7, 1, -0.6), 7: (0.5, 1, -0.5), 11: (0.6, 0.8, -0.7)},
        l_aim={0: CARRY_L_AIM, 1: CARRY_L_AIM, 3: L_POINT, 4: L_POINT, 5: L_TUCK, 11: L_TUCK},
        r_fingers={0: CARRY_FINGERS, 4: CARRY_FINGERS, 5: 0.7, 6: 0.4, 11: 0.9},
        l_fingers={0: CARRY_FINGERS, 1: CARRY_FINGERS, 3: 0.3, 4: 0.4, 5: 1.6, 11: 1.4},
    )
    return standing_throw("qb_throw_bullet", "QBThrowBullet", n, rel, k, 1)


def qb_throw_lob():
    """High-arc touch throw: bigger, slower cock with the weight back, a longer
    left step, release at frame 7 with the hand high and the ball going up, and a
    long follow-through."""
    n, rel = 15, 7
    k = tracks(
        hips={0: (0.0, 0.03, 0.80), 3: (-0.04, 0.12, 0.815), 6: (0.0, -0.04, 0.78),
              7: (0.02, -0.09, 0.785), 10: (0.05, -0.17, 0.79), 15: (0.05, -0.16, 0.80)},
        hips_rot={0: (10, -4, DROP_YAW), 3: (2, -10, -68), 6: (8, -2, -50), 7: (11, 3, -30),
                  10: (16, 7, -6), 15: (13, 4, -2)},
        spine={0: (2, 0, 0), 3: (-2, -3, -5), 6: (0, -1, -3), 7: (2, 2, 5), 10: (4, 3, 8),
               15: (3, 2, 5)},
        chest={0: (3, 2, 5), 3: (-6, -6, -14), 6: (-3, -4, -14), 7: (4, 8, 8), 10: (10, 7, 15),
               15: (6, 4, 10)},
        upper={0: (1, 0, 0), 3: (-5, -3, -10), 6: (-3, -1, -10), 7: (2, 5, 8), 10: (7, 3, 14),
               15: (4, 1, 8)},
        look_pitch={0: 0, 3: 8, 7: 18, 9: 12, 15: 4},
        l_ball={0: SET_L_BALL, 2: SET_L_BALL, 6: (0.02, -0.66), 15: (0.02, -0.66)},
        l_yaw={0: SET_L_YAW, 6: -22.0, 15: -22.0},
        l_raise={0: 0.0, 2: 10.0, 3: 8.0, 5: 2.0, 6: 0.0, 15: 0.0},
        l_lift={0: 0.0, 2: 0.0, 3: 0.09, 4: 0.10, 5: 0.05, 6: 0.0, 15: 0.0},
        r_yaw={0: SET_R_YAW, 7: SET_R_YAW, 11: -42.0, 15: -40.0},
        r_raise={0: 0.0, 6: 0.0, 7: 8.0, 10: 32.0, 11: 38.0, 15: 36.0},
        l_knee={0: yaw_dir(-30, 0.1), 3: yaw_dir(-30, 0.5), 6: yaw_dir(-22, 0.1), 15: yaw_dir(-22, 0.1)},
        r_knee={0: yaw_dir(-76, 0.1), 6: yaw_dir(-70, 0.0), 11: yaw_dir(-35, -0.3), 15: yaw_dir(-35, -0.3)},
        r={0: CARRY_R, 1: LOB_LIFT_1[0], 2: LOB_LIFT_2[0], 3: (-0.40, 0.18, 1.71), 5: (-0.32, 0.18, 1.78),
           6: (-0.04, 0.15, 1.89),
           7: (-0.22, -0.12, 1.90), 8: (-0.18, -0.35, 1.70), 11: (-0.10, -0.39, 1.27),
           15: (-0.12, -0.36, 1.27)},
        r_elbow={0: CARRY_R_ELBOW, 2: CARRY_R_ELBOW, 3: (-1, 0.25, -0.2), 5: (-1, -0.2, -0.15), 6: (-1, 0.0, -0.3),
                 7: (-1, -0.1, -0.5), 8: (-0.9, 0.2, -0.7), 11: (-0.4, 0.4, -1), 15: (-0.5, 0.4, -1)},
        r_aim={0: CARRY_R_AIM, 2: CARRY_R_AIM, 3: AIM_COCK, 5: AIM_LAYBACK, 6: AIM_LOB_COMING,
               7: AIM_LOB_RELEASE, 8: AIM_SNAP,
               11: AIM_FINISH, 15: AIM_FINISH},
        l={0: CARRY_L, 1: LOB_LIFT_1[1], 2: LOB_LIFT_2[1], 4: (0.56, -0.15, 1.47), 6: (0.56, -0.18, 1.42), 7: (0.42, -0.14, 1.22),
           10: (0.31, 0.02, 1.10), 15: (0.29, -0.06, 1.12)},
        l_elbow={0: CARRY_L_ELBOW, 1: LIFT_L_ELBOW, 2: LIFT_L_ELBOW, 4: (0.1, 0.3, -1), 6: (0.3, 0.3, -1), 7: (0.6, 0.8, -0.7),
                 10: (0.5, 1, -0.5), 15: (0.6, 0.8, -0.7)},
        l_aim={0: CARRY_L_AIM, 2: CARRY_L_AIM, 4: L_POINT, 6: L_POINT, 7: L_TUCK, 15: L_TUCK},
        r_fingers={0: CARRY_FINGERS, 6: CARRY_FINGERS, 7: 0.7, 8: 0.4, 15: 0.9},
        l_fingers={0: CARRY_FINGERS, 2: CARRY_FINGERS, 4: 0.3, 6: 0.4, 7: 1.4, 15: 1.4},
    )
    return standing_throw("qb_throw_lob", "QBThrowLob", n, rel, k, 2)


# ---------------------------------------------------------------- on the run
RUN_SPEED = 5.0       # m/s the scramble legs in these clips are made for
RUN_CONTACT = 0.11


def run_legs(p, t, period, speed=RUN_SPEED, lift=0.30, contact=RUN_CONTACT):
    """Scramble stride, in place: the body runs toward -Y, so planted balls slide
    +Y at speed. One full cycle (two steps) per period."""
    g = (0.0, speed)
    lf = stride_foot(t, period, 0.0, contact, g, (0.10, 0.02), 4, (2, 6, 38), lift,
                     (0.02, 0.0), 15, carry_v=0.3)
    rf = stride_foot(t, period, period / 2, contact, g, (-0.10, 0.02), -4, (2, 6, 38), lift,
                     (-0.02, 0.0), 15, carry_v=0.3)
    put_foot(p, "l", lf, (0.1, -1, 0.0) if lf["down"] else (0.1, -1, 0.5))
    put_foot(p, "r", rf, (-0.1, -1, 0.0) if rf["down"] else (-0.1, -1, 0.5))


def run_hips(t, period):
    w = 2 * math.pi * t / period
    bob = math.cos(2 * w - 1.0)
    return (0.018 * math.sin(w), 0.03, 0.88 - 0.028 * bob), (12, -2.5 * math.sin(w), 5 * math.sin(w))


SCRAMBLE_T = 22 / FPS     # two long bounding strides a loop
SCRAMBLE_SPEED = tuning.value(QB_DROP, "scramble_clip_base_mps")  # m/s the scramble is made for: he only scrambles on turbo
SCRAMBLE_CONTACT = 0.10   # s each foot is on the turf (0.9 m under the hips); the rest is flight
# Ball tucked high and tight (upper chest's rest frame): the forearm lies along
# the outside of the ball at the low ribs, elbow back, and the flat hand caps the
# ball's nose, palm back at it. In game Ball lays the ball along the forearm
# (carry_tuck_back_m, carry_tuck_in_m), between the arm and the ribs.
TUCK_R = (-0.24, -0.27, 1.31)
TUCK_R_ELBOW = (-1.0, 0.6, -0.5)
TUCK_R_AIM = (0.85, -0.15, 0.5, -0.25, 0.95, 0.1)
TUCK_FINGERS = 0.3        # the model's fingers are not skinned to the finger bones, so this barely shows
# The free left arm's run swing: wrist forward and up, then back by the hip.
PUMP_MID = (0.24, -0.10, 1.18)
PUMP_SWING = (-0.02, 0.24, -0.10)   # added at the back of the swing, taken off at the front
PUMP_ELBOW = (0.45, 1.0, -0.55)


def qb_scramble_run():
    """Scramble: he has left the pocket and is a runner. Long, unhurried strides
    with a real flight between them, leaning into the run, the ball tucked low in
    the right arm and the left arm pumping; the shoulders turn against the hips
    and the eyes stay a little upfield."""
    frames = int(round(SCRAMBLE_T * FPS))
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        w = 2 * math.pi * t / SCRAMBLE_T
        swing = math.sin(w)
        bob = math.cos(2 * w - 1.0)
        sway = math.sin(w - 0.6)
        p = {"hips": (0.022 * swing, 0.03, 0.875 - 0.05 * bob),
             "hips_rot": (16, -3.5 * swing, 8 * swing),
             "spine": (4 + 2.0 * bob, 2.5 * sway, -6.0 * swing),
             "chest": (3 + 1.5 * bob, 2.0 * sway, -5.0 * swing),
             "upper": (1, 0.5 * sway, -3.0 * swing)}
        run_legs(p, t, SCRAMBLE_T, SCRAMBLE_SPEED, lift=0.42, contact=SCRAMBLE_CONTACT)
        eyes(p, 15.0, -2.0)
        # the left arm is back as the left foot lands in front (frame 0), and
        # the tucked ball rides each landing a beat behind the hips
        back = math.cos(w - 0.25)
        pump = tuple(m + s * back for m, s in zip(PUMP_MID, PUMP_SWING))
        tuck = (TUCK_R[0], TUCK_R[1] - 0.025 * back, TUCK_R[2] - 0.02 * math.cos(2 * w - 1.6))
        hands(p, tuck, TUCK_R_ELBOW, TUCK_R_AIM, pump, PUMP_ELBOW)
        p["r_fingers"], p["l_fingers"] = TUCK_FINGERS, 0.8
        keys.append((t, p, "linear"))
    return dict(action="QBScrambleRun", duration=SCRAMBLE_T, loop=True, keys=keys,
                marks={"left foot lands": 0, "right foot lands": frames // 2})


POCKET_MOVE_T = 20 / FPS   # two steps a loop: 3 a second, judged by eye from REF video (decision 0018)
POCKET_MOVE_SPEED = tuning.value(QB_DROP, "pocket_move_clip_base_mps")  # m/s without turbo in the pocket (#704)


def qb_pocket_move():
    """Moving in the pocket without turbo (#704, Tim's reference): he faces where
    he goes but stays tall, short quick steps under him, ball up by the right ear
    in both hands, shoulders loose over the hips. In game the torso twist keeps
    his chest upfield over these legs."""
    frames = int(round(POCKET_MOVE_T * FPS))
    keys = []
    for f in range(frames + 1):
        t = f / FPS
        w = 2 * math.pi * t / POCKET_MOVE_T
        swing = math.sin(w)
        bob = math.cos(2 * w - 1.0)
        sway = math.sin(w - 0.6)
        p = {"hips": (0.015 * swing, 0.03, 0.895 - 0.018 * bob),
             "hips_rot": (5, -2 * swing, 4 * swing),
             "spine": (2 + 1.0 * bob, 1.5 * sway, -3.5 * swing),
             "chest": (2 + 0.5 * bob, 1.0 * sway, -2.5 * swing),
             "upper": (1, 0.5 * sway, -1.0 * swing)}
        run_legs(p, t, POCKET_MOVE_T, POCKET_MOVE_SPEED, lift=0.14)
        eyes(p, 20.0, -2.0)
        carriage(p, (0.006 * swing, 0.006 * math.cos(2 * w - 1.4), -0.014 * math.cos(2 * w - 1.6)),
                 elbows=0.04 * swing, high=True)
        keys.append((t, p, "linear"))
    return dict(action="QBPocketMove", duration=POCKET_MOVE_T, loop=True, keys=keys,
                marks={"left foot lands": 0, "right foot lands": frames // 2})


def upper_body_clip(action, n, period, release, k, look_yaw, hold):
    """Upper-body clip over the scramble stride. In game UpperBodyLayer plays
    only Spine and below (data/players/upper_body_tuning.tres), so all the turn
    is in the spine chain. The legs only place the hips while solving the arms:
    the clip keys the upper layer alone (#719 item 5); see it over a leg set
    with build.py --combo."""
    keys = []
    for f in range(n + 1):
        t = f / FPS
        c = at(k, f)
        hips, hips_rot = run_hips(t, period)
        p = {"hips": hips, "hips_rot": hips_rot, "spine": c["spine"], "chest": c["chest"],
             "upper": c["upper"]}
        run_legs(p, t, period)
        eyes(p, c["look_yaw"] if "look_yaw" in c else look_yaw, c.get("look_pitch", 0.0))
        hands(p, c["r"], c["r_elbow"], c["r_aim"], c["l"], c["l_elbow"], c["l_aim"])
        p["r_fingers"], p["l_fingers"] = c["r_fingers"], c["l_fingers"]
        keys.append((t, p, "linear"))
    return dict(action=action, duration=n / FPS, loop=False, keys=keys,
                marks={"release": release}, layer="upper", fix=dict(soften=30.0, keep=(0, hold)))


ON_RUN_N, ON_RUN_REL = 16, 8


def throw_on_run_tracks():
    """Upper body of the throw on the run; qb_throw_plant puts planted legs under it."""
    gather = lifted(0.0, 0.01, -0.03)
    return tracks(
        spine={0: (0, 0, 0), 2: (2, 0, -4), 5: (-2, -4, -22), 7: (-1, -2, -18), 8: (5, 4, 4),
               10: (8, 4, 12), 16: (2, 1, 2)},
        chest={0: (2, 2, 0), 2: (4, 1, -6), 5: (-3, -7, -30), 7: (0, -4, -24), 8: (9, 9, 6),
               10: (13, 7, 16), 16: (3, 2, 2)},
        upper={0: (0, 0, 0), 2: (1, 0, -4), 5: (-4, -4, -26), 7: (-1, -1, -20), 8: (6, 5, 6),
               10: (9, 3, 14), 16: (2, 0, 2)},
        look_pitch={0: 0.0, 5: 3.0, 8: 0.0, 16: 0.0},
        r={0: CARRY_R, 2: gather[0], 3: LIFT_1[0], 5: (-0.40, 0.11, 1.64), 7: (-0.41, 0.15, 1.66),
           8: (-0.24, -0.20, 1.80), 9: (-0.17, -0.43, 1.50), 11: (-0.06, -0.38, 1.22),
           16: (-0.14, -0.24, 1.30)},
        r_elbow={0: CARRY_R_ELBOW, 3: CARRY_R_ELBOW, 5: (-1, 0.15, -0.25), 7: (-1, -0.45, -0.1),
                 8: (-1, 0.0, -0.2), 9: (-0.8, 0.2, -0.8), 11: (-0.5, 0.4, -1), 16: (-0.7, 0.4, -1)},
        r_aim={0: CARRY_R_AIM, 3: CARRY_R_AIM, 5: AIM_COCK, 7: AIM_LAYBACK, 8: AIM_RELEASE, 9: AIM_SNAP,
               11: AIM_FINISH, 16: (0.2, -0.8, -0.5, -0.8, 0.0, -0.3)},
        l={0: CARRY_L, 2: gather[1], 3: LIFT_1[1], 6: (0.55, -0.16, 1.34), 7: (0.54, -0.18, 1.30),
           8: (0.36, -0.10, 1.14), 10: (0.31, 0.04, 1.08), 16: (0.27, -0.20, 1.08)},
        l_elbow={0: CARRY_L_ELBOW, 2: CARRY_L_ELBOW, 3: LIFT_L_ELBOW, 6: (0.1, 0.3, -1), 7: (0.4, 0.3, -1),
                 8: (0.7, 1, -0.6), 10: (0.5, 1, -0.5), 16: (0.6, 0.6, -0.8)},
        l_aim={0: CARRY_L_AIM, 3: CARRY_L_AIM, 6: L_POINT, 7: L_POINT, 8: L_TUCK, 16: L_TUCK},
        r_fingers={0: CARRY_FINGERS, 7: CARRY_FINGERS, 8: 0.7, 9: 0.4, 16: 1.0},
        l_fingers={0: CARRY_FINGERS, 3: CARRY_FINGERS, 6: 0.3, 7: 0.4, 8: 1.6, 16: 1.2},
    )


def qb_throw_on_run():
    """Throw on the run: the legs keep running (they come from the run clips in
    game). He gathers the ball into both hands at his chest, lifts it by the ear
    as the shoulders coil back and the off arm reaches at the target, then the
    chest whips through and releases at frame 8 over the top; the arm finishes
    across the body and both hands come back in front."""
    return upper_body_clip("QBThrowOnRun", ON_RUN_N, SCRAMBLE_T, ON_RUN_REL, throw_on_run_tracks(), 0.0, 3)


PLANT_SPEED = 3.0      # m/s the body is taken to drift at while a plant foot is down
PLANT_WINDUP_S = tuning.value("data/rules/ball_tuning.tres", "throw_windup_s")  # the game's windup the plant's timing is made for
PLANT_WHIP_S = tuning.const_value("scripts/player/player_visual.gd", "THROW_CLIP_WHIP_S")  # the last part of the windup the game plays at the clip's own speed


def plant_real_s(f):
    """Seconds into a PLANT_WINDUP_S throw at which the game shows clip frame f.
    The game stretches the clip's lift to fill the windup, plays the last
    PLANT_WHIP_S before the release at the clip's own speed, and everything
    after the release at the clip's own speed (PlayerVisual.throw_clip_time)."""
    t, rel = f / FPS, ON_RUN_REL / FPS
    lift_clip, lift_real = rel - PLANT_WHIP_S, PLANT_WINDUP_S - PLANT_WHIP_S
    if t <= lift_clip:
        return t * lift_real / lift_clip
    if t <= rel:
        return lift_real + (t - lift_clip)
    return PLANT_WINDUP_S + (t - rel)


def plant_sweep(x, y_land, f_land, f_lift):
    """Per-frame ball-of-foot keys for a planted foot: it lands at (x, y_land) on
    frame f_land and slides back under a body drifting at PLANT_SPEED, in the
    game's own time, until frame f_lift."""
    t0 = plant_real_s(f_land)
    return {f: (x, y_land + PLANT_SPEED * (plant_real_s(f) - t0)) for f in range(f_land, f_lift + 1)}


def qb_throw_plant():
    """Legs for the throw on the run with a plant (the upper body is the throw on
    the run's, and in game UpperBodyLayer plays that over this). He is braking
    hard through the first frames, so no foot is down: a gather hop off the left
    foot. The right foot lands toes out at frame 4 once he is down to a drift, the
    hips sink and open, the left steps at the target and lands at frame 7, he
    throws over it at frame 8, and the right leg swings through to land at 14 as
    the left pushes off, back in his run by the end.

    Planted feet slide back at PLANT_SPEED in the game's time (plant_real_s). In
    game FootLock pins them to the turf, so a body faster or slower than
    PLANT_SPEED still leaves them where they landed."""
    n, rel = ON_RUN_N, ON_RUN_REL
    k = throw_on_run_tracks()
    r_ball = {0: (-0.11, -0.10), 2: (-0.14, -0.30)}
    r_ball.update(plant_sweep(-0.16, -0.34, 4, 9))
    r_ball.update({11: (-0.13, 0.02), 13: (-0.11, -0.32)})
    r_ball.update(plant_sweep(-0.10, -0.36, 14, 16))
    l_ball = {0: (0.10, 0.30), 2: (0.11, 0.26), 4: (0.12, 0.04), 6: (0.12, -0.38)}
    l_ball.update(plant_sweep(0.12, -0.46, 7, 14))
    l_ball.update({15: (0.12, 0.30), 16: (0.11, 0.34)})
    legs = tracks(
        hips={0: (0.0, 0.03, 0.88), 2: (-0.01, 0.05, 0.895), 4: (-0.03, 0.07, 0.83), 5: (-0.03, 0.06, 0.805),
              7: (-0.01, 0.01, 0.82), 8: (0.03, -0.05, 0.845), 12: (0.02, -0.02, 0.875), 16: (0.0, 0.03, 0.88)},
        hips_rot={0: (12, 0, 0), 4: (2, -4, -22), 7: (5, -1, -16), 8: (12, 4, -2), 11: (15, 3, 7),
                  16: (12, 0, 0)},
        r_ball=r_ball,
        r_yaw={0: -8.0, 3: -34.0, 4: -38.0, 8: -34.0, 9: -30.0, 11: -10.0, 16: -4.0},
        r_raise={0: 10.0, 3: 0.0, 6: 0.0, 8: 24.0, 9: 40.0, 11: 30.0, 13: 6.0, 14: 0.0, 16: 10.0},
        r_lift={0: 0.12, 2: 0.10, 3: 0.05, 4: 0.0, 9: 0.0, 10: 0.08, 11: 0.16, 13: 0.06, 14: 0.0, 16: 0.0},
        l_ball=l_ball,
        l_yaw={0: 4.0, 5: -10.0, 7: -12.0, 12: -4.0, 16: 4.0},
        l_raise={0: 35.0, 2: 40.0, 5: 8.0, 7: 0.0, 11: 0.0, 13: 12.0, 14: 30.0, 16: 40.0},
        l_lift={0: 0.10, 2: 0.16, 4: 0.14, 6: 0.07, 7: 0.0, 14: 0.0, 15: 0.06, 16: 0.12},
        r_knee={0: yaw_dir(-8, 0.4), 4: yaw_dir(-38, 0.1), 8: yaw_dir(-30, 0.0), 11: yaw_dir(-10, 0.4),
                16: yaw_dir(-4, 0.3)},
        l_knee={0: yaw_dir(4, 0.0), 4: yaw_dir(-8, 0.5), 7: yaw_dir(-12, 0.1), 16: yaw_dir(4, 0.0)},
    )
    keys = []
    for f in range(n + 1):
        c, g = at(k, f), at(legs, f)
        p = {"hips": g["hips"], "hips_rot": g["hips_rot"], "spine": c["spine"], "chest": c["chest"],
             "upper": c["upper"]}
        for side in ("l", "r"):
            ank, frot = on_ball(g[side + "_ball"], g[side + "_yaw"], g[side + "_raise"])
            lift = g[side + "_lift"]
            p[side + "_foot"] = (ank[0], ank[1], ank[2] + lift)
            p[side + "_foot_rot"] = frot
            p[side + "_toes_free"] = 1.0 if lift > 0.005 else 0.0
            p[side + "_knee"] = g[side + "_knee"]
        eyes(p, 0.0, c.get("look_pitch", 0.0))
        hands(p, c["r"], c["r_elbow"], c["r_aim"], c["l"], c["l_elbow"], c["l_aim"])
        p["r_fingers"], p["l_fingers"] = c["r_fingers"], c["l_fingers"]
        keys.append((f / FPS, p, "linear"))
    return dict(action="QBThrowPlant", duration=n / FPS, loop=False, keys=keys,
                marks={"release": rel}, fix=dict(soften=30.0, plant=True, keep=(0, 3)))


def qb_pitch_lateral():
    """Option pitch: on the run, the right hand pushes the ball off the
    collarbone out to the right and a little back, thumb turning down, and
    follows through at the trailing back; released at frame 4. The left arm
    lets go and swings out for balance. Upper-body friendly like the run throw."""
    n, rel = 9, 4
    k = tracks(
        spine={0: (0, 0, 0), 2: (1, 0, 5), 4: (2, -3, -8), 6: (2, -4, -12), 9: (1, -1, -4)},
        chest={0: (2, 2, 0), 2: (3, 2, 8), 4: (4, -6, -12), 6: (4, -7, -16), 9: (3, -2, -6)},
        upper={0: (0, 0, 0), 2: (1, 0, 4), 4: (2, -4, -8), 6: (2, -4, -10), 9: (1, -1, -3)},
        look_yaw={0: 0.0, 2: -40.0, 4: -75.0, 7: -75.0, 9: -40.0},
        r={0: CARRY_R, 2: (-0.18, -0.24, 1.27), 3: (-0.36, -0.30, 1.23), 4: (-0.52, -0.25, 1.22),
           6: (-0.60, -0.10, 1.22), 9: (-0.36, -0.12, 1.10)},
        r_elbow={0: CARRY_R_ELBOW, 2: (-0.6, 0.6, -1), 3: (-0.3, 0.8, -1), 4: (-0.2, 0.6, -1),
                 6: (-0.1, 0.4, -1), 9: (-0.4, 0.8, -1)},
        r_aim={0: CARRY_R_AIM, 2: (0.0, -0.8, 0.6, -1.0, 0.0, 0.0), 4: (-0.2, -0.8, -0.5, -1.0, 0.3, 0.0),
               6: (-0.7, -0.2, -0.6, 0.0, 0.7, -0.7), 9: (0.1, -0.9, -0.4, -0.9, 0.0, 0.3)},
        l={0: CARRY_L, 2: (-0.02, -0.36, 1.22), 4: (0.30, -0.12, 1.10), 6: (0.36, 0.04, 1.06),
           9: (0.28, -0.20, 1.04)},
        l_elbow={0: CARRY_L_ELBOW, 2: (0.9, -0.1, -0.8), 4: (0.8, 0.6, -0.6), 6: (0.6, 1, -0.5),
                 9: (0.6, 0.6, -0.8)},
        l_aim={0: CARRY_L_AIM, 2: (-0.2, -0.9, 0.2, -0.3, 0.3, 0.9), 4: L_TUCK, 9: L_TUCK},
        r_fingers={0: CARRY_FINGERS, 3: CARRY_FINGERS, 4: 0.6, 5: 0.3, 9: 0.9},
        l_fingers={0: CARRY_FINGERS, 2: 0.8, 4: 0.6, 9: 1.0},
    )
    return upper_body_clip("QBPitchLateral", n, 0.4, rel, k, 0.0, 2)


CLIPS = {
    "qb_dropback": qb_dropback,
    "qb_throw_bullet": qb_throw_bullet,
    "qb_throw_lob": qb_throw_lob,
    "qb_throw_on_run": qb_throw_on_run,
    "qb_throw_plant": qb_throw_plant,
    "qb_pitch_lateral": qb_pitch_lateral,
    "qb_pocket_shuffle_right": qb_pocket_shuffle_right,
    "qb_pocket_shuffle_left": qb_pocket_shuffle_left,
    "qb_scramble_run": qb_scramble_run,
    "qb_pocket_move": qb_pocket_move,
    "qb_pocket_set": qb_pocket_set,
}
