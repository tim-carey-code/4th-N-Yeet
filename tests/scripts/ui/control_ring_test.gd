# The control ring (issue #209): shows on the human-controlled body only, flat
# on the turf, driven by data, and never adds physics nodes.
class_name ControlRingTest
extends GdUnitTestSuite

const CAPSULE := preload("res://scenes/match/player_capsule.tscn")
const TUNING_PATH := "res://data/ui/control_ring_tuning.tres"


func _body(human := true) -> PlayerController:
	var body := CAPSULE.instantiate() as PlayerController
	body.human_controlled = human
	add_child(body)
	return auto_free(body)


func _ring(body: PlayerController, tuning: ControlRingTuning = null, slot := 0) -> ControlRing:
	var ring := ControlRing.attach(body, tuning, slot)
	ring.refresh()
	return ring


func test_tuning_file_loads_and_validates() -> void:
	var tuning := load(TUNING_PATH) as ControlRingTuning
	assert_object(tuning).is_not_null()
	assert_array(tuning.validate()).is_empty()
	assert_float(tuning.inner_radius_m).is_greater(0.35)


func test_bad_tuning_is_reported() -> void:
	var tuning := ControlRingTuning.new()
	tuning.thickness_m = 0.0
	tuning.segments = 3
	assert_int(tuning.validate().size()).is_equal(2)


func test_visible_only_while_human_controlled() -> void:
	var human := _body(true)
	var cpu := _body(false)
	var human_ring := _ring(human)
	var cpu_ring := _ring(cpu)
	assert_bool(human_ring.visible).is_true()
	assert_bool(cpu_ring.visible).is_false()
	human.human_controlled = false
	cpu.human_controlled = true
	human_ring.refresh()
	cpu_ring.refresh()
	assert_bool(human_ring.visible).is_false()
	assert_bool(cpu_ring.visible).is_true()


func test_adds_only_a_mesh_no_physics_nodes() -> void:
	var body := _body()
	var before := body.find_children("*", "CollisionObject3D", true, false).size() \
		+ body.find_children("*", "CollisionShape3D", true, false).size()
	var ring := _ring(body)
	var after := body.find_children("*", "CollisionObject3D", true, false).size() \
		+ body.find_children("*", "CollisionShape3D", true, false).size()
	assert_int(after).is_equal(before)
	assert_object(ring).is_instanceof(MeshInstance3D)
	# The only child is the name tag (#523), a plain label with no physics.
	for child in ring.get_children():
		assert_object(child).is_instanceof(Label3D)


func test_sits_flat_on_the_turf_even_when_the_body_is_airborne() -> void:
	var body := _body()
	var ring := _ring(body)
	body.global_position = Vector3(3.0, 2.5, -4.0)
	body.rotation = Vector3(0.4, 1.0, 0.2)
	ring.refresh()
	var tuning := ring.tuning
	assert_vector(ring.global_position).is_equal_approx(Vector3(3.0, tuning.height_m, -4.0), Vector3.ONE * 0.0001)
	assert_vector(ring.global_basis.y).is_equal_approx(Vector3.UP, Vector3.ONE * 0.0001)


func test_ring_size_comes_from_the_tuning() -> void:
	var tuning := ControlRingTuning.new()
	tuning.inner_radius_m = 1.0
	tuning.thickness_m = 0.5
	var ring := _ring(_body(), tuning)
	var aabb := ring.mesh.get_aabb()
	var radius := tuning.inner_radius_m + tuning.thickness_m + tuning.turbo_gap_m + tuning.turbo_thickness_m
	assert_float(aabb.size.x).is_equal_approx(radius * 2.0, 0.0001)
	assert_float(aabb.size.y).is_equal_approx(0.0, 0.0001)
	var small := _ring(_body())
	assert_float(small.mesh.get_aabb().size.x).is_less(aabb.size.x)


func test_slot_picks_the_colour_from_the_tuning() -> void:
	var tuning := load(TUNING_PATH) as ControlRingTuning
	var one := _ring(_body(), null, 0)
	var two := _ring(_body(), null, 1)
	assert_object((one.material_override as ShaderMaterial).get_shader_parameter(&"slot_color")).is_equal(tuning.color_for_slot(0))
	assert_object((two.material_override as ShaderMaterial).get_shader_parameter(&"slot_color")).is_equal(tuning.color_for_slot(1))
	assert_bool(tuning.color_for_slot(0) == tuning.color_for_slot(1)).is_false()


