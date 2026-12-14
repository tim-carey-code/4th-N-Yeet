# The QB's 3 / 5 / 7-step dropback and pocket stance (issue #439). Depths are in
# yards behind where he lines up, shortened and quickened for the small arena.
# Footwork values only change how the drop looks: tune them by eye in a live match.
class_name QBDropTuning
extends Resource

## How deep a 3, 5 and 7-step drop goes, yards behind the QB's spot.
@export var depth_3_yd: float = 2.0
@export var depth_5_yd: float = 3.0
@export var depth_7_yd: float = 4.0
## How fast the QB backpedals through the drop, yards per second. The footwork
## cadence follows from this: the steps are spread over the time the drop takes.
@export var drop_speed_yd_s: float = 9.0
## Fastest footfall rate the legs show, steps per second (a quick drop is over before
## all its steps would fit at the drop's own pace, so the legs shuffle at this rate).
@export var max_cadence: float = 11.0
## Yaw of the chest toward the throwing-arm sideline once set, degrees.
@export_range(0.0, 90.0) var stance_yaw_deg: float = 65.0
## Seconds the stance takes to turn in after the last step, and to turn out again.
@export var stance_in_s: float = 0.12
@export var stance_out_s: float = 0.10
## Hips open toward the throwing side on a 5 and 7-step drop, degrees.
@export_range(0.0, 60.0) var hip_open_deg: float = 28.0
## Thigh swing front to back and shin bend per step, as a share of a full aim.
@export_range(0.0, 1.0) var thigh_swing: float = 0.55
@export_range(0.0, 1.0) var shin_bend: float = 0.45
## Sideways cross of the feet on a 5 and 7-step drop, as a share of a full aim.
@export_range(0.0, 1.0) var crossover: float = 0.35
## A pocket QB moving more than this far off his facing (the cosine of the angle
## between his run and where he faces; -0.25 is about 105 degrees) backpedals with
## the dropback clip instead of the forward run (#654). The crossover clip (#704) is
## made for going back, so a slide closer to sideways shuffles instead (see Pocket
## shuffle).
@export_range(-1.0, 0.0) var backpedal_cos: float = -0.25
## Ground speed the dropback clip's steps were made for, in m/s: it plays at
## speed / this, from 1x up to backpedal_max_scale (#578, #654). The skip drop
## from #704 is made for 3.6 m/s (a 0.4 s loop). The cap is low (1.4x) so a fast
## drop slides a little instead of the feet going frantic (Tim's playtest, #704).
@export var backpedal_clip_base_mps: float = 3.6
@export var backpedal_max_scale: float = 1.4
## Slowest the dropback clip plays, as a share of its own speed (#704): below
## backpedal_clip_base_mps the steps slow down with the body instead of running
## at full pace on the spot.
@export_range(0.0, 1.0) var backpedal_min_scale: float = 0.5

@export_group("Pocket shuffle")
## A pocket QB moving sideways (facing upfield, not backpedaling, not yet turned to
## scramble) shuffles with the pocket shuffle clips (#704): square to the line,
## quick chop steps, ball high and ready. He shuffles when his sideways share of the
## run (the sine of its angle off his facing) is at least this.
@export_range(0.0, 1.0) var shuffle_sin: float = 0.6
## Ground speed the shuffle clips' steps were made for, m/s (0.8 m a 0.33 s loop),
## and the slowest and fastest they play, as a share of their own speed.
@export var shuffle_clip_base_mps: float = 3.0
@export_range(0.0, 1.0) var shuffle_min_scale: float = 0.5
@export var shuffle_max_scale: float = 2.2

@export_group("Scramble run")
## Ground speed the scramble run's steps were made for (two bounding steps a
## 0.73 s loop, each foot down for 0.9 m), and the slowest and fastest it plays, as
## a share of its own speed (#704). A planted foot stays still on the turf only
## while his speed is inside base x min to base x max; past the cap it slides. The
## clip's own cadence is slow (2.7 steps a second), so the cap can reach the
## fastest turbo run without the feet going frantic.
@export var scramble_clip_base_mps: float = 9.0
@export_range(0.0, 1.0) var scramble_min_scale: float = 0.4
@export var scramble_max_scale: float = 1.32

@export_group("Pocket move")
## Ground speed the pocket move clip's short steps were made for (#704), and the
## slowest and fastest it plays, as a share of its own speed.
@export var pocket_move_clip_base_mps: float = 2.4
@export_range(0.0, 1.0) var pocket_move_min_scale: float = 0.6
@export var pocket_move_max_scale: float = 1.15

