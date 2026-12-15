# The live 3D backdrop behind the main menu and Exhibition setup (issue #795):
# the real field and arena at dusk, the two picked teams' players squared up at
# midfield in their kits, and a slow camera swing around them. Everything comes
# from data (the arena, the kits, data/ui/front_end_tuning.tres); nothing here
# is gameplay. It only owns a camera and an environment while it is in the tree.
class_name MenuBackdrop
extends Node3D

const DEFAULT_TUNING := preload("res://data/ui/front_end_tuning.tres")
const DEFAULT_ARENA := preload("res://data/arenas/capsule_7v7.tres")
const PLAYER_SCENE := preload("res://assets/characters/base_player.glb")
## Gear the backdrop players wear (no helmets, decision 0020).
const GEAR_PIECES: Array = ["Gear_Jersey", "Gear_Cleats"]
const SKY_SHADER := preload("res://assets/arenas/dusk_sky.gdshader")

@export var tuning: FrontEndTuning = DEFAULT_TUNING
@export var arena: ArenaData = DEFAULT_ARENA
## False stops the camera swing (screenshots, tests).
@export var animate := true

var field: Field
var camera: Camera3D
## Home player first, then the visitor.
var players: Array[Node3D] = []
var _time := 0.0


func _ready() -> void:
	_build_environment()
	field = Field.new()
	field.name = &"Field"
	field.arena = arena
	add_child(field)
	for side in 2:
		var player := PLAYER_SCENE.instantiate() as Node3D
		player.name = &"HomePlayer" if side == 0 else &"VisitorPlayer"
		add_child(player)
		players.append(player)
		var anim := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim != null and anim.has_animation(tuning.idle_clip):
			anim.get_animation(tuning.idle_clip).loop_mode = Animation.LOOP_LINEAR
			anim.play(tuning.idle_clip)
			# Out of step, so the two don't breathe in sync.
			anim.seek(anim.current_animation_length * 0.37 * side, true)
	_place_players()
	camera = Camera3D.new()
	camera.name = &"Camera"
	camera.fov = tuning.camera_fov_deg
	add_child(camera)
	camera.make_current()
	_place_camera()


func _process(delta: float) -> void:
	if animate:
		_time += delta
		_place_camera()


## Dresses the two players in these kits (home first): body colours, jersey
## and cleats, no helmet (decision 0020).
func set_kits(home: UniformColors, visitor: UniformColors) -> void:
	var kits := [home, visitor]
	for side in players.size():
		if kits[side] == null:
			continue
		var p := players[side]
		JerseyMaterial.apply(p, kits[side])
		for piece: String in GEAR_PIECES:
			var old := p.find_child(piece, true, false)
			if old != null:
				old.get_parent().remove_child(old)
				old.free()
		Gear.equip(p, kits[side], GEAR_PIECES)


## Camera position at `t` seconds into the swing.
func camera_position_at(t: float) -> Vector3:
	var swing := sin(TAU * t / maxf(tuning.camera_swing_period_s, 0.1))
	var angle := deg_to_rad(tuning.camera_base_angle_deg + tuning.camera_swing_deg * swing)
	var breathe := sin(TAU * t / maxf(tuning.camera_breathe_period_s, 0.1)) * tuning.camera_breathe_m
	var r := tuning.camera_radius_m + breathe
	return Vector3(cos(angle) * r, tuning.camera_height_m, sin(angle) * r)


func _place_camera() -> void:
	if camera == null:
		return
	camera.position = camera_position_at(_time)
	camera.look_at(Vector3(0.0, tuning.camera_look_height_m, 0.0))


## Home stands on its own side of midfield (-Z) facing downfield, the visitor
## faces back; each turns a little toward the camera side (+X).
func _place_players() -> void:
	var half := tuning.players_spread_m * 0.5
	for side in players.size():
		var p := players[side]
		var dir := 1.0 if side == 0 else -1.0
		p.position = Vector3(0.0, 0.0, -half * dir)
		# The model faces +Z at rotation 0.
		var face := 0.0 if side == 0 else PI
		p.rotation.y = face + deg_to_rad(tuning.players_turn_deg) * dir


func _build_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.55, 0.68)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.4, 0.17, 0.32)
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	var world := WorldEnvironment.new()
	world.name = &"WorldEnvironment"
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.name = &"Sun"
	sun.transform = Transform3D(Basis(Vector3(0.866, 0.0, -0.5), Vector3(-0.354, 0.707, -0.612), Vector3(0.354, 0.707, 0.612)), Vector3(0.0, 20.0, 0.0))
	sun.light_color = Color(1.0, 0.86, 0.72)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
