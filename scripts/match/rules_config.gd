# Core rule numbers from docs/gdd/03-rules-of-the-game.md.
# Clocks and conversions get their own fields when their issues land.
class_name RulesConfig
extends Resource

## Downs to reach the next first-down line.
@export var downs_per_series: int = 0
## Every drive starts this many yards from the receiving team's own goal line.
@export var drive_start_yd: float = 0.0
## Points for a touchdown.
@export var touchdown_points: int = 0
## Points for a safety, scored by the defense.
@export var safety_points: int = 0
## After a safety, the scoring team starts at this many yards from its own goal line.
@export var safety_restart_yd: float = 0.0
