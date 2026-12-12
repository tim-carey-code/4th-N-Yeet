# One row of the animation event table (issue #550): when it fires, which sound cue
# plays and which particle burst shows. Data only (data/players/anim_event_table.tres).
class_name AnimEvent
extends Resource

## The clip it is keyed to (&"Jog", &"Sprint"), or a state trigger the visual fires
## itself: &"land" (airborne to grounded) or &"wall_touch" (a wall run or catch begins).
@export var clip: StringName = &""
## Where in the clip's loop it fires, 0 to 1. Ignored for state triggers.
@export_range(0.0, 1.0) var phase: float = 0.0
## The SfxCue id MatchSfx plays; empty for none.
@export var cue_id: StringName = &""
## The AnimParticle id to burst; empty for none.
@export var particle_id: StringName = &""
## Only fires at or above this ground speed, in m/s.
@export_range(0.0, 20.0) var min_speed_mps: float = 0.0
