# Regression for the per-tick pass order of PlayerController.physics_step (#621).
# Plan (input, lunge contact, wall moves) -> one move -> land -> face.
extends GdUnitTestSuite


## Records each phase as it runs, then lets the real one run.
class RecordingBody extends PlayerController:
	var order: Array[StringName] = []

	func _phase_plan(delta: float) -> bool:
		order.append(&"plan")
		return super(delta)

	func _phase_move() -> void:
		order.append(&"move")
		super()

	func _phase_land() -> void:
		order.append(&"land")
		super()

	func _phase_face(delta: float, held: bool) -> void:
		order.append(&"face")
		super(delta, held)

	func _step_tackle_slide(delta: float) -> void:
		order.append(&"slide")
		super(delta)

	func _check_lunge_contact(speed_mps: float) -> bool:
		order.append(&"lunge_contact")
		return super(speed_mps)


var _body: RecordingBody


func before_test() -> void:
	_body = RecordingBody.new()
	_body.human_controlled = false
	add_child(_body)


func after_test() -> void:
	if is_instance_valid(_body):
		_body.get_parent().remove_child(_body)
		_body.free()


func test_a_normal_tick_runs_plan_move_land_face_once_each() -> void:
	_body.move_command = Vector3(0, 0, 1)
	_body.physics_step(1.0 / 60.0)
	assert_array(_body.order).is_equal([&"plan", &"move", &"land", &"face"])


func test_the_order_holds_every_tick() -> void:
	_body.move_command = Vector3(0, 0, 1)
	for i in 3:
		_body.physics_step(1.0 / 60.0)
	assert_int(_body.order.count(&"move")).is_equal(3)
	assert_array(_body.order.slice(4, 8)).is_equal([&"plan", &"move", &"land", &"face"])


func test_a_tackle_slide_moves_once_and_skips_the_other_phases() -> void:
	_body.start_tackle_slide(Vector3(2, 0, 0), 4.0)
	_body.physics_step(1.0 / 60.0)
	assert_array(_body.order).is_equal([&"slide"])


func test_lunge_contact_resolves_inside_plan_before_the_body_moves() -> void:
	var tackle := Tackle.new()
	tackle.tuning = (tackle.tuning as TackleTuning).duplicate()
	tackle.tuning.lunge_windup_s = 0.0
	tackle.tuning.lunge_reach_m = 1.6
	add_child(tackle)
	var carrier := PlayerController.new()
	carrier.human_controlled = false
	add_child(carrier)
	carrier.global_position = Vector3(0, 0, 0.5)
	var defense: DefenseAITuning = load("res://data/difficulty/defense_ai_default.tres")
	assert_bool(_body.start_tackle_lunge(Vector3(0, 0, 1), carrier, tackle, defense)).is_true()
	_body.physics_step(1.0 / 60.0)
	assert_array(_body.order).is_equal([&"plan", &"lunge_contact", &"move", &"land", &"face"])
	for n in [carrier, tackle]:
		n.get_parent().remove_child(n)
		n.free()
