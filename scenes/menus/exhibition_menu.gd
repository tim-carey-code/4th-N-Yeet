# The Exhibition setup screen (issue #163, docs/gdd/17 Phase 2), rebuilt on
# Molten Steel for Haymaker (#795). The two teams face off at the top on team
# plates with the tale of the tape between them; under them a short list of
# big rows (home team, visitor team, which side you play, difficulty), then
# KICK OFF, which has focus when the screen opens, so a default game is one
# press away. Kits, game length, first-to, quarter length and the mercy rule
# sit behind MORE OPTIONS (Y). X randomizes the matchup, B goes back.
# Controller and keyboard first: up and down walk the rows and wrap, left and
# right (or accept) change a value. Teams come from the MatchSetup data, every
# word from translations/hud.csv, sizes from data/ui/front_end_tuning.tres. The
# choices live in ExhibitionSetup.
class_name ExhibitionMenu
extends Control

## The player confirmed: the config holds "setup" (MatchSetup), "human_team"
## (0, 1 or -1 to watch) and "difficulty".
signal confirmed(config: Dictionary)
## The player backed out.
signal back_requested

const DEFAULT_FRONT_END := preload("res://data/ui/front_end_tuning.tres")
const DEFAULT_MATCH := preload("res://data/match/capsule_match.tres")
const DEFAULT_LEAGUE := preload("res://data/franchise/league.tres")
const DEFAULT_FRANCHISE_TUNING := preload("res://data/franchise/franchise_tuning.tres")
const DEFAULT_WEIGHTS := preload("res://data/players/overall_weights.tres")
## Preview bars run from the lowest to the highest rating.
const BAR_MIN := float(PlayerData.RATING_MIN)
const BAR_MAX := float(PlayerData.RATING_MAX)
const KIT_KEYS: Array[StringName] = [&"HUD_MENU_EXH_KIT_AUTO", &"HUD_MENU_EXH_KIT_HOME", &"HUD_MENU_EXH_KIT_AWAY"]
const STAT_KEYS := {
	&"overall": &"HUD_MENU_EXH_STAT_OVERALL", &"offense": &"HUD_MENU_EXH_STAT_OFFENSE",
	&"defense": &"HUD_MENU_EXH_STAT_DEFENSE", &"speed": &"HUD_MENU_EXH_STAT_SPEED",
}
## Team, side and setting rows, top to bottom. `setting` rows edit GameSettings.
## `more` rows only show after MORE OPTIONS.
const ROWS: Array[Dictionary] = [
	{"key": &"home", "title": &"HUD_MENU_EXH_HOME"},
	{"key": &"visitor", "title": &"HUD_MENU_EXH_VISITOR"},
	{"key": &"side", "title": &"HUD_MENU_EXH_SIDE"},
	{"key": &"difficulty", "title": &"HUD_OPT_DIFFICULTY", "setting": true},
	{"key": &"home_kit", "title": &"HUD_MENU_EXH_HOME_KIT", "more": true},
	{"key": &"visitor_kit", "title": &"HUD_MENU_EXH_VISITOR_KIT", "more": true},
	{"key": &"game_length", "title": &"HUD_OPT_GAME_LENGTH", "setting": true, "more": true},
	{"key": &"first_to_points", "title": &"HUD_OPT_FIRST_TO", "setting": true, "more": true},
	{"key": &"quarter_minutes", "title": &"HUD_OPT_QUARTER_LENGTH", "setting": true, "more": true},
	{"key": &"mercy_rule", "title": &"HUD_OPT_MERCY_RULE", "setting": true, "more": true},
]
const SIDE_KEYS: Array[StringName] = [&"HUD_MENU_EXH_SIDE_HOME", &"HUD_MENU_EXH_SIDE_VISITOR", &"HUD_MENU_EXH_SIDE_CPU"]

