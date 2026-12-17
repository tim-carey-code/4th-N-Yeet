# Records a play for Instant Replay (issue #261). While the match is LIVE or in
# its post-play WHISTLE hold (#679) it samples every player body's and the
# ball's transform at sample_hz into a bounded ReplayClip. It only reads
# transforms, so it can't change physics, rules or stats.
#
# Two clips are kept: current (the play being recorded, or the one that just
# ended) and previous (the play before it). At every snap (LIVE entry) a new
# current starts and the old one becomes previous, so previous survives the
# whistle, the post-play hold and the play call until the next snap.
class_name ReplayRecorder
extends RefCounted

const DEFAULT_TUNING := preload("res://data/match/replay_tuning.tres")

var tuning: ReplayTuning = DEFAULT_TUNING
var ball: Ball = null
## Bodies per team (Array of Array of PlayerController).
var rosters: Array = []
var current: ReplayClip = null
var previous: ReplayClip = null

var _live := false
var _clock_s := 0.0
var _accum_s := 0.0


func bind(p_ball: Ball, p_rosters: Array) -> void:
	ball = p_ball
	rosters = p_rosters


## True when there is something to replay.
func has_clip() -> bool:
	return (current != null and not current.is_empty()) or (previous != null and not previous.is_empty())


func is_recording() -> bool:
	return _live


## Call on every match phase change. Records through the WHISTLE hold (#679);
## a new clip starts only when a play goes live.
func on_phase(phase: int) -> void:
	_live = phase == MatchStateMachine.Phase.LIVE \
			or phase == MatchStateMachine.Phase.WHISTLE
	if phase != MatchStateMachine.Phase.LIVE:
		return
	if current != null and not current.is_empty():
		previous = current
	current = ReplayClip.new(tuning.max_frames())
	_clock_s = 0.0
	_accum_s = 0.0


## Call every live frame with the frame's delta; records at sample_hz.
func capture(delta: float) -> void:
	if not _live or current == null or ball == null or not is_instance_valid(ball) or delta <= 0.0:
		return
	_clock_s += delta
	_accum_s += delta
	var period := 1.0 / tuning.sample_hz
	if not current.is_empty() and _accum_s < period:
		return
	_accum_s = fmod(_accum_s, period) if not current.is_empty() else 0.0
	current.add(_clock_s, snapshot(ball, rosters))


## Every body's transform in roster order, then the ball's, then the ball mesh's.
## The slot count is fixed for a match, so frames can be blended.
static func snapshot(p_ball: Ball, p_rosters: Array) -> Array:
	var out: Array = []
	for roster: Array in p_rosters:
		for body: Node3D in roster:
			out.append(body.global_transform if is_instance_valid(body) else Transform3D.IDENTITY)
	out.append(p_ball.global_transform)
	var mesh := p_ball.get_node_or_null(^"Mesh") as Node3D
	out.append(mesh.global_transform if mesh != null else Transform3D.IDENTITY)
	return out


## Puts a snapshot back: the inverse of snapshot().
static func apply(frame: Array, p_ball: Ball, p_rosters: Array) -> void:
	var i := 0
	for roster: Array in p_rosters:
		for body: Node3D in roster:
			if i < frame.size() and is_instance_valid(body) and body.is_inside_tree():
				body.global_transform = frame[i]
			i += 1
	if p_ball == null or not is_instance_valid(p_ball) or not p_ball.is_inside_tree():
		return
	if i < frame.size():
		p_ball.global_transform = frame[i]
	var mesh := p_ball.get_node_or_null(^"Mesh") as Node3D
	if mesh != null and is_instance_valid(mesh) and i + 1 < frame.size():
		mesh.global_transform = frame[i + 1]
