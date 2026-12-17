# Tests for MatchJuice, the tuning data and the banner (issue #171): signal
# triggers, Engine.time_scale restoration, the screen shake option, banner text
# and its place on a 1280x800 screen. A fake clock drives the effects.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")
const GameSettingsScript := preload("res://scripts/autoload/game_settings.gd")
const SETTINGS_FILE := "user://test_match_juice_settings.cfg"

var _bus: Node
var _settings: Node
var _juice: MatchJuice
var _ball: Ball
var _tackle: Tackle
var _camera: MatchCamera
var _banner: BigPlayBanner
var _flash: ColorRect
var _t := 100.0


func before_test() -> void:
	TranslationServer.set_locale("en")
	DirAccess.remove_absolute(SETTINGS_FILE)
	Engine.time_scale = 1.0
	_t = 100.0
	_bus = EventsScript.new()
	_settings = GameSettingsScript.new()
	_settings.events = _bus
	_settings.settings_path = SETTINGS_FILE
	_settings.save_delay = 0.0
	_settings.load_settings()
	_ball = auto_free(Ball.new())
	_tackle = auto_free(Tackle.new())
	_camera = auto_free(MatchCamera.new())
	_banner = BigPlayBanner.new()
	add_child(_banner)
	_flash = ColorRect.new()
	add_child(_flash)
	_juice = MatchJuice.new()
	_juice.events = _bus
	_juice.settings = _settings
	_juice.camera = _camera
	_juice.banner = _banner
	_juice.flash = _flash
	_juice.now_sec = func() -> float: return _t
	# Most tests check the effects against full speed; the game speed has its own.
	_juice.tuning = (load("res://data/match/presentation_juice.tres") as PresentationJuiceTuning).duplicate()
	_juice.tuning.game_speed = 1.0
	add_child(_juice)
	_juice.bind_ball(_ball)
	_juice.bind_tackle(_tackle)


func after_test() -> void:
	if is_instance_valid(_juice):
		if _juice.get_parent() == self:
			remove_child(_juice)
		_juice.free()
	Engine.time_scale = 1.0
	remove_child(_banner)
	_banner.free()
	remove_child(_flash)
	_flash.free()
	_settings.free()
	_bus.free()
	DirAccess.remove_absolute(SETTINGS_FILE)


## A hit as the Tackle reports it: contact_made, then carrier_down.
func _hit(outcome: int, tier: int) -> void:
	_tackle.contact_made.emit(ContactEvent.tackle(null, null, outcome, tier, 10.0))
	_tackle.carrier_down.emit(null, outcome)


func _advance(sec: float) -> void:
	_t += sec
	_juice.tick()


func test_shipped_tuning_is_valid() -> void:
	var t := load("res://data/match/presentation_juice.tres") as PresentationJuiceTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()


func test_bad_tuning_is_reported() -> void:
	var t := PresentationJuiceTuning.new()
	t.hit_stop_time_scale = 0.0
	t.banner_sec = 0.0
	assert_int(t.validate().size()).is_equal(2)


func test_shipped_hit_tier_tuning_is_valid() -> void:
	var t := load("res://data/match/hit_tier_tuning.tres") as HitTierTuning
	assert_object(t).is_not_null()
	assert_array(Array(t.validate())).is_empty()


func test_big_hit_slows_time_shakes_and_shows_banner() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_equal(_juice.hit_tiers.shake_m[HitTier.Tier.HEAVY])
	assert_str(_banner.current_text()).is_equal("BIG HIT")
	assert_bool(_banner.visible).is_true()


func test_a_sack_stops_time_shakes_and_shows_its_banner() -> void:
	var sacks: SackDetector = auto_free(SackDetector.new())
	_juice.bind_sacks(sacks)
	sacks.sacked.emit(null, null, 4.0)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_equal(
			_juice.hit_tiers.shake_m[_juice.hit_tiers.sack_tier])
	assert_str(_banner.current_text()).is_equal("SACK")
	# A sack that was also a big hit keeps the sack banner.
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	assert_str(_banner.current_text()).is_equal("SACK")
	remove_child(_juice)
	assert_bool(sacks.sacked.is_connected(_juice._on_sacked)).is_false()


