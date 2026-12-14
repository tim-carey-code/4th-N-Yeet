# The batch-3 celebration and taunt clips wired into PlayerVisual (issue #738, Phase B):
# the three touchdown celebrations and the high step drive the whole body, the chest
# thump and the ball spin play on the upper layer, a teammate without the ball never
# spikes (Decision 2), and the ball draws the spike leaving the hand without changing
# possession (Decision 1). Each test starts with the clips taken out of the player's
# library and puts a stand-in Animation of a known length where it needs one, so the
# coded FlairPose fallbacks are checked apart from the authored files.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const BALL_SCENE := preload("res://scenes/match/ball.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const FRAME := 1.0 / 60.0
const CELEBRATE_CLIPS: Array[StringName] = [PlayerVisual.CELEBRATE_SPIKE, PlayerVisual.CELEBRATE_BACKFLIP,
		PlayerVisual.CELEBRATE_ARCADE_POSE]
const UPPER_CLIPS: Array[StringName] = [PlayerVisual.TAUNT_CHEST_THUMP_CLIP,
		PlayerVisual.TAUNT_BALL_SPIN_CLIP]

var _bus: Node
var _body: PlayerController
var _v: PlayerVisual
## Every visual under test is stepped here, like the game steps them all.
var _vs: Array[PlayerVisual] = []
var _ball: Ball


func before_test() -> void:
	PlayerVisual._move_clip_cache.clear()
	UpperBodyLayer._clip_cache.clear()
	_body = _player()
	_v = _body.get_node("Visual") as PlayerVisual
	_vs = [_v]
	_bus = auto_free(EventsScript.new())
	_ball = auto_free(BALL_SCENE.instantiate()) as Ball
	_ball.events = _bus
	add_child(_ball)
	_ball.set_physics_process(false)
	_body.ball = _ball
	_ball.give_to(_body)
	await await_idle_frame()
	for clip: StringName in CELEBRATE_CLIPS + [PlayerVisual.TAUNT_HIGH_STEP] + UPPER_CLIPS:
		_uninstall(_v, clip)
	_step(FRAME)


func after_test() -> void:
	PlayerVisual._move_clip_cache.clear()
	UpperBodyLayer._clip_cache.clear()


func _player() -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	body.set_physics_process(false)
	return body


func _visual_of(body: PlayerController) -> PlayerVisual:
	var v := body.get_node("Visual") as PlayerVisual
	_vs.append(v)
	return v


