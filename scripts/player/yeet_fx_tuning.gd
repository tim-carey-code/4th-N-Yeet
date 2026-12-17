# Look of a player in Yeet mode (issue #813, Haymaker): glowing ribbon trails off the
# feet, hands and ball, hot afterimage ghosts, sparks and dust on cuts and stops,
# embers off the feet, a glow pool on the turf and the rim glow's heat. Only looks;
# no gameplay reads it. The ghost cadence (interval, lifetime, count) and the base
# glow colour and strength stay in PlayerVisualTuning (yeet_trail_*, yeet_glow_*).
#
# Every count here is a cap per trailing player (the human-controlled player and the
# ball carrier), so a Steam Deck budget is the sum of the *_count and *_points fields.
class_name YeetFxTuning
extends Resource

@export_group("Ribbon trails")
## Skeleton bones that drag a ribbon. Missing bones are skipped.
@export var ribbon_bones: PackedStringArray = PackedStringArray()
## The held ball drags a ribbon too.
@export var ribbon_ball: bool = false
## Half width of a ribbon at its head, in meters.
@export var ribbon_width_m: float = 0.0
## Multiplier on ribbon_width_m for the ball's ribbon.
@export var ribbon_ball_width_scale: float = 1.0
## Seconds a ribbon point lives before it is dropped.
@export var ribbon_lifetime_s: float = 0.0
## A new ribbon point is laid every this many meters of travel.
@export var ribbon_segment_m: float = 0.0
## Most points per ribbon (oldest dropped first).
@export var ribbon_max_points: int = 0
## Head, middle and tail colours of a ribbon (alpha scales its brightness).
@export var ribbon_head_color: Color = Color.WHITE
@export var ribbon_mid_color: Color = Color.WHITE
@export var ribbon_tail_color: Color = Color.WHITE
## Brightness multiplier in the additive ribbon shader.
@export var ribbon_intensity: float = 1.0
## Share of a ribbon's core that burns white near its head (0..1).
@export var ribbon_core_white: float = 0.0
## Ribbons draw only at or above this ground speed.
@export var ribbon_min_speed_mps: float = 0.0

@export_group("Afterimage ghosts")
## Colour of a fresh ghost; it cools to PlayerVisualTuning.yeet_trail_color as it fades.
@export var ghost_hot_color: Color = Color.WHITE
## Brightness multiplier of a ghost in the additive ghost shader.
@export var ghost_intensity: float = 1.0
## How hard a ghost's edges glow over its body (higher = thinner rim).
@export var ghost_rim_power: float = 2.0
## Share of a ghost's brightness that fills its body (the rest is rim).
@export var ghost_fill: float = 0.3
## How much bigger a ghost grows by the end of its life (0.1 = 10%).
@export var ghost_swell: float = 0.0

@export_group("Cut and stop sparks")
## A cut is a heading change at least this fast, in degrees per second ...
@export var cut_turn_deg_per_s: float = 0.0
## ... while running at least this fast before the turn.
@export var cut_min_speed_mps: float = 0.0
## A stop is slowing down at least this hard, in m/s per second ...
@export var stop_decel_mps2: float = 0.0
## ... from at least this speed.
@export var stop_min_speed_mps: float = 0.0
## Shortest gap between two bursts, seconds.
@export var burst_cooldown_s: float = 0.0
## Sparks per burst, their life, speed range, gravity, size (width x length) and colours.
@export var spark_count: int = 0
@export var spark_lifetime_s: float = 0.0
@export var spark_speed_mps: float = 0.0
@export var spark_gravity_mps2: float = 0.0
@export var spark_size_m: Vector2 = Vector2.ZERO
@export var spark_spread_deg: float = 0.0
@export var spark_hot_color: Color = Color.WHITE
@export var spark_cold_color: Color = Color.WHITE
## Dust puffs per burst, their life, size and colour.
@export var dust_count: int = 0
@export var dust_lifetime_s: float = 0.0
@export var dust_speed_mps: float = 0.0
@export var dust_size_m: float = 0.0
@export var dust_color: Color = Color.WHITE

@export_group("Embers")
## Embers alive at once off a running Yeet player's feet (0 turns them off).
@export var ember_count: int = 0
@export var ember_lifetime_s: float = 0.0
@export var ember_rise_mps: float = 0.0
@export var ember_size_m: float = 0.0
@export var ember_color: Color = Color.WHITE

