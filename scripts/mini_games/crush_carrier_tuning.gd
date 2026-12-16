# Numbers for the Crush the Carrier street mini-game (free-for-all: whoever
# holds the ball is hunted by everyone else). The data lives in
# data/rules/crush_carrier_tuning.tres. Every value here is a first guess for
# Tim's playtest.
class_name CrushCarrierTuning
extends Resource

@export_group("Round")
## Players on the field, the human included. Each one plays for himself.
@export_range(2, 8) var player_count: int = 6
## Round length in seconds.
@export var round_sec: float = 90.0
## Players start on a ring this far from the ball, which drops at midfield.
@export var spawn_radius_m: float = 9.0
## The ball is dropped from this height at the start and after it leaves the arena.
@export var drop_height_m: float = 3.0
## Seconds before a ball that left the arena is dropped again at midfield.
@export var respawn_delay_sec: float = 0.8
## Turbo bar refilled per second for everyone but the ball carrier, on top of
## the walk refill: the round has no breaks between plays, so the bar needs a
## way back. The carrier's bar does not refill: he tires, the hunters do not.
@export var turbo_refill_per_sec: float = 0.1

@export_group("Carrying")
## The ball carrier runs at this share of his top speed: the ball slows you down,
## so moves (juke, spin, stiff arm, hurdle) are how you stay alive.
@export var carrier_speed_scale: float = 0.92
## Points per second while holding the ball, from the moment it is picked up.
@export var carry_points_per_sec: float = 2.0
## Extra points per second added for every second held in one run.
@export var carry_ramp_per_sec: float = 0.25
## The ramp stops growing after this many seconds held.
@export var carry_ramp_cap_sec: float = 8.0

@export_group("Hits")
## Points to the hitter for each down outcome.
@export var points_wrap: int = 10
@export var points_big_hit: int = 25
@export var points_wall_slam: int = 10
## Points to the hitter who knocks the ball loose (tackle fumble or strip).
@export var points_forced_fumble: int = 20
## Extra points by hit tier (LIGHT, SOLID, HEAVY, MONSTER), on top of the down.
@export var points_by_tier: Array[int] = [0, 5, 10, 20]
## Points to the carrier when he beats a tackle (broken tackle, juke, spin, hurdle).
@export var points_beat_tackle: int = 8
## Multiplies points_beat_tackle when the carrier beat it with a style move.
@export var style_beat_multiplier: float = 2.0

@export_group("After a hit")
## Seconds a tackled carrier stays down before he gets up and plays again.
@export var carrier_down_sec: float = 1.6
## Seconds a wrap tackler stays down after riding the carrier to the turf.
@export var tackler_down_sec: float = 1.0
## Seconds a tackled carrier cannot pick the ball back up, counted from the hit.
@export var carrier_pickup_lock_sec: float = 2.4
## Seconds the hitter cannot pick the ball up, counted from the hit.
@export var tackler_pickup_lock_sec: float = 0.6
## The ball pops out of a downed carrier: flat speed range and upward pop, m/s.
@export var pop_flat_min_mps: float = 3.0
@export var pop_flat_max_mps: float = 6.0
@export var pop_up_mps: float = 4.5

@export_group("CPU")
## A CPU hunter never starts a tackle lunge farther than this from the carrier, m.
## Closer when the carrier runs away from him (see CrushCarrierBrain.lunge_reach).
@export var cpu_lunge_range_m: float = 3.4
## CPU hunters give a man who just scooped the ball this many seconds before
## they tackle, so a pickup is not an instant pile-on. The human may still hit.
@export var cpu_pickup_grace_sec: float = 0.5
## Chance per lunge that a CPU with Turbo left goes for a big hit instead of a wrap.
@export var cpu_big_hit_chance: float = 0.45
## Chance per lunge that a CPU dives instead.
@export var cpu_dive_chance: float = 0.15
## Seconds between CPU tackle tries, random in this range.
@export var cpu_tackle_think_min_sec: float = 0.25
@export var cpu_tackle_think_max_sec: float = 0.6
## A CPU carrier tries a move when the nearest hunter is this close and closing, m.
@export var cpu_move_range_m: float = 3.2
## Chance per decision that a CPU carrier uses a move when a hunter is in range.
@export var cpu_move_chance: float = 0.55
## Chance that a CPU carrier's move is a style move (Style modifier held).
@export var cpu_style_chance: float = 0.3
## Seconds between CPU carrier move decisions.
@export var cpu_move_think_sec: float = 0.35
## A CPU hunter saves his Turbo for the last this-many meters to the carrier.
@export var cpu_hunter_turbo_range_m: float = 8.0
## A CPU carrier uses Turbo when a hunter is inside this distance, m.
@export var cpu_turbo_range_m: float = 7.0
## A CPU carrier steers away from a wall when inside this distance of it, m.
@export var cpu_wall_margin_m: float = 4.0
## CPU hunters fan out this far to each side of the carrier's path while they
## are farther than cpu_flank_close_m, then close straight in.
@export var cpu_flank_width_m: float = 4.0
@export var cpu_flank_close_m: float = 4.0
## How far ahead CPU hunters lead the carrier: seconds per meter of distance,
## up to cpu_lead_max_sec, so far hunters cut him off instead of trailing.
@export var cpu_lead_per_m: float = 0.08
@export var cpu_lead_max_sec: float = 1.0

@export_group("Medals")
## The human's final score for each medal.
@export var bronze_score: int = 60
@export var silver_score: int = 120
@export var gold_score: int = 200


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if player_count < 2:
		errors.append("player_count must be at least 2")
	if round_sec <= 0.0:
		errors.append("round_sec must be positive")
	if spawn_radius_m <= 0.0:
		errors.append("spawn_radius_m must be positive")
	if carry_points_per_sec < 0.0 or carry_ramp_per_sec < 0.0 or carry_ramp_cap_sec < 0.0:
		errors.append("carry values cannot be negative")
	if points_wrap < 0 or points_big_hit < 0 or points_wall_slam < 0 or points_forced_fumble < 0 \
			or points_beat_tackle < 0:
		errors.append("point values cannot be negative")
	if points_by_tier.size() != HitTier.COUNT:
		errors.append("points_by_tier needs one value per hit tier")
	if carrier_speed_scale <= 0.0:
		errors.append("carrier_speed_scale must be positive")
	if pop_flat_max_mps < pop_flat_min_mps:
		errors.append("pop_flat_max_mps must be at least pop_flat_min_mps")
	if cpu_tackle_think_max_sec < cpu_tackle_think_min_sec:
		errors.append("cpu_tackle_think_max_sec must be at least cpu_tackle_think_min_sec")
	if bronze_score < 0 or silver_score < bronze_score or gold_score < silver_score:
		errors.append("medal scores must be non-negative and ascending")
	return errors


## Translation key of the medal for the human's score.
func medal_key_for(score: int) -> StringName:
	if score >= gold_score:
		return &"HUD_MINIGAME_TIER_GOLD"
	if score >= silver_score:
		return &"HUD_MINIGAME_TIER_SILVER"
	if score >= bronze_score:
		return &"HUD_MINIGAME_TIER_BRONZE"
	return &"HUD_MINIGAME_TIER_NONE"
