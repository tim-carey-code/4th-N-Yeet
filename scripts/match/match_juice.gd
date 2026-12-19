class_name MatchJuice
extends Node
## Big-play presentation juice (issue #171, docs/gdd/11): a short hit-stop and
## camera shake on big hits, forced fumbles and touchdowns, a 0.3 s slow-mo and
## side lean on wall catches, and the big-play banner. All numbers come from
## data/match/presentation_juice.tres.
##
## It only listens: Events (scores, phase changes) and, through bind_ball(),
## bind_tackle() and bind_sacks(), the Ball's, Tackle's and SackDetector's own
## signals. It never changes play. A sack gets the big-hit hit-stop and shake
## and its own banner, which wins over the big-hit one.
## It is built only for a match running on engine frames (auto_run), so a match
## stepped by hand (tests, headless AI sims) keeps exact timing.
##
## Time safety: hit-stop and slow-mo set Engine.time_scale, timed on the real
## clock (not the scaled one), so they always end. time_scale is put back to 1.0
## when the last effect ends, on pause (cancel_effects), when a new play call
## starts, and when this node leaves the tree (a rematch, quitting a scene).
## A whistle ends a wall catch slow-mo at once; a hit-stop that started the same
## moment (the tackle itself whistles the play) runs out its tenth of a second.
##
## Screen shake can be turned off with GameSettings gameplay/screen_shake; the
## same option turns off the white screen flash of HEAVY and MONSTER hits and
## wall slams (#785). Hit-stop and slow-mo are brief time effects, not camera
## motion, and stay on.
##
## Yeet mode (#789, decision 0021): a cash-in is a moment. Play freezes for a
## beat, the camera pushes in, the screen flashes the Yeet color, it shakes and
## the YEET MODE banner shows; the sting is MatchSfx's yeet_cash_in cue. While
## any team is in Yeet mode the screen keeps a slow pulsing tint (the `tint`
## rect). The moment starts on the next tick after the cash-in, so a phase
## change in the same frame (CPU teams cash in as they line up) cannot cancel it.

const EventsBus := preload("res://scripts/autoload/events.gd")
const TUNING_PATH := "res://data/match/presentation_juice.tres"
const HIT_TIER_TUNING_PATH := "res://data/match/hit_tier_tuning.tres"
const SETTING_SECTION := &"gameplay"
const SETTING_SHAKE := &"screen_shake"
const SETTING_HIT_CAM := &"hit_cam"
## Banner priorities: a lower one never replaces a higher one still showing.
## Banners the HUD style callouts already say near the play (#790). With the
## callouts on screen the centre banner skips them: one moment, one word.
const CALLOUT_COVERED: Array[StringName] = [&"HUD_BANNER_BIG_HIT", &"HUD_BANNER_SACK",
		&"HUD_BANNER_INTERCEPTION", &"HUD_BANNER_WALL_CATCH", &"HUD_BANNER_HOTSPOT",
		&"HUD_BANNER_HOTSPOT_JUKE", &"HUD_BANNER_HOTSPOT_SPIN", &"HUD_BANNER_HOTSPOT_STIFF_ARM",
		&"HUD_BANNER_HOTSPOT_HURDLE", &"HUD_BANNER_HOTSPOT_TRUCK"]
const BANNER_PRIORITY := {
	&"HUD_BANNER_TOUCHDOWN": 3,
	&"HUD_BANNER_SAFETY": 3,
	&"HUD_BANNER_INTERCEPTION": 2,
	&"HUD_BANNER_WALL_CATCH": 1,
	&"HUD_BANNER_BIG_HIT": 1,
	&"HUD_BANNER_SACK": 2,
	&"HUD_BANNER_HOTSPOT": 1,
	&"HUD_BANNER_HOTSPOT_JUKE": 1,
	&"HUD_BANNER_HOTSPOT_SPIN": 1,
	&"HUD_BANNER_HOTSPOT_STIFF_ARM": 1,
	&"HUD_BANNER_HOTSPOT_HURDLE": 1,
	&"HUD_BANNER_HOTSPOT_TRUCK": 1,
	&"HUD_BANNER_YEET_MODE": 3,
	&"HUD_BANNER_YEET_CLASH": 3,
}

