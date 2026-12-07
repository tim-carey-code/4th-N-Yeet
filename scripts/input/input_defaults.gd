class_name InputDefaults
extends Resource
## Every gameplay input action and its default bindings, as data
## (docs/decisions/0009-game-data-as-tres.md, defaults from
## docs/gdd/05-core-gameplay-and-controls.md).
##
## actions: action name -> {
##   "keyboard": PackedStringArray of bindings (keyboard and mouse),
##   "controller": PackedStringArray of bindings (gamepad),
##   "deadzone": float, optional, 0.0 to 1.0 (Godot's InputMap default is 0.5),
## }
##
## A binding is text so it diffs cleanly and saves as JSON:
##   "key:W"                 physical key, named like the editor does
##   "mouse:1"               mouse button index
##   "joy_button:a"          gamepad button (see InputService.JOY_BUTTONS)
##   "joy_axis:left_x-"      gamepad axis and direction, "+" or "-"
## Several actions can share a binding (Space is jump, snap and switch
## defender): the match state decides which one applies.

@export var actions: Dictionary[StringName, Dictionary] = {}
