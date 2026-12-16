# Developer tool (#250): listen to the hit sounds side by side. One row per cue, one button
# per candidate (Tim's pack file, then the layered builds A, B, C). A button swaps that
# candidate into the real sound catalog and plays the cue the way a match does, including
# the big-hit duck of the crowd bed and the music. Not player-facing. Run:
#   godot --path . res://scenes/audio/hit_audition.tscn
extends Control

const CUES := [
	{"cue": &"tackle_light", "tier": HitTier.Tier.LIGHT, "label": "LIGHT tackle"},
	{"cue": &"tackle", "tier": HitTier.Tier.SOLID, "label": "SOLID tackle"},
	{"cue": &"big_hit", "tier": HitTier.Tier.HEAVY, "label": "HEAVY big hit"},
	{"cue": &"big_hit_monster", "tier": HitTier.Tier.MONSTER, "label": "MONSTER haymaker"},
	{"cue": &"block_hit", "tier": -1, "label": "Block pop"},
]
const VARIANTS := ["pack", "a", "b", "c"]
const DIR := "res://assets/audio/sfx/hit_candidates/%s_%s.wav"

var _sfx := MatchSfx.new()


func _ready() -> void:
	AudioService.start_loop(&"crowd_bed")
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("separation", 14)
	add_child(box)
	var title := Label.new()
	title.text = "Hit sound audition: pack = the sound pack's file, A balanced, B crunchy, C boomy.\n" \
			+ "The crowd bed runs under it so you hear the big-hit duck too."
	box.add_child(title)
	for row in CUES:
		var line := HBoxContainer.new()
		var name_label := Label.new()
		name_label.text = row["label"]
		name_label.custom_minimum_size.x = 220
		line.add_child(name_label)
		for variant: String in VARIANTS:
			var button := Button.new()
			button.text = variant.to_upper()
			button.custom_minimum_size = Vector2(110, 48)
			button.pressed.connect(_play.bind(row["cue"], row["tier"], variant))
			line.add_child(button)
		box.add_child(line)
	var tier_hint := Label.new()
	tier_hint.text = "Duck depths come from data/audio/audio_tuning.tres (guesses)."
	box.add_child(tier_hint)
	_sfx.audio = AudioService
	add_child(_sfx)


func _play(cue_id: StringName, tier: int, variant: String) -> void:
	var cue := AudioService.get_sfx_catalog().find_cue(cue_id)
	var path := DIR % [cue_id, variant]
	if cue == null or not ResourceLoader.exists(path):
		return
	cue.stream = load(path)
	AudioService.play_sfx(cue_id)
	if tier == HitTier.Tier.MONSTER:
		AudioService.play_sfx(&"hit_thud")
	if tier >= 0:
		_sfx._duck_for_hit(tier)
