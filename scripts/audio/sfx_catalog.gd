class_name SfxCatalog
extends Resource
## The list of sound effects AudioService can play (data/audio/sfx_catalog.tres).

@export var cues: Array[SfxCue] = []
## Most one-shot cues that can sound at once; a new one over this cuts the oldest.
@export_range(1, 32) var max_voices: int = 8


## The cue with this id, or null.
func find_cue(cue_id: StringName) -> SfxCue:
	for cue in cues:
		if cue != null and cue.id == cue_id:
			return cue
	return null


## Problems with the catalog (empty means fine): missing stream, duplicate id.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var seen := {}
	for cue in cues:
		if cue == null:
			problems.append("empty cue slot")
			continue
		if cue.id == &"":
			problems.append("cue without id")
		elif seen.has(cue.id):
			problems.append("duplicate cue %s" % cue.id)
		seen[cue.id] = true
		if cue.stream == null:
			problems.append("cue %s has no stream" % cue.id)
	return problems
