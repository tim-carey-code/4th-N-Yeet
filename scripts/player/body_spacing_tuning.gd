# Tuning for BodySpacing (Haymaker, arcade feel): how close two player bodies may
# stand before they shove each other apart. Values live in
# data/players/body_spacing_tuning.tres. Every number there is a first GUESS for
# the game-designer to tune by feel. Script defaults are 0.0 on purpose, so a
# missing field shows up in validate().
class_name BodySpacingTuning
extends Resource

## Closest two opponents' body centres may get (metres). Two capsules of radius
## 0.35 touch at 0.7.
@export var opponent_gap_m: float = 0.0
## Closest two teammates' body centres may get (metres). Smaller than the
## opponent gap so a crowded line still fits.
@export var teammate_gap_m: float = 0.0
## Gap a block holds the blocker and his defender at (metres): pushed apart when
## closer, so a lockup never reads as two players inside each other.
@export var block_gap_m: float = 0.0
## Share of the overlap the ball carrier takes when he meets an opponent (0..1).
## Below 0.5 he barrels through and the defender is shoved aside more.
@export_range(0.0, 1.0) var carrier_push_share: float = 0.0
## Solver passes per physics frame. More passes settle a pile faster.
@export var iterations: int = 0
## Teammate pairs that include the ball holder are skipped when true, so
## handoffs, pitches and the snap exchange still meet hand to hand.
@export var skip_holder_teammates: bool = true


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if opponent_gap_m <= 0.0:
		errors.append("opponent_gap_m must be positive")
	if teammate_gap_m <= 0.0:
		errors.append("teammate_gap_m must be positive")
	if block_gap_m <= 0.0:
		errors.append("block_gap_m must be positive")
	if iterations < 1:
		errors.append("iterations must be at least 1")
	return errors
