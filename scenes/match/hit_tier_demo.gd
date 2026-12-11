# Demo for the tackle-feel upgrades (issues #470 hit tiers, #472 hit cam): a
# carrier and a defender meet three times at different closing speeds, and the
# juice (hit-stop, shake) scales with each hit. The readout is a developer label,
# not player-facing UI. Run it with:
#   godot --path . res://scenes/match/hit_tier_demo.tscn
# Pass "-- --autopilot" to run the fixed three-hit script (used for the PR demo).
# The demo sets the contest odds so the outcomes are the ones named: wrap, wrap,
# big hit; everything else is the shipped MatchJuice and Tackle.
extends Node3D

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")

## One hit each: label, carrier and tackler move commands (0 to 1), turbo, forced outcome.
const HITS := [
	{"label": "TAP WRAP", "carrier": 0.25, "tackler": 0.25, "turbo": false, "big": false},
	{"label": "RUNNING WRAP", "carrier": 1.0, "tackler": 1.0, "turbo": false, "big": false},
	{"label": "HEAD-ON BIG HIT", "carrier": 1.0, "tackler": 1.0, "turbo": true, "big": true},
]
const START_GAP_M := 12.0
const HIT_RANGE_M := 1.2
const RESET_AFTER_SEC := 1.6
## Seconds the demo's own clock advances per physics frame at 60 Hz, so hit-stop
## lasts the same in a recording as live.
const REAL_STEP := 1.0 / 60.0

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
	var banner := BigPlayBanner.new()
	$Hud.add_child(banner)
	_juice = MatchJuice.new()
	_juice.camera = _camera
	_juice.banner = banner
	_juice.now_sec = func() -> float: return _real_now
	add_child(_juice)
	_juice.bind_tackle(_tackle)
	_tackle.hit_landed.connect(_on_hit_landed)
	Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	var mid := Node3D.new()
	add_child(mid)
	_camera.setup(null, _camera.arena, 1, mid)
	_camera.set_distance(MatchCamera.Distance.CLOSE)
	_camera.snap_to_target()
	_next_hit()


func _physics_process(delta: float) -> void:
	_real_now += REAL_STEP if delta > 0.0 else 0.0
	_since_reset += delta
	var gap := _carrier.global_position.distance_to(_tackler.global_position)
	if not _done and gap <= HIT_RANGE_M:
		_done = true
		_since_reset = 0.0
		var hit: Dictionary = HITS[_index]
		_tackle.tuning.wrap_base = 0.0 if hit["big"] else 1.0
		_tackle.tuning.big_hit_base = 1.0 if hit["big"] else 0.0
		_tackle.tuning.broken_tackle_base = 0.0
		_tackle.tuning.stumble_base = 0.0
		_tackle.tuning.big_hit_attempt_big_hit_bonus = 0.0
		_tackle.tuning.big_hit_attempt_whiff_bonus = 0.0
		var c := TackleParticipant.create(100.0, _carrier.get_speed())
		var d := TackleParticipant.create(100.0, _tackler.get_speed(), 50.0, 50.0, 70.0, 70.0)
		_tackle.attempt_tackle(_carrier, c, _tackler, d,
				Tackle.Attempt.BIG_HIT if hit["big"] else Tackle.Attempt.WRAP)
		_carrier.move_command = Vector3.ZERO
		_tackler.move_command = Vector3.ZERO
		_carrier.turbo_command = false
		_tackler.turbo_command = false
	elif _done and _since_reset > RESET_AFTER_SEC:
		Events.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
		_next_hit()
	_readout.text = _last_text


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
	_last_text = "%s" % hit["label"]


func _on_hit_landed(_c: Node3D, _t: Node3D, _outcome: int, tier: int, closing: float) -> void:
	var hit: Dictionary = HITS[_index]
	_last_text = "%s\nclosing %.1f m/s  tier %s  hit-stop %.2f s  shake %.2f m" % [hit["label"],
			closing, HitTier.Tier.keys()[tier], _juice.hit_tiers.hit_stop_sec[tier],
			_juice.hit_tiers.shake_m[tier]]


func _make_player() -> PlayerController:
	var p := PLAYER_SCENE.instantiate() as PlayerController
	p.human_controlled = false
	p.tackle = _tackle
	add_child(p)
	return p
