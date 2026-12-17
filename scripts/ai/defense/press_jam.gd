# Press jam: a CPU man defender lined up on his receiver at the snap can jam him
# at the line. The receiver is held to a crawl and shoved sideways for a beat,
# the defender stays planted. Strong receivers shake it sooner; a human receiver
# breaks free by pressing juke, spin or stiff arm. AIDefenseDriver owns one.
# Looks only play from the signals; nothing here touches the ball.
class_name PressJam
extends RefCounted

## A jam started: the receiver is held for hold_s seconds.
signal jam_started(defender: PlayerController, receiver: PlayerController, hold_s: float)
## A jam ended. beaten is true when the receiver broke free early.
signal jam_ended(defender: PlayerController, receiver: PlayerController, beaten: bool)

const ESCAPE_ACTIONS: Array[StringName] = [&"juke_left", &"juke_right", &"spin", &"stiff_arm"]

var tuning: PressJamTuning = preload("res://data/rules/press_jam_tuning.tres")
var rng := RandomNumberGenerator.new()
## Live jams: {defender, receiver, left_s, hold_s, presses, cpu_escape_at_s, dir}.
var jams: Array[Dictionary] = []
var _stalls: Dictionary = {}
var _held: Dictionary = {}
var _elapsed_s := 0.0
var _decided := false
## Counters for probes and tests: presses planned and men considered since creation.
var plans_made := 0
var men_seen := 0
## Defenders that chose to press this play, by instance id: the receiver.
var _planned: Dictionary = {}


func seed_rng(seed_value: int) -> void:
	rng.seed = seed_value ^ 0x9E55


## Forgets every jam and frees every body (between plays).
func reset() -> void:
	for j in jams:
		_free(j)
	jams.clear()
	for id: int in _stalls:
		var d = _stalls[id]["defender"]
		if is_instance_valid(d):
			d.lock_partner = null
	_stalls.clear()
	_held.clear()
	_planned.clear()
	_elapsed_s = 0.0
	_decided = false


## True while this defender is planted in a jam or stalled after losing one.
func holds_defender(body: Node) -> bool:
	if body == null:
		return false
	for j in jams:
		if j["defender"] == body:
			return true
	return _stalls.has(body.get_instance_id())


## The jam a human receiver is stuck in, for the prompt: {receiver, progress 0..1}, or
## empty with none. progress is his presses toward breaking free.
func human_jam() -> Dictionary:
	for j in jams:
		var r = j["receiver"]
		if is_instance_valid(r) and r.human_controlled:
			var need := maxi(tuning.escape_presses, 1)
			return {"receiver": r, "progress": clampf(float(j["presses"]) / float(need), 0.0, 1.0)}
	return {}


func is_jammed(receiver: Node) -> bool:
	for j in jams:
		if j["receiver"] == receiver:
			return true
	return false


## Seconds an even-ish matchup holds, from Strength (the defender's, with his
## Coverage) against the receiver's Strength and Agility.
func hold_seconds(defender: PlayerController, receiver: PlayerController) -> float:
	var diff := _def_rating(defender) - _rec_rating(receiver)
	return clampf(tuning.base_hold_s + diff * tuning.hold_s_per_rating_point,
			tuning.min_hold_s, tuning.max_hold_s)


## Before the snap: each CPU man defender whose receiver stands near the line may
## choose to press. He steps up to a spot in front of the receiver (inside shade).
## pairs: [{defender, receiver}]. attack_world is the flat unit vector the offense
## runs along.
func plan(pairs: Array, attack_world: Vector3) -> void:
	_planned.clear()
	if tuning == null or not tuning.enabled:
		return
	for p: Dictionary in pairs:
		var d: PlayerController = p["defender"]
		var r: PlayerController = p["receiver"]
		if d == null or r == null or not is_instance_valid(d) or not is_instance_valid(r) or d.human_controlled:
			continue
		men_seen += 1
		var to_def := Vector3(d.global_position.x - r.global_position.x, 0.0, d.global_position.z - r.global_position.z)
		var ahead := to_def.dot(attack_world)
		if ahead < tuning.min_front_m or ahead > tuning.align_range_m or absf(to_def.dot(attack_world.cross(Vector3.UP))) > tuning.align_range_m:
			continue
		if rng.randf() >= tuning.press_chance:
			continue
		_planned[d.get_instance_id()] = r
		plans_made += 1
		var inward := Vector3(-signf(r.global_position.x), 0.0, 0.0) * tuning.inside_shade_m
		var spot := r.global_position + attack_world * tuning.press_gap_m + inward
		d.global_position = Vector3(spot.x, d.global_position.y, spot.z)
		d.velocity = Vector3.ZERO


