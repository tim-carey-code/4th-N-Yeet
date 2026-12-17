# Exaggerated contact (Haymaker): on a hit the bodies squash and stretch and a
# burst flies off the contact point.
#
# The hit body squashes (shorter and wider) and the hitter stretches tall as he
# drives through; both spring back with a small overshoot. Bigger hit tiers pop
# harder and longer. A grab, a block and a broken tackle pop too. It scales each
# body's Visual node only (never the collision body) and runs on game time, so a
# hit-stop freezes the squash at its deepest: the frozen frame reads as the hit.
# Looks only: it never changes play.
class_name ContactPop
extends Node3D

@export var tuning: ContactPopTuning = preload("res://data/match/contact_pop_tuning.tres")

const BACK_C1 := 1.70158
const BURST_POOL := 4

## Running pops: visual instance id -> {visual, rest, delta, t, dur}.
var _pops: Dictionary = {}
var _bursts: Array[CPUParticles3D] = []
var _next_burst := 0
var _tackle: Tackle = null
var _blocking: Blocking = null


func _ready() -> void:
	if tuning == null:
		push_error("ContactPop: no tuning")
	else:
		for e in tuning.validate():
			push_error("ContactPop: invalid tuning: %s" % e)


func _exit_tree() -> void:
	clear()
	if _tackle != null and is_instance_valid(_tackle):
		_tackle.contact_made.disconnect(_on_contact)
		_tackle.broken_tackle_contact.disconnect(_on_broken_tackle)
		_tackle.grab_started.disconnect(_on_grab_started)
	if _blocking != null and is_instance_valid(_blocking):
		_blocking.contact_made.disconnect(_on_block_contact)
	_tackle = null
	_blocking = null


func bind(tackle: Tackle, blocking: Blocking = null) -> void:
	_tackle = tackle
	if tackle != null:
		tackle.contact_made.connect(_on_contact)
		tackle.broken_tackle_contact.connect(_on_broken_tackle)
		tackle.grab_started.connect(_on_grab_started)
	_blocking = blocking
	if blocking != null:
		blocking.contact_made.connect(_on_block_contact)


func _process(delta: float) -> void:
	step(delta)


## Advances every pop by `delta` game seconds. Public for tests.
func step(delta: float) -> void:
	for id: int in _pops.keys():
		var p: Dictionary = _pops[id]
		var visual: Node3D = p["visual"]
		if not is_instance_valid(visual):
			_pops.erase(id)
			continue
		p["t"] = float(p["t"]) + delta
		var k := clampf(float(p["t"]) / float(p["dur"]), 0.0, 1.0)
		if k >= 1.0:
			visual.scale = p["rest"]
			_pops.erase(id)
			continue
		var left := 1.0 - back_out(k)
		visual.scale = (p["rest"] as Vector3) * (Vector3.ONE + (p["delta"] as Vector3) * left)


## Puts every body back at its rest scale at once.
func clear() -> void:
	for p: Dictionary in _pops.values():
		if is_instance_valid(p["visual"]):
			(p["visual"] as Node3D).scale = p["rest"]
	_pops.clear()


## Ease-out with overshoot: 0 at k = 0, 1 at k = 1, a little past 1 just before.
static func back_out(k: float) -> float:
	var m := k - 1.0
	return 1.0 + (BACK_C1 + 1.0) * m * m * m + BACK_C1 * m * m


## True while `body` is mid-pop.
func is_popping(body: Node3D) -> bool:
	var visual := _visual_of(body)
	return visual != null and _pops.has(visual.get_instance_id())


## Squashes `body` by `amount` (shorter and wider) over `dur` seconds.
func squash(body: Node3D, amount: float, dur: float) -> void:
	_pop(body, Vector3(amount, -amount, amount), dur)


## Stretches `body` by `amount` (taller and thinner) over `dur` seconds.
func stretch(body: Node3D, amount: float, dur: float) -> void:
	_pop(body, Vector3(-amount * 0.5, amount, -amount * 0.5), dur)


func _pop(body: Node3D, delta_scale: Vector3, dur: float) -> void:
	if tuning == null or not tuning.enabled or dur <= 0.0 or delta_scale.is_zero_approx():
		return
	var visual := _visual_of(body)
	if visual == null:
		return
	var id := visual.get_instance_id()
	# A pop on a body mid-pop keeps the first rest scale, never the squashed one.
	var rest: Vector3 = _pops[id]["rest"] if _pops.has(id) else visual.scale
	_pops[id] = {"visual": visual, "rest": rest, "delta": delta_scale, "t": 0.0, "dur": dur}
	visual.scale = rest * (Vector3.ONE + delta_scale)


