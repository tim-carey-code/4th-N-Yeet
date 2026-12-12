# One scripted input in a drill's timeline (issue #616): on this frame, body N
# gets this command. The runner (PR 3) sets the body's command field the same
# way the AI does, so no input map or project.godot change is needed.
class_name DrillCommand
extends Resource

## The command fields a drill may set. Names match PlayerController.
const COMMANDS: Array[StringName] = [
	&"move", &"turbo", &"juke", &"spin", &"stiff_arm", &"hurdle", &"dive",
	&"jump", &"truck",
]

## Physics frame (60 Hz) the command takes effect on. 0 is the first frame.
@export var frame: int = 0
@export var body: int = 0
@export var command: StringName = &"move"
## Stick direction for "move" as degrees about the up axis (0 is downfield);
## for button commands, 1.0 pressed and 0.0 released.
@export var value: float = 0.0
## "move" only: stick length 0..1. Ignored by button commands.
@export_range(0.0, 1.0) var strength: float = 1.0
## Button commands only: press on `frame`, release the next frame, and repeat
## every `repeat_every` frames until `repeat_until` (exclusive). 0 is a single
## command. Used to ask for a move again as soon as its cooldown ends.
@export var repeat_every: int = 0
@export var repeat_until: int = 0
## `frame` counts from the first frame the body is on a wall run, not from the
## drill start. The command waits until then.
@export var from_wall_run_start: bool = false
## The command fires once, on the first frame at or after `frame` that the
## body's centre is within this many metres of the +x wall (0 = off). Wall
## drills use it so the jump comes at the same spot on any arena width.
@export var when_wall_within_m: float = 0.0
