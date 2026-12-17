# The batch-2 contact clips wired into PlayerVisual (issue #737): carrier dive, strip
# swipe, hit react, big hit react, hurdled fall, get up from prone and the three line
# sheds. Each test starts with these clips taken out of the player's library and puts
# in a stand-in Animation of a known length where it needs one, so the fitting and the
# coded fallbacks are checked apart from the authored files.
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const EventsScript := preload("res://scripts/autoload/events.gd")
const FRAME := 1.0 / 60.0
const CONTACT_CLIPS: Array[StringName] = [PlayerVisual.CARRIER_DIVE, PlayerVisual.STRIP_SWIPE,
		PlayerVisual.HIT_REACT_CLIP, PlayerVisual.BIG_HIT_REACT_CLIP, PlayerVisual.HURDLED_FALL,
		PlayerVisual.GET_UP_PRONE, PlayerVisual.SHED_SWIM, PlayerVisual.SHED_SWIM_LEFT,
		PlayerVisual.SHED_RIP, PlayerVisual.SHED_RIP_LEFT, PlayerVisual.SHED_POWER]

var _tackle: Tackle
var _carrier: PlayerController
var _tackler: PlayerController
var _cv: PlayerVisual
var _tv: PlayerVisual


func before_test() -> void:
	var bus: Node = auto_free(EventsScript.new())
	_tackle = auto_free(Tackle.new()) as Tackle
	_tackle.events = bus
	_tackle.tuning = load("res://data/rules/tackle_tuning.tres")
	add_child(_tackle)
	_carrier = _player()
	_tackler = _player()
	_carrier.tackle = _tackle
	_tackler.tackle = _tackle
	_cv = _carrier.get_node("Visual") as PlayerVisual
	_tv = _tackler.get_node("Visual") as PlayerVisual
	await await_idle_frame()
	for v: PlayerVisual in [_cv, _tv]:
		for clip: StringName in CONTACT_CLIPS:
			_uninstall(v, clip)
	_step(FRAME)


func after_test() -> void:
	PlayerVisual._move_clip_cache.clear()
	UpperBodyLayer._clip_cache.clear()


func _player(left_handed := false) -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.carrier_moves_need_ball = false
	if left_handed:
		var data := PlayerData.new()
		data.dominant_hand = PlayerData.Hand.LEFT
		body.player_data = data
	add_child(body)
	body.set_physics_process(false)
	return body


func _step(seconds: float) -> void:
	for i in maxi(1, ceili(seconds / FRAME)):
		for v: PlayerVisual in [_cv, _tv]:
			v._physics_process(FRAME)
			v.animation_tree.advance(FRAME)


## Takes a clip out of the player's library, as if its file were missing.
func _uninstall(v: PlayerVisual, clip: StringName) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	if lib.has_animation(clip):
		lib.remove_animation(clip)
	v._move_clips_ready.erase(clip)


## A stand-in clip of a known length.
func _install(v: PlayerVisual, clip: StringName, length_s: float) -> void:
	var lib := v.animation_player.get_animation_library(&"")
	var anim := Animation.new()
	anim.length = length_s
	if lib.has_animation(clip):
		lib.remove_animation(clip)
	lib.add_animation(clip, anim)
	v._move_clips_ready[clip] = true


func _scale(v: PlayerVisual, clip: StringName) -> float:
	return v.animation_tree.get("parameters/%s_scale/scale" % clip) as float


func _clip_is_on(v: PlayerVisual) -> String:
	return String(v.active_move_clip())


# --- the new signal -------------------------------------------------------

func _contact_signals() -> Array:
	var seen := []
	_tackle.broken_tackle_contact.connect(
			func(_c: Node3D, _t: Node3D, armor: bool) -> void: seen.append(armor))
	return seen


## A tuning where every contest is BROKEN_TACKLE.
func _always_break() -> void:
	_tackle.tuning = _tackle.tuning.duplicate() as TackleTuning
	_tackle.tuning.broken_tackle_base = 1.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.wrap_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.dive_attempt_whiff_bonus = 0.0


