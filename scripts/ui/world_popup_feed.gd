# Floating 3D arcade callout popups over big plays (issue #339).
# Visual only: spawns billboarded, unshaded Label3D popups above players when
# Tackle, Ball or SackDetector announce high-impact moments. Never touches
# physics, rules or stats. Wired in Match._build() only when with_hud is true.
# With screen_callouts set (#790, the match HUD's StyleCallouts) every moment goes
# there instead, as a big on-screen callout near the player, and no 3D popup spawns.
class_name WorldPopupFeed
extends Node3D

const DEFAULT_TUNING := preload("res://data/ui/world_popup_tuning.tres")

@export var tuning: WorldPopupTuning = DEFAULT_TUNING

## The HUD's on-screen callouts (#790). Null keeps the 3D popups.
var screen_callouts: StyleCallouts = null

var _tackle: Tackle = null
var _ball: Ball = null
var _sacks: SackDetector = null
var _bound_players: Array[PlayerController] = []
## Active popups: [{label: Label3D, age: float, base_color: Color, outline_color: Color}].
var _active: Array[Dictionary] = []


func _ready() -> void:
	if tuning != null:
		for e in tuning.validate():
			push_error("WorldPopupFeed: invalid tuning: %s" % e)


func _exit_tree() -> void:
	unbind()
	clear()


func bind(tackle: Tackle, ball: Ball, sacks: SackDetector = null) -> void:
	unbind()
	_tackle = tackle
	if _tackle != null and is_instance_valid(_tackle):
		_tackle.carrier_down.connect(_on_carrier_down)
		_tackle.forced_fumble.connect(_on_forced_fumble)
		_tackle.move_beat_tackle.connect(_on_move_beat_tackle)
		_tackle.wall_iframes_beat_tackle.connect(_on_wall_juke)
	_ball = ball
	if _ball != null and is_instance_valid(_ball):
		_ball.wall_caught.connect(_on_wall_caught)
		_ball.intercepted.connect(_on_intercepted)
	_sacks = sacks
	if _sacks != null and is_instance_valid(_sacks):
		_sacks.sacked.connect(_on_sacked)


## Hears wall hotspot hits (issue #516) from the bodies, for the popup burst.
func bind_rosters(rosters: Array) -> void:
	_unbind_rosters()
	for team_roster: Variant in rosters:
		for body: Variant in team_roster:
			var player := body as PlayerController
			if player == null:
				continue
			player.hotspot_hit.connect(_on_hotspot_hit)
			_bound_players.append(player)


func _unbind_rosters() -> void:
	for player in _bound_players:
		if is_instance_valid(player):
			for conn in player.hotspot_hit.get_connections():
				if conn["callable"].get_object() == self:
					player.hotspot_hit.disconnect(conn["callable"])
	_bound_players.clear()


func unbind() -> void:
	if _tackle != null and is_instance_valid(_tackle):
		if _tackle.carrier_down.is_connected(_on_carrier_down):
			_tackle.carrier_down.disconnect(_on_carrier_down)
		if _tackle.forced_fumble.is_connected(_on_forced_fumble):
			_tackle.forced_fumble.disconnect(_on_forced_fumble)
		if _tackle.move_beat_tackle.is_connected(_on_move_beat_tackle):
			_tackle.move_beat_tackle.disconnect(_on_move_beat_tackle)
		if _tackle.wall_iframes_beat_tackle.is_connected(_on_wall_juke):
			_tackle.wall_iframes_beat_tackle.disconnect(_on_wall_juke)
	_tackle = null
	if _ball != null and is_instance_valid(_ball):
		if _ball.wall_caught.is_connected(_on_wall_caught):
			_ball.wall_caught.disconnect(_on_wall_caught)
		if _ball.intercepted.is_connected(_on_intercepted):
			_ball.intercepted.disconnect(_on_intercepted)
	_ball = null
	if _sacks != null and is_instance_valid(_sacks):
		if _sacks.sacked.is_connected(_on_sacked):
			_sacks.sacked.disconnect(_on_sacked)
	_sacks = null
	_unbind_rosters()


func active_count() -> int:
	return _active.size()


func clear() -> void:
	for entry in _active:
		var lbl: Label3D = entry["label"]
		if is_instance_valid(lbl):
			if lbl.get_parent() != null:
				lbl.get_parent().remove_child(lbl)
			lbl.free()
	_active.clear()


## Spawns a floating 3D callout above `world_pos`. Public so tests can drive it.
func spawn(text: String, world_pos: Vector3, color: Color) -> Label3D:
	if tuning == null or text.is_empty():
		return null
	while _active.size() >= tuning.max_active:
		_remove_at(0)
	var lbl := Label3D.new()
	lbl.text = text
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.shaded = false
	lbl.pixel_size = tuning.pixel_size
	lbl.font_size = tuning.font_size
	lbl.outline_size = tuning.outline_size
	lbl.modulate = color
	lbl.outline_modulate = tuning.outline_color
	lbl.top_level = true
	add_child(lbl)
	lbl.global_position = world_pos + Vector3.UP * tuning.height_offset_m
	lbl.scale = Vector3.ONE
	_active.append({"label": lbl, "age": 0.0, "base_color": color, "outline_color": tuning.outline_color})
	return lbl


func _process(delta: float) -> void:
	step(delta)