func test_a_wall_slam_holds_longer_and_shakes_harder_than_a_big_hit() -> void:
	var heavy_stop: float = _juice.hit_tiers.hit_stop_sec[HitTier.Tier.HEAVY]
	var heavy_shake: float = _juice.hit_tiers.shake_m[HitTier.Tier.HEAVY]
	assert_float(_juice.tuning.hit_stop_wall_slam_sec).is_greater(heavy_stop)
	assert_float(_juice.tuning.shake_wall_slam_m).is_greater(heavy_shake)
	_tackle.wall_slam_tackle.emit(null, null, ArenaData.Wall.LEFT_SIDE)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_equal(_juice.tuning.shake_wall_slam_m)
	# The big hit that usually comes with it does not cut the hold short.
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	_advance(heavy_stop + 0.01)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)


func test_a_wrap_gets_a_tiny_hit_stop_and_shake_but_no_banner() -> void:
	_hit(Tackle.Outcome.WRAP, HitTier.Tier.LIGHT)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_equal(_juice.hit_tiers.shake_m[HitTier.Tier.LIGHT])
	assert_float(_juice.current_shake_amplitude()).is_less(_juice.hit_tiers.shake_m[HitTier.Tier.HEAVY])
	assert_bool(_banner.visible).is_false()


func test_hit_stop_and_shake_grow_with_the_tier() -> void:
	var last_stop := 0.0
	var last_shake := 0.0
	for tier in HitTier.COUNT:
		_juice.cancel_effects()
		_hit(Tackle.Outcome.BIG_HIT, tier)
		var stop: float = _juice.hit_tiers.hit_stop_sec[tier]
		assert_float(stop).is_greater_equal(last_stop)
		assert_float(_juice.current_shake_amplitude()).is_greater_equal(last_shake)
		last_stop = stop
		last_shake = _juice.current_shake_amplitude()
	assert_float(last_shake).is_greater_equal(0.35)
	assert_float(last_stop).is_greater_equal(0.08)


func test_a_lighter_hit_never_shortens_a_longer_hit_stop() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	_hit(Tackle.Outcome.WRAP, HitTier.Tier.LIGHT)
	_advance(_juice.hit_tiers.hit_stop_sec[HitTier.Tier.HEAVY] - 0.01)
	assert_float(Engine.time_scale).is_less(1.0)
	_advance(0.02)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_float(_juice.current_shake_amplitude()).is_greater(0.0)


func test_hit_stop_ends_on_the_real_clock() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	_advance(_juice.hit_tiers.hit_stop_sec[HitTier.Tier.HEAVY] - 0.01)
	assert_float(Engine.time_scale).is_less(1.0)
	_advance(0.02)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(_juice.time_effect_active()).is_false()


func test_forced_fumble_hit_stop_and_shake() -> void:
	_tackle.forced_fumble.emit(null, null, Vector3.ZERO)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_equal(_juice.tuning.shake_fumble_m)


func test_wall_catch_slow_mo_lean_and_banner() -> void:
	_ball.wall_caught.emit(null)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.wall_slow_mo_scale)
	assert_str(_banner.current_text()).is_equal("WALL CATCH")
	_advance(0.2)
	assert_float(_camera.h_offset).is_greater(0.0)
	_advance(_juice.tuning.wall_slow_mo_sec)
	assert_float(Engine.time_scale).is_equal(1.0)


func test_wall_slow_mo_can_be_turned_off_in_the_data() -> void:
	_juice.tuning = _juice.tuning.duplicate()  # never edit the cached shipped resource
	_juice.tuning.wall_slow_mo_enabled = false
	_ball.wall_caught.emit(null)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_str(_banner.current_text()).is_equal("WALL CATCH")


func test_whistle_ends_a_wall_catch_slow_mo() -> void:
	_ball.wall_caught.emit(null)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	assert_float(Engine.time_scale).is_equal(1.0)


func test_a_new_play_call_ends_every_effect() -> void:
	_tackle.forced_fumble.emit(null, null, Vector3.ZERO)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_float(_juice.current_shake_amplitude()).is_equal(0.0)
	assert_float(_camera.h_offset).is_equal(0.0)


