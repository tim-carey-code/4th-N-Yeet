# Decaying horizontal momentum carry across cuts and action transitions (#608 / #626).
# Combines a linear fade over the active window with per-step geometric decay.
class_name MomentumCarry
extends RefCounted

var tuning: MomentumCarryTuning
var _vel := Vector3.ZERO
var _elapsed_s := 0.0
var _window_s := 0.0
var _active := false


func _init(p_tuning: MomentumCarryTuning = null) -> void:
	tuning = p_tuning


## Captures horizontal entry velocity, scaled by surface_scale and capped at max_carry_mps.
func capture(vel: Vector3, surface_scale: float = 1.0) -> void:
	if tuning == null:
		clear()
		return
	var flat := Vector3(vel.x, 0.0, vel.z)
	var factor := maxf(tuning.surface_factor * surface_scale, 0.0)
	flat *= factor
	if flat.length_squared() <= 0.0001:
		clear()
		return
	_vel = flat.limit_length(tuning.max_carry_mps)
	_window_s = maxf(tuning.window_s * factor, 0.001)
	_elapsed_s = 0.0
	_active = true


## Advances one step and returns the carried velocity contribution (m/s).
func step(delta: float, speed_cap_mps: float = INF, surface_scale: float = 1.0) -> Vector3:
	if not _active or tuning == null or delta <= 0.0:
		return Vector3.ZERO
	_elapsed_s += delta
	if _elapsed_s >= _window_s:
		clear()
		return Vector3.ZERO
	var cap := minf(speed_cap_mps, tuning.max_carry_mps) * maxf(surface_scale, 0.0)
	if _vel.length() > cap:
		_vel = _vel.limit_length(cap)
	var progress := clampf(_elapsed_s / _window_s, 0.0, 1.0)
	var out := _vel * (1.0 - progress)
	_vel *= pow(tuning.decay_per_60hz_step, delta * 60.0)
	return out


func mirror_x() -> void:
	_vel.x = -_vel.x


func is_active() -> bool:
	return _active


func clear() -> void:
	_vel = Vector3.ZERO
	_elapsed_s = 0.0
	_window_s = 0.0
	_active = false