@export_group("Throw clips")
## A QB throwing at or above this speed (m/s) and not set in the pocket throws on
## the run (#704): the upper-body clip over the legs' run. Slower, he plants and
## throws the bullet or the lob with his whole body.
@export var throw_on_run_min_mps: float = 2.0
## Throwing on the run his hips turn at most this far toward the target (#704);
## the chest twist turns the rest, so his legs keep running where he goes.
@export_range(0.0, 180.0) var throw_on_run_body_turn_deg: float = 25.0


## Yards of drop for a step count (3, 5 or 7); 0 for anything else.
func depth_yd(steps: int) -> float:
	match steps:
		3:
			return depth_3_yd
		5:
			return depth_5_yd
		7:
			return depth_7_yd
	return 0.0


## Seconds a drop takes: its depth at the drop speed.
func drop_seconds(steps: int) -> float:
	return depth_yd(steps) / drop_speed_yd_s if drop_speed_yd_s > 0.0 else 0.0


## Footfalls per second for a step count: its steps spread over the drop's time,
## no faster than max_cadence.
func cadence(steps: int) -> float:
	var s := drop_seconds(steps)
	return minf(float(steps) / s, max_cadence) if s > 0.0 else 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not (depth_3_yd > 0.0 and depth_3_yd < depth_5_yd and depth_5_yd < depth_7_yd):
		errors.append("drop depths must be above 0 and grow from 3 to 5 to 7 steps")
	if not is_finite(drop_speed_yd_s) or drop_speed_yd_s <= 0.0:
		errors.append("drop_speed_yd_s must be above 0")
	if not is_finite(max_cadence) or max_cadence <= 0.0:
		errors.append("max_cadence must be above 0")
	if stance_in_s <= 0.0 or stance_out_s <= 0.0:
		errors.append("stance_in_s and stance_out_s must be above 0")
	if not is_finite(backpedal_cos) or backpedal_cos < -1.0 or backpedal_cos > 0.0:
		errors.append("backpedal_cos must be between -1 and 0")
	if not is_finite(backpedal_clip_base_mps) or backpedal_clip_base_mps <= 0.0:
		errors.append("backpedal_clip_base_mps must be above 0")
	if not is_finite(backpedal_max_scale) or backpedal_max_scale < 1.0:
		errors.append("backpedal_max_scale must be at least 1")
	if not is_finite(backpedal_min_scale) or backpedal_min_scale <= 0.0 or backpedal_min_scale > 1.0:
		errors.append("backpedal_min_scale must be above 0 and at most 1")
	if not is_finite(shuffle_sin) or shuffle_sin < 0.0 or shuffle_sin > 1.0:
		errors.append("shuffle_sin must be between 0 and 1")
	if not is_finite(shuffle_clip_base_mps) or shuffle_clip_base_mps <= 0.0:
		errors.append("shuffle_clip_base_mps must be above 0")
	if not is_finite(shuffle_min_scale) or shuffle_min_scale <= 0.0 \
			or not is_finite(shuffle_max_scale) or shuffle_max_scale < maxf(shuffle_min_scale, 1.0):
		errors.append("shuffle_min_scale must be above 0 and shuffle_max_scale at least 1 and the min")
	if not is_finite(scramble_clip_base_mps) or scramble_clip_base_mps <= 0.0:
		errors.append("scramble_clip_base_mps must be above 0")
	if not is_finite(scramble_min_scale) or scramble_min_scale <= 0.0 \
			or not is_finite(scramble_max_scale) or scramble_max_scale < maxf(scramble_min_scale, 1.0):
		errors.append("scramble_min_scale must be above 0 and scramble_max_scale at least 1 and the min")
	if not is_finite(pocket_move_clip_base_mps) or pocket_move_clip_base_mps <= 0.0:
		errors.append("pocket_move_clip_base_mps must be above 0")
	if not is_finite(pocket_move_min_scale) or pocket_move_min_scale <= 0.0 \
			or not is_finite(pocket_move_max_scale) or pocket_move_max_scale < maxf(pocket_move_min_scale, 1.0):
		errors.append("pocket_move_min_scale must be above 0 and pocket_move_max_scale at least 1 and the min")
	if not is_finite(throw_on_run_min_mps) or throw_on_run_min_mps < 0.0:
		errors.append("throw_on_run_min_mps must not be negative")
	return errors