func _step(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		for v: PlayerVisual in _vs:
			v._physics_process(FRAME)
			v.animation_tree.advance(FRAME)
		# The controller's own state machine, as the game's physics would: the taunt
		# ends itself at its duration.
		_body.carrier_moves.step(Vector3.ZERO, FRAME)
		if is_instance_valid(_ball):
			_ball.advance(FRAME)


## Steps the ball alone until its drawn spike bounce has run to `age_s` from its
## release (#738). No-op before the draw has started.
func _step_ball_to(age_s: float) -> void:
	if not is_instance_valid(_ball):
		return
	var guard := 2000
	while _ball._spike_draw_age_s >= 0.0 and _ball._spike_draw_age_s < age_s and guard > 0:
		_ball.advance(FRAME)
		guard -= 1


## Takes a clip out of the player's library, as if its file were missing.
func _uninstall(v: PlayerVisual, clip: StringName) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	if lib.has_animation(clip):
		lib.remove_animation(clip)
	v._move_clips_ready.erase(clip)


## A stand-in move clip of a known length.
func _install(v: PlayerVisual, clip: StringName, length_s: float) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	var anim := Animation.new()
	anim.length = length_s
	if lib.has_animation(clip):
		lib.remove_animation(clip)
	lib.add_animation(clip, anim)
	v._move_clips_ready[clip] = true


## A stand-in upper-layer clip of a known length.
func _install_upper(v: PlayerVisual, clip: StringName, length_s: float) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	var anim := Animation.new()
	anim.length = length_s
	if lib.has_animation(clip):
		lib.remove_animation(clip)
	lib.add_animation(clip, anim)


func _scale(v: PlayerVisual, clip: StringName) -> float:
	return v.animation_tree.get("parameters/%s_scale/scale" % clip) as float


func _clip_is_on(v: PlayerVisual) -> String:
	return String(v.active_move_clip())


func _end_celebration() -> void:
	_step(_v.flair.celebration_s)
	assert_bool(_v.is_in_flair()).is_false()


func _start_taunt() -> void:
	_body.carrier_moves.start_taunt()
	_body.taunted.emit()


# --- the celebrations -------------------------------------------------------

func test_each_celebration_plays_its_clip_and_turns_the_coded_pose_off() -> void:
	for clip: StringName in CELEBRATE_CLIPS:
		_install(_v, clip, _v.flair.celebration_s)
	var clips: Array[StringName] = [PlayerVisual.CELEBRATE_SPIKE, PlayerVisual.CELEBRATE_BACKFLIP,
			PlayerVisual.CELEBRATE_ARCADE_POSE]
	for kind: int in [FlairPose.Celebration.SPIKE, FlairPose.Celebration.BACKFLIP,
			FlairPose.Celebration.ARCADE_POSE]:
		_body.roster_index = kind
		_body.celebrate()
		_step(0.1)
		assert_str(_clip_is_on(_v)).is_equal(String(clips[kind]))
		# The coded celebration pose is off while the clip drives the body.
		assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
		_end_celebration()


func test_the_coded_celebration_pose_is_the_fallback_without_the_clip() -> void:
	_body.celebrate()
	_step(0.1)
	assert_str(_clip_is_on(_v)).is_empty()
	assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()
	assert_int(_v._celebrate_kind).is_equal(FlairPose.Celebration.SPIKE)


## Decision 2 (#738): only the scorer gets the spike clip; a teammate without the
## ball takes the next celebration in the order that is not the spike, on the pick
## and on an explicit spike kind alike. Holding the ball decides, not the roster.
func test_a_teammate_without_the_ball_never_spikes() -> void:
	var scorer := _body
	var sv := _v
	var teammate := _player()
	var tv := _visual_of(teammate)
	scorer.roster_index = 0
	teammate.roster_index = 0
	for v: PlayerVisual in [sv, tv]:
		for clip: StringName in CELEBRATE_CLIPS:
			_install(v, clip, v.flair.celebration_s)
	# The scorer holds the ball, so he spikes.
	scorer.celebrate()
	_step(0.1)
	assert_int(sv._celebrate_kind).is_equal(FlairPose.Celebration.SPIKE)
	assert_str(_clip_is_on(sv)).is_equal(String(PlayerVisual.CELEBRATE_SPIKE))
	_end_celebration()
	# A teammate picks the next non-spike celebration instead.
	teammate.celebrate()
	_step(0.1)
	assert_int(tv._celebrate_kind).is_equal(FlairPose.Celebration.BACKFLIP)
	assert_str(_clip_is_on(tv)).is_equal(String(PlayerVisual.CELEBRATE_BACKFLIP))
	_end_celebration()
	# An explicit spike kind is overridden for him too.
	teammate.celebrate(FlairPose.Celebration.SPIKE)
	_step(0.1)
	assert_int(tv._celebrate_kind).is_equal(FlairPose.Celebration.BACKFLIP)
	_end_celebration()
	# The scorer keeps an explicit spike.
	scorer.celebrate(FlairPose.Celebration.SPIKE)
	_step(0.1)
	assert_int(sv._celebrate_kind).is_equal(FlairPose.Celebration.SPIKE)
	_end_celebration()


func test_the_celebration_clips_are_ball_hand_one_shots_and_the_high_step_loops() -> void:
	for clip: StringName in CELEBRATE_CLIPS:
		assert_bool(PlayerVisual.MOVE_CLIPS[clip].get("ball_hand", false)).is_true()
		assert_bool(PlayerVisual.MOVE_CLIPS[clip].get("loop", true)).is_false()
	assert_bool(PlayerVisual.MOVE_CLIPS[PlayerVisual.TAUNT_HIGH_STEP].get("ball_hand", false)).is_true()
	assert_bool(PlayerVisual.MOVE_CLIPS[PlayerVisual.TAUNT_HIGH_STEP].get("loop", false)).is_true()


# --- the high step ----------------------------------------------------------

func test_the_high_step_taunt_plays_its_looped_clip_and_turns_the_coded_bob_off() -> void:
	_install(_v, PlayerVisual.TAUNT_HIGH_STEP, 0.4)
	_start_taunt()
	_step(0.1)
	assert_str(_clip_is_on(_v)).is_equal(String(PlayerVisual.TAUNT_HIGH_STEP))
	assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	# The taunt outlasts the 0.4 s clip: it loops until the taunt ends.
	_step(0.5)
	assert_str(_clip_is_on(_v)).is_equal(String(PlayerVisual.TAUNT_HIGH_STEP))
	# It ends with the taunt's duration.
	_step(_body.carrier_tuning.taunt_duration_s)
	assert_str(_clip_is_on(_v)).is_empty()


func test_the_coded_high_step_is_the_fallback_without_the_clip() -> void:
	_start_taunt()
	_step(0.1)
	assert_str(_clip_is_on(_v)).is_empty()
	assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_high_step_clip_scale_keeps_pace_between_its_floor_and_cap() -> void:
	var mt: MovementTuning = _body.movement.tuning
	var ct: CarrierMoveTuning = _body.carrier_tuning
	var v_ref := mt.top_speed_mps * (1.0 - ct.taunt_speed_cost)
	assert_float(v_ref).is_greater(0.0)
	assert_float(PlayerVisual.high_step_clip_scale(v_ref, mt, ct, _v.tuning)).is_equal_approx(1.0, 0.0001)
	assert_float(PlayerVisual.high_step_clip_scale(0.0, mt, ct, _v.tuning)).is_equal(_v.tuning.min_time_scale)
	assert_float(PlayerVisual.high_step_clip_scale(100.0, mt, ct, _v.tuning)).is_equal(_v.tuning.max_time_scale)
	assert_float(PlayerVisual.high_step_clip_scale(v_ref * 0.8, mt, ct, _v.tuning)).is_equal_approx(0.8, 0.0001)
	# Missing tunings leave the clip at its authored speed.
	assert_float(PlayerVisual.high_step_clip_scale(10.0, null, ct, _v.tuning)).is_equal(1.0)
	assert_float(PlayerVisual.high_step_clip_scale(10.0, mt, null, _v.tuning)).is_equal(1.0)
	# The wiring reads the body's own speed.
	_install(_v, PlayerVisual.TAUNT_HIGH_STEP, 0.4)
	_start_taunt()
	_step(0.1)
	assert_float(_scale(_v, PlayerVisual.TAUNT_HIGH_STEP)).is_equal_approx(
			PlayerVisual.high_step_clip_scale(_body.get_speed(), mt, ct, _v.tuning), 0.0001)


# --- the upper-layer taunts -------------------------------------------------

func test_the_chest_thump_plays_on_the_upper_layer_and_turns_the_coded_pose_off() -> void:
	_body.roster_index = 1
	_install_upper(_v, PlayerVisual.TAUNT_CHEST_THUMP_CLIP, _body.carrier_tuning.taunt_duration_s)
	_start_taunt()
	_step(0.1)
	assert_str(String(_v.upper_body.active_clip())).is_equal(String(PlayerVisual.TAUNT_CHEST_THUMP_CLIP))
	assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	# It ends with the taunt's duration, on the layer's clock.
	_step(_body.carrier_tuning.taunt_duration_s)
	assert_str(String(_v.upper_body.active_clip())).is_empty()


func test_the_coded_chest_thump_is_the_fallback_without_the_clip() -> void:
	_body.roster_index = 1
	_start_taunt()
	_step(0.1)
	assert_str(String(_v.upper_body.active_clip())).is_empty()
	assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_a_cancelled_taunt_stops_the_layer_clip() -> void:
	_body.roster_index = 2
	_install_upper(_v, PlayerVisual.TAUNT_BALL_SPIN_CLIP, _body.carrier_tuning.taunt_duration_s)
	_start_taunt()
	_step(0.1)
	assert_str(String(_v.upper_body.active_clip())).is_equal(String(PlayerVisual.TAUNT_BALL_SPIN_CLIP))
	_body.carrier_moves.reset()
	_step(0.01)
	assert_str(String(_v.upper_body.active_clip())).is_empty()
	assert_bool(_v.is_in_flair()).is_false()


func test_the_upper_taunt_clips_are_ball_hand_clips() -> void:
	for clip: StringName in UPPER_CLIPS:
		assert_bool(UpperBodyLayer.CLIPS[clip].get("ball_hand", false)).is_true()


# --- the ball: spike draw and palm spin -------------------------------------

## Decision 1 (#738): the drawn spike bounce is visual only. Ball.holder and
## Ball.state never change, the mesh falls, bounces once to the tuning height,
## rolls to rest and holds there, and the drawing resets on give_to().
func test_the_spike_draws_the_ball_leaving_the_hand_without_changing_possession() -> void:
	_install(_v, PlayerVisual.CELEBRATE_SPIKE, _v.flair.celebration_s)
	_body.roster_index = 0
	_body.celebrate()
	# Step until the celebration passes the release: the draw starts, possession not.
	_step(_v.spike_release_s() + 0.05)
	assert_float(_ball._spike_draw_age_s).is_greater_equal(0.0)
	assert_object(_ball.holder).is_same(_body)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	var from := _ball._spike_draw_from as Vector3
	var tuning := _ball.tuning
	var rest := tuning.ball_radius_m
	var g := tuning.spike_gravity_mps2
	var fall_s := sqrt(2.0 * maxf(from.y - rest, 0.0) / g)
	var bounce_s := 2.0 * sqrt(2.0 * tuning.spike_bounce_height_m / g)
	# The drop carries it below where it left the hand (a real release height).
	if fall_s > 0.1:
		_step_ball_to(_ball._spike_draw_age_s + 0.05)
		assert_float(_ball._mesh.global_transform.origin.y).is_less(from.y)
	# The bounce peaks at the tuning height above the turf.
	_step_ball_to(fall_s + bounce_s * 0.5)
	assert_float(_ball._mesh.global_transform.origin.y).is_equal_approx(
			rest + tuning.spike_bounce_height_m, 0.02)
	# Then it rolls to rest on the turf and holds there past the celebration's end.
	_step_ball_to(fall_s + bounce_s + tuning.spike_roll_s + 0.05)
	var rested := _ball._mesh.global_transform.origin
	assert_float(rested.y).is_equal_approx(rest, 0.001)
	_end_celebration()
	_step_ball_to(_ball._spike_draw_age_s + 0.3)
	assert_float(_ball._mesh.global_transform.origin.distance_to(rested)).is_less(0.005)
	assert_object(_ball.holder).is_same(_body)
	assert_int(_ball.state).is_equal(Ball.State.HELD)
	# give_to resets the drawing: the next play's ball is back in a hand.
	var other := _player()
	_ball.give_to(other)
	assert_float(_ball._spike_draw_age_s).is_less(0.0)
	assert_object(_ball.holder).is_same(other)


func test_the_spike_draw_resets_on_the_next_play() -> void:
	_install(_v, PlayerVisual.CELEBRATE_SPIKE, _v.flair.celebration_s)
	_body.celebrate()
	_step(_v.spike_release_s() + 0.05)
	assert_float(_ball._spike_draw_age_s).is_greater_equal(0.0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP,
			MatchStateMachine.Phase.WHISTLE, false)
	assert_float(_ball._spike_draw_age_s).is_less(0.0)


## Decision 3 (#738): the ball spin is the ball on the palm — the palm grip path
## turns on for the clip, the progress runs 0 to 1 over the taunt, the drawn ball
## turns about the palm normal, and the body never spins.
func test_the_ball_spin_taunt_draws_the_ball_on_the_palm_with_its_progress() -> void:
	_body.roster_index = 2
	_install_upper(_v, PlayerVisual.TAUNT_BALL_SPIN_CLIP, _body.carrier_tuning.taunt_duration_s)
	assert_float(_v.ball_spin_progress()).is_less(0.0)
	_start_taunt()
	_step(0.1)
	assert_str(String(_v.upper_body.active_clip())).is_equal(String(PlayerVisual.TAUNT_BALL_SPIN_CLIP))
	assert_bool(_v.is_ball_in_palms()).is_true()
	var progress := _v.ball_spin_progress()
	assert_float(progress).is_greater(0.0)
	assert_float(progress).is_less(1.0)
	assert_float(_v.ball_spin_turns()).is_equal(_v.flair.ball_spin_turns)
	var later := _v.ball_spin_progress()
	_step(0.2)
	assert_float(_v.ball_spin_progress()).is_greater(later)
	# The coded body spin stays off while the clip plays: the pose is the identity.
	assert_bool(_v._flair_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	# It ends with the taunt: the ball is back in the carry hand.
	_step(_body.carrier_tuning.taunt_duration_s)
	assert_bool(_v.is_ball_in_palms()).is_false()
	assert_float(_v.ball_spin_progress()).is_less(0.0)


func test_the_ball_spin_palm_draw_turns_the_ball_about_the_palm_normal() -> void:
	_body.roster_index = 2
	_install_upper(_v, PlayerVisual.TAUNT_BALL_SPIN_CLIP, _body.carrier_tuning.taunt_duration_s)
	_start_taunt()
	_step(0.3)
	assert_float(_v.ball_spin_progress()).is_greater(0.0)
	var hand := (_ball._carry_skeleton.global_transform
			* _ball._carry_skeleton.get_bone_global_pose(_ball._carry_bone)).orthonormalized()
	var normal := hand.basis.x if _ball._carry_left else -hand.basis.x
	# The mesh sits in the palm spot (the spin turns it about that point).
	var expected := hand.origin + hand.basis.y * _ball.tuning.carry_palm_along_m \
			+ normal * _ball.tuning.carry_palm_out_m
	assert_float(_ball._mesh.global_transform.origin.distance_to(expected)).is_less(0.02)
	# And the spin carries it round: the basis changes while the progress grows.
	var early := _ball._mesh.global_transform.basis
	_step(0.2)
	assert_bool(_ball._mesh.global_transform.basis.is_equal_approx(early)).is_false()