## The bus to listen on. Null means the Events autoload; tests pass their own.
var events: EventsBus = null
var tuning: PresentationJuiceTuning
## Hit-stop and shake per hit size (#470).
var hit_tiers: HitTierTuning
var tuning_path: String = TUNING_PATH
## The settings store. Null means the GameSettings autoload (if there is one).
var settings: Node = null
## The camera that shakes, and the banner that shows the big play. Both optional.
var camera: MatchCamera = null
var banner: BigPlayBanner = null
## Full-screen rect the hit flash paints (#785). Optional; its colour is set here.
var flash: ColorRect = null
## The full-screen Yeet mode tint (#789), under the flash. Null skips it.
var tint: ColorRect = null
## Where "now" comes from, in seconds of real time. Null means the engine's
## real clock; tests pass a fake.
var now_sec: Callable = Callable()
## False in tests that only check the bookkeeping: never touch Engine.time_scale.
var drive_engine_time_scale := true
## Set on leaving the tree: time goes back to 1.0 for the menus.
var _leaving := false
## True while the pause menu is up: menus run at full speed. The Match sets it.
var menu_paused := false
## The match phase. The game speed applies only while bodies move on the field
## (PRE_SNAP, LIVE, WHISTLE); the play call, breaks and the final whistle run at
## full speed. -1 (no phase seen yet, e.g. tests) counts as on the field.
var _phase := -1
const _SLOW_PHASES: Array[int] = [-1, MatchStateMachine.Phase.PRE_SNAP,
		MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.WHISTLE]
## True when the HUD style callouts are up (the Match sets it): the centre banner
## then skips the moments they already call (CALLOUT_COVERED).
var callouts_on_screen := false

var _ball: Ball = null
var _tackle: Tackle = null
var _sacks: SackDetector = null
var _bound_bus: EventsBus = null
var _yeet_meter: MatchYeetMeter = null
var _bound_players: Array[PlayerController] = []
## Effect id -> { "scale": float, "end": real seconds }.
var _time_effects: Dictionary = {}
var _shake_amp := 0.0
var _last_tick := -1.0
var _lean_end := 0.0
var _lean_target := 0.0
var _lean := 0.0
var _banner_end := 0.0
## Screen flash (#785): peak opacity and when it started (real seconds).
var _flash_peak := 0.0
var _flash_start := 0.0
var _flash_len := 0.0
var _flash_color := Color.WHITE
## A cash-in waiting for the next tick to start its moment (#789).
var _yeet_pending := false
## Real time the Yeet push-in started, or -1.
var _yeet_push_start := -1.0
## Teams in Yeet mode right now (team -> true), for the tint.
var _yeet_teams: Dictionary = {}
var _banner_priority := 0
## Hit cam (#472): when the punch-in began (real seconds, -1 for none) and the
## plays started since the last slow-mo.
var _punch_start := -1.0
## Real-clock start of the style beat camera punch (decision 0022), or -1.
var _style_punch_start := -1.0
var _plays_since_hit_cam := 1000000
var _def_celebration := Style2Clips.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not now_sec.is_valid():
		now_sec = func() -> float: return Time.get_ticks_usec() / 1000000.0
	_last_tick = _now()
	if hit_tiers == null:
		hit_tiers = load(HIT_TIER_TUNING_PATH) as HitTierTuning
		if hit_tiers == null:
			push_error("MatchJuice: missing hit tier tuning at %s" % HIT_TIER_TUNING_PATH)
			hit_tiers = HitTierTuning.new()
		for problem in hit_tiers.validate():
			push_error("MatchJuice: hit tier tuning: %s" % problem)
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	if tuning == null:
		tuning = _load_tuning()
	_flash_color = tuning.flash_color
	_flash_len = tuning.flash_sec
	_apply_flash(0.0)
	_apply_tint(0.0)
	_bound_bus = _bus()
	_bound_bus.match_scored.connect(_on_scored)
	_bound_bus.match_phase_changed.connect(_on_phase_changed)
	_bound_bus.yeet_meter_activated.connect(_on_yeet_activated)
	_bound_bus.yeet_meter_ended.connect(_on_yeet_ended)
	_bound_bus.yeet_meter_clashed.connect(_on_yeet_clashed)