func test_turbo_arc_reads_drain_refill_and_active_state() -> void:
	var body := _body()
	var ring := _ring(body)
	var material := ring.material_override as ShaderMaterial
	assert_float(material.get_shader_parameter(&"turbo_fraction")).is_equal(1.0)
	body.movement.step(Vector3.FORWARD, true, 0.25)
	ring.refresh()
	var drained: float = material.get_shader_parameter(&"turbo_fraction")
	assert_float(drained).is_less(1.0)
	assert_float(drained).is_equal_approx(body.get_turbo(), 0.0001)
	assert_bool(material.get_shader_parameter(&"turbo_active")).is_true()
	body.movement.step(Vector3.ZERO, false, 1.0)
	ring.refresh()
	assert_float(material.get_shader_parameter(&"turbo_fraction")).is_greater(drained)
	assert_bool(material.get_shader_parameter(&"turbo_active")).is_false()


func test_the_arc_uses_the_newly_controlled_bodys_turbo_and_warning_tuning() -> void:
	var body := _body(false)
	var ring := _ring(body)
	var material := ring.material_override as ShaderMaterial
	assert_bool(ring.visible).is_false()
	body.movement.turbo = 0.0
	body.human_controlled = true
	ring.refresh()
	assert_bool(ring.visible).is_true()
	assert_float(material.get_shader_parameter(&"turbo_fraction")).is_equal(0.0)
	assert_float(material.get_shader_parameter(&"low_threshold")).is_equal_approx(ring.tuning.turbo_low_threshold, 0.0001)
	assert_object(material.get_shader_parameter(&"low_track_color")).is_equal(ring.tuning.turbo_low_track_color)
	assert_int(ring.mesh.get_surface_count()).is_equal(1)


# --- Name tag (issue #523) ---

func _named_body(last: String, first := "Pat", nick := "") -> PlayerController:
	var body := _body()
	var data := PlayerData.new()
	data.first_name = first
	data.last_name = last
	data.nickname = nick
	body.player_data = data
	return body


func test_name_tag_defaults_validate_and_bad_values_are_reported() -> void:
	var tuning := load(TUNING_PATH) as ControlRingTuning
	assert_array(tuning.validate()).is_empty()
	assert_int(tuning.name_font_size).is_greater(0)
	var bad := tuning.duplicate() as ControlRingTuning
	bad.name_pixel_size = 0.0
	assert_int(bad.validate().size()).is_equal(1)
	bad.name_font_size = -1
	assert_bool(bad.validate().is_empty()).is_false()


func test_name_tag_shows_the_controlled_players_last_name() -> void:
	var ring := _ring(_named_body("Vega"))
	assert_str(ring.name_text()).is_equal("Vega")
	var tag := ring.get_name_tag()
	assert_int(tag.billboard).is_equal(BaseMaterial3D.BILLBOARD_ENABLED)
	assert_bool(tag.is_visible_in_tree()).is_true()


func test_name_tag_follows_a_change_of_player_data() -> void:
	var body := _named_body("Vega")
	var ring := _ring(body)
	var other := PlayerData.new()
	other.last_name = "Price"
	body.player_data = other
	ring.refresh()
	assert_str(ring.name_text()).is_equal("Price")


func test_name_tag_falls_back_to_the_nickname_then_to_nothing() -> void:
	assert_str(_ring(_named_body("", "Pat", "Flash")).name_text()).is_equal("Flash")
	assert_str(_ring(_named_body("", "Pat", "")).name_text()).is_equal("")
	assert_str(_ring(_body()).name_text()).is_equal("")


func test_name_tag_hides_with_the_ring_for_cpu_players() -> void:
	var body := _named_body("Vega")
	var ring := _ring(body)
	body.human_controlled = false
	ring.refresh()
	assert_bool(ring.visible).is_false()
	assert_bool(ring.get_name_tag().is_visible_in_tree()).is_false()


func test_name_tag_is_off_when_the_tuning_says_so() -> void:
	var tuning := (load(TUNING_PATH) as ControlRingTuning).duplicate() as ControlRingTuning
	tuning.name_font_size = 0
	var ring := _ring(_named_body("Vega"), tuning)
	assert_object(ring.get_name_tag()).is_null()
	assert_str(ring.name_text()).is_equal("")


func test_name_tag_comes_from_the_tuning() -> void:
	var tuning := (load(TUNING_PATH) as ControlRingTuning).duplicate() as ControlRingTuning
	tuning.name_font_size = 30
	tuning.name_pixel_size = 0.01
	tuning.name_offset_px = Vector2(4, 50)
	var tag := _ring(_named_body("Vega"), tuning).get_name_tag()
	assert_int(tag.font_size).is_equal(30)
	assert_float(tag.pixel_size).is_equal_approx(0.01, 0.0001)
	assert_vector(tag.offset).is_equal(Vector2(4, -50))


func test_name_tag_adds_no_physics_nodes() -> void:
	var body := _named_body("Vega")
	var before := body.find_children("*", "CollisionObject3D", true, false).size()
	_ring(body)
	assert_int(body.find_children("*", "CollisionObject3D", true, false).size()).is_equal(before)
