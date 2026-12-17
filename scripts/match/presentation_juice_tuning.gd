# Tuning for the big-play presentation juice (issue #171, docs/gdd/11): hit-stop,
# camera shake, wall-catch slow-mo and the big-play banner. Values live in
# data/match/presentation_juice.tres. Every number here is a first guess for the
# game-designer to tune by feel.
class_name PresentationJuiceTuning
extends Resource

@export_group("Game speed (Haymaker)")
## The pace of a running match: Engine.time_scale with no effect on. Below 1.0
## everything (runs, jumps, the ball, animations, the game clock) plays slower
## and heavier, with every distance, arc and timing kept. Hit-stops and slow-mos
## still go lower. Only matches on engine frames; hand-stepped sims ignore it.
@export_range(0.3, 1.0) var game_speed: float = 1.0

@export_group("Hit-stop")
## Hit-stop seconds and shake per hit size live in data/match/hit_tier_tuning.tres
## (issue #470).
## Real seconds the game crawls on a forced fumble.
@export var hit_stop_fumble_sec: float = 0.1
## Real seconds the game crawls when a tackle slams the carrier into a wall (#475).
@export var hit_stop_wall_slam_sec: float = 0.12
## Engine.time_scale during a hit-stop (0 would freeze the physics step).
@export_range(0.01, 1.0) var hit_stop_time_scale: float = 0.05

@export_group("Camera shake")
## Peak camera offset for a forced fumble, in meters.
@export var shake_fumble_m: float = 0.5
## Peak camera offset for a wall-slam tackle, in meters (#475).
@export var shake_wall_slam_m: float = 0.6
## Peak camera offset for a touchdown, in meters.
@export var shake_touchdown_m: float = 0.25
## How fast a shake dies out: the offset falls to a third every 1 / decay seconds.
@export var shake_decay_per_sec: float = 6.0
## How fast the shake wobbles, in Hz.
@export var shake_frequency_hz: float = 28.0

@export_group("Screen flash (#785)")
## Real seconds a hit's screen flash takes to fade out. Its peak opacity per hit
## tier is HitTierTuning.flash_alpha.
@export var flash_sec: float = 0.15
## Peak opacity of the flash on a wall-slam tackle.
@export_range(0.0, 1.0) var flash_wall_slam_alpha: float = 0.0
## Colour of the flash (its alpha is ignored).
@export var flash_color: Color = Color(1, 1, 1)

@export_group("Wall catch slow-mo")
## Turns the slow-mo and side lean on a wall catch on or off.
@export var wall_slow_mo_enabled: bool = true
## Engine.time_scale during the wall catch slow-mo.
@export_range(0.05, 1.0) var wall_slow_mo_scale: float = 0.4
## Real seconds the slow-mo lasts.
@export var wall_slow_mo_sec: float = 0.3
## Sideways camera lean during the slow-mo, in meters (0 turns the lean off).
@export var wall_lean_m: float = 0.6

@export_group("Banner")
## Real seconds a big-play banner stays on screen.
@export var banner_sec: float = 1.6
## Font size at 720 p height, in pixels (scales with the window).
@export var banner_font_size: int = 64
## Outline width, in pixels at 720 p height.
@export var banner_outline_px: int = 10
## Banner center, as a share of the screen height from the top. Sits below the
## scoreboard and above the play picker.
@export_range(0.1, 0.5) var banner_y_frac: float = 0.28
@export var banner_color: Color = Color(1.0, 0.85, 0.2)
@export var banner_outline_color: Color = Color(0, 0, 0)

