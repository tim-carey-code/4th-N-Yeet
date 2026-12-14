# Gameplay marker row in AnimEventTable (issue #629): marks when momentum carry
# ends, contact lands, untouchable i-frames apply, recovery runs, or a move can be
# cancelled, keyed to normalized clip phase [0, 1].
class_name AnimMarker
extends Resource

enum Kind { MOMENTUM_END, CONTACT, UNTOUCHABLE, RECOVERY, CANCEL }

## Clip name this marker belongs to (e.g. &"juke_left", &"spin_move", &"catch_hands").
@export var clip: StringName = &""
## Gameplay marker category.
@export var kind: Kind = Kind.MOMENTUM_END
## Start phase in [0, 1]. For point markers, this is the trigger phase.
@export_range(0.0, 1.0) var phase: float = 0.0
## Optional end phase in [0, 1]. When end_phase > phase, defines a half-open window
## [phase, end_phase). When 0.0 or == phase, this marker is a point marker at `phase`.
@export_range(0.0, 1.0) var end_phase: float = 0.0


## True when this marker defines a half-open active window [phase, end_phase).
func is_window() -> bool:
	return end_phase > phase


## True when `t` falls inside this marker's half-open window [phase, end_phase).
func is_active_at(t: float) -> bool:
	return is_window() and t >= phase and t < end_phase


## Stable lowercase StringName for a marker kind.
static func kind_name(k: Kind) -> StringName:
	match k:
		Kind.MOMENTUM_END:
			return &"momentum_end"
		Kind.CONTACT:
			return &"contact"
		Kind.UNTOUCHABLE:
			return &"untouchable"
		Kind.RECOVERY:
			return &"recovery"
		Kind.CANCEL:
			return &"cancel"
	return &""