func _exit_tree() -> void:
	_leaving = true
	cancel_effects()
	if is_instance_valid(_bound_bus):
		if _bound_bus.match_scored.is_connected(_on_scored):
			_bound_bus.match_scored.disconnect(_on_scored)
		if _bound_bus.match_phase_changed.is_connected(_on_phase_changed):
			_bound_bus.match_phase_changed.disconnect(_on_phase_changed)
		for pair: Array in [[_bound_bus.yeet_meter_activated, _on_yeet_activated],
				[_bound_bus.yeet_meter_ended, _on_yeet_ended],
				[_bound_bus.yeet_meter_clashed, _on_yeet_clashed]]:
			if (pair[0] as Signal).is_connected(pair[1]):
				(pair[0] as Signal).disconnect(pair[1])
	_bound_bus = null
	if _ball != null and is_instance_valid(_ball):
		if _ball.intercepted.is_connected(_on_intercepted):
			_ball.intercepted.disconnect(_on_intercepted)
		if _ball.wall_caught.is_connected(_on_wall_caught):
			_ball.wall_caught.disconnect(_on_wall_caught)
	if _tackle != null and is_instance_valid(_tackle):
		if _tackle.forced_fumble.is_connected(_on_forced_fumble):
			_tackle.forced_fumble.disconnect(_on_forced_fumble)
		if _tackle.carrier_down.is_connected(_on_carrier_down):
			_tackle.carrier_down.disconnect(_on_carrier_down)
		if _tackle.wall_slam_tackle.is_connected(_on_wall_slam_tackle):
			_tackle.wall_slam_tackle.disconnect(_on_wall_slam_tackle)
		if _tackle.contact_made.is_connected(_on_contact_made):
			_tackle.contact_made.disconnect(_on_contact_made)
		if _tackle.hit_landed.is_connected(_on_hit_landed):
			_tackle.hit_landed.disconnect(_on_hit_landed)
		if _tackle.grab_started.is_connected(_on_grab_started):
			_tackle.grab_started.disconnect(_on_grab_started)
	if _sacks != null and is_instance_valid(_sacks) and _sacks.sacked.is_connected(_on_sacked):
		_sacks.sacked.disconnect(_on_sacked)
	_unbind_rosters()
	if _yeet_meter != null and is_instance_valid(_yeet_meter) \
			and _yeet_meter.hotspot_combo_paid.is_connected(_on_hotspot_combo):
		_yeet_meter.hotspot_combo_paid.disconnect(_on_hotspot_combo)
	if _yeet_meter != null and is_instance_valid(_yeet_meter) \
			and _yeet_meter.style_beat_paid.is_connected(_on_style_beat):
		_yeet_meter.style_beat_paid.disconnect(_on_style_beat)
	_yeet_meter = null


func _process(_delta: float) -> void:
	tick()


func bind_ball(ball: Ball) -> void:
	_ball = ball
	ball.intercepted.connect(_on_intercepted)
	ball.wall_caught.connect(_on_wall_caught)


func bind_tackle(tackle: Tackle) -> void:
	_tackle = tackle
	tackle.forced_fumble.connect(_on_forced_fumble)
	tackle.carrier_down.connect(_on_carrier_down)
	tackle.wall_slam_tackle.connect(_on_wall_slam_tackle)
	tackle.contact_made.connect(_on_contact_made)
	tackle.hit_landed.connect(_on_hit_landed)
	tackle.grab_started.connect(_on_grab_started)


func bind_sacks(sacks: SackDetector) -> void:
	_sacks = sacks
	sacks.sacked.connect(_on_sacked)


## Hears wall hotspot hits (issue #516) from the bodies, for the HOTSPOT banner.
func bind_rosters(rosters: Array) -> void:
	_unbind_rosters()
	for team_roster: Variant in rosters:
		for body: Variant in team_roster:
			var player := body as PlayerController
			if player == null:
				continue
			player.hotspot_hit.connect(_on_hotspot_hit)
			_bound_players.append(player)


