# Tests for the football model on scenes/match/ball.tscn (issue #214): the
# placeholder capsule is replaced by assets/props/football.glb, sized and
# oriented like a real ball, and the ball's collision nodes are unchanged.
extends GdUnitTestSuite

const BALL_SCENE := "res://scenes/match/ball.tscn"
## The ball is 7,832 triangles; this leaves room for a re-export but
## catches a raw multi-million-triangle download committed by mistake.
const MAX_TRIS := 10000

var _ball: Node3D


func before_test() -> void:
	_ball = auto_free((load(BALL_SCENE) as PackedScene).instantiate())


func _mesh_instances(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		out.append(node as MeshInstance3D)
	if root is MeshInstance3D:
		out.append(root as MeshInstance3D)
	return out


func _tris(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		n += idx.size() / 3 if not idx.is_empty() else (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n


func test_mesh_is_the_football_model() -> void:
	var mesh_node := _ball.get_node(^"Mesh")
	assert_str(mesh_node.scene_file_path).is_equal("res://assets/props/football.glb")
	var instances := _mesh_instances(mesh_node)
	assert_int(instances.size()).is_equal(1)
	assert_bool(instances[0].mesh is CapsuleMesh).is_false()


func test_football_fits_the_triangle_budget() -> void:
	var mi := _mesh_instances(_ball.get_node(^"Mesh"))[0]
	assert_int(_tris(mi.mesh)).is_less_equal(MAX_TRIS)


func test_football_is_regulation_size_along_the_flight_axis() -> void:
	var mi := _mesh_instances(_ball.get_node(^"Mesh"))[0]
	var box := mi.get_aabb()
	# Long axis on Z, like the Loose capsule shape; about 0.28 m by 0.17 m.
	assert_float(box.size.z).is_equal_approx(0.28, 0.01)
	assert_float(box.size.x).is_between(0.12, 0.2)
	assert_float(box.size.y).is_between(0.12, 0.2)
	assert_vector(box.get_center()).is_equal_approx(Vector3.ZERO, Vector3.ONE * 0.01)


func test_visual_mesh_adds_no_physics() -> void:
	var mesh_node := _ball.get_node(^"Mesh")
	assert_array(mesh_node.find_children("*", "CollisionObject3D", true, false)).is_empty()
	assert_array(mesh_node.find_children("*", "CollisionShape3D", true, false)).is_empty()


func test_collision_nodes_are_unchanged() -> void:
	var body := _ball.get_node(^"Body") as Area3D
	assert_object(body).is_not_null()
	assert_int(body.collision_layer).is_equal(32)
	var body_shape := body.get_node(^"Shape") as CollisionShape3D
	assert_float((body_shape.shape as SphereShape3D).radius).is_equal_approx(0.14, 0.0001)
	var loose := _ball.get_node(^"Loose") as RigidBody3D
	assert_object(loose).is_not_null()
	assert_int(loose.collision_mask).is_equal(15)
	var loose_shape := (loose.get_node(^"Shape") as CollisionShape3D).shape as CapsuleShape3D
	assert_float(loose_shape.radius).is_equal_approx(0.09, 0.0001)
	assert_float(loose_shape.height).is_equal_approx(0.28, 0.0001)
	assert_int(_ball.find_children("*", "CollisionObject3D", true, false).size()).is_equal(2)
