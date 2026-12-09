# Calls a callable every physics step after every body has moved (issue #235):
# a high process_physics_priority runs after the default 0 of the player
# bodies, so the Match can clamp positions before the frame is drawn.
class_name LatePhysicsHook
extends Node

var callback: Callable


func _init() -> void:
	process_physics_priority = 100


func _physics_process(_delta: float) -> void:
	if callback.is_valid():
		callback.call()