@export_group("Ground glow")
## Radius of the glow pool on the turf under a trailing player (0 turns it off).
@export var ground_glow_radius_m: float = 0.0
@export var ground_glow_color: Color = Color.WHITE
@export var ground_glow_strength: float = 0.0
## The pool fades out by this height above the ground (jumps, hurdles).
@export var ground_glow_fade_height_m: float = 1.0

@export_group("Rim glow heat")
## Colour the rim burns towards at its hottest edge.
@export var glow_hot_color: Color = Color.WHITE
## Rim falloff (higher = thinner rim), pulse rate and pulse share.
@export var glow_rim_power: float = 2.0
## Share of the glow that washes the whole body, not just the rim (0..1).
@export var glow_fill: float = 0.0
@export var glow_pulse_hz: float = 0.0
@export var glow_pulse_share: float = 0.0
## Heat bands that climb the body: share of brightness, spacing in meters and speed.
@export var glow_band_share: float = 0.0
## Glow brightness share once the play's Yeet shrug is spent (decision 0023):
## the next one-on-one tackle lands, so the glow dims and stops pulsing to say so.
## 1 = no change. GUESS.
@export var glow_spent_share: float = 1.0
## Once the shrug is spent, stop the afterimages, ribbons and ground effects too.
@export var trail_off_when_spent: bool = false
@export var glow_band_spacing_m: float = 1.0
@export var glow_band_speed_mps: float = 0.0


@export_group("Style flare")
## Decision 0022: a style move (LT + move) leaves afterimages behind the carrier
## even outside Yeet mode. Seconds between flare ghosts; 0 turns the flare off.
@export var style_flare_interval_s: float = 0.0
## The flare ghosts' cool color (the hot core is ghost_hot_color), so a style move
## reads apart from Yeet mode's orange.
@export var style_flare_color: Color = Color.WHITE
## The flare also drags the ribbon trails.
@export var style_flare_ribbons: bool = false


## Error messages for out-of-range values (empty when valid).
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if ribbon_width_m < 0.0:
		errors.append("ribbon_width_m cannot be negative")
	if ribbon_lifetime_s <= 0.0:
		errors.append("ribbon_lifetime_s must be above 0")
	if ribbon_segment_m <= 0.0:
		errors.append("ribbon_segment_m must be above 0")
	if ribbon_max_points < 2:
		errors.append("ribbon_max_points must be at least 2")
	if ribbon_core_white < 0.0 or ribbon_core_white > 1.0:
		errors.append("ribbon_core_white must be 0..1")
	if ghost_fill < 0.0 or ghost_fill > 1.0:
		errors.append("ghost_fill must be 0..1")
	if not is_finite(style_flare_interval_s) or style_flare_interval_s < 0.0:
		errors.append("style_flare_interval_s cannot be negative")
	if ghost_swell < 0.0:
		errors.append("ghost_swell cannot be negative")
	if burst_cooldown_s < 0.0:
		errors.append("burst_cooldown_s cannot be negative")
	if spark_count < 0 or dust_count < 0 or ember_count < 0:
		errors.append("particle counts cannot be negative")
	if spark_count > 0 and spark_lifetime_s <= 0.0:
		errors.append("spark_lifetime_s must be above 0")
	if dust_count > 0 and dust_lifetime_s <= 0.0:
		errors.append("dust_lifetime_s must be above 0")
	if ember_count > 0 and ember_lifetime_s <= 0.0:
		errors.append("ember_lifetime_s must be above 0")
	if ground_glow_radius_m < 0.0:
		errors.append("ground_glow_radius_m cannot be negative")
	if ground_glow_fade_height_m <= 0.0:
		errors.append("ground_glow_fade_height_m must be above 0")
	if glow_fill < 0.0 or glow_fill > 1.0:
		errors.append("glow_fill must be 0..1")
	if glow_band_spacing_m <= 0.0:
		errors.append("glow_band_spacing_m must be above 0")
	if not is_finite(glow_spent_share) or glow_spent_share < 0.0 or glow_spent_share > 1.0:
		errors.append("glow_spent_share must be 0..1")
	return errors


## Particles one trailing player can have alive at most: two spark and two dust
## pools, plus the embers (Steam Deck budget, #813).
func max_particles() -> int:
	return 2 * spark_count + 2 * dust_count + ember_count


## Ribbon trail count for one trailing player.
func ribbon_count() -> int:
	return ribbon_bones.size() + (1 if ribbon_ball else 0)