func test_cancel_effects_restores_time_scale_for_a_pause() -> void:
	_ball.wall_caught.emit(null)
	_juice.cancel_effects()
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(_banner.visible).is_false()


func test_leaving_the_tree_restores_time_scale() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	remove_child(_juice)
	assert_float(Engine.time_scale).is_equal(1.0)
	_juice.free()


func test_shake_off_setting_skips_shake_only() -> void:
	_settings.set_value(&"gameplay", &"screen_shake", false)
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	assert_float(_juice.current_shake_amplitude()).is_equal(0.0)
	_advance(0.01)
	assert_float(_camera.h_offset).is_equal(0.0)
	assert_float(_camera.v_offset).is_equal(0.0)
	# The brief hit-stop and the banner still happen.
	assert_float(Engine.time_scale).is_less(1.0)
	assert_str(_banner.current_text()).is_equal("BIG HIT")


func test_shake_on_moves_the_view_then_dies_out() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	_advance(0.013)
	assert_bool(_camera.h_offset != 0.0 or _camera.v_offset != 0.0).is_true()
	_advance(2.0)
	_advance(0.1)
	assert_float(_juice.current_shake_amplitude()).is_equal(0.0)
	assert_float(_camera.h_offset).is_equal(0.0)


func test_shake_defaults_on() -> void:
	assert_bool(_juice.shake_enabled()).is_true()


func test_touchdown_banner_and_shake() -> void:
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_str(_banner.current_text()).is_equal("TOUCHDOWN")
	assert_float(_juice.current_shake_amplitude()).is_equal(_juice.tuning.shake_touchdown_m)


func test_safety_and_interception_banners_and_try_has_none() -> void:
	_bus.match_scored.emit(0, MatchScore.Kind.TRY_RUN, 1, 7, 0)
	assert_bool(_banner.visible).is_false()
	_bus.match_scored.emit(1, MatchScore.Kind.SAFETY, 2, 7, 2)
	assert_str(_banner.current_text()).is_equal("SAFETY")
	_advance(_juice.tuning.banner_sec + 0.1)
	assert_bool(_banner.visible).is_false()
	_ball.intercepted.emit(null)
	assert_str(_banner.current_text()).is_equal("INTERCEPTION")


func test_lower_priority_banner_does_not_replace_a_touchdown() -> void:
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	_tackle.carrier_down.emit(null, Tackle.Outcome.BIG_HIT)
	assert_str(_banner.current_text()).is_equal("TOUCHDOWN")


func test_banner_outlives_the_phase_change_but_not_its_time() -> void:
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_bool(_banner.visible).is_true()
	_advance(_juice.tuning.banner_sec + 0.1)
	assert_bool(_banner.visible).is_false()


func test_banner_keys_are_all_translated() -> void:
	for key: StringName in MatchJuice.BANNER_PRIORITY:
		assert_str(tr(key)).is_not_equal(String(key))


func test_banner_sits_below_the_scoreboard_and_above_the_picker_at_1280x800() -> void:
	var viewport_h := 800.0
	var t := _juice.tuning
	var banner_center_y := viewport_h * t.banner_y_frac
	var banner_half := t.banner_font_size * (viewport_h / 720.0) * 0.7
	var hud_t := load("res://data/ui/hud_tuning.tres") as HudTuning
	# The scoreboard strip: margin, one line of text and its panel padding.
	var board_bottom := viewport_h * hud_t.margin_frac \
			+ (hud_t.scoreboard_font_size + 2 * hud_t.panel_padding_px.y) * (viewport_h / 720.0) * 2.0
	assert_float(banner_center_y - banner_half).is_greater(board_bottom)
	# The play picker takes the lower right; the banner stays in the upper third.
	assert_float(banner_center_y + banner_half).is_less(viewport_h * 0.5)


# --- Hit cam: slow-mo and camera punch-in (#472) ---

func _monster() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.MONSTER)