## The meter reports a hotspot combo (a windowed move beat a tackle, issue #516):
## the bigger HOTSPOT <MOVE>! banner.
func bind_yeet_meter(meter: MatchYeetMeter) -> void:
	_yeet_meter = meter
	if _yeet_meter != null and is_instance_valid(_yeet_meter):
		_yeet_meter.hotspot_combo_paid.connect(_on_hotspot_combo)
		_yeet_meter.style_beat_paid.connect(_on_style_beat)


func _unbind_rosters() -> void:
	for player in _bound_players:
		if is_instance_valid(player):
			for conn in player.hotspot_hit.get_connections():
				if conn["callable"].get_object() == self:
					player.hotspot_hit.disconnect(conn["callable"])
	_bound_players.clear()


## Ends every effect now: time_scale back to 1.0, no shake or lean, banner gone
## (unless keep_banner). Call on pause, rematch and teardown.
func cancel_effects(keep_banner := false) -> void:
	_time_effects.clear()
	_shake_amp = 0.0
	_lean = 0.0
	_lean_target = 0.0
	_lean_end = 0.0
	_punch_start = -1.0
	_style_punch_start = -1.0
	_yeet_push_start = -1.0
	_apply_time_scale()
	_apply_camera_offset(0.0)
	_apply_fov_punch(0.0)
	_flash_peak = 0.0
	_apply_flash(0.0)
	if not keep_banner:
		_banner_end = 0.0
		_banner_priority = 0
		if banner != null and is_instance_valid(banner):
			banner.hide_banner()


## True while a hit-stop or slow-mo is running.
func time_effect_active() -> bool:
	return not _time_effects.is_empty()


func current_shake_amplitude() -> float:
	return _shake_amp


## Opacity of the hit flash right now, 0 to 1 (#785).
func current_flash_alpha() -> float:
	return _flash_alpha_at(_now())


func shake_enabled() -> bool:
	if settings != null and settings.has_method("has_setting") \
			and settings.has_setting(SETTING_SECTION, SETTING_SHAKE):
		return bool(settings.get_value(SETTING_SECTION, SETTING_SHAKE))
	return true


## Advances the effects to the current real time (engine frames call this every
## frame; tests call it with a fake clock).
func tick() -> void:
	var now := _now()
	if _yeet_pending:
		_yeet_pending = false
		_start_yeet_moment()
	for id: StringName in _time_effects.keys():
		if now >= float(_time_effects[id]["end"]):
			_time_effects.erase(id)
	_apply_time_scale()
	var dt := maxf(now - _last_tick, 0.0) if _last_tick >= 0.0 else 0.0
	_last_tick = now
	_shake_amp *= exp(-tuning.shake_decay_per_sec * dt)
	if _shake_amp < 0.001:
		_shake_amp = 0.0
	if now >= _lean_end:
		_lean_target = 0.0
	_lean = lerpf(_lean, _lean_target, 1.0 - exp(-10.0 * dt))
	_apply_camera_offset(now)
	_tick_punch_in(now)
	_apply_flash(_flash_alpha_at(now))
	_apply_tint(now)
	if _banner_priority > 0 and now >= _banner_end:
		_banner_priority = 0
		if banner != null and is_instance_valid(banner):
			banner.hide_banner()


func _on_scored(_team: int, kind: int, _points: int, _score_0: int, _score_1: int) -> void:
	if kind == MatchScore.Kind.TOUCHDOWN:
		_add_shake(tuning.shake_touchdown_m)
		_show_banner(&"HUD_BANNER_TOUCHDOWN")
	elif kind == MatchScore.Kind.SAFETY:
		_show_banner(&"HUD_BANNER_SAFETY")


func _on_phase_changed(phase: int, _previous: int, _is_try: bool) -> void:
	_phase = phase
	_apply_time_scale()
	match phase:
		MatchStateMachine.Phase.WHISTLE:
			# The slow-mo and lean of a wall catch end with the play.
			_time_effects.erase(&"wall_slow_mo")
			_lean_target = 0.0
			_apply_time_scale()
			_def_celebration.trigger_on_whistle()
		MatchStateMachine.Phase.LIVE:
			_def_celebration.reset()
			_plays_since_hit_cam = mini(_plays_since_hit_cam + 1, 1000000)
		_:
			# A new play call, a break or the end of the game: no motion effect
			# carries over. The banner finishes its own few seconds.
			_def_celebration.reset()
			cancel_effects(true)


