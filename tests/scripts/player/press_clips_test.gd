# Tests for the press jam clips: the defender and receiver of a PressJam play
# press_jam_defender / press_jam_receiver once from the jam's start, and give the body
# back when it ends.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const FRAME := 1.0 / 60.0

var _jam: PressJam
var _def: PlayerController
var _rec: PlayerController
var _def_vis: PlayerVisual
var _rec_vis: PlayerVisual


func before_test() -> void:
	_jam = PressJam.new()
	_jam.tuning = _jam.tuning.duplicate()
	_jam.tuning.press_chance = 1.0
	_jam.tuning.cpu_escape_chance = 0.0
	_jam.seed_rng(3)
	_rec = _player(Vector3.ZERO)
	_def = _player(Vector3(0, 0, 1.0))
	_def_vis = _def.get_node("Visual") as PlayerVisual
	_rec_vis = _rec.get_node("Visual") as PlayerVisual
	await await_idle_frame()


func after_test() -> void:
	_jam.reset()


func _player(at: Vector3) -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	body.global_position = at
	body.set_physics_process(false)
	return body


func _step(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		_def_vis._physics_process(FRAME)
		_rec_vis._physics_process(FRAME)
		_def_vis.animation_tree.advance(FRAME)
		_rec_vis.animation_tree.advance(FRAME)


func _jam_up() -> void:
	var pairs := [{"defender": _def, "receiver": _rec}]
	_jam.plan(pairs, Vector3(0, 0, 1))
	_jam.start(pairs, Vector3(0, 0, 1))
	assert_bool(_jam.is_jammed(_rec)).is_true()


func test_a_jam_plays_the_press_pair() -> void:
	_jam_up()
	assert_str(String(_def.press_jam_role)).is_equal("defender")
	assert_str(String(_rec.press_jam_role)).is_equal("receiver")
	_step(0.1)
	assert_str(String(_def_vis.active_move_clip())).is_equal("press_jam_defender")
	assert_str(String(_rec_vis.active_move_clip())).is_equal("press_jam_receiver")


func test_the_clips_end_with_the_jam() -> void:
	_jam_up()
	_step(0.1)
	_jam.mash(_rec)
	_jam.mash(_rec)
	_jam.step(FRAME)
	assert_str(String(_def.press_jam_role)).is_equal("")
	assert_str(String(_rec.press_jam_role)).is_equal("")
	_step(FRAME * 2.0)
	assert_str(String(_def_vis.active_move_clip())).is_not_equal("press_jam_defender")
	assert_str(String(_rec_vis.active_move_clip())).is_not_equal("press_jam_receiver")


func test_a_clip_plays_once_not_loops() -> void:
	_jam.tuning.min_hold_s = 0.95
	_jam.tuning.max_hold_s = 0.95
	_jam.tuning.base_hold_s = 0.95
	_jam_up()
	_step(0.8)
	assert_str(String(_rec.press_jam_role)).is_equal("receiver")
	assert_str(String(_rec_vis.active_move_clip())).is_not_equal("press_jam_receiver")