func test_monster_hit_slow_mo_starts_after_the_hit_stop_and_ends_on_its_own() -> void:
	var tiers := _juice.hit_tiers
	var stop: float = tiers.hit_stop_sec[HitTier.Tier.MONSTER]
	_monster()
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	_advance(stop + 0.01)
	assert_float(Engine.time_scale).is_equal(tiers.slow_mo_scale)
	_advance(tiers.slow_mo_sec - 0.02)
	assert_float(Engine.time_scale).is_equal(tiers.slow_mo_scale)
	_advance(0.05)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(_juice.time_effect_active()).is_false()


func test_a_lighter_tier_has_no_slow_mo_or_punch_in() -> void:
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	_advance(_juice.hit_tiers.hit_stop_sec[HitTier.Tier.HEAVY] + 0.01)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_bool(_juice.punch_in_active()).is_false()
	assert_float(_camera.fov_punch_deg).is_equal(0.0)


func test_punch_in_narrows_the_fov_then_eases_back_to_the_normal_view() -> void:
	var tiers := _juice.hit_tiers
	var base := _camera.desired_fov()
	_monster()
	_advance(tiers.punch_in_in_sec)
	assert_float(_camera.fov_punch_deg).is_equal_approx(tiers.punch_in_fov_deg, 0.01)
	assert_float(_camera.fov).is_equal_approx(base - tiers.punch_in_fov_deg, 0.01)
	_advance(tiers.punch_in_ease_sec * 0.5)
	assert_float(_camera.fov_punch_deg).is_between(0.0, tiers.punch_in_fov_deg)
	_advance(tiers.punch_in_ease_sec)
	assert_float(_camera.fov_punch_deg).is_equal(0.0)
	assert_float(_camera.fov).is_equal_approx(base, 0.001)
	assert_bool(_juice.punch_in_active()).is_false()


func test_hit_cam_option_off_skips_slow_mo_and_punch_in_but_not_hit_stop_or_shake() -> void:
	_settings.set_value(&"gameplay", &"hit_cam", false)
	_monster()
	assert_bool(_juice.punch_in_active()).is_false()
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_greater(0.0)
	_advance(_juice.hit_tiers.hit_stop_sec[HitTier.Tier.MONSTER] + 0.01)
	assert_float(Engine.time_scale).is_equal(1.0)


func test_hit_cam_defaults_on() -> void:
	assert_bool(_juice.hit_cam_enabled()).is_true()


func test_hit_cam_waits_the_cooldown_in_plays() -> void:
	var tiers := _juice.hit_tiers
	_monster()
	_advance(1.0)
	assert_bool(_juice.punch_in_active()).is_false()
	# The same play's whistle and the next calls are not new plays...
	_monster()
	assert_bool(_juice.punch_in_active()).is_false()
	for i in tiers.hit_cam_cooldown_plays:
		_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_monster()
	assert_bool(_juice.punch_in_active()).is_true()


func test_a_new_play_call_and_a_pause_cancel_the_slow_mo_and_punch_in() -> void:
	var tiers := _juice.hit_tiers
	_monster()
	_advance(tiers.hit_stop_sec[HitTier.Tier.MONSTER] + 0.01)
	_advance(tiers.punch_in_in_sec)
	assert_float(Engine.time_scale).is_less(1.0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_float(_camera.fov_punch_deg).is_equal(0.0)
	assert_bool(_juice.punch_in_active()).is_false()
	# Pause: cancel_effects puts everything back too.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	for i in tiers.hit_cam_cooldown_plays:
		_bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	_monster()
	_advance(tiers.hit_stop_sec[HitTier.Tier.MONSTER] + 0.01)
	_juice.cancel_effects()
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_float(_camera.fov_punch_deg).is_equal(0.0)


func test_the_slow_mo_survives_the_whistle_that_the_hit_itself_blows() -> void:
	var tiers := _juice.hit_tiers
	_monster()
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.WHISTLE, MatchStateMachine.Phase.LIVE, false)
	_advance(tiers.hit_stop_sec[HitTier.Tier.MONSTER] + 0.01)
	assert_float(Engine.time_scale).is_equal(tiers.slow_mo_scale)


