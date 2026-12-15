# Demo for the tackle-feel upgrades (issues #470 hit tiers, #471 sounds, #472 hit cam): a
# carrier and a defender meet three times at different closing speeds, and the
# juice (hit-stop, shake) scales with each hit. The readout is a developer label,
# not player-facing UI. Run it with:
#   godot --path . res://scenes/match/hit_tier_demo.tscn
# Pass "-- --autopilot" to run the fixed three-hit script (used for the PR demo).
# The demo sets the contest odds so the outcomes are the ones named; everything
# else is the shipped MatchJuice, MatchSfx and Tackle. The sounds play for real
# (#471) and the readout names the cues.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")

## One hit each: label, carrier and tackler move commands (0 to 1), turbo, forced outcome.
const HITS := [
	{"label": "HEAD-ON BIG HIT", "carrier": 1.0, "tackler": 1.0, "turbo": true, "outcome": "big"},
	{"label": "RUNNING WRAP", "carrier": 1.0, "tackler": 1.0, "turbo": false, "outcome": "wrap"},
	{"label": "TAP WRAP", "carrier": 0.25, "tackler": 0.25, "turbo": false, "outcome": "wrap"},
	{"label": "STUMBLE", "carrier": 0.5, "tackler": 0.5, "turbo": false, "outcome": "stumble"},
	{"label": "MISSED TACKLE", "carrier": 0.5, "tackler": 0.5, "turbo": false, "outcome": "broken"},
]
const START_GAP_M := 12.0
const HIT_RANGE_M := 1.2
const RESET_AFTER_SEC := 1.6

@onready var _camera: MatchCamera = $Camera
@onready var _readout: Label = $Hud/Readout

var _tackle: Tackle
var _juice: MatchJuice
var _carrier: PlayerController
var _tackler: PlayerController
var _index := -1
var _since_reset := 0.0
var _done := false
var _real_now := 0.0
var _last_text := ""
var _frame_scale := 1.0
var _sfx: MatchSfx
var _tier_text := ""


## Plays every cue through the real AudioService and remembers the names, so the
## readout can show what MatchSfx chose.
class CueTap:
	extends RefCounted
	var heard: Array[String] = []

	func play_sfx(cue_id: StringName) -> bool:
		heard.append(String(cue_id))
		return AudioService.play_sfx(cue_id)

	func start_loop(cue_id: StringName) -> bool:
		return false

	func stop_loop(_cue_id: StringName) -> void:
		pass


var _tap := CueTap.new()


func _ready() -> void:
	_tackle = Tackle.new()
	_tackle.tuning = _tackle.tuning.duplicate()
	_tackle.tuning.wrap_fumble_chance = 0.0
	_tackle.tuning.big_hit_fumble_chance = 0.0
	_tackle.tuning.low_turbo_fumble_bonus = 0.0
	for key: String in ["broken_tackle_shift", "stumble_shift", "wrap_shift", "big_hit_shift"]:
		_tackle.tuning.set(key, 0.0)
	add_child(_tackle)
	_carrier = _make_player()
	_tackler = _make_player()
	var flash := ColorRect.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.visible = false
	$Hud.add_child(flash)
	var banner := BigPlayBanner.new()
	$Hud.add_child(banner)
	_juice = MatchJuice.new()
	_juice.camera = _camera
	# Every monster hit gets the hit cam here (the shipped limit is one every few plays).
	_juice.hit_tiers = (load("res://data/match/hit_tier_tuning.tres") as HitTierTuning).duplicate()
	_juice.hit_tiers.hit_cam_cooldown_plays = 0
	_juice.banner = banner
	_juice.flash = flash
	_juice.now_sec = func() -> float: return _real_now
	add_child(_juice)
	_juice.bind_tackle(_tackle)
	_sfx = MatchSfx.new()
	_sfx.audio = _tap
	add_child(_sfx)
	_sfx.bind_tackle(_tackle)
	_tackle.hit_landed.connect(_on_hit_landed)
	Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var mid := Node3D.new()
	add_child(mid)
	_camera.setup(null, _camera.arena, 1, mid)
	_camera.set_distance(MatchCamera.Distance.CLOSE)
	_camera.snap_to_target()
	_next_hit()