@export var front_end: FrontEndTuning = DEFAULT_FRONT_END
@export var match_setup: MatchSetup = DEFAULT_MATCH
## Where the rating preview and the match get each team's players: the Franchise
## league's hand-made rosters, generated ones for the other teams.
@export var league: FranchiseLeague = DEFAULT_LEAGUE
@export var franchise_tuning: FranchiseTuning = DEFAULT_FRANCHISE_TUNING
@export var overall_weights: OverallWeights = DEFAULT_WEIGHTS
## Random numbers for the Randomize button. Tests set a seed.
var rng := RandomNumberGenerator.new()
## Seed for the generated rosters (guess: any fixed number keeps them stable).
@export var roster_seed: int = 1
## The settings store. Null means the GameSettings autoload; tests pass their own.
## Set it before the menu enters the tree.
var settings: Node = null
var model: ExhibitionSetup
## MORE OPTIONS is open: the extra rows show and the face-off band hides.
var expanded := false
var last_matchup_preview: Dictionary = {}

var _shade: ColorRect
var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _face_off: HBoxContainer
var _plates: Array[TeamPlate] = []
var _rows_box: VBoxContainer
var _more_btn: Button
var _start_btn: Button
var _prompt_bar: PanelContainer
var _prompts: PromptBar
var _randomize_btn: Button
var _more_prompt_btn: Button
var _back_btn: Button
var _rows: Dictionary = {}  # key -> OptionRow
var _preview: VBoxContainer
var _vs_label: Label
var _preview_stats: Dictionary = {}  # stat key -> {"name", "values", "bars"}
var _preview_edge_label: Label
var _preview_stars: Array[Label] = []
var _roster_cache: Dictionary = {}  # team name -> TeamRoster


func _ready() -> void:
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	model = new_setup()
	model.load_picks()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	var bus := get_node_or_null(^"/root/Events")
	if bus != null and bus.has_signal(&"input_device_changed"):
		bus.input_device_changed.connect(func(_t: StringName, _id: int) -> void: _refresh_prompts())
	_on_viewport_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		refresh()


## Handle the Y keyboard shortcut (Tab) before Viewport GUI focus consumes it as ui_focus_next (#854).
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and MenuPrompts.is_shortcut(event, &"y", front_end):
		toggle_more_options()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		_back()
	elif MenuPrompts.is_shortcut(event, &"x", front_end):
		UiSfx.play(&"ui_confirm")
		randomize_matchup()
	elif MenuPrompts.is_shortcut(event, &"y", front_end):
		toggle_more_options()
	else:
		return
	get_viewport().set_input_as_handled()


## Shows the screen with KICK OFF focused and the extra rows folded away,
## starting from the last picks (#795).
func open() -> void:
	visible = true
	expanded = false
	model.load_picks()
	refresh()
	_on_viewport_resized()
	_focus_first()
	UiFx.slam_in(_panel)


func get_row(key: StringName) -> OptionRow:
	return _rows.get(key)


func get_randomize_button() -> Button:
	return _randomize_btn


func get_more_button() -> Button:
	return _more_btn


func get_preview_edge_label() -> Label:
	return _preview_edge_label


func get_preview_star_labels() -> Array[Label]:
	return _preview_stars


## The face-off plates, home first.
func get_team_plates() -> Array[TeamPlate]:
	return _plates


## The tale-of-the-tape line for a stat key: {"name", "values", "bars"}.
func get_preview_stat(key: StringName) -> Dictionary:
	return _preview_stats.get(key, {})


func get_start_button() -> Button:
	return _start_btn


func get_back_button() -> Button:
	return _back_btn


func get_panel() -> PanelContainer:
	return _panel


func get_prompt_bar() -> Control:
	return _prompt_bar


func get_prompt_text() -> String:
	var texts := Array(_prompts.get_texts())
	for btn: Button in [_randomize_btn, _more_prompt_btn, _back_btn]:
		texts.append_array(Array((btn.get_child(0) as PromptBar).get_texts()))
	return "  ".join(texts)


## Randomize (#351): a new random matchup (teams, kits, side) in one press. The
## focus stays where it is; rows and the preview refresh.
func randomize_matchup() -> void:
	model.randomize_matchup(rng)
	model.save_picks()
	refresh()