func test_leaving_the_tree_mid_slow_mo_restores_time_and_the_camera() -> void:
	_monster()
	_advance(_juice.hit_tiers.hit_stop_sec[HitTier.Tier.MONSTER] + 0.01)
	_advance(0.05)
	remove_child(_juice)
	assert_float(Engine.time_scale).is_equal(1.0)
	assert_float(_camera.fov_punch_deg).is_equal(0.0)
	_juice.free()


func test_the_hit_cam_tuning_rejects_bad_values() -> void:
	var t := (load("res://data/match/hit_tier_tuning.tres") as HitTierTuning).duplicate() as HitTierTuning
	t.slow_mo_sec = 0.0
	t.slow_mo_scale = 0.0
	t.punch_in_fov_deg = 90.0
	t.hit_cam_min_tier = 9
	assert_int(t.validate().size()).is_equal(4)


# --- Haymaker contact pass (#785) ---

func test_heavy_and_monster_hits_flash_the_screen_and_it_fades() -> void:
	var tiers := _juice.hit_tiers
	assert_float(tiers.flash_alpha[HitTier.Tier.HEAVY]).is_greater(0.0)
	assert_float(tiers.flash_alpha[HitTier.Tier.MONSTER]).is_greater_equal(tiers.flash_alpha[HitTier.Tier.HEAVY])
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	assert_float(_juice.current_flash_alpha()).is_equal_approx(tiers.flash_alpha[HitTier.Tier.HEAVY], 0.001)
	assert_bool(_flash.visible).is_true()
	assert_float(_flash.color.a).is_equal_approx(tiers.flash_alpha[HitTier.Tier.HEAVY], 0.001)
	_advance(_juice.tuning.flash_sec * 0.5)
	assert_float(_juice.current_flash_alpha()).is_less(tiers.flash_alpha[HitTier.Tier.HEAVY])
	_advance(_juice.tuning.flash_sec)
	assert_float(_juice.current_flash_alpha()).is_equal(0.0)
	assert_bool(_flash.visible).is_false()


func test_light_and_solid_hits_do_not_flash() -> void:
	_hit(Tackle.Outcome.WRAP, HitTier.Tier.SOLID)
	assert_float(_juice.current_flash_alpha()).is_equal(0.0)
	assert_bool(_flash.visible).is_false()


func test_the_flash_is_off_with_screen_shake() -> void:
	_settings.set_value(&"gameplay", &"screen_shake", false)
	_monster()
	assert_float(_juice.current_flash_alpha()).is_equal(0.0)
	assert_bool(_flash.visible).is_false()


func test_a_wall_slam_flashes() -> void:
	_tackle.wall_slam_tackle.emit(null, null, ArenaData.Wall.LEFT_SIDE)
	assert_float(_juice.current_flash_alpha()).is_equal_approx(_juice.tuning.flash_wall_slam_alpha, 0.001)


func test_cancel_effects_clears_the_flash() -> void:
	_monster()
	_juice.cancel_effects()
	assert_float(_juice.current_flash_alpha()).is_equal(0.0)
	assert_bool(_flash.visible).is_false()


func test_shipped_contact_juice_is_arcade_hard() -> void:
	var tiers := load("res://data/match/hit_tier_tuning.tres") as HitTierTuning
	# Every SOLID or harder hit stops time long enough to feel (#785).
	for i in range(HitTier.Tier.SOLID, HitTier.COUNT):
		assert_float(tiers.hit_stop_sec[i]).is_greater_equal(0.075)
	# The hit cam may fire on any MONSTER hit: at most one play of cooldown.
	assert_int(tiers.hit_cam_cooldown_plays).is_less_equal(1)
	assert_array(Array(tiers.validate())).is_empty()


func test_bad_flash_tuning_is_reported() -> void:
	var tiers := (load("res://data/match/hit_tier_tuning.tres") as HitTierTuning).duplicate()
	tiers.flash_alpha = PackedFloat32Array([0.0, 0.0, 1.5, 2.0])
	assert_array(Array(tiers.validate())).is_not_empty()
	var t := (load("res://data/match/presentation_juice.tres") as PresentationJuiceTuning).duplicate()
	t.flash_sec = 0.0
	t.flash_wall_slam_alpha = 2.0
	assert_int(t.validate().size()).is_equal(2)


