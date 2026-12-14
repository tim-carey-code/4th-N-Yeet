# Catch in stride (issue #232): which catches keep the receiver's momentum and
# which stop him. A clean catch (running with the ball, nobody on him, no wall
# leap) lets him run through it; a hard one (contested, ball behind or across
# him, wall leap) slows him. Every value is a Guess for the game-designer to
# tune in data/players/catch_stride_tuning.tres.
class_name CatchStrideTuning
extends Resource

## Slowest the receiver may be going and still catch in stride, in m/s. Slower
## than this he is standing and waiting for the ball. Guess.
@export var in_stride_min_speed_mps: float = 0.0
## Widest angle, in degrees, between the way he runs and the way the ball is
## travelling when it arrives, for an in-stride catch. 0 is the ball coming
## from behind him in his run direction, 90 is across him. Guess.
@export var in_stride_max_angle_deg: float = 0.0
## A defender this close to the catch, in meters, makes it a contested (hard)
## catch. Guess.
@export var contest_radius_m: float = 0.0
## In stride: share of his run speed he keeps carrying with a neutral stick
## right after the catch (0 to 1). Guess.
@export var in_stride_carry_share: float = 0.0
## In stride: seconds the carried momentum fades out over once the stick is
## neutral. A stick push takes over smoothly at once. Guess.
@export var carry_time_s: float = 0.0
## Hard catch: his speed right after the catch, as a share of what he had (0 to 1). Guess.
@export var hard_catch_speed_share: float = 0.0
## Hard catch: seconds he is held to hard_catch_speed_share of top speed
## while he gathers himself. Guess.
@export var hard_catch_recover_s: float = 0.0
## In-stride YAC burst (#462): speed multiplier applied for
## in_stride_yac_boost_s after a clean in-stride catch. Guess.
@export var in_stride_yac_boost_scale: float = 1.0
## Duration of the in-stride YAC speed burst, in seconds (0 disables). Guess.
@export var in_stride_yac_boost_s: float = 0.0
## Seconds after catching a forward pass during which a BIG_HIT can jar the
## ball loose as an incomplete knockout drop (#462). 0 disables. Guess.
@export var knockout_drop_window_s: float = 0.0
## Probability (0..1) that a BIG_HIT inside knockout_drop_window_s forces an
## incomplete knockout drop instead of a tackle/fumble. Guess.
@export var knockout_drop_chance: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if in_stride_min_speed_mps < 0.0:
		errors.append("in-stride minimum speed cannot be negative")
	if in_stride_max_angle_deg <= 0.0 or in_stride_max_angle_deg > 180.0:
		errors.append("in-stride max angle must be over 0 and at most 180 degrees")
	if contest_radius_m <= 0.0:
		errors.append("contest radius must be positive")
	if in_stride_carry_share < 0.0 or in_stride_carry_share > 1.0:
		errors.append("in-stride carry share must be between 0 and 1")
	if carry_time_s <= 0.0:
		errors.append("carry time must be positive")
	if hard_catch_speed_share < 0.0 or hard_catch_speed_share > 1.0:
		errors.append("hard catch speed share must be between 0 and 1")
	if hard_catch_recover_s < 0.0:
		errors.append("hard catch recovery cannot be negative")
	if hard_catch_speed_share >= in_stride_carry_share:
		errors.append("a hard catch must slow him more than an in-stride one")
	if in_stride_yac_boost_scale < 1.0:
		errors.append("in-stride YAC boost scale must be at least 1.0")
	if in_stride_yac_boost_s < 0.0:
		errors.append("in-stride YAC boost duration cannot be negative")
	if knockout_drop_window_s < 0.0:
		errors.append("knockout drop window cannot be negative")
	if knockout_drop_chance < 0.0 or knockout_drop_chance > 1.0:
		errors.append("knockout drop chance must be between 0 and 1")
	return errors