func _on_intercepted(catcher: BallCatcher) -> void:
	_def_celebration.record_pick(catcher)
	_show_banner(&"HUD_BANNER_INTERCEPTION")


func _on_wall_caught(_catcher: BallCatcher) -> void:
	_show_banner(&"HUD_BANNER_WALL_CATCH")
	if tuning.wall_slow_mo_enabled:
		_add_time_effect(&"wall_slow_mo", tuning.wall_slow_mo_scale, tuning.wall_slow_mo_sec)
		if tuning.wall_lean_m > 0.0:
			_lean_target = tuning.wall_lean_m
			_lean_end = _now() + tuning.wall_slow_mo_sec


func _on_forced_fumble(_carrier: Node3D, tackler: Node3D, _velocity: Vector3) -> void:
	_def_celebration.record_forced_fumble(tackler)
	_add_time_effect(&"hit_stop_fumble", tuning.hit_stop_time_scale, tuning.hit_stop_fumble_sec)
	_add_shake(tuning.shake_fumble_m)


func _on_hit_landed(_carrier: Node3D, tackler: Node3D, _outcome: int, tier: int, _closing: float) -> void:
	_def_celebration.record_big_hit(tackler, tier)


func _on_carrier_down(_carrier: Node3D, outcome: int) -> void:
	if outcome != Tackle.Outcome.BIG_HIT:
		return
	_show_banner(&"HUD_BANNER_BIG_HIT")


## A wall-slam tackle (#475): a longer hit-stop and a harder shake than a plain
## big hit. Its own effect id, so the big hit that usually comes with it does
## not cut it short.
func _on_wall_slam_tackle(_carrier: Node3D, _tackler: Node3D, _wall: int) -> void:
	_add_time_effect(&"hit_stop_wall_slam", tuning.hit_stop_time_scale, tuning.hit_stop_wall_slam_sec)
	_add_shake(tuning.shake_wall_slam_m)
	_add_flash(tuning.flash_wall_slam_alpha)


## Every wrap and big hit gets hit-stop and shake scaled to its tier (#470).
func _on_contact_made(event: ContactEvent) -> void:
	if event.kind != ContactEvent.Kind.TACKLE:
		return
	_hit_juice(event.tier)
	_hit_cam(event.tier)


## A grab's first contact gets its hit-stop, shake and flash at once (tackle
## feel): before, a grab stayed silent until it ended 0.75 s later.
func _on_grab_started(carrier: Node3D, tackler: Node3D, _window_s: float) -> void:
	var tiers: HitTierTuning = _tackle.hit_tier_tuning if _tackle != null and is_instance_valid(_tackle) \
			else hit_tiers
	_hit_juice(HitTier.grab_contact_tier(carrier, tackler, tiers))


func _on_sacked(_passer: Node3D, tackler: Node3D, _loss_yd: float) -> void:
	# Same effect id as a hit's: a sack that is also a hit stops time once, at the
	# longer of the two.
	_def_celebration.record_sack(tackler)
	_hit_juice(hit_tiers.sack_tier)
	_show_banner(&"HUD_BANNER_SACK")


## A wall run or wall jump touched a hotspot (issue #516).
func _on_hotspot_hit(_carrier: Node3D) -> void:
	_show_banner(&"HUD_BANNER_HOTSPOT")


## A windowed move beat a tackle inside the hotspot combo window (issue #516):
## the bigger banner names the move, e.g. HOTSPOT HURDLE!
func _on_hotspot_combo(_carrier: Node3D, move: int) -> void:
	var key := _hotspot_move_key(move)
	if key != &"":
		_show_banner(key)