## At the snap: every planned press in reach starts its jam.
func start(pairs: Array, attack_world: Vector3) -> void:
	_decided = true
	if tuning == null or not tuning.enabled:
		return
	for p: Dictionary in pairs:
		var d: PlayerController = p["defender"]
		var r: PlayerController = p["receiver"]
		if d == null or r == null or not is_instance_valid(d) or not is_instance_valid(r):
			continue
		if d.human_controlled or is_jammed(r) or holds_defender(d) or _planned.get(d.get_instance_id()) != r:
			continue
		var to_def := Vector3(d.global_position.x - r.global_position.x, 0.0, d.global_position.z - r.global_position.z)
		if to_def.length() > tuning.press_range_m or to_def.dot(attack_world) < tuning.min_front_m:
			continue
		_begin(d, r, to_def)


func _begin(d: PlayerController, r: PlayerController, to_def: Vector3) -> void:
	var hold := hold_seconds(d, r)
	var side := Vector3(-to_def.z, 0.0, to_def.x)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	# Shove along the lateral axis, toward the side the receiver already stands on.
	var off := r.global_position - d.global_position
	if side.dot(off) < 0.0:
		side = -side
	var cpu_escape := -1.0
	if not r.human_controlled:
		var elus := float(r.player_data.elusiveness) if r.player_data != null else 60.0
		if rng.randf() < clampf(tuning.cpu_escape_chance * elus / 60.0, 0.0, 1.0):
			cpu_escape = hold * rng.randf_range(0.4, 0.8)
	jams.append({"defender": d, "receiver": r, "left_s": hold, "hold_s": hold,
			"presses": 0, "cpu_escape_at_s": cpu_escape, "dir": side})
	d.lock_partner = r
	d.move_command = Vector3.ZERO
	d.press_jam_role = &"defender"
	r.press_jam_role = &"receiver"
	jam_started.emit(d, r, hold)


## One mash press by a human receiver. Breaks free on the last press needed.
func mash(receiver: Node) -> void:
	for j in jams:
		if j["receiver"] == receiver:
			j["presses"] = int(j["presses"]) + 1
			if int(j["presses"]) >= tuning.escape_presses:
				j["left_s"] = 0.0
				j["beaten"] = true


func step(delta: float) -> void:
	_elapsed_s += delta
	var done: Array[Dictionary] = []
	for j in jams:
		var d: PlayerController = j["defender"]
		var r: PlayerController = j["receiver"]
		if not is_instance_valid(d) or not is_instance_valid(r):
			done.append(j)
			continue
		if r.human_controlled:
			for action in ESCAPE_ACTIONS:
				var h := r.read_action_held(action)
				if h and not bool(_held.get(action, false)):
					mash(r)
				_held[action] = h
		elapsed_check(j, delta)
		d.move_command = Vector3.ZERO
		if r.movement != null:
			r.movement.hold_scale = minf(r.movement.hold_scale, tuning.receiver_speed_scale)
		var dt := minf(delta, maxf(float(j["left_s"]), 0.0))
		r.move_and_collide((j["dir"] as Vector3) * (tuning.shove_m / maxf(float(j["hold_s"]), 0.05)) * dt)
		j["left_s"] = float(j["left_s"]) - delta
		if float(j["left_s"]) <= 0.0:
			done.append(j)
	for j in done:
		jams.erase(j)
		_free(j)
		var d = j["defender"]
		var beaten := bool(j.get("beaten", false))
		if beaten and is_instance_valid(d):
			_stalls[d.get_instance_id()] = {"defender": d, "left_s": tuning.beaten_defender_stall_s}
		elif is_instance_valid(d):
			d.lock_partner = null
		jam_ended.emit(j["defender"], j["receiver"], beaten)
	for id: int in _stalls.keys():
		var s: Dictionary = _stalls[id]
		var sd = s["defender"]
		if not is_instance_valid(sd):
			_stalls.erase(id)
			continue
		sd.move_command = Vector3.ZERO
		s["left_s"] = float(s["left_s"]) - delta
		if float(s["left_s"]) <= 0.0:
			sd.lock_partner = null
			_stalls.erase(id)


func elapsed_check(j: Dictionary, _delta: float) -> void:
	var at := float(j["cpu_escape_at_s"])
	if at >= 0.0 and float(j["hold_s"]) - float(j["left_s"]) >= at:
		j["left_s"] = 0.0
		j["beaten"] = true


func _free(j: Dictionary) -> void:
	var r = j["receiver"]
	if is_instance_valid(r):
		r.press_jam_role = &""
		if r.movement != null:
			r.movement.hold_scale = 1.0
	var d = j["defender"]
	if is_instance_valid(d):
		d.press_jam_role = &""


func _def_rating(body: PlayerController) -> float:
	var data := body.player_data if body != null else null
	if data == null:
		return 60.0
	return lerpf(float(data.strength), float(data.coverage), 0.5)


func _rec_rating(body: PlayerController) -> float:
	var data := body.player_data if body != null else null
	if data == null:
		return 60.0
	return lerpf(float(data.strength), float(data.agility), 0.5)