## MORE OPTIONS (Y): shows or hides the kit and game-length rows. Focus stays
## on the MORE OPTIONS button when it had it, otherwise on KICK OFF.
func toggle_more_options() -> void:
	expanded = not expanded
	UiSfx.play(&"ui_focus")
	var had_more_focus := _more_btn.has_focus()
	refresh()
	_on_viewport_resized()
	if had_more_focus:
		_more_btn.grab_focus()
	elif not _focus_is_inside(_rows_box):
		_start_btn.grab_focus()


## The rows showing, then MORE OPTIONS and KICK OFF, top to bottom (the focus ring).
func get_focusables() -> Array[Control]:
	var out: Array[Control] = []
	for row_def: Dictionary in ROWS:
		var row: OptionRow = _rows[row_def["key"]]
		if row.visible:
			out.append(row)
	out.append(_more_btn)
	out.append(_start_btn)
	return out


## Steps a row one choice up or down. wrap goes round the ends (accept).
func step(key: StringName, direction: int, wrap: bool) -> void:
	match key:
		&"home":
			model.step_team(true, direction)
		&"visitor":
			model.step_team(false, direction)
		&"home_kit":
			model.step_kit(true, direction)
		&"visitor_kit":
			model.step_kit(false, direction)
		&"side":
			model.step_side(direction)
		_:
			model.step_setting(key, direction, wrap)
	model.save_picks()
	refresh()


## Confirms the choices (KICK OFF).
func confirm() -> void:
	confirmed.emit(model.launch_config())


## PLAY NOW: the last picks (or the default matchup) and the player's gameplay settings.
func quick_play_config() -> Dictionary:
	var setup := new_setup()
	setup.load_picks()
	return setup.launch_config()


## A fresh default matchup with this screen's rosters and settings (the main
## menu's PLAY NOW uses one).
func new_setup() -> ExhibitionSetup:
	var defaults := ExhibitionSetup.new(match_setup, settings)
	defaults.roster_provider = _roster_for
	defaults.weights = overall_weights
	return defaults


func refresh() -> void:
	if _panel == null:
		return
	_title_label.text = _t(&"HUD_MENU_EXH_TITLE")
	_more_btn.text = _t(&"HUD_MENU_EXH_FEWER" if expanded else &"HUD_MENU_EXH_MORE")
	_start_btn.text = _t(&"HUD_MENU_EXH_START")
	for row_def: Dictionary in ROWS:
		var key: StringName = row_def["key"]
		var row: OptionRow = _rows[key]
		var is_setting: bool = row_def.get("setting", false)
		var applies := not is_setting or (model.get_setting(key) != null and model.setting_applies(key))
		row.visible = applies and (expanded or not row_def.get("more", false))
		if applies:
			row.set_texts(_t(row_def["title"]), _value_text(key))
	_face_off.visible = not expanded
	_refresh_preview()
	_refresh_prompts()
	_wire_focus()