## A style move beat a tackler (decision 0022): a short slow-mo, a quick camera
## punch, a style-colored flash and a little shake, so LT + move reads as a moment.
func _on_style_beat(_carrier: Node3D, _move: int, _points: float) -> void:
	if _is_tree_paused():
		return
	if tuning.style_beat_slow_mo_sec > 0.0 and tuning.style_beat_slow_mo_scale < 1.0:
		_add_time_effect(&"style_beat", tuning.style_beat_slow_mo_scale, tuning.style_beat_slow_mo_sec)
	if tuning.style_beat_fov_deg > 0.0 and camera != null and is_instance_valid(camera):
		_style_punch_start = _now()
	_add_flash(tuning.style_beat_flash_alpha, tuning.style_beat_flash_color, tuning.style_beat_flash_sec)
	_add_shake(tuning.style_beat_shake_m)


## True while the style beat camera punch runs (tests).
func style_punch_active() -> bool:
	return _style_punch_start >= 0.0


static func _hotspot_move_key(move: int) -> StringName:
	match move:
		CarrierMoves.State.JUKE: return &"HUD_BANNER_HOTSPOT_JUKE"
		CarrierMoves.State.SPIN: return &"HUD_BANNER_HOTSPOT_SPIN"
		CarrierMoves.State.STIFF_ARM: return &"HUD_BANNER_HOTSPOT_STIFF_ARM"
		CarrierMoves.State.HURDLE: return &"HUD_BANNER_HOTSPOT_HURDLE"
		CarrierMoves.State.TRUCK: return &"HUD_BANNER_HOTSPOT_TRUCK"
	return &""


func _hit_juice(tier: int) -> void:
	var i := clampi(tier, 0, HitTier.COUNT - 1)
	_add_time_effect(&"hit_stop_hit", tuning.hit_stop_time_scale, hit_tiers.hit_stop_sec[i])
	_add_shake(hit_tiers.shake_m[i])
	if hit_tiers.flash_alpha.size() == HitTier.COUNT:
		_add_flash(hit_tiers.flash_alpha[i])


## The big-hit slow-mo and camera punch-in (#472): on the top tiers, when the
## option is on and enough plays passed since the last one. The slow-mo starts
## when the hit-stop ends, so the two read as one beat.
func _hit_cam(tier: int) -> void:
	if tier < hit_tiers.hit_cam_min_tier or not hit_cam_enabled() or _is_tree_paused():
		return
	if _plays_since_hit_cam < hit_tiers.hit_cam_cooldown_plays:
		return
	_plays_since_hit_cam = 0
	var now := _now()
	var hit_stop_sec: float = hit_tiers.hit_stop_sec[clampi(tier, 0, HitTier.COUNT - 1)]
	_add_time_effect(&"hit_slow_mo", hit_tiers.slow_mo_scale, hit_tiers.slow_mo_sec, hit_stop_sec)
	if camera != null and is_instance_valid(camera):
		_punch_start = now


## `delay` holds the effect back that many real seconds (the slow-mo waits for
## the hit-stop); it still ends on its own clock, so it can never get stuck.
func _add_time_effect(id: StringName, scale: float, seconds: float, delay := 0.0) -> void:
	if _is_tree_paused():
		return
	var start := _now() + delay
	var end := start + seconds
	if _time_effects.has(id):
		# Overlapping effects of one kind never shorten each other.
		end = maxf(end, float(_time_effects[id]["end"]))
		start = minf(start, float(_time_effects[id]["start"]))
	_time_effects[id] = {"scale": maxf(scale, PresentationJuiceTuning.MIN_TIME_SCALE),
			"start": start, "end": end}
	_apply_time_scale()


func _add_shake(amplitude_m: float) -> void:
	if not shake_enabled():
		return
	_shake_amp = maxf(_shake_amp, amplitude_m)


## A white flash that fades out over flash_sec; a stronger one replaces a weaker
## one still fading. Off with screen shake (the comfort option).
func _add_flash(alpha: float, color: Variant = null, seconds := 0.0) -> void:
	if alpha <= 0.0 or not shake_enabled() or _is_tree_paused():
		return
	var now := _now()
	if alpha < _flash_alpha_at(now):
		return
	_flash_peak = clampf(alpha, 0.0, 1.0)
	_flash_start = now
	_flash_color = color if color is Color else tuning.flash_color
	_flash_len = seconds if seconds > 0.0 else tuning.flash_sec
	_apply_flash(_flash_peak)