# --- Yeet mode moment (#789) ---

func test_a_cash_in_freezes_pushes_in_flashes_and_shows_the_banner_on_the_next_tick() -> void:
	var t := _juice.tuning
	assert_float(t.yeet_freeze_sec).is_greater(0.0)
	assert_float(t.yeet_push_fov_deg).is_greater(0.0)
	_bus.yeet_meter_activated.emit(0)
	# A phase change in the same frame (CPU teams cash in as they line up) must not cancel it.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	_advance(0.0)
	assert_float(_juice.wanted_time_scale()).is_equal_approx(t.yeet_freeze_time_scale, 0.001)
	assert_bool(_juice.yeet_push_active()).is_true()
	assert_bool(_banner.visible).is_true()
	assert_str(_banner.current_text()).is_equal("YEET MODE")
	assert_float(_juice.current_flash_alpha()).is_equal_approx(t.yeet_flash_alpha, 0.001)
	assert_float(_flash.color.r).is_equal_approx(t.yeet_flash_color.r, 0.001)
	assert_float(_flash.color.g).is_equal_approx(t.yeet_flash_color.g, 0.001)
	_advance(t.yeet_push_in_sec)
	assert_float(_camera.fov_punch_deg).is_equal_approx(t.yeet_push_fov_deg, 0.01)
	# The freeze ends on the real clock, then the push eases back out.
	_advance(t.yeet_freeze_sec)
	assert_float(_juice.wanted_time_scale()).is_equal(1.0)
	_advance(t.yeet_push_ease_sec + 0.01)
	assert_bool(_juice.yeet_push_active()).is_false()
	assert_float(_camera.fov_punch_deg).is_equal(0.0)


func test_the_tint_stays_while_a_team_is_in_yeet_mode_and_clears_when_it_ends() -> void:
	var tint := ColorRect.new()
	add_child(tint)
	_juice.tint = tint
	assert_float(_juice.current_tint_alpha()).is_equal(0.0)
	_bus.yeet_meter_activated.emit(1)
	_advance(5.0)
	assert_float(_juice.current_tint_alpha()).is_greater(0.0)
	assert_bool(tint.visible).is_true()
	# A new play call cancels motion effects, not the tint.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	_advance(0.1)
	assert_bool(tint.visible).is_true()
	_bus.yeet_meter_ended.emit(1)
	_advance(0.1)
	assert_float(_juice.current_tint_alpha()).is_equal(0.0)
	assert_bool(tint.visible).is_false()
	remove_child(tint)
	tint.free()


func test_a_clash_shows_its_banner_without_a_freeze() -> void:
	_bus.yeet_meter_clashed.emit(0)
	_advance(0.0)
	assert_str(_banner.current_text()).is_equal("YEET CLASH")
	assert_float(_juice.wanted_time_scale()).is_equal(1.0)


func test_the_yeet_flash_is_off_with_screen_shake_but_the_freeze_stays() -> void:
	_settings.set_value(&"gameplay", &"screen_shake", false)
	_bus.yeet_meter_activated.emit(0)
	_advance(0.0)
	assert_float(_juice.current_flash_alpha()).is_equal(0.0)
	assert_float(_juice.wanted_time_scale()).is_less(1.0)


# --- Style beat (decision 0022) ---

func _bind_meter() -> MatchYeetMeter:
	var meter := MatchYeetMeter.new()
	meter.events = _bus
	add_child(meter)
	_juice.bind_yeet_meter(meter)
	return meter