## Scales fonts, rows and plates for a viewport size (1280x800 = 1:1). Rows
## shrink when MORE OPTIONS is open so every row still fits the screen.
func apply_sizes(screen_height: float, screen_width: float = -1.0) -> void:
	if _panel == null or front_end == null:
		return
	var fe := front_end
	var w := screen_width if screen_width > 0.0 else (get_viewport_rect().size.x if is_inside_tree() else screen_height * 1.6)
	var k := FrontEndTuning.scale_for(Vector2(w, screen_height))
	var gap := roundi(fe.list_gap_px * 0.7 * k)
	var pad := MoltenSteel.TOKENS.panel_padding_px * k
	_title_label.add_theme_font_size_override(&"font_size", fe.font(fe.exh_title_font_px, k))
	_vbox.add_theme_constant_override(&"separation", roundi(gap * 1.5))
	_rows_box.add_theme_constant_override(&"separation", gap)
	var bar_k := MenuPrompts.prompt_bar_scale(k)
	_prompts.apply_size(bar_k)
	for btn: Button in [_randomize_btn, _more_prompt_btn, _back_btn]:
		var chip := btn.get_child(0) as PromptBar
		chip.apply_size(bar_k)
		btn.custom_minimum_size = chip.get_combined_minimum_size()
	var prompt_h := _prompt_bar.get_combined_minimum_size().y

	# Face-off band.
	var plate_size := fe.exh_plate_size_px * k
	for plate: TeamPlate in _plates:
		plate.apply_sizes(plate_size, fe.exh_plate_logo_px * k, fe.font(fe.plate_name_font_px, k),
				fe.font(fe.plate_info_font_px, k), fe.min_font_px)
	_face_off.add_theme_constant_override(&"separation", roundi(fe.list_gap_px * 2.0 * k))
	_apply_preview_sizes(k)
	var band_h := maxf(plate_size.y, _preview.get_combined_minimum_size().y) if _face_off.visible else 0.0

	# Rows: as big as the tuning says, smaller if they would not fit.
	var rows: Array[Button] = []
	var visible_rows := 0
	for row: OptionRow in _rows.values():
		rows.append(row)
		if row.visible:
			visible_rows += 1
	rows.append(_more_btn)
	visible_rows += 1
	var title_h := _title_label.get_combined_minimum_size().y
	var avail := screen_height * 0.97 - prompt_h - title_h - band_h - pad.y * 2.0 - gap * 3.0 * 1.5 \
			- fe.exh_kickoff_size_px.y * k - visible_rows * gap
	var row_px := fe.font(fe.exh_row_font_px, k)
	var row_h := minf(fe.exh_row_size_px.y * k, maxf(row_px * 1.35, avail / float(maxi(visible_rows, 1))))
	if row_h < fe.exh_row_size_px.y * k:
		row_px = fe.font(roundi(row_h / 1.6 / maxf(k, 0.01)), k)
	for btn: Button in rows:
		btn.custom_minimum_size = Vector2(fe.exh_row_size_px.x * k, row_h)
		btn.add_theme_font_size_override(&"font_size", row_px)
	_start_btn.custom_minimum_size = fe.exh_kickoff_size_px * k
	_start_btn.add_theme_font_size_override(&"font_size", fe.font(fe.exh_kickoff_font_px, k))

	var box := _panel.get_theme_stylebox(&"panel") as SteelPlateStyle
	if box != null:
		MoltenSteel.set_padding(box, pad.x, pad.y)
	_panel.reset_size()


func _on_viewport_resized() -> void:
	var vp := get_viewport_rect().size
	apply_sizes(vp.y, vp.x)


func _value_text(key: StringName) -> String:
	match key:
		&"home":
			return model.home_team().team_name
		&"visitor":
			return model.visitor_team().team_name
		&"home_kit":
			return _t(KIT_KEYS[model.home_kit_choice])
		&"visitor_kit":
			return _t(KIT_KEYS[model.visitor_kit_choice])
		&"side":
			return _t(SIDE_KEYS[model.side])
	var value: Variant = model.get_setting(key)
	if typeof(value) == TYPE_BOOL:
		return _t(&"HUD_OPT_ON" if value else &"HUD_OPT_OFF")
	if key == &"quarter_minutes":
		return _t(&"HUD_OPT_MINUTES_FMT").format({"minutes": value})
	if typeof(value) == TYPE_STRING_NAME or typeof(value) == TYPE_STRING:
		return _t(StringName("HUD_OPT_VALUE_%s" % String(value).to_upper()))
	return str(value)


func _focus_first() -> void:
	_start_btn.grab_focus()


func _focus_is_inside(node: Node) -> bool:
	var owner_ctrl := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return owner_ctrl != null and node.is_ancestor_of(owner_ctrl)


## Up and down walk the showing rows and wrap round; left and right belong to
## the rows' own stepping.
func _wire_focus() -> void:
	var list := get_focusables()
	FocusWrap.wrap_vertical(list)
	for c: Control in list:
		c.set_focus_neighbor(SIDE_LEFT, c.get_path_to(c))
		c.set_focus_neighbor(SIDE_RIGHT, c.get_path_to(c))


