# A knockable street prop (issue #557): a rigid body that sleeps until a player
# or the ball touches it, then wakes, plays a hit cue, gets shoved, settles and
# sleeps again.
#
# Props never block anyone (CEO decision). The prop's body sits on its own
# physics layer that players and the ball do not collide with, so it is only
# ever moved by the shove from the touch sensor, never by pushing back. Players
# are kinematic, so the sensor (an Area3D that sees the player and ball layers)
# is what notices a touch.
class_name StreetProp
extends RigidBody3D

## A touch woke the prop. `toucher` is the player or ball that did it.
signal knocked(prop: StreetProp, toucher: Node3D)
## The prop came to rest and went back to sleep.
signal settled(prop: StreetProp)

## Physics layer for props. Not named in project.godot (that file is one-PR-at-
## a-time); nothing but the props themselves and this file use it.
const LAYER_PROP := 7
## Layers this file reads, mirroring Field.LAYER_*. Not read from Field: ArenaData
## loads PropData, which loads the prop scene, so Field here would be a cycle.
const LAYER_GROUND := 1
const WALL_LAYERS: Array[int] = [2, 3, 4]
const LAYER_PLAYER := 5
const LAYER_BALL := 6
const DEFAULT_TUNING: PropTuning = preload("res://data/match/prop_tuning.tres")

@export var tuning: PropTuning = DEFAULT_TUNING

## How many times a touch has woken this prop.
var wake_count: int = 0
## Sound cue played when a touch wakes it (from PropData).
var hit_cue: StringName = &"wall_hit"
var _awake_cycle: bool = false
var _start_asleep: bool = true
var _sensor: Area3D


## Builds the prop from `data`: its scene, mass, friction, bounce and sleep flag.
## Returns null if the data or its scene is unusable.
static func create(data: PropData) -> StreetProp:
	if data == null or data.scene == null:
		return null
	var prop := data.scene.instantiate() as StreetProp
	if prop == null:
		push_error("StreetProp: scene root is not a StreetProp")
		return null
	prop.mass = data.mass
	var material := PhysicsMaterial.new()
	material.friction = data.friction
	material.bounce = data.bounce
	prop.physics_material_override = material
	prop.hit_cue = data.hit_cue
	prop.position = Vector3(data.position.x, 0.0, data.position.y)
	prop.rotation.y = deg_to_rad(data.yaw_deg)
	prop._start_asleep = data.sleeping
	return prop


func _ready() -> void:
	can_sleep = true
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER_PROP, true)
	# Rest on the ground and stay inside the walls, and nothing else.
	set_collision_mask_value(LAYER_GROUND, true)
	for layer: int in WALL_LAYERS:
		set_collision_mask_value(layer, true)
	_build_sensor()
	sleeping_state_changed.connect(_on_sleeping_state_changed)
	# Set after the body is in the world, or the first physics step wakes it.
	sleeping = _start_asleep
	if _start_asleep:
		# The first physics step wakes a body just placed on the ground and nudges
		# it a hair (under a millimeter) to resolve the contact. Put it back to
		# sleep once that is done, so it is still until touched.
		_resleep_after_first_step()


func _resleep_after_first_step() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if wake_count == 0 and is_inside_tree():
		sleeping = true


func _build_sensor() -> void:
	_sensor = Area3D.new()
	_sensor.name = "TouchSensor"
	_sensor.collision_layer = 0
	_sensor.collision_mask = 0
	_sensor.set_collision_mask_value(LAYER_PLAYER, true)
	_sensor.set_collision_mask_value(LAYER_BALL, true)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = tuning.sensor_radius_m
	shape.shape = sphere
	_sensor.add_child(shape)
	add_child(_sensor)
	_sensor.body_entered.connect(_on_sensor_body_entered)


func _on_sensor_body_entered(body: Node3D) -> void:
	touch(body)


## A player or ball touched the prop. Wakes it and shoves it away if it was
## settled and the touch was fast enough. Returns true if it woke the prop.
func touch(toucher: Node3D) -> bool:
	if _awake_cycle or toucher == null or toucher == self:
		return false
	var velocity := _velocity_of(toucher)
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < tuning.min_touch_speed_mps:
		return false
	_awake_cycle = true
	wake_count += 1
	sleeping = false
	var away := global_position - toucher.global_position
	away.y = 0.0
	var dir := away.normalized() if away.length() > 0.001 else Vector3(velocity.x, 0.0, velocity.z).normalized()
	var push := minf(speed * tuning.push_transfer, tuning.max_push_speed_mps)
	apply_central_impulse((dir * push + Vector3.UP * tuning.pop_speed_mps) * mass)
	_play_hit_cue()
	knocked.emit(self, toucher)
	return true


func _on_sleeping_state_changed() -> void:
	if sleeping and _awake_cycle:
		_awake_cycle = false
		settled.emit(self)


func _play_hit_cue() -> void:
	if hit_cue == &"" or not is_inside_tree():
		return
	var audio := get_node_or_null(^"/root/AudioService")
	if audio != null:
		audio.call(&"play_sfx", hit_cue)


static func _velocity_of(node: Node3D) -> Vector3:
	if node is CharacterBody3D:
		return (node as CharacterBody3D).velocity
	if node is RigidBody3D:
		return (node as RigidBody3D).linear_velocity
	return Vector3.ZERO
