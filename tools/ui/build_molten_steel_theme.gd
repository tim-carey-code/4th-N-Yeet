# Rebuilds assets/ui/theme/molten_steel_theme.tres from data/ui/molten_steel_tokens.tres
# (issue #794). Run after changing a token or the builder:
#   godot --headless --path . -s res://tools/ui/build_molten_steel_theme.gd
# Writes the token file with its defaults first if it does not exist yet.
extends SceneTree

const TOKENS_PATH := "res://data/ui/molten_steel_tokens.tres"
const THEME_PATH := "res://assets/ui/theme/molten_steel_theme.tres"


func _init() -> void:
	var tokens: MoltenSteelTokens
	if ResourceLoader.exists(TOKENS_PATH):
		tokens = load(TOKENS_PATH) as MoltenSteelTokens
	else:
		tokens = MoltenSteelTokens.new()
		var err_t := ResourceSaver.save(tokens, TOKENS_PATH)
		if err_t != OK:
			push_error("Could not write %s (%d)" % [TOKENS_PATH, err_t])
			quit(1)
			return
	var theme := MoltenSteelThemeBuilder.build(tokens)
	var err := ResourceSaver.save(theme, THEME_PATH)
	if err != OK:
		push_error("Could not write %s (%d)" % [THEME_PATH, err])
		quit(1)
		return
	print("Wrote ", THEME_PATH)
	quit(0)