func _build() -> void:
	_shade = ColorRect.new()
	_shade.name = &"Shade"
	_shade.color = Color(MoltenSteel.TOKENS.soot, front_end.overlay_shade_alpha)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_shade)

	# The panel centred above the prompt bar; containers keep it there.
	var screen := VBoxContainer.new()
	screen.name = &"Screen"
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_theme_constant_override(&"separation", 0)
	add_child(screen)
	var center := CenterContainer.new()
	center.name = &"Center"
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	screen.add_child(center)
	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	_panel.add_theme_stylebox_override(&"panel", MoltenSteel.panel_style())
	center.add_child(_panel)
	_vbox = VBoxContainer.new()
	_vbox.name = &"Layout"
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel.add_child(_vbox)

	_title_label = Label.new()
	_title_label.name = &"Title"
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.theme_type_variation = MoltenSteel.HEADLINE
	_vbox.add_child(_title_label)

	_face_off = HBoxContainer.new()
	_face_off.name = &"FaceOff"
	_face_off.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_child(_face_off)
	for side in 2:
		var plate := TeamPlate.new()
		plate.name = &"HomePlate" if side == 0 else &"VisitorPlate"
		_plates.append(plate)
		_face_off.add_child(plate)
		if side == 0:
			_build_preview(_face_off)

	_rows_box = VBoxContainer.new()
	_rows_box.name = &"Rows"
	_rows_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_vbox.add_child(_rows_box)
	for row_def: Dictionary in ROWS:
		var key: StringName = row_def["key"]
		var row := OptionRow.new()
		row.name = String(key)
		row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_style_button(row)
		row.stepped.connect(func(direction: int, wrap: bool) -> void: step(key, direction, wrap))
		_rows_box.add_child(row)
		_rows[key] = row
	_more_btn = Button.new()
	_more_btn.name = &"MoreOptions"
	_more_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(_more_btn)
	UiSfx.bind_focus(_more_btn)
	_more_btn.pressed.connect(toggle_more_options)
	_rows_box.add_child(_more_btn)
	_start_btn = Button.new()
	_start_btn.name = &"Start"
	_start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_button(_start_btn)
	UiSfx.bind(_start_btn)
	_start_btn.pressed.connect(confirm)
	_vbox.add_child(_start_btn)

	_build_prompt_bar(screen)
	refresh()


## The bottom bar (#796 PromptBar chips): A select and left/right change, then
## X, Y and B as chips a mouse can click too (the pad uses the buttons themselves).
func _build_prompt_bar(parent: Control) -> void:
	_prompt_bar = PanelContainer.new()
	_prompt_bar.name = &"PromptBar"
	_prompt_bar.theme_type_variation = MoltenSteel.PROMPT_BAR
	parent.add_child(_prompt_bar)
	var row := HBoxContainer.new()
	row.name = &"Prompts"
	_prompt_bar.add_child(row)
	_prompts = _bare_prompt_bar()
	_prompts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_prompts)
	_randomize_btn = _prompt_button(row, &"Randomize", randomize_matchup)
	UiSfx.bind(_randomize_btn)
	_more_prompt_btn = _prompt_button(row, &"MorePrompt", toggle_more_options)
	_back_btn = _prompt_button(row, &"Back", _back)


func _bare_prompt_bar() -> PromptBar:
	var bar := PromptBar.new()
	bar.docked = false
	bar.plate = false
	return bar