func _process(delta: float) -> void:
	# Real seconds: delta carries the time scale that was set when the frame began,
	# so undo that one (not the one the juice sets later in this frame).
	_real_now += delta / maxf(_frame_scale, 0.001)
	_frame_scale = Engine.time_scale
	_readout.text = "%s\ntime scale %.2f   field of view %.1f" % [_last_text, Engine.time_scale, _camera.fov]


func _physics_process(delta: float) -> void:
	_since_reset += delta
	var gap := _carrier.global_position.distance_to(_tackler.global_position)
	if not _done and gap <= HIT_RANGE_M:
		_done = true
		_since_reset = 0.0
		var hit: Dictionary = HITS[_index]
		var weights := {"wrap": 0, "big": 0, "stumble": 0, "broken": 0}
		weights[hit["outcome"]] = 1
		_tackle.tuning.wrap_base = weights["wrap"]
		_tackle.tuning.big_hit_base = weights["big"]
		_tackle.tuning.broken_tackle_base = weights["broken"]
		_tackle.tuning.stumble_base = weights["stumble"]
		_tap.heard.clear()
		_tackle.tuning.big_hit_attempt_big_hit_bonus = 0.0
		_tackle.tuning.big_hit_attempt_whiff_bonus = 0.0
		var c := TackleParticipant.create(100.0, _carrier.get_speed())
		var d := TackleParticipant.create(100.0, _tackler.get_speed(), 50.0, 50.0, 70.0, 70.0)
		_tackle.attempt_tackle(_carrier, c, _tackler, d,
				Tackle.Attempt.BIG_HIT if hit["outcome"] == "big" else Tackle.Attempt.WRAP)
		_last_text = "%s\n%ssound: %s" % [hit["label"], _tier_text,
				", ".join(_tap.heard) if not _tap.heard.is_empty() else "none"]
		_carrier.move_command = Vector3.ZERO
		_tackler.move_command = Vector3.ZERO
		_carrier.turbo_command = false
		_tackler.turbo_command = false
	elif _done and _since_reset > RESET_AFTER_SEC:
		Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
		_next_hit()


func _next_hit() -> void:
	_index = (_index + 1) % HITS.size()
	var hit: Dictionary = HITS[_index]
	_done = false
	_since_reset = 0.0
	_carrier.global_position = Vector3(0, 0.1, -START_GAP_M * 0.5)
	_tackler.global_position = Vector3(0, 0.1, START_GAP_M * 0.5)
	_carrier.velocity = Vector3.ZERO
	_tackler.velocity = Vector3.ZERO
	_carrier.move_command = Vector3(0, 0, float(hit["carrier"]))
	_tackler.move_command = Vector3(0, 0, -float(hit["tackler"]))
	_carrier.turbo_command = bool(hit["turbo"])
	_tackler.turbo_command = bool(hit["turbo"])
	_tier_text = ""
	_last_text = "%s" % hit["label"]


func _on_hit_landed(_c: Node3D, _t: Node3D, _outcome: int, tier: int, closing: float) -> void:
	var hit: Dictionary = HITS[_index]
	_tier_text = "closing %.1f m/s  tier %s  hit-stop %.2f s  shake %.2f m\n" % [closing,
			HitTier.Tier.keys()[tier], _juice.hit_tiers.hit_stop_sec[tier], _juice.hit_tiers.shake_m[tier]]


func _make_player() -> PlayerController:
	var p := PLAYER_SCENE.instantiate() as PlayerController
	p.human_controlled = false
	p.tackle = _tackle
	add_child(p)
	return p
