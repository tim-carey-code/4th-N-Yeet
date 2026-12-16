# Turns ratings into gameplay tuning values (issue #168, GDD 04 and 08). A
# rating of 40 maps to the "worst" end, 99 to the "best" end, linearly. With no
# PlayerData the movement tuning remains the caller's base resource.
# Data file: data/players/rating_mapping.tres.
class_name RatingMapping
extends Resource

## Top speed at Speed 40 and 99 (GDD 04: 6.5 to 9.0 m/s).
@export var top_speed_mps_min: float = 0.0
@export var top_speed_mps_max: float = 0.0
## Seconds to top speed at Acceleration 40 and 99 (GDD 04: 1.8 to 0.8).
@export var time_to_top_speed_s_slowest: float = 0.0
@export var time_to_top_speed_s_fastest: float = 0.0
## Running cut turn rate and speed retention at Agility 40 and 99.
@export var cut_turn_rate_deg_s_min: float = 540.0
@export var cut_turn_rate_deg_s_max: float = 1080.0
@export var cut_speed_retention_min: float = 0.65
@export var cut_speed_retention_max: float = 0.92
## Turbo carve width at Agility 40 and 99 (#492), as the share of the cut turn rate kept at
## full turbo speed. Both 0 keeps the base tuning's sprint_turn_rate_scale.
@export var sprint_turn_rate_scale_min: float = 0.0
@export var sprint_turn_rate_scale_max: float = 0.0
## Weight that counts as "average" and how much heavier players accelerate
## slower: share of time added per +100 lb (GDD 08: heavy = slower to accelerate).
@export var average_weight_lb: float = 0.0
@export var weight_accel_penalty_per_100lb: float = 0.0
## Body build (#793): how much wider than average a heavy player stands and how much
## slimmer a light one does, as a width scale per 100 lb off average_weight_lb, kept
## inside build_width_min..build_width_max. 0 per 100 lb leaves every body the same.
@export var build_width_per_100lb: float = 0.0
@export var build_width_min: float = 1.0
@export var build_width_max: float = 1.0


## 0..1 for a rating (40 -> 0, 99 -> 1).
static func rating_share(rating: int) -> float:
	return clampf(float(rating - PlayerData.RATING_MIN) / float(PlayerData.RATING_MAX - PlayerData.RATING_MIN), 0.0, 1.0)


func top_speed_mps(player: PlayerData, fallback: float) -> float:
	if player == null:
		return fallback
	return lerpf(top_speed_mps_min, top_speed_mps_max, rating_share(player.speed))


func time_to_top_speed_s(player: PlayerData, fallback: float) -> float:
	if player == null:
		return fallback
	var t := lerpf(time_to_top_speed_s_slowest, time_to_top_speed_s_fastest, rating_share(player.acceleration))
	var extra_lb := float(player.weight_lb) - average_weight_lb
	return maxf(t * (1.0 + weight_accel_penalty_per_100lb * extra_lb / 100.0), 0.1)


## Width scale of this player's body from their weight (1.0 = the model as built).
func build_width_for(player: PlayerData) -> float:
	if player == null:
		return 1.0
	var extra_lb := float(player.weight_lb) - average_weight_lb
	return clampf(1.0 + build_width_per_100lb * extra_lb / 100.0, build_width_min, build_width_max)


## A copy of `base` with this player's speed, acceleration and cutting. `base` is
## never changed (it is a shared resource). Null player returns `base`.
func movement_tuning_for(base: MovementTuning, player: PlayerData) -> MovementTuning:
	if player == null or base == null:
		return base
	var t := base.duplicate() as MovementTuning
	t.top_speed_mps = top_speed_mps(player, base.top_speed_mps)
	t.time_to_top_speed_s = time_to_top_speed_s(player, base.time_to_top_speed_s)
	var agility := rating_share(player.agility)
	t.cut_turn_rate_deg_s = lerpf(cut_turn_rate_deg_s_min, cut_turn_rate_deg_s_max, agility)
	t.cut_speed_retention = lerpf(cut_speed_retention_min, cut_speed_retention_max, agility)
	if sprint_turn_rate_scale_max > 0.0:
		t.sprint_turn_rate_scale = lerpf(sprint_turn_rate_scale_min, sprint_turn_rate_scale_max, agility)
	return t


## Tackle inputs for a player at a given speed. Null player: the defaults.
func tackle_participant_for(player: PlayerData, speed_mps: float, default_mass_kg: float = 95.0) -> TackleParticipant:
	var p := TackleParticipant.new()
	p.speed_mps = speed_mps
	if player == null:
		p.mass_kg = default_mass_kg
		return p
	p.mass_kg = player.mass_kg()
	p.break_tackle = float(player.break_tackle)
	p.strength = float(player.strength)
	p.tackling = float(player.tackling)
	p.hit_power = float(player.hit_power)
	return p


## Sets a catcher's Catching rating from the player. Null player: unchanged.
func apply_to_catcher(catcher: BallCatcher, player: PlayerData) -> void:
	if catcher == null or player == null:
		return
	catcher.catching = player.catching


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if top_speed_mps_min <= 0.0 or top_speed_mps_max < top_speed_mps_min:
		errors.append("top speed range must be positive and min <= max")
	if time_to_top_speed_s_fastest <= 0.0 or time_to_top_speed_s_slowest < time_to_top_speed_s_fastest:
		errors.append("time to top speed range must be positive and fastest <= slowest")
	if not is_finite(cut_turn_rate_deg_s_min) or not is_finite(cut_turn_rate_deg_s_max) \
			or cut_turn_rate_deg_s_min <= 0.0 or cut_turn_rate_deg_s_max < cut_turn_rate_deg_s_min:
		errors.append("cut turn rate range must be finite, positive, and min <= max")
	if not is_finite(cut_speed_retention_min) or not is_finite(cut_speed_retention_max) \
			or cut_speed_retention_min <= 0.0 or cut_speed_retention_max > 1.0 \
			or cut_speed_retention_max < cut_speed_retention_min:
		errors.append("cut speed retention range must satisfy 0 < min <= max <= 1")
	var carve_off := sprint_turn_rate_scale_min == 0.0 and sprint_turn_rate_scale_max == 0.0
	if not carve_off and (not is_finite(sprint_turn_rate_scale_min) or not is_finite(sprint_turn_rate_scale_max)
			or sprint_turn_rate_scale_min <= 0.0 or sprint_turn_rate_scale_max > 1.0
			or sprint_turn_rate_scale_max < sprint_turn_rate_scale_min):
		errors.append("sprint turn rate scale range must be both 0 or satisfy 0 < min <= max <= 1")
	if average_weight_lb <= 0.0:
		errors.append("average weight must be positive")
	if weight_accel_penalty_per_100lb < 0.0:
		errors.append("weight penalty cannot be negative")
	if build_width_per_100lb < 0.0 or build_width_min <= 0.0 or build_width_max < build_width_min:
		errors.append("build width needs a non-negative slope and 0 < min <= max")
	return errors
