# One small particle burst a data event can ask for (issue #550): the turf dust a
# foot kicks up, the puff of a landing. Looks only: tune by eye in a live match.
# Rows live in the AnimEventTable (data/players/anim_event_table.tres).
class_name AnimParticle
extends Resource

## The name events use, e.g. &"turf_dust".
@export var id: StringName = &""
## Particles per burst.
@export_range(1, 64) var amount: int = 5
## Seconds each particle lives.
@export_range(0.05, 3.0) var lifetime_s: float = 0.4
## Size of one particle at birth, in meters.
@export_range(0.01, 1.0) var size_m: float = 0.12
## Speed the particles leave at, in m/s, spread over a cone around straight up.
@export_range(0.0, 10.0) var speed_mps: float = 1.0
## Cone half-angle of that spread, in degrees.
@export_range(0.0, 90.0) var spread_deg: float = 40.0
## Upward pull of the dust, in m/s^2 (negative settles it back down).
@export var gravity_mps2: float = -2.0
## Colour at birth; the alpha fades to nothing over the life.
@export var color: Color = Color(0.62, 0.56, 0.42, 0.55)
