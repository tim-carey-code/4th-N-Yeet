# Turns ratings into gameplay tuning values (issue #168, GDD 04 and 08). A
# rating of 40 maps to the "worst" end, 99 to the "best" end, linearly. With no
# PlayerData every function returns the caller's existing default, so matches
# without a roster behave as before. Data file: data/players/rating_mapping.tres.
class_name RatingMapping
extends Resource

## Top speed at Speed 40 and 99 (GDD 04: 6.5 to 9.0 m/s).
@export var top_speed_mps_min: float = 0.0
@export var top_speed_mps_max: float = 0.0
## Seconds to top speed at Acceleration 40 and 99 (GDD 04: 1.8 to 0.8).
@export var time_to_top_speed_s_slowest: float = 0.0
@export var time_to_top_speed_s_fastest: float = 0.0
## Weight that counts as "average" and how much heavier players accelerate
## slower: share of time added per +100 lb (GDD 08: heavy = slower to accelerate).
@export var average_weight_lb: float = 0.0
@export var weight_accel_penalty_per_100lb: float = 0.0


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


## A copy of `base` with this player's speed and acceleration. `base` itself is
## never changed (it is a shared resource). Null player returns `base`.
func movement_tuning_for(base: MovementTuning, player: PlayerData) -> MovementTuning:
	if player == null or base == null:
		return base
	var t := base.duplicate() as MovementTuning
	t.top_speed_mps = top_speed_mps(player, base.top_speed_mps)
	t.time_to_top_speed_s = time_to_top_speed_s(player, base.time_to_top_speed_s)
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
	if average_weight_lb <= 0.0:
		errors.append("average weight must be positive")
	if weight_accel_penalty_per_100lb < 0.0:
		errors.append("weight penalty cannot be negative")
	return errors
