# gdUnit4 tests for the UiFx autoload: focus sparks, press punch, slam in (issue #794).
extends GdUnitTestSuite

const UiFxScript := preload("res://scripts/autoload/ui_fx.gd")


func _fx() -> Node:
	var fx := auto_free(UiFxScript.new()) as Node
	add_child(fx)
	return fx


func test_autoload_is_registered() -> void:
	assert_object(get_tree().root.get_node_or_null(^"UiFx")).is_not_null()


func test_tuning_loads_from_data() -> void:
	var fx := _fx()
	assert_object(fx.tuning).is_not_null()
	assert_str(fx.tuning.resource_path).is_equal(UiFxScript.TUNING_PATH)


func test_sparks_fly_off_the_top_of_the_focused_control() -> void:
	var fx := _fx()
	var btn := auto_free(Button.new()) as Button
	btn.position = Vector2(100, 200)
	btn.size = Vector2(240, 50)
	add_child(btn)
	var emitter := fx.spark_at(btn) as CPUParticles2D
	assert_object(emitter).is_not_null()
	assert_vector(emitter.position).is_equal_approx(Vector2(220, 200), Vector2(0.5, 0.5))
	assert_float(emitter.emission_rect_extents.x).is_equal_approx(120.0, 0.5)
	assert_bool(emitter.emitting).is_true()


func test_focus_change_sparks_the_new_focus() -> void:
	var fx := _fx()
	var a := auto_free(Button.new()) as Button
	var b := auto_free(Button.new()) as Button
	b.position = Vector2(0, 300)
	b.size = Vector2(100, 40)
	add_child(a)
	add_child(b)
	for e: CPUParticles2D in fx._emitters:
		e.emitting = false
	b.grab_focus()
	await await_idle_frame()
	await await_idle_frame()
	var hit := false
	for e: CPUParticles2D in fx._emitters:
		if e.emitting and is_equal_approx(e.position.y, 300.0):
			hit = true
	assert_bool(hit).is_true()


func test_no_sparks_when_turned_off_or_hidden() -> void:
	var fx := _fx()
	var btn := auto_free(Button.new()) as Button
	add_child(btn)
	btn.visible = false
	assert_object(fx.spark_at(btn)).is_null()
	btn.visible = true
	fx.tuning = fx.tuning.duplicate()
	fx.tuning.sparks = false
	assert_object(fx.spark_at(btn)).is_null()


func test_pressed_buttons_punch_and_spring_back() -> void:
	var fx := _fx()
	var btn := auto_free(Button.new()) as Button
	btn.size = Vector2(100, 40)
	add_child(btn)
	fx.punch(btn)
	assert_float(btn.scale.x).is_equal_approx(fx.tuning.press_scale, 0.001)
	assert_vector(btn.pivot_offset).is_equal(Vector2(50, 20))
	await await_millis(int(fx.tuning.press_sec * 1000.0) + 120)
	assert_vector(btn.scale).is_equal_approx(Vector2.ONE, Vector2(0.01, 0.01))


func test_buttons_added_anywhere_get_the_punch() -> void:
	var fx := _fx()
	var btn := auto_free(Button.new()) as Button
	add_child(btn)
	assert_bool(btn.pressed.is_connected(fx.punch)).is_true()


func test_slam_in_lands_at_full_size_and_opacity() -> void:
	var fx := _fx()
	var panel := auto_free(PanelContainer.new()) as PanelContainer
	panel.size = Vector2(200, 100)
	add_child(panel)
	var tw: Tween = fx.slam_in(panel)
	assert_float(panel.scale.x).is_equal_approx(fx.tuning.slam_from_scale, 0.001)
	assert_float(panel.modulate.a).is_equal(0.0)
	await tw.finished
	assert_vector(panel.scale).is_equal_approx(Vector2.ONE, Vector2(0.001, 0.001))
	assert_float(panel.modulate.a).is_equal_approx(1.0, 0.001)
	assert_float(panel.rotation_degrees).is_equal_approx(0.0, 0.001)