func _flash_alpha_at(now: float) -> float:
	if _flash_peak <= 0.0 or _flash_len <= 0.0:
		return 0.0
	var k := 1.0 - (now - _flash_start) / _flash_len
	if k <= 0.0:
		_flash_peak = 0.0
		return 0.0
	return _flash_peak * k


func _apply_flash(alpha: float) -> void:
	if flash == null or not is_instance_valid(flash):
		return
	var c := _flash_color
	c.a = alpha
	flash.color = c
	flash.visible = alpha > 0.0


func _show_banner(key: StringName) -> void:
	if callouts_on_screen and CALLOUT_COVERED.has(key):
		return
	var priority: int = BANNER_PRIORITY.get(key, 1)
	if _banner_priority > priority:
		return
	_banner_priority = priority
	_banner_end = _now() + tuning.banner_sec
	if banner != null and is_instance_valid(banner):
		banner.show_banner(key)


## Engine.time_scale is the slowest running effect, or the game speed with none
## (1.0 while paused and once the match leaves the tree).
func _apply_time_scale() -> void:
	if not drive_engine_time_scale:
		return
	var scale := wanted_time_scale()
	if not is_equal_approx(Engine.time_scale, scale):
		Engine.time_scale = scale


## The match's own pace with no effect running (Haymaker): tuning.game_speed
## while bodies move on the field, 1.0 while paused or replaying (the tree is
## paused), at the play call, in breaks, at the final whistle, or leaving.
func base_time_scale() -> float:
	if _leaving or menu_paused or tuning == null or _is_tree_paused() or not _SLOW_PHASES.has(_phase):
		return 1.0
	return tuning.game_speed


## Current time scale this node wants, for tests that do not drive the engine.
## Effects that have not started yet (the slow-mo behind a hit-stop) do not count.
func wanted_time_scale() -> float:
	var scale := base_time_scale()
	var now := _now()
	for effect: Dictionary in _time_effects.values():
		if now >= float(effect["start"]):
			scale = minf(scale, float(effect["scale"]))
	return scale


## Narrows the field of view: quick in, then an ease back out (quadratic).
func _tick_punch_in(now: float) -> void:
	if _punch_start < 0.0 and _yeet_push_start < 0.0 and _style_punch_start < 0.0:
		return
	var deg := 0.0
	if _punch_start >= 0.0:
		var t := now - _punch_start
		if t < hit_tiers.punch_in_in_sec:
			deg = hit_tiers.punch_in_fov_deg * (t / hit_tiers.punch_in_in_sec)
		elif t < hit_tiers.punch_in_in_sec + hit_tiers.punch_in_ease_sec:
			var k := 1.0 - (t - hit_tiers.punch_in_in_sec) / hit_tiers.punch_in_ease_sec
			deg = hit_tiers.punch_in_fov_deg * k * k
		else:
			_punch_start = -1.0
	if _yeet_push_start >= 0.0:
		deg = maxf(deg, _yeet_push_deg(now - _yeet_push_start))
	if _style_punch_start >= 0.0:
		deg = maxf(deg, _style_punch_deg(now - _style_punch_start))
	_apply_fov_punch(deg)


## The Yeet push-in at t seconds (#789): in over yeet_push_in_sec, held while
## the freeze runs, then a quadratic ease back out. Ends itself when done.
func _yeet_push_deg(t: float) -> float:
	var full := tuning.yeet_push_fov_deg
	var t_in := tuning.yeet_push_in_sec
	var hold_end := maxf(t_in, tuning.yeet_freeze_sec)
	if t < t_in:
		return full * (t / t_in)
	if t < hold_end:
		return full
	if t < hold_end + tuning.yeet_push_ease_sec:
		var k := 1.0 - (t - hold_end) / tuning.yeet_push_ease_sec
		return full * k * k
	_yeet_push_start = -1.0
	return 0.0


## The style beat punch at t seconds: quick in, quadratic ease out, then off.
func _style_punch_deg(t: float) -> float:
	var full := tuning.style_beat_fov_deg
	var t_in := tuning.style_beat_punch_in_sec
	if t < t_in:
		return full * (t / t_in)
	if t < t_in + tuning.style_beat_punch_ease_sec:
		var k := 1.0 - (t - t_in) / tuning.style_beat_punch_ease_sec
		return full * k * k
	_style_punch_start = -1.0
	return 0.0