func _participants() -> Array:
	return [TackleParticipant.create(90.0, 5.0, 100.0, 50.0, 50.0, 50.0),
			TackleParticipant.create(90.0, 5.0, 0.0, 50.0, 50.0, 50.0)]


func test_a_broken_tackle_with_contact_emits_the_signal_and_an_evaded_one_does_not() -> void:
	var seen := _contact_signals()
	_tackle._live = true
	_always_break()
	var p := _participants()
	# A carrier who breaks every tackle: the contest reports BROKEN_TACKLE with contact.
	var broken := 0
	for i in 40:
		_tackle._down_this_play = false
		if _tackle.attempt_tackle(_carrier, p[0], _tackler, p[1]) == Tackle.Outcome.BROKEN_TACKLE:
			broken += 1
	assert_int(broken).is_greater(0)
	assert_int(seen.size()).is_equal(broken)
	assert_bool(seen.has(true)).is_false()
	# A strip that misses reports BROKEN_TACKLE too, with no contact.
	seen.clear()
	_tackle._release_hurdled()  # the broken tackles mowed the tackler down
	var strips := 0
	for i in 20:
		if _tackle.attempt_strip(_carrier, p[0], _tackler, p[1]) == Tackle.Outcome.BROKEN_TACKLE:
			strips += 1
	assert_int(strips).is_greater(0)
	assert_int(seen.size()).is_equal(0)


func test_a_yeet_armor_bounce_emits_the_signal_with_the_armor_flag() -> void:
	var seen := _contact_signals()
	_tackle._live = true
	_tackle.rng.seed = 737
	_tackle.tuning = _tackle.tuning.duplicate() as TackleTuning
	_tackle.tuning.broken_tackle_base = 0.0
	_tackle.tuning.stumble_base = 0.0
	_tackle.tuning.big_hit_base = 0.0
	_tackle.tuning.wrap_base = 1.0
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.broken_tackle_shift = 0.0
	_tackle.tuning.yeet_auto_break_first = true
	_tackle.tuning.yeet_armor_charges = 1
	# The older one-charge armor: the #789 break-every-tackle rule is off here.
	_tackle.tuning.yeet_break_every_one_on_one = false
	_tackle.tuning.gang_tackle_bypass_armor = false
	_tackle.team_of = func(_n: Variant) -> int: return 0
	_tackle.yeet = YeetMeter.new()
	_tackle.yeet.add_points(0, 100.0)
	assert_bool(_tackle.yeet.activate(0)).is_true()
	_carrier.human_controlled = true
	var p := _participants()
	# The armor soaks the first tackle: a bounce, flagged. The second wraps him.
	assert_int(_tackle.attempt_tackle(_carrier, p[0], _tackler, p[1])).is_equal(Tackle.Outcome.BROKEN_TACKLE)
	assert_array(seen).is_equal([true])
	_tackle._down_this_play = false
	assert_int(_tackle.attempt_tackle(_carrier, p[0], _tackler, p[1])).is_equal(Tackle.Outcome.WRAP)
	assert_array(seen).is_equal([true])


# --- carrier dive ---------------------------------------------------------

