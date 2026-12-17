# Tests for ContactPop (Haymaker): hits squash the hit body, stretch the hitter,
# spring back to rest, and throw a burst. Looks only.
extends GdUnitTestSuite

var _pop: ContactPop
var _nodes: Array = []


func before_test() -> void:
	_pop = ContactPop.new()
	_pop.tuning = (load("res://data/match/contact_pop_tuning.tres") as ContactPopTuning).duplicate()
	add_child(_pop)
	_pop.set_process(false)


func after_test() -> void:
	for n in _nodes + [_pop]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()


func _body(x: float, rest := Vector3.ONE) -> Node3D:
	var b := Node3D.new()
	var v := Node3D.new()
	v.name = "Visual"
	v.scale = rest
	b.add_child(v)
	add_child(b)
	b.global_position = Vector3(x, 0, 0)
	_nodes.append(b)
	return b


func _vis(b: Node3D) -> Node3D:
	return b.get_node("Visual") as Node3D


func test_tuning_is_valid_and_on() -> void:
	var t: ContactPopTuning = load("res://data/match/contact_pop_tuning.tres")
	assert_array(t.validate()).is_empty()
	assert_bool(t.enabled).is_true()
	# Bigger tiers pop harder.
	for i in HitTier.COUNT - 1:
		assert_float(t.squash[i + 1]).is_greater(t.squash[i])
		assert_int(t.burst_amount[i + 1]).is_greater(t.burst_amount[i])


func test_a_hit_squashes_the_target_stretches_the_hitter_then_springs_back() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	var e := ContactEvent.tackle(tackler, carrier, Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY, 8.0, 0.0)
	_pop._on_contact(e)
	var sq := _pop.tuning.squash[HitTier.Tier.HEAVY]
	assert_float(_vis(carrier).scale.y).is_equal_approx(1.0 - sq, 0.001)
	assert_float(_vis(carrier).scale.x).is_equal_approx(1.0 + sq, 0.001)
	assert_float(_vis(tackler).scale.y).is_greater(1.0)
	assert_float(_vis(tackler).scale.x).is_less(1.0)
	assert_int(_pop.last_burst_amount).is_equal(_pop.tuning.burst_amount[HitTier.Tier.HEAVY])
	# Springs back, overshooting a little on the way, and ends exactly at rest.
	var overshoot := false
	for i in 60:
		_pop.step(1.0 / 60.0)
		if _vis(carrier).scale.y > 1.001:
			overshoot = true
	assert_bool(overshoot).is_true()
	assert_vector(_vis(carrier).scale).is_equal(Vector3.ONE)
	assert_vector(_vis(tackler).scale).is_equal(Vector3.ONE)
	assert_bool(_pop.is_popping(carrier)).is_false()


func test_a_second_hit_mid_pop_keeps_the_real_rest_scale() -> void:
	var rest := Vector3(1.1, 1.1, 1.1)
	var carrier := _body(0.0, rest)
	_pop.squash(carrier, 0.2, 0.2)
	_pop.step(0.02)
	_pop.squash(carrier, 0.2, 0.2)
	for i in 30:
		_pop.step(1.0 / 60.0)
	assert_vector(_vis(carrier).scale).is_equal_approx(rest, Vector3(0.0001, 0.0001, 0.0001))


func test_off_does_nothing() -> void:
	_pop.tuning.enabled = false
	var carrier := _body(0.0)
	_pop.squash(carrier, 0.2, 0.2)
	assert_vector(_vis(carrier).scale).is_equal(Vector3.ONE)


func test_grabs_and_broken_tackles_pop_too() -> void:
	var carrier := _body(0.0)
	var tackler := _body(0.7)
	_pop._on_grab_started(carrier, tackler, 1.0)
	assert_float(_vis(carrier).scale.y).is_less(1.0)
	_pop.clear()
	_pop._on_broken_tackle(carrier, tackler, false)
	# The carrier powers through tall; the tackler bounces off squashed.
	assert_float(_vis(carrier).scale.y).is_greater(1.0)
	assert_float(_vis(tackler).scale.y).is_less(1.0)
	_pop.clear()
	assert_vector(_vis(carrier).scale).is_equal(Vector3.ONE)


func test_a_body_with_no_visual_is_skipped() -> void:
	var bare := Node3D.new()
	add_child(bare)
	_nodes.append(bare)
	_pop.squash(bare, 0.2, 0.2)
	assert_bool(_pop.is_popping(bare)).is_false()