@export_group("Yeet mode moment (#789, guesses)")
## Cashing in freezes play for this many real seconds...
@export var yeet_freeze_sec: float = 0.45
## ...at this time scale.
@export_range(0.01, 1.0) var yeet_freeze_time_scale: float = 0.03
## The camera pushes in by narrowing the field of view this many degrees...
@export var yeet_push_fov_deg: float = 14.0
## ...over this many seconds, holds it while the freeze runs, then eases back out.
@export var yeet_push_in_sec: float = 0.12
@export var yeet_push_ease_sec: float = 0.6
## Shake on the cash-in, in meters.
@export var yeet_shake_m: float = 0.5
## A colored flash on the cash-in (off with screen shake, like the hit flash).
@export_range(0.0, 1.0) var yeet_flash_alpha: float = 0.7
@export var yeet_flash_color: Color = Color(1.0, 0.45, 0.05)
## How long the cash-in flash fades. 0 uses flash_sec.
@export var yeet_flash_sec: float = 0.45
## The screen tint while any team is in Yeet mode: color, base opacity, and a slow
## pulse (pulse_share of the opacity, pulse_hz times a second).
@export var yeet_tint_color: Color = Color(1.0, 0.35, 0.0)
@export_range(0.0, 1.0) var yeet_tint_alpha: float = 0.0
@export_range(0.0, 1.0) var yeet_tint_pulse_share: float = 0.0
@export var yeet_tint_pulse_hz: float = 0.0

@export_group("Style beat (decision 0022)")
## A style move (LT + move) beat a tackler: a short slow-mo so the move reads,
## a quick camera punch, a flash in the style color and a little shake. 0 seconds
## or 0 degrees turns each part off. The flash and shake follow the screen shake
## option like every other flash.
@export var style_beat_slow_mo_sec: float = 0.0
@export_range(0.01, 1.0) var style_beat_slow_mo_scale: float = 1.0
@export var style_beat_fov_deg: float = 0.0
@export var style_beat_punch_in_sec: float = 0.05
@export var style_beat_punch_ease_sec: float = 0.3
@export_range(0.0, 1.0) var style_beat_flash_alpha: float = 0.0
@export var style_beat_flash_color: Color = Color(1.0, 0.8, 0.15)
@export var style_beat_flash_sec: float = 0.2
@export var style_beat_shake_m: float = 0.0

## Never let any effect push time_scale outside this, whatever the data says.
const MIN_TIME_SCALE := 0.01


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if not is_finite(game_speed) or game_speed < 0.3 or game_speed > 1.0:
		errors.append("game_speed must be between 0.3 and 1.0")
	for key: String in ["hit_stop_fumble_sec", "hit_stop_wall_slam_sec", "wall_slow_mo_sec",
			"banner_sec", "shake_decay_per_sec", "shake_frequency_hz", "flash_sec"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	for key: String in ["shake_fumble_m", "shake_wall_slam_m", "shake_touchdown_m", "wall_lean_m"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if flash_wall_slam_alpha < 0.0 or flash_wall_slam_alpha > 1.0:
		errors.append("flash_wall_slam_alpha must be between 0 and 1")
	if hit_stop_time_scale < MIN_TIME_SCALE or hit_stop_time_scale > 1.0:
		errors.append("hit_stop_time_scale must be between 0.01 and 1")
	if wall_slow_mo_scale < MIN_TIME_SCALE or wall_slow_mo_scale > 1.0:
		errors.append("wall_slow_mo_scale must be between 0.01 and 1")
	for key: String in ["yeet_freeze_sec", "yeet_push_fov_deg", "yeet_push_in_sec", "yeet_push_ease_sec",
			"yeet_shake_m", "yeet_flash_sec", "yeet_tint_pulse_hz"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s cannot be negative" % key)
	if yeet_freeze_time_scale < MIN_TIME_SCALE or yeet_freeze_time_scale > 1.0:
		errors.append("yeet_freeze_time_scale must be between 0.01 and 1")
	if yeet_push_fov_deg > 0.0 and yeet_push_in_sec <= 0.0:
		errors.append("yeet_push_in_sec must be positive when yeet_push_fov_deg is on")
	for key: String in ["style_beat_slow_mo_sec", "style_beat_fov_deg", "style_beat_punch_in_sec",
			"style_beat_punch_ease_sec", "style_beat_flash_sec", "style_beat_shake_m"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s cannot be negative" % key)
	if style_beat_slow_mo_scale < MIN_TIME_SCALE or style_beat_slow_mo_scale > 1.0:
		errors.append("style_beat_slow_mo_scale must be between 0.01 and 1")
	if style_beat_fov_deg > 0.0 and style_beat_punch_in_sec <= 0.0:
		errors.append("style_beat_punch_in_sec must be positive when style_beat_fov_deg is on")
	if banner_font_size < 9:
		errors.append("banner_font_size must be at least 9")
	return errors
