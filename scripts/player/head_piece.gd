# One hair style or headwear piece worn on the Head bone (#891). The mesh comes from
# tools/blender/fit_head_piece.py, already fitted to the base player's head in its rest
# pose, so it needs no skin weights. Lists of these live in PlayerLookTuning.
class_name HeadPiece
extends Resource

enum Tint { NONE, HAIR, TEAM_PRIMARY, TEAM_SECONDARY, TEAM_TRIM }

## The fitted piece (.glb with one mesh).
@export var scene: PackedScene
## What colour it takes: the player's hair colour, a team colour, or as painted.
@export var tint: Tint = Tint.NONE
## Mean linear brightness of the texels the mesh uses, printed by fit_head_piece.py, so the
## tint keeps the painted shading.
@export var detail_reference: float = 0.0
## Turned half a turn about the vertical (a cap worn backwards).
@export var backwards: bool = false
## Hair stays on under it (a headband). Otherwise only the short base hair shows.
@export var shows_hair: bool = false
## The short base hair under it takes the skin tone (shaved sides under a mohawk).
@export var bare_scalp: bool = false


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if scene == null:
		errors.append("scene is missing")
	if tint != Tint.NONE and detail_reference <= 0.0:
		errors.append("a tinted piece needs detail_reference above 0")
	return errors
