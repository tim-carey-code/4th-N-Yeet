# Batch 9 tackling and pump-fake-bite clip selection (issue #754).
# Pure logic: PlayerVisual and TackleMotion query these helpers; nothing here
# alters tackle rules, AI decisions, or movement.
class_name TacklingClips
extends RefCounted

const TACKLE_LUNGE_WRAP := &"tackle_lunge_wrap"
const TACKLE_LUNGE_BIG_HIT := &"tackle_lunge_big_hit"
const TACKLE_WHIFF_STUMBLE := &"tackle_whiff_stumble"
const TACKLE_WRAP_BEHIND_DEFENDER := &"tackle_wrap_behind_defender"
const TACKLE_WRAP_BEHIND_CARRIER := &"tackle_wrap_behind_carrier"
const PUMP_FAKE_BITE := &"pump_fake_bite"

var bite_age_s := -1.0
var bite_duration_s := 0.0


## Lunge or whiff-recovery clip for a standing tackle attempt (`WRAP` or `BIG_HIT`),
## or &"" for dives (handled by `_dive_tackle_clip`) or idle phases.
static func lunge_clip_for(attempt: int, lunge_phase: int) -> StringName:
	if attempt != Tackle.Attempt.WRAP and attempt != Tackle.Attempt.BIG_HIT:
		return &""
	match lunge_phase:
		PlayerController.LungePhase.WINDUP, PlayerController.LungePhase.ACTIVE:
			return TACKLE_LUNGE_BIG_HIT if attempt == Tackle.Attempt.BIG_HIT else TACKLE_LUNGE_WRAP
		PlayerController.LungePhase.RECOVER:
			return TACKLE_WHIFF_STUMBLE
	return &""


## True when the tackler approaches from behind the carrier (flat facing dot below `behind_dot`).
static func is_wrap_from_behind(carrier_fwd: Vector3, carrier_pos: Vector3,
		tackler_pos: Vector3, behind_dot: float) -> bool:
	var fwd := Vector2(carrier_fwd.x, carrier_fwd.z)
	var to_tackler := Vector2(tackler_pos.x - carrier_pos.x, tackler_pos.z - carrier_pos.z)
	if fwd.length_squared() < 1e-6 or to_tackler.length_squared() < 1e-6:
		return false
	return fwd.normalized().dot(to_tackler.normalized()) < behind_dot


func start_pump_fake_bite(duration_s: float) -> void:
	if duration_s <= 0.0:
		return
	bite_duration_s = duration_s
	bite_age_s = 0.0


func step(delta: float) -> void:
	if bite_age_s < 0.0 or delta <= 0.0:
		return
	bite_age_s += delta
	if bite_age_s >= bite_duration_s:
		bite_age_s = -1.0


func active_bite_clip(has_clip: bool) -> StringName:
	return PUMP_FAKE_BITE if bite_age_s >= 0.0 and has_clip else &""


func reset() -> void:
	bite_age_s = -1.0
	bite_duration_s = 0.0