func _prompt_button(parent: Control, node_name: StringName, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.name = node_name
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.add_child(_bare_prompt_bar())
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


func _refresh_prompts() -> void:
	if _prompts == null:
		return
	_prompts.set_prompts([
		PromptBar.button(&"a", &"HUD_MENU_PROMPT_SELECT"),
		PromptBar.button(&"dpad", &"HUD_MENU_PROMPT_CHANGE", "", "‹ ›"),
	])
	(_randomize_btn.get_child(0) as PromptBar).set_prompts([
		PromptBar.button(&"x", &"HUD_MENU_PROMPT_RANDOMIZE", MenuPrompts.key_label(&"x", front_end))])
	(_more_prompt_btn.get_child(0) as PromptBar).set_prompts([
		PromptBar.button(&"y", &"HUD_MENU_PROMPT_FEWER" if expanded else &"HUD_MENU_PROMPT_MORE",
				MenuPrompts.key_label(&"y", front_end))])
	(_back_btn.get_child(0) as PromptBar).set_prompts([PromptBar.button(&"b", &"HUD_MENU_PROMPT_BACK")])
	for btn: Button in [_randomize_btn, _more_prompt_btn, _back_btn]:
		btn.custom_minimum_size = btn.get_child(0).get_combined_minimum_size()


## The tale of the tape between the plates: VS, four rating bars per side,
## who has the edge and each side's star player.
func _build_preview(parent: Control) -> void:
	_preview = VBoxContainer.new()
	_preview.name = &"Preview"
	_preview.alignment = BoxContainer.ALIGNMENT_CENTER
	_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(_preview)
	_vs_label = Label.new()
	_vs_label.name = &"VS"
	_vs_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_vs_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_vs_label.theme_type_variation = MoltenSteel.HEADLINE
	_preview.add_child(_vs_label)
	for key: StringName in STAT_KEYS:
		var line := HBoxContainer.new()
		line.name = String(key)
		_preview.add_child(line)
		var values: Array[Label] = []
		var bars: Array[ProgressBar] = []
		for side in 2:
			var value := Label.new()
			value.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			value.theme_type_variation = MoltenSteel.SCORE
			var bar := ProgressBar.new()
			bar.min_value = BAR_MIN
			bar.max_value = BAR_MAX
			bar.show_percentage = false
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN if side == 0 else ProgressBar.FILL_BEGIN_TO_END
			bars.append(bar)
			values.append(value)
			if side == 0:
				line.add_child(value)
				line.add_child(bar)
				var name_label := Label.new()
				name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
				name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				name_label.theme_type_variation = MoltenSteel.PROMPT
				line.add_child(name_label)
				_preview_stats[key] = {"name": name_label}
			else:
				line.add_child(bar)
				line.add_child(value)
		_preview_stats[key]["values"] = values
		_preview_stats[key]["bars"] = bars
	_preview_edge_label = Label.new()
	_preview_edge_label.name = &"MatchupEdge"
	_preview_edge_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_preview_edge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_edge_label.theme_type_variation = MoltenSteel.MOLTEN
	_preview.add_child(_preview_edge_label)
	var stars_row := HBoxContainer.new()
	stars_row.name = &"KeyPlayers"
	_preview.add_child(stars_row)
	for side in 2:
		var star := Label.new()
		star.name = &"HomeStar" if side == 0 else &"VisitorStar"
		star.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		star.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		star.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		star.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		star.clip_text = true
		stars_row.add_child(star)
		_preview_stars.append(star)


func _refresh_preview() -> void:
	if _preview == null:
		return
	var kits := model.kits()
	var you := model.human_team()
	_vs_label.text = _t(&"HUD_MENU_VS")
	for side in 2:
		var is_home := side == 0
		var team := model.home_team() if is_home else model.visitor_team()
		var summary := model.rating_summary(is_home)
		var side_text := _t(SIDE_KEYS[side]).to_upper()
		var info := side_text
		if summary != null:
			info = _t(&"HUD_MENU_PLATE_INFO").format({"side": side_text, "ovr": summary.overall})
		_plates[side].set_team(team, kits[side], info, you == side)
		for entry: Array in (summary.entries() if summary != null else []):
			var stat: Dictionary = _preview_stats[entry[0]]
			(stat["values"][side] as Label).text = str(entry[1])
			var bar: ProgressBar = stat["bars"][side]
			bar.value = entry[1]
			var fill := MoltenSteel.panel_style(false)
			fill.fill = _flat_gradient(TeamPlate.team_text_color(team.home if team != null and team.home != null else kits[side]))
			MoltenSteel.set_padding(fill, 0.0, 0.0)
			fill.set_corner_radius_all(0)
			bar.add_theme_stylebox_override(&"fill", fill)
		if summary == null:
			for key: StringName in _preview_stats:
				(_preview_stats[key]["values"][side] as Label).text = "-"
				(_preview_stats[key]["bars"][side] as ProgressBar).value = BAR_MIN
	for key: StringName in _preview_stats:
		(_preview_stats[key]["name"] as Label).text = _t(STAT_KEYS[key])
	_refresh_tale_of_the_tape()


static func _flat_gradient(color: Color) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([color.lightened(0.15), color.darkened(0.3)])
	return g


func _refresh_tale_of_the_tape() -> void:
	if _preview_edge_label == null:
		return
	var home_team := model.home_team()
	var away_team := model.visitor_team()
	var home_roster := _roster_for(home_team.team_name) if home_team != null else null
	var away_roster := _roster_for(away_team.team_name) if away_team != null else null
	last_matchup_preview = MatchupPreview.compare(home_roster, away_roster, overall_weights)
	var edge_team := int(last_matchup_preview.get("edge_team", -1))
	var diff := absi(int(last_matchup_preview.get("overall_diff", 0)))
	if edge_team == 0 and home_team != null:
		_preview_edge_label.text = _t(&"HUD_MENU_EXH_EDGE").format({"team": home_team.team_name, "diff": diff})
	elif edge_team == 1 and away_team != null:
		_preview_edge_label.text = _t(&"HUD_MENU_EXH_EDGE").format({"team": away_team.team_name, "diff": diff})
	else:
		_preview_edge_label.text = _t(&"HUD_MENU_EXH_EVEN")
	var sides: Array[Dictionary] = [
		last_matchup_preview.get("home", {}) as Dictionary,
		last_matchup_preview.get("away", {}) as Dictionary,
	]
	for side in 2:
		var s := sides[side]
		var star_name := String(s.get("star_name", ""))
		if star_name.is_empty():
			_preview_stars[side].text = "-"
		else:
			_preview_stars[side].text = _t(&"HUD_MENU_EXH_STAR_FORMAT").format({
				"jersey": int(s.get("star_jersey", 0)),
				"name": star_name,
				"ovr": int(s.get("star_ovr", 0)),
			})


func _apply_preview_sizes(k: float) -> void:
	if _preview == null:
		return
	var fe := front_end
	var small_px := fe.font(fe.exh_stat_font_px, k)
	_preview.add_theme_constant_override(&"separation", roundi(4.0 * k))
	_preview.custom_minimum_size.x = 330.0 * k
	_vs_label.add_theme_font_size_override(&"font_size", fe.font(roundi(fe.exh_title_font_px * 0.7), k))
	for key: StringName in _preview_stats:
		var stat: Dictionary = _preview_stats[key]
		(stat["name"] as Label).add_theme_font_size_override(&"font_size", small_px)
		(stat["name"] as Label).custom_minimum_size.x = 92.0 * k
		for side in 2:
			(stat["values"][side] as Label).add_theme_font_size_override(&"font_size", fe.font(roundi(fe.exh_stat_font_px * 1.2), k))
			(stat["values"][side] as Label).custom_minimum_size.x = 34.0 * k
			(stat["bars"][side] as ProgressBar).custom_minimum_size = fe.exh_stat_bar_px * k
	_preview_edge_label.add_theme_font_size_override(&"font_size", small_px)
	for star in _preview_stars:
		star.add_theme_font_size_override(&"font_size", small_px)
		star.custom_minimum_size.x = 160.0 * k


## A team's players for the preview and the match, kept once per team.
func _roster_for(team_name: String) -> TeamRoster:
	if not _roster_cache.has(team_name):
		var roster: TeamRoster = null
		for id in league.ids():
			if league.display_name(id) == team_name:
				roster = league.roster_for(id, roster_seed, franchise_tuning)
				break
		_roster_cache[team_name] = roster
	return _roster_cache[team_name]


func _back() -> void:
	UiSfx.play(&"ui_cancel")
	back_requested.emit()


func _style_button(btn: Button) -> void:
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	MoltenSteel.style_button(btn)


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