func test_the_carrier_dive_clip_replaces_the_coded_dive_and_slide_and_is_fitted_to_both() -> void:
	_install(_cv, PlayerVisual.CARRIER_DIVE, 0.8)
	_cv.controller.carrier_moves.state = CarrierMoves.State.DIVE
	_step(0.1)
	assert_str(_clip_is_on(_cv)).is_equal(String(PlayerVisual.CARRIER_DIVE))
	assert_bool(_cv._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	var dive_s := _carrier.carrier_moves.tuning.dive_duration_s
	assert_float(_scale(_cv, PlayerVisual.CARRIER_DIVE)).is_equal_approx(
			0.8 / (dive_s + _cv.tuning.dive_slide_s), 0.001)


func test_the_coded_dive_pose_is_the_fallback_without_the_clip() -> void:
	_cv.controller.carrier_moves.state = CarrierMoves.State.DIVE
	_step(0.2)
	assert_str(_clip_is_on(_cv)).is_empty()
	assert_bool(_cv._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_the_dived_carrier_lies_prone_then_gets_up_after_the_delay_scaled_to_the_get_up() -> void:
	_install(_cv, PlayerVisual.CARRIER_DIVE, 0.8)
	_install(_cv, PlayerVisual.GET_UP_PRONE, 0.8)
	_cv.controller.carrier_moves.state = CarrierMoves.State.DIVE
	_step(0.1)
	_cv.controller.carrier_moves.state = CarrierMoves.State.NONE
	_carrier.dive_landed.emit()
	var tm := _cv.tackle_motion.tuning
	_step(_cv.tuning.dive_slide_s + tm.carrier_getup_delay_s * 0.5)
	assert_str(_clip_is_on(_cv)).is_equal(String(PlayerVisual.CARRIER_DIVE))
	_step(tm.carrier_getup_delay_s * 0.5 + 0.1)
	assert_str(_clip_is_on(_cv)).is_equal(String(PlayerVisual.GET_UP_PRONE))
	assert_float(_scale(_cv, PlayerVisual.GET_UP_PRONE)).is_equal_approx(0.8 / tm.carrier_getup_s, 0.001)
	_step(tm.carrier_getup_s + 0.2)
	assert_str(_clip_is_on(_cv)).is_empty()


func test_a_dived_carrier_with_no_prone_get_up_clip_is_up_when_the_slide_ends() -> void:
	_install(_cv, PlayerVisual.CARRIER_DIVE, 0.8)
	_carrier.dive_landed.emit()
	_step(_cv.tuning.dive_slide_s * 0.5)
	assert_str(_clip_is_on(_cv)).is_equal(String(PlayerVisual.CARRIER_DIVE))
	_step(_cv.tuning.dive_slide_s)
	assert_str(_clip_is_on(_cv)).is_empty()


# --- strip swipe and hit react (upper layer) ------------------------------

func test_a_strip_plays_the_swipe_on_the_upper_layer_and_turns_the_coded_lean_off() -> void:
	_install(_tv, PlayerVisual.STRIP_SWIPE, 0.26)
	_tackle.strip_attempted.emit(_carrier, _tackler)
	assert_str(String(_tv.upper_body.active_clip())).is_equal(String(PlayerVisual.STRIP_SWIPE))
	_step(0.05)
	assert_bool(_tv._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()


func test_the_coded_strip_lean_is_the_fallback_without_the_clip() -> void:
	_tackle.strip_attempted.emit(_carrier, _tackler)
	assert_str(String(_tv.upper_body.active_clip())).is_empty()
	_step(0.05)
	assert_bool(_tv._action_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_a_broken_tackle_jolts_the_carrier_with_hit_react_on_the_upper_layer() -> void:
	_install(_cv, PlayerVisual.HIT_REACT_CLIP, 0.28)
	_tackle.broken_tackle_contact.emit(_carrier, _tackler, false)
	assert_str(String(_cv.upper_body.active_clip())).is_equal(String(PlayerVisual.HIT_REACT_CLIP))
	assert_str(String(_tv.upper_body.active_clip())).is_empty()


func test_upper_layer_clips_are_mirrored_for_a_left_handed_player() -> void:
	# A stand-in clip with the ball arm authored on the right.
	var anim := Animation.new()
	anim.length = 0.26
	var t := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t, NodePath("Skeleton3D:RightUpperArm"))
	anim.rotation_track_insert_key(t, 0.0, Quaternion(0.3, 0.2, 0.1, 0.9).normalized())
	UpperBodyLayer._clip_cache[PlayerVisual.STRIP_SWIPE] = anim
	var table: BoneMirrorTable = load("res://data/players/bone_mirror_table.tres")
	var plain := UpperBodyLayer.load_clip(PlayerVisual.STRIP_SWIPE, "Skeleton3D")
	var mirrored := UpperBodyLayer.load_clip(PlayerVisual.STRIP_SWIPE, "Skeleton3D", table)
	assert_str(String(plain.track_get_path(0))).is_equal("Skeleton3D:RightUpperArm")
	assert_str(String(mirrored.track_get_path(0))).is_equal("Skeleton3D:LeftUpperArm")
	var q: Quaternion = mirrored.track_get_key_value(0, 0)
	var src: Quaternion = plain.track_get_key_value(0, 0)
	assert_float(q.y).is_equal_approx(-src.y, 0.0001)
	# A clip without the ball_hand flag is never mirrored.
	UpperBodyLayer._clip_cache[&"stiff_arm"] = anim
	var stiff := UpperBodyLayer.load_clip(&"stiff_arm", "Skeleton3D", table)
	assert_str(String(stiff.track_get_path(0))).is_equal("Skeleton3D:RightUpperArm")


func test_a_left_handed_players_library_holds_the_mirrored_upper_clip() -> void:
	var anim := Animation.new()
	anim.length = 0.26
	var t := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t, NodePath("Skeleton3D:RightUpperArm"))
	anim.rotation_track_insert_key(t, 0.0, Quaternion.IDENTITY)
	UpperBodyLayer._clip_cache[PlayerVisual.HIT_REACT_CLIP] = anim
	var lefty := _player(true)
	var v := lefty.get_node("Visual") as PlayerVisual
	var lib_clip := v.animation_player.get_animation(PlayerVisual.HIT_REACT_CLIP)
	assert_str(String(lib_clip.track_get_path(0)).get_slice(":", 1)).is_equal("LeftUpperArm")
	var righty := _player()
	var rv := righty.get_node("Visual") as PlayerVisual
	assert_str(String(rv.animation_player.get_animation(PlayerVisual.HIT_REACT_CLIP).track_get_path(0)) \
			.get_slice(":", 1)).is_equal("RightUpperArm")


# --- big hit react --------------------------------------------------------

func test_a_stiff_arm_toss_plays_big_hit_react_from_the_start() -> void:
	_install(_tv, PlayerVisual.BIG_HIT_REACT_CLIP, 0.38)
	_tackle.tackler_tossed.emit(_carrier, _tackler)
	_step(0.1)
	assert_str(_clip_is_on(_tv)).is_equal(String(PlayerVisual.BIG_HIT_REACT_CLIP))
	assert_float(_tv._bhr_from_s).is_equal(0.0)
	assert_float(_scale(_tv, PlayerVisual.BIG_HIT_REACT_CLIP)).is_equal_approx(1.0, 0.001)
	_step(0.5)
	assert_str(_clip_is_on(_tv)).is_empty()


func test_a_toss_without_the_clip_keeps_the_coded_reaction() -> void:
	_tackle.tackler_tossed.emit(_carrier, _tackler)
	assert_int(_tv.current_action()).is_equal(PlayerVisual.Action.BIG_HIT_REACT)


func test_a_bounce_starts_the_clip_at_the_landing_frame() -> void:
	_install(_tv, PlayerVisual.BIG_HIT_REACT_CLIP, 0.38)
	_tackle.broken_tackle_contact.emit(_carrier, _tackler, false)
	_step(0.05)
	assert_str(_clip_is_on(_tv)).is_equal(String(PlayerVisual.BIG_HIT_REACT_CLIP))
	var air_s := 2.0 * _carrier.carrier_moves.tuning.style_stiff_arm_toss_pop_mps / _tv.controller.tuning.gravity_mps2
	assert_float(air_s).is_equal_approx(0.18, 0.02)
	assert_float(_tv._bhr_from_s).is_equal_approx(air_s, 0.001)
	assert_float(_tv.big_hit_react_landing_s()).is_equal_approx(air_s, 0.001)
	# Only the landing is left on screen, not the whole clip.
	assert_float(_tv._bhr_play_s()).is_equal_approx(0.38 - air_s, 0.001)
	# The carrier is not bounced.
	assert_str(_clip_is_on(_cv)).is_empty()


# --- hurdled fall ---------------------------------------------------------

func _hurdle_the_tackler() -> void:
	_tackle._knock_down(_carrier, _tackler)
	assert_bool(_tackle.is_hurdled(_tackler)).is_true()


func _dive_lunge(phase: PlayerController.LungePhase) -> void:
	_tackler.lunge_phase = phase
	_tackler._lunge_attempt = Tackle.Attempt.DIVE


func test_a_hurdled_diver_used_to_play_the_dive_clips_under_the_coded_forward_fall() -> void:
	# The bug (#737): with only the dive clips in the model, a hurdled diver plays them
	# and the coded forward knockdown is multiplied on top.
	_install(_tv, PlayerVisual.TACKLE_DIVE_AIR, 0.3)
	_install(_tv, PlayerVisual.TACKLE_WHIFF_LAND, 0.4)
	_dive_lunge(PlayerController.LungePhase.RECOVER)
	_hurdle_the_tackler()
	_step(0.2)
	# Fixed: no dive clip while he is down; the coded fall is the only thing on him.
	assert_str(_clip_is_on(_tv)).is_empty()
	assert_bool(_tv._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_hurdled_fall_outranks_the_dive_clips_and_turns_the_coded_forward_pose_off() -> void:
	_install(_tv, PlayerVisual.TACKLE_DIVE_AIR, 0.3)
	_install(_tv, PlayerVisual.TACKLE_WHIFF_LAND, 0.4)
	_install(_tv, PlayerVisual.HURDLED_FALL, 0.3)
	_dive_lunge(PlayerController.LungePhase.ACTIVE)
	_hurdle_the_tackler()
	_step(0.2)
	assert_str(_clip_is_on(_tv)).is_equal(String(PlayerVisual.HURDLED_FALL))
	assert_bool(_tv._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_true()
	# He stays on the fall until the knockdown ends, then it is the get-up.
	_step(_tackle.tuning.hurdle_knockdown_s - 0.4)
	assert_str(_clip_is_on(_tv)).is_equal(String(PlayerVisual.HURDLED_FALL))


func test_a_diver_enters_the_fall_at_the_dive_air_pose_and_an_upright_tackler_from_the_start() -> void:
	_install(_tv, PlayerVisual.HURDLED_FALL, 0.3)
	_dive_lunge(PlayerController.LungePhase.ACTIVE)
	_hurdle_the_tackler()
	_step(0.1)
	assert_bool(_tv._hurdled_diver).is_true()
	assert_float(_tv._entry_s(PlayerVisual.HURDLED_FALL)).is_equal_approx(_tv.tuning.hurdled_fall_diver_entry_s, 0.0001)
	assert_float(_tv.tuning.hurdled_fall_diver_entry_s).is_greater(0.0)
	# An upright tackler.
	var other := _player()
	var ov := other.get_node("Visual") as PlayerVisual
	_install(ov, PlayerVisual.HURDLED_FALL, 0.3)
	other.tackle = _tackle
	_tackle._knock_down(_carrier, other)
	ov._physics_process(FRAME)
	ov._physics_process(FRAME)
	assert_bool(ov._hurdled_diver).is_false()
	assert_float(ov._entry_s(PlayerVisual.HURDLED_FALL)).is_equal(0.0)


func test_a_hurdled_tackler_gets_up_with_get_up_prone_fitted_to_the_hurdle_get_up() -> void:
	_install(_tv, PlayerVisual.HURDLED_FALL, 0.3)
	_install(_tv, PlayerVisual.GET_UP_PRONE, 0.8)
	_hurdle_the_tackler()
	for i in ceili((_tackle.tuning.hurdle_knockdown_s + 0.1) / FRAME):
		_tackle._physics_process(FRAME)
		_step(FRAME)
	assert_str(_clip_is_on(_tv)).is_equal(String(PlayerVisual.GET_UP_PRONE))
	assert_float(_scale(_tv, PlayerVisual.GET_UP_PRONE)).is_equal_approx(0.8 / _tackle.tuning.hurdle_getup_s, 0.001)


# --- line sheds -----------------------------------------------------------

func test_each_shed_move_plays_its_clip_fitted_to_its_time() -> void:
	for pair: Array in [[Blocking.ShedMove.SWIM, PlayerVisual.SHED_SWIM, _tv.tuning.swim_s],
			[Blocking.ShedMove.RIP, PlayerVisual.SHED_RIP, _tv.tuning.rip_s],
			[Blocking.ShedMove.POWER, PlayerVisual.SHED_POWER, _tv.tuning.power_s]]:
		_install(_tv, pair[1], 0.5)
		_tv.play_shed_move(pair[0], -1.0)
		_step(0.05)
		assert_str(_clip_is_on(_tv)).is_equal(String(pair[1]))
		assert_float(_scale(_tv, pair[1])).is_equal_approx(0.5 / float(pair[2]), 0.001)
		# The coded shed lean is off while the clip plays; only its sideways shift is left.
		assert_bool(_tv._line_pose.basis.is_equal_approx(Basis.IDENTITY)).is_true()
		assert_float(Vector2(_tv._line_pose.origin.y, _tv._line_pose.origin.z).length()).is_equal_approx(0.0, 0.0001)
		_step(float(pair[2]) + 0.3)
		assert_str(_clip_is_on(_tv)).is_empty()


func test_swim_and_rip_pick_the_left_or_right_copy_by_side() -> void:
	for pair: Array in [[Blocking.ShedMove.SWIM, PlayerVisual.SHED_SWIM, PlayerVisual.SHED_SWIM_LEFT],
			[Blocking.ShedMove.RIP, PlayerVisual.SHED_RIP, PlayerVisual.SHED_RIP_LEFT]]:
		_install(_tv, pair[1], 0.5)
		_install(_tv, pair[2], 0.5)
		# Authored past the blocker's left shoulder: the defender goes to his right (-X).
		_tv.play_shed_move(pair[0], -1.0)
		_step(0.05)
		assert_str(_clip_is_on(_tv)).is_equal(String(pair[1]))
		_step(0.6)
		_tv.play_shed_move(pair[0], 1.0)
		_step(0.05)
		assert_str(_clip_is_on(_tv)).is_equal(String(pair[2]))
		_step(0.6)


func test_a_missing_shed_clip_keeps_the_coded_shed_pose() -> void:
	_tv.play_shed_move(Blocking.ShedMove.RIP, 1.0)
	_step(0.1)
	assert_str(_clip_is_on(_tv)).is_empty()
	assert_bool(_tv._line_pose.is_equal_approx(Transform3D.IDENTITY)).is_false()


func test_the_left_shed_copy_is_the_authored_clip_mirrored_at_load() -> void:
	var anim := Animation.new()
	anim.length = 0.4
	var t := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t, NodePath("Skeleton3D:LeftUpperArm"))
	anim.rotation_track_insert_key(t, 0.0, Quaternion(0.3, 0.2, 0.1, 0.9).normalized())
	PlayerVisual._move_clip_cache[PlayerVisual.SHED_SWIM] = anim
	PlayerVisual._move_clip_cache[PlayerVisual.SHED_SWIM_LEFT] = anim
	var v := _player().get_node("Visual") as PlayerVisual
	v._ensure_move_clips(true)
	var left := v.animation_player.get_animation(PlayerVisual.SHED_SWIM)
	var mirrored := v.animation_player.get_animation(PlayerVisual.SHED_SWIM_LEFT)
	assert_str(String(left.track_get_path(0)).get_slice(":", 1)).is_equal("LeftUpperArm")
	assert_str(String(mirrored.track_get_path(0)).get_slice(":", 1)).is_equal("RightUpperArm")
	# The wall clips use the same flag.
	assert_bool(PlayerVisual.MOVE_CLIPS[PlayerVisual.WALL_RUN_RIGHT].get("side_mirror", false)).is_true()


# --- review fixes (PR 744) ---------------------------------------------------

func test_a_left_handed_carrier_gets_up_with_the_mirrored_prone_get_up() -> void:
	assert_bool(PlayerVisual.MOVE_CLIPS[PlayerVisual.GET_UP_PRONE].get("ball_hand", false)).is_true()
	assert_bool(PlayerVisual.MOVE_CLIPS[PlayerVisual.CARRIER_DIVE].get("ball_hand", false)).is_true()


func test_a_shed_clip_from_a_lockup_has_no_coded_lean_on_top_only_the_sideways_shift() -> void:
	_install(_tv, PlayerVisual.SHED_SWIM, 0.4)
	_tv._lockup_blend = 1.0
	_tv.play_shed_move(Blocking.ShedMove.SWIM, -1.0)
	_step(_tv.tuning.swim_s * 0.5)
	assert_str(_clip_is_on(_tv)).is_equal(String(PlayerVisual.SHED_SWIM))
	var pose := _tv._line_pose
	assert_bool(pose.basis.is_equal_approx(Basis.IDENTITY)).is_true()
	assert_float(pose.origin.y).is_equal_approx(0.0, 0.0001)
	assert_float(pose.origin.z).is_equal_approx(0.0, 0.0001)
	# He moves toward his right (-X), round the blocker.
	assert_float(pose.origin.x).is_less(-0.05)


func test_hit_react_does_not_cut_a_throw_on_the_run() -> void:
	_install(_cv, PlayerVisual.HIT_REACT_CLIP, 0.28)
	if not _cv.play_upper_body(&"qb_throw_on_run"):
		return  # no throw clip in this model
	_tackle.broken_tackle_contact.emit(_carrier, _tackler, false)
	assert_str(String(_cv.upper_body.active_clip())).is_equal("qb_throw_on_run")


func test_a_diver_or_a_wall_mover_does_not_bounce() -> void:
	_install(_tv, PlayerVisual.BIG_HIT_REACT_CLIP, 0.38)
	_tv._move_clip = PlayerVisual.TACKLE_DIVE_AIR
	_tackle.broken_tackle_contact.emit(_carrier, _tackler, false)
	assert_str(String(_tv._bhr_clip)).is_empty()
	_tv._move_clip = &""
	_tackler.wall_moves.state = WallMoves.State.values()[1]
	_tackle.broken_tackle_contact.emit(_carrier, _tackler, false)
	assert_str(String(_tv._bhr_clip)).is_empty()


func test_a_hurdled_tacklers_get_up_window_is_the_rules_hurdle_get_up() -> void:
	_tv._knockdown_forward = true
	assert_float(_tv._line_getup_s()).is_equal(_tackle.tuning.hurdle_getup_s)
	_tv._knockdown_forward = false
	assert_float(_tv._line_getup_s()).is_equal(_tv.tuning.knockdown_getup_s)


func test_the_strip_fades_in_quickly() -> void:
	_install(_tv, PlayerVisual.STRIP_SWIPE, 0.26)
	_tackle.strip_attempted.emit(_carrier, _tackler)
	var shot := (_tv.animation_tree.tree_root as AnimationNodeBlendTree).get_node(UpperBodyLayer.NODE) as AnimationNodeOneShot
	assert_float(shot.fadein_time).is_equal(_tv.upper_body_tuning.quick_fade_in_s)
	assert_float(shot.fadein_time).is_less(_tv.upper_body_tuning.fade_in_s)
