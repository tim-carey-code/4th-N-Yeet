# Runs one drill rep on the real field (issue #616). Builds a fresh field from
# an ArenaData, spawns the drill's bodies with human_controlled = false, feeds
# them the drill's command timeline one physics frame at a time, samples body 0
# through TelemetrySampler every frame, and measures the result.
#
# Everything happens inside real physics frames (_physics_process), never in a
# loop that calls body.physics_step() by hand: move_and_slide() uses the
# engine's own frame step. Run the scene with --fixed-fps 60 so every frame is
# exactly 1/60 s and the numbers do not depend on machine speed.
#
# This node is a child of the body parents, so on each frame it runs first:
# it reads the state left by the previous frame's step, then sets this frame's
# commands, then the bodies step.
class_name DrillRunner
extends Node

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FIELD_SCENE := preload("res://scenes/match/field.tscn")
const EventsBus := preload("res://scripts/autoload/events.gd")
## Frames the bodies stand still on the turf before frame 0, so they are on the
## floor and the match is live when the timeline starts.
const SETTLE_FRAMES := 5
## Spawn height above the turf, as the dev sandbox does.
const SPAWN_LIFT_M := 0.1

signal finished(result: Dictionary)

var _world: Node3D
var _events: EventsBus
var _tackle: Tackle
var _bodies: Array[PlayerController] = []
var _def: DrillDefinition
var _trace: DrillTrace
var _sampler := TelemetrySampler.new()
var _running := false
var _settle_left := 0
var _frame := 0
var _next_command := 0


## Runs one rep. Awaitable: `var result = await runner.run(...)`. The result is
## {metrics: {name: value}, frames: int, ended: String, trace: DrillTrace}.
## `ended` is "max_frames", "stopped" or "error".
func run(def: DrillDefinition, arena: ArenaData, preset: DrillRatingPreset,
		seed_value: int) -> Dictionary:
	_def = def
	_trace = DrillTrace.new()
	_build_world(arena, preset, seed_value)
	_settle_left = SETTLE_FRAMES
	_frame = 0
	_next_command = 0
	_running = true
	var result: Dictionary = await finished
	_teardown()
	return result


func _build_world(arena: ArenaData, preset: DrillRatingPreset, seed_value: int) -> void:
	seed(seed_value)
	_world = Node3D.new()
	_world.name = "DrillWorld"
	add_child(_world)
	var field := FIELD_SCENE.instantiate()
	field.arena = arena
	field.dressing_enabled = false
	field.props_enabled = false
	_world.add_child(field)
	_events = EventsBus.new()
	_events.name = "DrillEvents"
	_world.add_child(_events)
	_tackle = Tackle.new()
	_tackle.name = "DrillTackle"
	_tackle.events = _events
	_tackle.rng.seed = seed_value
	_world.add_child(_tackle)
	_bodies.clear()
	for spec in _def.bodies:
		var body := PLAYER_SCENE.instantiate() as PlayerController
		body.human_controlled = false
		body.carrier_moves_need_ball = false
		body.events = _events
		body.tackle = _tackle
		if preset != null:
			var data := PlayerData.new()
			preset.apply_to(data)
			body.player_data = data
		_world.add_child(body)
		body.global_position = spec.start + Vector3(0.0, SPAWN_LIFT_M, 0.0)
		body.rotation.y = deg_to_rad(spec.facing_deg)
		_bodies.append(body)
	_events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)


func _teardown() -> void:
	_bodies.clear()
	if _world != null:
		remove_child(_world)
		_world.free()
		_world = null


func _physics_process(_delta: float) -> void:
	if not _running:
		return
	if _settle_left > 0:
		_settle_left -= 1
		return
	# State after the previous frame's step.
	_sampler.sample(_bodies[0], null, _tackle)
	_trace.add(_sampler)
	var why := _end_reason()
	if why != "":
		_running = false
		finished.emit.call_deferred(_result(why))
		return
	_apply_commands()
	_frame += 1


func _end_reason() -> String:
	if _frame >= _def.max_frames:
		return "max_frames"
	if _def.end_when_stopped and _frame > _last_command_frame() \
			and _sampler.speed < DrillMeasure.STOPPED_MPS:
		return "stopped"
	return ""


func _last_command_frame() -> int:
	return _def.commands[_def.commands.size() - 1].frame if not _def.commands.is_empty() else 0


func _apply_commands() -> void:
	while _next_command < _def.commands.size() and _def.commands[_next_command].frame <= _frame:
		_apply(_def.commands[_next_command])
		_next_command += 1


func _apply(c: DrillCommand) -> void:
	var body := _bodies[c.body]
	var pressed := c.value > 0.5
	match c.command:
		&"move":
			# Strength 0 is a released stick; otherwise value is the heading in
			# degrees about the up axis, 0 downfield (+z).
			if c.strength <= 0.0:
				body.move_command = Vector3.ZERO
			else:
				var a := deg_to_rad(c.value)
				body.move_command = Vector3(sin(a), 0.0, cos(a)) * c.strength
		&"turbo":
			body.turbo_command = pressed
		&"juke":
			body.juke_command = int(c.value)
		&"spin":
			body.spin_command = pressed
		&"stiff_arm":
			body.stiff_arm_command = pressed
		&"dive":
			body.dive_command = pressed
		&"jump":
			body.jump_command = pressed


func _result(ended: String) -> Dictionary:
	var ok := ended != "max_frames" or not _def.end_when_stopped
	return {
		"metrics": DrillMeasure.measure(_def.id, _trace, _def),
		"frames": _frame,
		"ended": ended if ok else "error",
		"trace": _trace,
	}
