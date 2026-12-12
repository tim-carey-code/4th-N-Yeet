# One knockable street prop in an arena's data (issue #557). The arena lists
# these in ArenaData.props; Field builds each one as a StreetProp.
class_name PropData
extends Resource

## Spot, in meters from the field centre: x across the field, z along it. Kept
## off the play lanes, see ArenaData.prop_in_play_lane().
@export var position: Vector2 = Vector2.ZERO
## Turn about the vertical axis, in degrees.
@export_range(-180.0, 180.0) var yaw_deg: float = 0.0
## The prop's scene. Its root must be a StreetProp.
@export var scene: PackedScene
## Mass in kilograms. Heavier props move less when touched.
@export_range(0.1, 500.0) var mass: float = 2.0
## Surface friction against the ground and other props.
@export_range(0.0, 1.0) var friction: float = 0.6
## How springy it is when it lands or hits something.
@export_range(0.0, 1.0) var bounce: float = 0.2
## True: the prop starts asleep and never moves until touched.
@export var sleeping: bool = true
## Sound cue played when a touch wakes it. A plain placeholder until the hit
## event table (#550) lands. Empty is silent.
@export var hit_cue: StringName = &"wall_hit"


## Problems with this prop, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if scene == null:
		errors.append("prop has no scene")
	if mass <= 0.0:
		errors.append("prop mass must be positive")
	return errors
