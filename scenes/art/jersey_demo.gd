# Demo for issue #127: two teams wear the same model and texture, tinted by the
# jersey colour-mask shader. Run it with:
#   godot --path . res://scenes/art/jersey_demo.tscn
# Space (or ui_accept) swaps between home and away kits. Pass "-- --autopilot"
# to swap on a timer for recording. The "near" camera is a close-up; "far" is
# the 12 m by 14 m match view, to check the teams read at match distance.
extends Node3D

const PLAYER_SCENE := preload("res://assets/characters/base_player.glb")
const KITS := [
	["res://data/teams/uniform_wreckers_home.tres", "res://data/teams/uniform_bandits_home.tres"],
	["res://data/teams/uniform_wreckers_away.tres", "res://data/teams/uniform_bandits_away.tres"],
]
const KIT_NAMES := ["HOME kits", "AWAY kits"]
## Both players stand this far from the middle, in meters.
const SPREAD_M := 0.9
const FAR_CAMERA := Vector3(0.0, 9.0, 12.0)
const NEAR_CAMERA := Vector3(0.0, 1.5, 3.2)
const AUTOPILOT_SWAP_S := 2.5

var kit_index := 0
var players: Array[Node3D] = []
var _autopilot := false
var _timer := 0.0
var _far := false

@onready var _camera: Camera3D = $Camera
@onready var _readout: Label = $Hud/Readout


func _ready() -> void:
	_autopilot = "--autopilot" in OS.get_cmdline_user_args()
	_far = "--far" in OS.get_cmdline_user_args()
	for side in 2:
		var player: Node3D = PLAYER_SCENE.instantiate()
		player.position = Vector3(-SPREAD_M if side == 0 else SPREAD_M, 0.0, 0.0)
		player.rotation.y = deg_to_rad(20.0 if side == 0 else -20.0)
		add_child(player)
		players.append(player)
		var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim != null and anim.has_animation("Idle_A"):
			anim.get_animation("Idle_A").loop_mode = Animation.LOOP_LINEAR
			anim.play("Idle_A")
	_apply_kits()
	_place_camera()


func _apply_kits() -> void:
	for side in 2:
		var colors := load(KITS[kit_index][side]) as UniformColors
		JerseyMaterial.apply(players[side], colors)
	_readout.text = "%s  (Space: swap kits)" % KIT_NAMES[kit_index]


func _place_camera() -> void:
	_camera.position = FAR_CAMERA if _far else NEAR_CAMERA
	_camera.look_at(Vector3(0.0, 0.9, 0.0))


func swap_kits() -> void:
	kit_index = (kit_index + 1) % KITS.size()
	_apply_kits()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		swap_kits()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_F:
		_far = not _far
		_place_camera()


func _process(delta: float) -> void:
	if _autopilot:
		_timer += delta
		if _timer >= AUTOPILOT_SWAP_S:
			_timer = 0.0
			swap_kits()
