# One head the game can swap in for the base player's own (#891). The mesh comes from
# tools/blender/fit_head.py: the base head's neck (surface named titan_atlas, drawn with
# the body's own material) plus the new head, skinned to the base skeleton, so every clip
# plays on it. Lists of these live in PlayerLookTuning.
class_name HeadFace
extends Resource

## Material name of the base neck surface in the fitted mesh.
const ATLAS_SURFACE := "titan_atlas"

## The fitted head (.glb with one skinned mesh named HeadMesh).
@export var scene: PackedScene
## White where the head's own texture is skin, baked by tools/art/bake_skin_mask.py.
@export var skin_mask: Texture2D
## Mean linear brightness of its skin texels, printed by the bake, so the skin tone keeps
## the painted shading.
@export var skin_reference: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if scene == null:
		errors.append("scene is missing")
	if skin_mask == null:
		errors.append("skin_mask is missing")
	if skin_reference <= 0.0:
		errors.append("skin_reference must be above 0")
	return errors
