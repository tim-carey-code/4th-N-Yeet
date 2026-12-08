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
	assert_array(ring.get_children()).is_empty()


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
	assert_float(aabb.size.x).is_equal_approx(3.0, 0.05)
	assert_float(aabb.size.y).is_equal_approx(0.0, 0.0001)
	var small := _ring(_body())
	assert_float(small.mesh.get_aabb().size.x).is_less(aabb.size.x)


func test_slot_picks_the_colour_from_the_tuning() -> void:
	var tuning := load(TUNING_PATH) as ControlRingTuning
	var one := _ring(_body(), null, 0)
	var two := _ring(_body(), null, 1)
	assert_object((one.material_override as StandardMaterial3D).albedo_color).is_equal(tuning.color_for_slot(0))
	assert_object((two.material_override as StandardMaterial3D).albedo_color).is_equal(tuning.color_for_slot(1))
	assert_bool(tuning.color_for_slot(0) == tuning.color_for_slot(1)).is_false()
