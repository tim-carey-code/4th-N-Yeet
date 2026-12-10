# Numbers for Instant Replay (issue #261): how often a play is recorded, how long
# a clip may get, the playback speeds and the orbit camera. Values live in
# data/match/replay_tuning.tres.
class_name ReplayTuning
extends Resource

@export_group("Recording")
## Frames recorded per second of live play.
@export var sample_hz: float = 0.0
## A clip never holds more than this many seconds; the oldest frames drop first.
@export var max_clip_s: float = 0.0

@export_group("Playback")
## The speeds the speed button cycles through, slowest first.
@export var speeds: PackedFloat32Array = PackedFloat32Array()
## Index into speeds for the starting speed (1x).
@export var default_speed_index: int = 0
## How far one scrub step (rewind or forward) moves the playhead, in seconds.
@export var scrub_step_s: float = 0.0

@export_group("Orbit camera")
## Look speed with the right stick or keys, in degrees per second.
@export var look_speed_deg_s: float = 0.0
## Look speed with the mouse, in degrees per pixel moved.
@export var mouse_look_deg_px: float = 0.0
@export var stick_deadzone: float = 0.0
## Highest and lowest the orbit camera may look from, in degrees above the ground.
@export var orbit_pitch_min_deg: float = 0.0
@export var orbit_pitch_max_deg: float = 0.0
## Closest and furthest the orbit camera may sit from the ball, in meters.
@export var orbit_distance_min_m: float = 0.0
@export var orbit_distance_max_m: float = 0.0
## How fast the zoom keys or triggers change the distance, in meters per second.
@export var orbit_zoom_speed_mps: float = 0.0


## Most frames a clip keeps.
func max_frames() -> int:
	return maxi(ceili(sample_hz * max_clip_s), 2)


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["sample_hz", "max_clip_s", "scrub_step_s", "look_speed_deg_s",
			"mouse_look_deg_px", "orbit_distance_min_m", "orbit_zoom_speed_mps"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if speeds.is_empty():
		errors.append("need at least one playback speed")
	for s in speeds:
		if s <= 0.0:
			errors.append("every playback speed must be positive")
			break
	if default_speed_index < 0 or default_speed_index >= speeds.size():
		errors.append("default_speed_index must point at a speed")
	if stick_deadzone < 0.0 or stick_deadzone >= 1.0:
		errors.append("stick_deadzone must be 0 to under 1")
	if orbit_pitch_min_deg >= orbit_pitch_max_deg:
		errors.append("orbit_pitch_min_deg must be below orbit_pitch_max_deg")
	if orbit_pitch_min_deg <= -90.0 or orbit_pitch_max_deg >= 90.0:
		errors.append("the orbit pitch limits must be between -90 and 90")
	if orbit_distance_min_m >= orbit_distance_max_m:
		errors.append("orbit_distance_min_m must be below orbit_distance_max_m")
	return errors