func test_a_style_beat_slows_time_punches_in_and_flashes_gold() -> void:
	var meter := _bind_meter()
	var t := _juice.tuning
	assert_float(t.style_beat_slow_mo_sec).is_greater(0.0)
	assert_float(t.style_beat_fov_deg).is_greater(0.0)
	meter.style_beat_paid.emit(null, CarrierMoves.State.SPIN, 24.0)
	assert_float(_juice.wanted_time_scale()).is_equal_approx(t.style_beat_slow_mo_scale, 0.001)
	assert_bool(_juice.style_punch_active()).is_true()
	assert_float(_juice.current_flash_alpha()).is_equal_approx(t.style_beat_flash_alpha, 0.001)
	assert_float(_flash.color.g).is_equal_approx(t.style_beat_flash_color.g, 0.001)
	_advance(t.style_beat_punch_in_sec)
	assert_float(_camera.fov_punch_deg).is_equal_approx(t.style_beat_fov_deg, 0.01)
	_advance(t.style_beat_slow_mo_sec + t.style_beat_punch_ease_sec + 0.01)
	assert_float(_juice.wanted_time_scale()).is_equal(1.0)
	assert_bool(_juice.style_punch_active()).is_false()
	remove_child(meter)
	meter.free()


func test_the_style_flash_is_off_with_screen_shake_but_the_slow_mo_stays() -> void:
	var meter := _bind_meter()
	_settings.set_value(&"gameplay", &"screen_shake", false)
	meter.style_beat_paid.emit(null, CarrierMoves.State.JUKE, 24.0)
	assert_float(_juice.current_flash_alpha()).is_equal(0.0)
	assert_float(_juice.wanted_time_scale()).is_less(1.0)
	remove_child(meter)
	meter.free()


func test_a_grab_hits_when_the_arms_land_not_when_it_ends() -> void:
	var carrier := CharacterBody3D.new()
	var tackler := CharacterBody3D.new()
	add_child(carrier)
	add_child(tackler)
	carrier.velocity = Vector3(0, 0, 6)
	tackler.velocity = Vector3(0, 0, -6)
	_tackle.grab_started.emit(carrier, tackler, 0.75)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	assert_float(_juice.current_shake_amplitude()).is_greater(0.0)
	remove_child(carrier)
	remove_child(tackler)
	carrier.free()
	tackler.free()


func test_the_match_runs_at_game_speed_and_effects_go_lower() -> void:
	var shipped: PresentationJuiceTuning = load("res://data/match/presentation_juice.tres")
	assert_array(shipped.validate()).is_empty()
	assert_float(shipped.game_speed).is_less(1.0)
	_juice.tuning.game_speed = 0.8
	_advance(0.01)
	assert_float(Engine.time_scale).is_equal_approx(0.8, 0.001)
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	_advance(5.0)
	assert_float(Engine.time_scale).is_equal_approx(0.8, 0.001)
	# The play call and the final whistle run at full speed; the field is slow again.
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PLAY_CALL, MatchStateMachine.Phase.WHISTLE, false)
	assert_float(Engine.time_scale).is_equal(1.0)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.PRE_SNAP, MatchStateMachine.Phase.PLAY_CALL, false)
	assert_float(Engine.time_scale).is_equal_approx(0.8, 0.001)
	_bus.match_phase_changed.emit(MatchStateMachine.Phase.GAME_END, MatchStateMachine.Phase.WHISTLE, false)
	assert_float(Engine.time_scale).is_equal(1.0)
	# Leaving the match puts the menus back at full speed.
	remove_child(_juice)
	assert_float(Engine.time_scale).is_equal(1.0)
	_juice.free()


func test_with_callouts_on_screen_the_banner_skips_what_they_already_say() -> void:
	_juice.callouts_on_screen = true
	_hit(Tackle.Outcome.BIG_HIT, HitTier.Tier.HEAVY)
	assert_bool(_banner.visible).is_false()
	# The hit-stop still lands.
	assert_float(Engine.time_scale).is_equal(_juice.tuning.hit_stop_time_scale)
	# A touchdown is not a callout: its banner still shows.
	_bus.match_scored.emit(0, MatchScore.Kind.TOUCHDOWN, 6, 6, 0)
	assert_str(_banner.current_text()).is_equal("TOUCHDOWN")


func test_freeing_events_bus_before_juice_exits_tree_cleanly() -> void:
	var bus := EventsScript.new()
	var juice := MatchJuice.new()
	juice.events = bus
	juice.settings = _settings
	juice.camera = _camera
	juice.banner = _banner
	juice.flash = _flash
	add_child(juice)
	bus.free()
	remove_child(juice)
	juice.free()
