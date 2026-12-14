# The snap and the air (issue #739, batch 4): which of the snap, jump, swat and
# landing clips a body should show, and how fast. PlayerVisual feeds it what the
# body is doing each physics frame and plays what it says. Looks only: nothing
# here moves a body or the ball's logic. Ball and the CPU toss timer share the
# snap's flight time from here, so it depends on tuning and distance alone.
class_name SnapAirClips
extends RefCounted

## The clips, as named in the player's animation library.
const CENTER_STANCE := &"center_stance"
const CENTER_SNAP := &"center_snap"
const QB_SHOTGUN_STANCE := &"qb_shotgun_stance"
const QB_CATCH_SNAP := &"qb_catch_snap"
const JUMP_AIR := &"jump_air"
const SWAT_LEAP := &"swat_leap"
const LAND_RUN := &"land_run"
const LAND_STAND := &"land_stand"

## When the ball leaves the center's hand in center_snap (frame 3 at 30 fps).
const CENTER_SNAP_RELEASE_S := 3.0 / 30.0
## When the hands close on the ball in qb_catch_snap (frame 9 at 30 fps).
const QB_CATCH_S := 9.0 / 30.0
## How far the catch may be slowed or sped up to meet the ball.
const CATCH_MIN_SCALE := 0.6
const CATCH_MAX_SCALE := 1.6
## The same for the air clips, fitted to the time left before touchdown.
const AIR_MIN_SCALE := 0.5
const AIR_MAX_SCALE := 2.0
## And for the running landing, keyed at the sprint speed.
const LAND_MIN_SCALE := 0.5
const LAND_MAX_SCALE := 1.6
## Where jump_air is entered from a wall: its apex, as a share of the clip.
const APEX_SHARE := 0.5

## The air clip in effect (JUMP_AIR, SWAT_LEAP or &""), where it was entered, how
## long ago and at what speed.
var air := &""
var air_entry_s := 0.0
var air_age_s := 0.0
var air_speed := 1.0
## The landing clip in effect (LAND_RUN, LAND_STAND or &""), its age and speed.
var land := &""
var land_age_s := 0.0
var land_speed := 1.0
## Seconds since the center snapped, INF when he is not snapping.
var snap_age_s := INF
## Seconds into the QB's catch, and its speed; INF when not catching.
var catch_age_s := INF
var catch_speed := 1.0

## The take-off heard since the last step: JUMP_AIR, SWAT_LEAP or &"".
var _take_off := &""
var _hurdled := false
## Off a wall (kicked off, or the wall ran out) and waiting for the air clip.
var _off_wall := false
var _was_airborne := false


## Seconds from the snap until the ball reaches a QB `distance_m` from his center.
static func snap_time_s(distance_m: float, t: BallTuning) -> float:
	if t == null or t.snap_speed_mps <= 0.0:
		return 0.0
	return CENTER_SNAP_RELEASE_S + maxf(distance_m, 0.0) / t.snap_speed_mps


## Playback speed of the QB's catch so his hands close as the ball arrives.
static func catch_scale(arrival_s: float) -> float:
	if arrival_s <= 0.0:
		return 1.0
	return clampf(QB_CATCH_S / arrival_s, CATCH_MIN_SCALE, CATCH_MAX_SCALE)


## Seconds until a body `height_m` over the turf, rising at `vy_mps`, touches down.
static func time_to_touchdown(vy_mps: float, gravity_mps2: float, height_m: float) -> float:
	if gravity_mps2 <= 0.0:
		return 0.0
	var h := maxf(height_m, 0.0)
	return (vy_mps + sqrt(vy_mps * vy_mps + 2.0 * gravity_mps2 * h)) / gravity_mps2


## Playback speed that ends `clip_left_s` of an air clip on touchdown.
static func air_scale(clip_left_s: float, to_touchdown_s: float) -> float:
	if to_touchdown_s <= 0.0 or clip_left_s <= 0.0:
		return 1.0
	return clampf(clip_left_s / to_touchdown_s, AIR_MIN_SCALE, AIR_MAX_SCALE)


static func landing_clip(speed_mps: float, stand_max_mps: float) -> StringName:
	return LAND_RUN if speed_mps >= stand_max_mps else LAND_STAND


static func landing_scale(clip: StringName, speed_mps: float, sprint_mps: float) -> float:
	if clip != LAND_RUN or sprint_mps <= 0.0:
		return 1.0
	return clampf(speed_mps / sprint_mps, LAND_MIN_SCALE, LAND_MAX_SCALE)


func jumped() -> void:
	_take_off = JUMP_AIR


## A hurdle has its own clip, which also lands itself.
func hurdled() -> void:
	_hurdled = true
	_take_off = &""


func swatted() -> void:
	_take_off = SWAT_LEAP


func off_wall() -> void:
	_off_wall = true


## One physics frame. `blocked` is true while something else owns the body (a dive,
## a tackle, a wall run or wall catch): no air or landing clip then. `kick_off` is
## true while the wall kick-off clip still plays. `jump_len_s` and `swat_len_s` are
## the clips' lengths.
func step(delta: float, airborne: bool, blocked: bool, kick_off: bool, vy_mps: float,
		gravity_mps2: float, height_m: float, speed_mps: float, jump_len_s: float,
		swat_len_s: float, stand_max_mps: float, sprint_mps: float) -> void:
	snap_age_s += delta
	air_age_s += delta
	land_age_s += delta
	if blocked:
		air = &""
		land = &""
		_take_off = &""
		_hurdled = false
		_off_wall = false
		_was_airborne = false
		return
	if airborne:
		_was_airborne = true
		land = &""
		if _take_off != &"":
			var length := jump_len_s if _take_off == JUMP_AIR else swat_len_s
			_start_air(_take_off, 0.0, length, time_to_touchdown(vy_mps, gravity_mps2, height_m))
			_take_off = &""
		elif _off_wall and not kick_off and not _hurdled:
			_start_air(JUMP_AIR, APEX_SHARE * jump_len_s, jump_len_s,
					time_to_touchdown(vy_mps, gravity_mps2, height_m))
			_off_wall = false
		return
	if _was_airborne:
		_was_airborne = false
		if not _hurdled:
			land = landing_clip(speed_mps, stand_max_mps)
			land_speed = landing_scale(land, speed_mps, sprint_mps)
			land_age_s = 0.0
		air = &""
		_hurdled = false
		_off_wall = false
		_take_off = &""


## Where the air clip is now, in its own seconds; it holds its last frame.
func air_time_s(length_s: float) -> float:
	return clampf(air_entry_s + air_age_s * air_speed, 0.0, maxf(length_s - 0.001, 0.0))


## Whether the landing clip still shows. After `min_share` of its play time a push
## on the stick (`stick`) may drop it.
func landing_on(length_s: float, stick: bool, min_share: float) -> bool:
	if land == &"":
		return false
	var play_s := length_s / maxf(land_speed, 0.01)
	if land_age_s >= play_s or (stick and land_age_s >= play_s * min_share):
		land = &""
		return false
	return true


func start_snap() -> void:
	snap_age_s = 0.0


## Back to nothing: the next play is lining up.
func reset() -> void:
	air = &""
	land = &""
	snap_age_s = INF
	catch_age_s = INF
	_take_off = &""
	_hurdled = false
	_off_wall = false
	_was_airborne = false


func _start_air(clip: StringName, entry_s: float, length_s: float, to_touchdown_s: float) -> void:
	air = clip
	air_entry_s = entry_s
	air_age_s = 0.0
	air_speed = air_scale(length_s - entry_s, to_touchdown_s)
