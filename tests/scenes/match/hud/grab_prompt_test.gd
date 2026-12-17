# Tests for the grab prompt (Haymaker): "mash to break free" over a grabbed human
# carrier with a bar of his presses, "tackle again to throw him" over a human grabber
# with a bar of the time left, nothing for a CPU-only grab or no grab.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const Phase := MatchStateMachine.Phase

var _bus: Node
var _tackle: Tackle
var _prompt: GrabPrompt
var _nodes: Array = []


func before_test() -> void:
	_bus = EventsScript.new()
	_tackle = Tackle.new()
	_tackle.events = _bus
	_tackle.grab_requires_floor = false
	_tackle.tuning = (load("res://data/rules/tackle_tuning.tres") as TackleTuning).duplicate()
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_shift = 0.0
	_tackle.tuning.big_hit_shift = 0.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.grab_cpu_escape_chance = 0.0
	_tackle.tuning.grab_cpu_throw_chance = 0.0
	add_child(_tackle)
	_tackle.set_physics_process(false)
	_bus.match_phase_changed.emit(Phase.LIVE, Phase.PRE_SNAP, false)
	_prompt = GrabPrompt.new()
	_prompt.tackle = _tackle
	add_child(_prompt)
	_prompt.set_process(false)


func after_test() -> void:
	for n in _nodes + [_prompt, _tackle]:
		if is_instance_valid(n):
			n.get_parent().remove_child(n)
			n.free()
	_nodes.clear()
	_bus.free()


func _body(x: float, human: bool) -> PlayerController:
	var b := PlayerController.new()
	b.events = _bus
	b.human_controlled = human
	b.carrier_moves_need_ball = false
	b.set_physics_process(false)
	add_child(b)
	b.global_position = Vector3(x, 0, 0)
	_nodes.append(b)
	return b


func _grab(carrier: PlayerController, tackler: PlayerController) -> void:
	_tackle.attempt_tackle(carrier, TackleParticipant.create(95.0, 6.0),
			tackler, TackleParticipant.create(95.0, 6.0))
	assert_bool(_tackle.is_grabbed(carrier)).is_true()


func test_tuning_is_valid() -> void:
	var t: GrabPromptTuning = load("res://data/ui/grab_prompt_tuning.tres")
	assert_array(t.validate()).is_empty()
	var bad := t.duplicate() as GrabPromptTuning
	bad.font_px = 0
	assert_array(bad.validate()).is_not_empty()


func test_nothing_shows_with_no_grab() -> void:
	_prompt.step(0.016)
	assert_int(_prompt.kind()).is_equal(GrabPrompt.Kind.NONE)
	assert_bool(_prompt.visible).is_false()


func test_a_grabbed_human_carrier_is_told_to_mash_and_the_bar_fills() -> void:
	_grab(_body(0.0, true), _body(0.7, false))
	_prompt.step(0.016)
	assert_int(_prompt.kind()).is_equal(GrabPrompt.Kind.MASH)
	assert_bool(_prompt.visible).is_true()
	assert_str(_prompt.text()).is_not_empty()
	assert_float(_prompt.fill()).is_equal(0.0)
	_tackle.grab_mash()
	_prompt.step(0.016)
	assert_float(_prompt.fill()).is_greater(0.0)


func test_a_human_grabber_is_told_to_throw_with_the_time_left() -> void:
	_grab(_body(0.0, false), _body(0.7, true))
	_prompt.step(0.016)
	assert_int(_prompt.kind()).is_equal(GrabPrompt.Kind.THROW)
	assert_float(_prompt.fill()).is_equal_approx(1.0, 0.01)
	_tackle.step_grab(_tackle.tuning.grab_window_s * 0.5)
	_prompt.step(0.016)
	assert_float(_prompt.fill()).is_equal_approx(0.5, 0.05)


func test_a_cpu_only_grab_shows_nothing() -> void:
	_grab(_body(0.0, false), _body(0.7, false))
	_prompt.step(0.016)
	assert_int(_prompt.kind()).is_equal(GrabPrompt.Kind.NONE)


func test_the_prompt_goes_when_the_grab_ends() -> void:
	_grab(_body(0.0, true), _body(0.7, false))
	_prompt.step(0.016)
	for i in _tackle.tuning.grab_presses_needed:
		_tackle.grab_mash()
	_prompt.step(0.016)
	assert_bool(_prompt.visible).is_false()


func test_the_words_are_in_the_hud_table() -> void:
	for key: StringName in [&"HUD_GRAB_MASH", &"HUD_GRAB_MASH_HINT", &"HUD_GRAB_THROW"]:
		assert_str(TranslationServer.translate(key)).is_not_equal(String(key))


func test_a_jammed_human_receiver_gets_the_mash_prompt() -> void:
	var drv := AIDefenseDriver.new()
	add_child(drv)
	drv.set_physics_process(false)
	_nodes.append(drv)
	drv.press.tuning = drv.press.tuning.duplicate()
	drv.press.tuning.press_chance = 1.0
	var rec := _body(0.0, true)
	var def := _body(0.0, false)
	def.global_position = Vector3(0, 0, 1.0)
	_prompt.press_drivers = [drv]
	_prompt.step(0.1)
	assert_int(_prompt.kind()).is_equal(GrabPrompt.Kind.NONE)
	var pairs := [{"defender": def, "receiver": rec}]
	drv.press.plan(pairs, Vector3(0, 0, 1))
	drv.press.start(pairs, Vector3(0, 0, 1))
	_prompt.step(0.1)
	assert_int(_prompt.kind()).is_equal(GrabPrompt.Kind.MASH)
	assert_float(_prompt.fill()).is_equal(0.0)
	drv.press.mash(rec)
	_prompt.step(0.1)
	assert_float(_prompt.fill()).is_greater(0.0)
