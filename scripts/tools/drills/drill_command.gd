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