static func _visual_of(body: Variant) -> Node3D:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body) or not (body is Node):
		return null
	return (body as Node).get_node_or_null(^"Visual") as Node3D


func _tier(i: int) -> int:
	return clampi(i, 0, HitTier.COUNT - 1)


func _on_contact(event: ContactEvent) -> void:
	if event == null or tuning == null:
		return
	var tier := _tier(event.tier)
	squash(event.target, tuning.squash[tier], tuning.spring_s[tier])
	stretch(event.actor, tuning.stretch[tier], tuning.spring_s[tier])
	_burst_between(event.actor, event.target, tier, 1.0)


func _on_block_contact(event: ContactEvent) -> void:
	if event == null or tuning == null or tuning.block_scale <= 0.0:
		return
	var tier := _tier(event.tier)
	var s := tuning.block_scale
	squash(event.target, tuning.squash[tier] * s, tuning.spring_s[tier])
	squash(event.actor, tuning.squash[tier] * s * 0.5, tuning.spring_s[tier])
	_burst_between(event.actor, event.target, tier, s)


func _on_grab_started(carrier: Node3D, tackler: Node3D, _window_s: float) -> void:
	if tuning == null or tuning.grab_scale <= 0.0:
		return
	var light := HitTier.Tier.LIGHT
	squash(carrier, tuning.squash[light] * tuning.grab_scale, tuning.spring_s[light])
	stretch(tackler, tuning.stretch[light] * tuning.grab_scale, tuning.spring_s[light])
	_burst_between(tackler, carrier, light, tuning.grab_scale)


func _on_broken_tackle(carrier: Node3D, tackler: Node3D, _armor: bool) -> void:
	if tuning == null or tuning.broken_tackle_pop <= 0.0:
		return
	var dur := tuning.spring_s[HitTier.Tier.SOLID]
	stretch(carrier, tuning.broken_tackle_pop, dur)
	squash(tackler, tuning.broken_tackle_pop, dur)
	_burst_between(tackler, carrier, HitTier.Tier.SOLID, 1.0)


## How many particles the last burst threw, for tests (0 = none yet).
var last_burst_amount := 0


func _burst_between(a: Node3D, b: Node3D, tier: int, share: float) -> void:
	if tuning == null or not tuning.enabled or not is_inside_tree():
		return
	var amount := int(round(tuning.burst_amount[tier] * share))
	if amount <= 0 or not (a is Node3D and is_instance_valid(a)) or not (b is Node3D and is_instance_valid(b)):
		return
	var at := (a.global_position + b.global_position) * 0.5
	at.y = maxf(a.global_position.y, b.global_position.y) + tuning.burst_height_m
	var p := _burst_emitter()
	p.amount = amount
	p.initial_velocity_min = tuning.burst_speed_mps[tier] * 0.5
	p.initial_velocity_max = tuning.burst_speed_mps[tier]
	p.global_position = at
	p.restart()
	p.emitting = true
	last_burst_amount = amount


func _burst_emitter() -> CPUParticles3D:
	if _bursts.size() < BURST_POOL:
		var p := CPUParticles3D.new()
		p.name = "Burst%d" % _bursts.size()
		p.top_level = true
		p.one_shot = true
		p.emitting = false
		p.explosiveness = 1.0
		p.lifetime = tuning.burst_lifetime_s
		p.direction = Vector3.UP
		p.spread = 180.0
		p.gravity = Vector3(0.0, -9.0, 0.0)
		p.scale_amount_min = tuning.burst_size_m * 0.6
		p.scale_amount_max = tuning.burst_size_m * 1.4
		var fade := Gradient.new()
		fade.set_color(0, tuning.burst_color)
		fade.set_color(1, Color(tuning.burst_color.r, tuning.burst_color.g, tuning.burst_color.b, 0.0))
		p.color_ramp = fade
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_texture = YeetGroundFx.soft_dot()
		quad.material = mat
		p.mesh = quad
		add_child(p)
		_bursts.append(p)
		return p
	var reuse := _bursts[_next_burst % _bursts.size()]
	_next_burst += 1
	return reuse
