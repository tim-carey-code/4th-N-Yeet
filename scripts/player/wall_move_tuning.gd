# Wall run, wall jump, wall catch and chain-link bounce values (issues #29, #32). Starting values
# come from docs/gdd/04-field-walls-and-physics.md (wall jump extra height,
# corners) and docs/gdd/05-core-gameplay-and-controls.md (under 45 degrees,
# 2 to 3 steps). Values marked "Guess" have no GDD number yet; the
# game-designer owns the data file, data/players/wall_move_tuning.tres.
# Ratings (Jumping) do not change these yet.
class_name WallMoveTuning
extends Resource

## A wall run starts only when the run meets the wall at under this angle, in
## degrees: 0 is running alongside it, 90 is straight into it (GDD 05: 45).
@export var max_approach_angle_deg: float = 0.0
## How far a run may be heading away from the wall and still start a wall run,
## in degrees (the negative side of the approach angle).
## Guess (GDD has no value), game-designer to tune.
@export var max_departure_angle_deg: float = 0.0
## "Sprint at a wall": the player must be at or over this share of top speed.
## Guess (GDD has no value), game-designer to tune.
@export var min_speed_share: float = 0.0
## Largest gap between the body and the wall that still counts as "at the
## wall", in meters. Guess (GDD has no value), game-designer to tune.
@export var wall_reach_m: float = 0.0
## How long a wall run lasts, in seconds. GDD 05 says 2 to 3 steps; at a sprint
## that is about 0.2 s a step. Guess, game-designer to tune.
@export var wall_run_duration_s: float = 0.0
## Highest the feet get above the turf during a wall run, in meters. The run is
## an arc that peaks halfway and lands at the end.
## Guess (GDD has no value), game-designer to tune.
@export var wall_run_peak_height_m: float = 0.0
## Height of an ordinary standing jump, in meters. The wall jump is this plus
## wall_jump_extra_height_m. The standing jump and hurdle (#119) use it too. Guess (GDD gives hand reach, not jump height).
@export var standing_jump_height_m: float = 0.0
## Extra height a wall jump gains over a standing jump, in meters (GDD 04: +1.2,
## fixed, plus the Jumping rating later).
@export var wall_jump_extra_height_m: float = 0.0
## Extra height a carrier's hurdle gains over a standing jump, in meters, so he clears a
## diving or low defender (#517 playtest: the plain standing jump looked too low). Guess.
@export var hurdle_extra_height_m: float = 0.0
## Angle the wall jump kicks off the wall at, in degrees from the wall's face.
## Guess (GDD says "at an angle"), game-designer to tune.
@export var wall_jump_angle_deg: float = 0.0
## Share of the wall-run horizontal speed kept on a wall jump (0..1).
@export var wall_jump_speed_scale: float = 0.0
## Cap on the flat kick-off speed of a wall jump, so a turbo run does not fly
## much further than a plain one. 0 means no cap. Guess.
@export var wall_jump_max_flat_mps: float = 0.0
## Share of the turbo bar a wall jump refunds (0 to 1, #460). Guess.
@export var wall_jump_turbo_refund: float = 0.0
## Share of the into-the-fence speed a chain-link fence sends back (0 = dead
## stop, 1 = full bounce). Guess (GDD has no value), game-designer to tune.
@export var fence_bounce: float = 0.0
## Slower than this into a chain-link fence, in m/s, and the player just stops
## against it with no bounce or rattle. Guess, game-designer to tune.
@export var fence_min_bounce_speed_mps: float = 0.0
## Wall catch (#32): extra hand reach while leaping off a wall plant, in meters,
## on top of the standing reach (GDD 05: +1.2).
@export var wall_catch_reach_bonus_m: float = 0.0
## Largest gap between the body and the wall that still lets a receiver plant
## for a wall catch, in meters. Guess (GDD has no value), game-designer to tune.
@export var wall_catch_range_m: float = 0.0
## Turbo + Jump near a wall (#259): how far from the wall the assisted wall jump
## still starts, in meters. Wider than wall_reach_m, but not so wide that the
## player springs at a wall from across the pitch. Also the reach of a mid-air
## Jump kick-off while Turbo is held.
@export var wall_assist_reach_m: float = 0.0
## Turbo + Jump (#259): seconds of quick wall steps before the player springs
## off on their own. Must be shorter than wall_run_duration_s.
@export var wall_assist_steps_s: float = 0.0
## Wall catch on the run: a receiver already running along the wall runs up it
## first, then springs off and snaps toward the pass. Fewest seconds of wall run
## before that spring. Guess, game-designer to tune.
@export var wall_catch_run_min_s: float = 0.0
## Longest wall catch run, in seconds: with a pass further off than that the run
## is stretched to wait for it, up to this. Guess, game-designer to tune.
@export var wall_catch_run_max_s: float = 0.0
## A pass arriving sooner than this (seconds) leaves no time for the run, so the
## receiver plants and leaps in place instead. Guess, game-designer to tune.
@export var wall_catch_min_lead_s: float = 0.0
## A CPU player starts the climb only when the pass is this close (seconds to
## arrival), so his wall run is about the normal length and not a long one that
## waits for the pass. A human chooses his own moment. Guess, game-designer to tune.
@export var wall_catch_cpu_start_s: float = 0.0
## In the air the leap keeps steering toward the point of the pass it is meeting,
## but gently: the flat velocity changes by at most this many m/s per second.
## Guess, game-designer to tune.
@export var wall_catch_steer_accel_mps2: float = 0.0
## Fastest flat speed of the spring toward the pass, in m/s. Guess,
## game-designer to tune.
@export var wall_catch_snap_speed_mps: float = 0.0


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if max_approach_angle_deg <= 0.0 or max_approach_angle_deg > 90.0:
		errors.append("max approach angle must be over 0 and at most 90 degrees")
	if max_departure_angle_deg < 0.0 or max_departure_angle_deg > 90.0:
		errors.append("max departure angle must be 0 to 90 degrees")
	if min_speed_share < 0.0 or min_speed_share > 1.0:
		errors.append("min speed share must be between 0 and 1")
	if wall_reach_m <= 0.0:
		errors.append("wall reach must be positive")
	if wall_run_duration_s <= 0.0:
		errors.append("wall run duration must be positive")
	if wall_run_peak_height_m < 0.0:
		errors.append("wall run peak height cannot be negative")
	if standing_jump_height_m < 0.0:
		errors.append("standing jump height cannot be negative")
	if wall_jump_extra_height_m < 0.0:
		errors.append("wall jump extra height cannot be negative")
	if hurdle_extra_height_m < 0.0:
		errors.append("hurdle extra height cannot be negative")
	if wall_jump_angle_deg <= 0.0 or wall_jump_angle_deg >= 90.0:
		errors.append("wall jump angle must be between 0 and 90 degrees")
	if wall_jump_speed_scale <= 0.0 or wall_jump_speed_scale > 1.0:
		errors.append("wall jump speed scale must be over 0 and at most 1")
	if wall_jump_max_flat_mps < 0.0:
		errors.append("wall jump max flat speed cannot be negative")
	if wall_jump_turbo_refund < 0.0 or wall_jump_turbo_refund > 1.0:
		errors.append("wall jump turbo refund must be between 0 and 1")
	if fence_bounce < 0.0 or fence_bounce > 1.0:
		errors.append("fence bounce must be between 0 and 1")
	if fence_min_bounce_speed_mps < 0.0:
		errors.append("fence min bounce speed cannot be negative")
	if wall_catch_reach_bonus_m < 0.0:
		errors.append("wall catch reach bonus cannot be negative")
	if wall_catch_range_m <= 0.0:
		errors.append("wall catch range must be positive")
	if wall_assist_reach_m < wall_reach_m:
		errors.append("wall assist reach must be at least the wall reach")
	if wall_assist_steps_s <= 0.0 or wall_assist_steps_s >= wall_run_duration_s:
		errors.append("wall assist steps must be over 0 and shorter than the wall run")
	if wall_catch_run_min_s <= 0.0 or wall_catch_run_min_s >= wall_run_duration_s:
		errors.append("wall catch run minimum must be over 0 and shorter than the wall run")
	if wall_catch_run_max_s < wall_run_duration_s:
		errors.append("wall catch run maximum must be at least the wall run duration")
	if wall_catch_min_lead_s <= wall_catch_run_min_s:
		errors.append("wall catch minimum lead must be longer than the wall catch run minimum")
	if wall_catch_cpu_start_s < wall_catch_min_lead_s:
		errors.append("wall catch CPU start must be at least the wall catch minimum lead")
	if wall_catch_steer_accel_mps2 < 0.0:
		errors.append("wall catch steer acceleration cannot be negative")
	if wall_catch_snap_speed_mps <= 0.0:
		errors.append("wall catch snap speed must be positive")
	return errors