## Advances all active popups by delta seconds. Public for deterministic tests.
func step(delta: float) -> void:
	if delta <= 0.0 or tuning == null:
		return
	var i := _active.size() - 1
	while i >= 0:
		var entry := _active[i]
		var age: float = float(entry["age"]) + delta
		entry["age"] = age
		var lbl: Label3D = entry["label"]
		if not is_instance_valid(lbl) or age >= tuning.duration_s:
			_remove_at(i)
		else:
			lbl.global_position += Vector3.UP * (tuning.rise_speed_mps * delta)
			var s := scale_for_age(age, tuning)
			lbl.scale = Vector3(s, s, s)
			var a := alpha_for_age(age, tuning)
			var base: Color = entry["base_color"]
			var out: Color = entry["outline_color"]
			lbl.modulate = Color(base.r, base.g, base.b, base.a * a)
			lbl.outline_modulate = Color(out.r, out.g, out.b, out.a * a)
		i -= 1


static func scale_for_age(age: float, t: WorldPopupTuning) -> float:
	if t.duration_s <= 0.0 or t.pop_in_share <= 0.0:
		return 1.0
	var pop_s := t.duration_s * t.pop_in_share
	if age >= pop_s:
		return 1.0
	var u := clampf(age / pop_s, 0.0, 1.0)
	return lerpf(t.pop_peak_scale, 1.0, u * u)


static func alpha_for_age(age: float, t: WorldPopupTuning) -> float:
	if t.duration_s <= 0.0:
		return 0.0
	if t.fade_out_share <= 0.0:
		return 1.0
	var fade_start := t.duration_s * (1.0 - t.fade_out_share)
	if age <= fade_start:
		return 1.0
	var fade_len := t.duration_s - fade_start
	return clampf(1.0 - (age - fade_start) / fade_len, 0.0, 1.0) if fade_len > 0.0 else 0.0


func _remove_at(index: int) -> void:
	var lbl: Label3D = _active[index]["label"]
	_active.remove_at(index)
	if is_instance_valid(lbl):
		if lbl.get_parent() != null:
			lbl.get_parent().remove_child(lbl)
		lbl.free()


func _on_carrier_down(carrier: Node3D, outcome: int) -> void:
	if outcome == Tackle.Outcome.BIG_HIT and is_instance_valid(carrier):
		_route(&"HUD_POPUP_BIG_HIT", carrier.global_position, tuning.big_hit_color, &"hit", _other_team(carrier))


func _on_forced_fumble(carrier: Node3D, _tackler: Node3D, _velocity: Vector3) -> void:
	if is_instance_valid(carrier):
		_route(&"HUD_POPUP_FUMBLE", carrier.global_position, tuning.turnover_color, &"turnover", _other_team(carrier))


func _on_move_beat_tackle(carrier: Node3D, _tackler: Node3D, move: int) -> void:
	if not is_instance_valid(carrier):
		return
	var key := _move_key(move)
	if key != &"":
		_route(key, carrier.global_position, tuning.move_color, &"", MatchYeetMeter.team_of(carrier))


func _on_wall_juke(carrier: Node3D, _tackler: Node3D) -> void:
	if is_instance_valid(carrier):
		_route(&"HUD_POPUP_WALL_JUKE", carrier.global_position, tuning.highlight_color, &"", MatchYeetMeter.team_of(carrier))


func _on_wall_caught(catcher: BallCatcher) -> void:
	if is_instance_valid(catcher):
		_route(&"HUD_POPUP_WALL_CATCH", catcher.global_position, tuning.highlight_color, &"highlight", catcher.team)


func _on_intercepted(catcher: BallCatcher) -> void:
	if is_instance_valid(catcher):
		_route(&"HUD_POPUP_PICKED", catcher.global_position, tuning.turnover_color, &"turnover", catcher.team)


func _on_sacked(passer: Node3D, _tackler: Node3D, _loss_yd: float) -> void:
	if is_instance_valid(passer):
		_route(&"HUD_POPUP_SACK", passer.global_position, tuning.big_hit_color, &"hit", _other_team(passer))


func _on_hotspot_hit(carrier: Node3D) -> void:
	if is_instance_valid(carrier):
		_route(&"HUD_POPUP_HOTSPOT", carrier.global_position, tuning.highlight_color, &"", MatchYeetMeter.team_of(carrier))


## Sends a moment to the HUD's callouts when there are any, otherwise spawns the 3D
## popup. big is the kind of a big moment (&"hit", &"turnover", &"highlight": SACK!,
## PICKED!, WALL CATCH! and the like, each in its colour); &"" is a style move.
func _route(key: StringName, world_pos: Vector3, color: Color, big: StringName, team: int) -> void:
	if screen_callouts != null and is_instance_valid(screen_callouts):
		var t := screen_callouts.tuning
		var tier := StyleCallouts.Tier.STYLE
		var shown := t.style_color
		if big != &"":
			tier = StyleCallouts.Tier.BIG
			shown = t.big_hit_color if big == &"hit" else (t.turnover_color if big == &"turnover" else t.highlight_color)
		screen_callouts.show_callout(_t(key), world_pos, tier, shown, team)
		return
	spawn(_t(key), world_pos, color)


## The team against this player (the defense that hit or sacked him), or -1.
static func _other_team(node: Node3D) -> int:
	var team := MatchYeetMeter.team_of(node)
	return 1 - team if team >= 0 else -1


static func _move_key(move: int) -> StringName:
	match move:
		CarrierMoves.State.JUKE: return &"HUD_POPUP_JUKE"
		CarrierMoves.State.SPIN: return &"HUD_POPUP_SPIN"
		CarrierMoves.State.STIFF_ARM: return &"HUD_POPUP_STIFF_ARM"
		CarrierMoves.State.HURDLE: return &"HUD_POPUP_HURDLE"
		CarrierMoves.State.TRUCK: return &"HUD_POPUP_TRUCK"
	return &""


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