func _apply_fov_punch(degrees: float) -> void:
	if camera != null and is_instance_valid(camera):
		camera.set_fov_punch(degrees)


func hit_cam_enabled() -> bool:
	if settings != null and settings.has_method("has_setting") \
			and settings.has_setting(SETTING_SECTION, SETTING_HIT_CAM):
		return bool(settings.get_value(SETTING_SECTION, SETTING_HIT_CAM))
	return true


## True while the camera punch-in runs (tests).
func punch_in_active() -> bool:
	return _punch_start >= 0.0


## True while the Yeet push-in runs (tests).
func yeet_push_active() -> bool:
	return _yeet_push_start >= 0.0


## Opacity of the Yeet mode tint right now (tests).
func current_tint_alpha() -> float:
	return _tint_alpha_at(_now())


func _on_yeet_activated(team: int) -> void:
	_yeet_teams[team] = true
	_yeet_pending = true


func _on_yeet_ended(team: int) -> void:
	_yeet_teams.erase(team)


## Two teams in Yeet mode cancelled out (decision 0021): a white flash, a shake
## and the YEET CLASH banner, no freeze.
func _on_yeet_clashed(_team: int) -> void:
	_add_shake(tuning.yeet_shake_m)
	_add_flash(tuning.yeet_flash_alpha, Color.WHITE, tuning.yeet_flash_sec)
	_show_banner(&"HUD_BANNER_YEET_CLASH")


## The cash-in moment (#789): freeze, push-in, shake, flash and banner.
func _start_yeet_moment() -> void:
	if _is_tree_paused():
		return
	if tuning.yeet_freeze_sec > 0.0:
		_add_time_effect(&"yeet_freeze", tuning.yeet_freeze_time_scale, tuning.yeet_freeze_sec)
	_add_shake(tuning.yeet_shake_m)
	_add_flash(tuning.yeet_flash_alpha, tuning.yeet_flash_color, tuning.yeet_flash_sec)
	_show_banner(&"HUD_BANNER_YEET_MODE")
	if tuning.yeet_push_fov_deg > 0.0 and camera != null and is_instance_valid(camera):
		_yeet_push_start = _now()


func _tint_alpha_at(now: float) -> float:
	if _yeet_teams.is_empty() or tuning.yeet_tint_alpha <= 0.0:
		return 0.0
	var pulse := 0.0
	if tuning.yeet_tint_pulse_hz > 0.0:
		pulse = tuning.yeet_tint_pulse_share * sin(now * tuning.yeet_tint_pulse_hz * TAU)
	return clampf(tuning.yeet_tint_alpha * (1.0 + pulse), 0.0, 1.0)


func _apply_tint(now: float) -> void:
	if tint == null or not is_instance_valid(tint):
		return
	var alpha := _tint_alpha_at(now)
	var c := tuning.yeet_tint_color
	c.a = alpha
	tint.color = c
	tint.visible = alpha > 0.0


func _apply_camera_offset(now: float) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	var offset := Vector2(_lean, 0.0)
	if _shake_amp > 0.0 and shake_enabled():
		var w := now * tuning.shake_frequency_hz * TAU
		offset += Vector2(sin(w * 1.0), sin(w * 1.31 + 1.7)) * _shake_amp
	elif not shake_enabled():
		_shake_amp = 0.0
	camera.set_view_offset(offset)


func _is_tree_paused() -> bool:
	return is_inside_tree() and get_tree().paused


func _now() -> float:
	return now_sec.call()


func _load_tuning() -> PresentationJuiceTuning:
	var t: PresentationJuiceTuning = null
	if ResourceLoader.exists(tuning_path):
		t = load(tuning_path) as PresentationJuiceTuning
	if t == null:
		push_error("MatchJuice: missing or invalid tuning at %s, using built-in values" % tuning_path)
		t = PresentationJuiceTuning.new()
	for problem in t.validate():
		push_error("MatchJuice: tuning %s: %s" % [tuning_path, problem])
	return t


func _bus() -> EventsBus:
	return events if events != null else Events
