# The Exhibition setup screen (issue #163, docs/gdd/17 Phase 2): pick the home
# and visitor teams, which side you play (or watch CPU vs CPU), difficulty and
# game length, then kick off. Controller and keyboard first: up and down walk
# the rows, left and right (or accept) change a value, cancel or BACK returns.
# Teams come from the MatchSetup data, every word from translations/hud.csv and
# sizes from data/ui/end_of_game_tuning.tres. The choices live in ExhibitionSetup.
class_name ExhibitionMenu
extends Control

## The player confirmed: the config holds "setup" (MatchSetup), "human_team"
## (0, 1 or -1 to watch) and "difficulty".
signal confirmed(config: Dictionary)
## The player backed out.
signal back_requested

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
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
const ROWS: Array[Dictionary] = [
	{"key": &"home", "title": &"HUD_MENU_EXH_HOME"},
	{"key": &"visitor", "title": &"HUD_MENU_EXH_VISITOR"},
	{"key": &"home_kit", "title": &"HUD_MENU_EXH_HOME_KIT"},
	{"key": &"visitor_kit", "title": &"HUD_MENU_EXH_VISITOR_KIT"},
	{"key": &"side", "title": &"HUD_MENU_EXH_SIDE"},
	{"key": &"difficulty", "title": &"HUD_OPT_DIFFICULTY", "setting": true},
	{"key": &"game_length", "title": &"HUD_OPT_GAME_LENGTH", "setting": true},
	{"key": &"first_to_points", "title": &"HUD_OPT_FIRST_TO", "setting": true},
	{"key": &"quarter_minutes", "title": &"HUD_OPT_QUARTER_LENGTH", "setting": true},
	{"key": &"mercy_rule", "title": &"HUD_OPT_MERCY_RULE", "setting": true},
]
const SIDE_KEYS: Array[StringName] = [&"HUD_MENU_EXH_SIDE_HOME", &"HUD_MENU_EXH_SIDE_VISITOR", &"HUD_MENU_EXH_SIDE_CPU"]

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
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

var _panel: PanelContainer
var _vbox: VBoxContainer
var _title_label: Label
var _randomize_btn: Button
var _start_btn: Button
var _back_btn: Button
var _rows: Dictionary = {}  # key -> OptionRow
var _preview: VBoxContainer
var _preview_names: Array[Label] = []
var _preview_swatches: Array[Array] = []  # per side: three ColorRects
var _preview_stats: Dictionary = {}  # stat key -> {"name", "values", "bars"}
var _preview_edge_label: Label
var _preview_stars_title: Label
var _preview_stars: Array[Label] = []
var last_matchup_preview: Dictionary = {}
var _roster_cache: Dictionary = {}  # team name -> TeamRoster


func _ready() -> void:
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	model = _default_setup()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	get_viewport().size_changed.connect(_on_viewport_resized)
	_on_viewport_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _panel != null:
		refresh()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		_back()
		get_viewport().set_input_as_handled()


## Shows the screen with the first row focused.
func open() -> void:
	visible = true
	refresh()
	apply_sizes(get_viewport_rect().size.y)
	_focus_first()


func get_row(key: StringName) -> OptionRow:
	return _rows.get(key)


func get_randomize_button() -> Button:
	return _randomize_btn


func get_preview_edge_label() -> Label:
	return _preview_edge_label


func get_preview_star_labels() -> Array[Label]:
	return _preview_stars


## Randomize (#351): a new random matchup (teams, kits, side) in one press. The
## focus stays where it is; rows and the preview refresh.
func randomize_matchup() -> void:
	model.randomize_matchup(rng)
	refresh()


func get_start_button() -> Button:
	return _start_btn


func get_back_button() -> Button:
	return _back_btn


func get_panel() -> PanelContainer:
	return _panel


## The rows showing, then Start and Back, top to bottom.
func get_focusables() -> Array[Control]:
	var out: Array[Control] = []
	for row_def: Dictionary in ROWS:
		var row: OptionRow = _rows[row_def["key"]]
		if row.visible:
			out.append(row)
	out.append(_randomize_btn)
	out.append(_start_btn)
	out.append(_back_btn)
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
	refresh()


## Confirms the choices (Start).
func confirm() -> void:
	confirmed.emit(model.launch_config())


## Quick Play uses the default matchup and the player's gameplay settings.
func quick_play_config() -> Dictionary:
	return _default_setup().launch_config()


func _default_setup() -> ExhibitionSetup:
	var defaults := ExhibitionSetup.new(match_setup, settings)
	defaults.roster_provider = _roster_for
	defaults.weights = overall_weights
	return defaults


func refresh() -> void:
	if _panel == null:
		return
	_title_label.text = _t(&"HUD_MENU_EXH_TITLE")
	_randomize_btn.text = _t(&"HUD_MENU_EXH_RANDOMIZE")
	_start_btn.text = _t(&"HUD_MENU_EXH_START")
	_back_btn.text = _t(&"HUD_MENU_EXH_BACK")
	for row_def: Dictionary in ROWS:
		var key: StringName = row_def["key"]
		var row: OptionRow = _rows[key]
		var is_setting: bool = row_def.get("setting", false)
		row.visible = not is_setting or (model.get_setting(key) != null and model.setting_applies(key))
		if row.visible:
			row.set_texts(_t(row_def["title"]), _value_text(key))
	_refresh_preview()
	_wire_focus()


## Scales fonts, padding and rows for a viewport size (720 p = 1:1). Rows are
## 3/4 of a button's height so every row fits 1280x800.
func apply_sizes(screen_height: float, screen_width: float = -1.0) -> void:
	if _panel == null or tuning == null:
		return
	var w := screen_width if screen_width > 0.0 else (get_viewport_rect().size.x if is_inside_tree() else screen_height * (16.0 / 9.0))
	var k := minf(maxf(screen_height, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX, maxf(w, 1.0) / 1280.0)
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var gap := roundi(tuning.content_gap_px * 0.4 * k)
	var pad_x := tuning.panel_padding_px.x * k
	var pad_y := tuning.panel_padding_px.y * 0.6 * k
	_title_label.add_theme_font_size_override(&"font_size", title_px)
	_vbox.add_theme_constant_override(&"separation", gap)
	var corner := roundi(tuning.panel_corner_px * k)
	var buttons: Array[Button] = [_randomize_btn, _start_btn, _back_btn]
	var visible_rows := 3
	for row: OptionRow in _rows.values():
		buttons.append(row)
		if row.visible:
			visible_rows += 1
	var avail_h := maxf(screen_height * 0.94 - _title_label.get_combined_minimum_size().y - pad_y * 2.0 - visible_rows * gap, 100.0)
	var raw_btn_h := tuning.button_min_size_px.y * 0.75 * k
	var btn_h := minf(raw_btn_h, maxf(float(btn_px) * 1.4, avail_h / float(maxi(visible_rows, 1))))
	var btn_min := Vector2(tuning.button_min_size_px.x * k * 3.4, btn_h)
	for btn: Button in buttons:
		btn.custom_minimum_size = btn_min
		btn.add_theme_font_size_override(&"font_size", btn_px)
		for style_name: StringName in [&"normal", &"hover", &"focus", &"pressed"]:
			var sb := btn.get_theme_stylebox(style_name) as StyleBoxFlat
			if sb != null:
				sb.set_corner_radius_all(corner)
	var box := _panel.get_theme_stylebox(&"panel") as StyleBoxFlat
	if box != null:
		box.set_corner_radius_all(corner)
		box.content_margin_left = pad_x
		box.content_margin_right = pad_x
		box.content_margin_top = pad_y
		box.content_margin_bottom = pad_y
	_apply_preview_sizes(k, btn_px)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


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
	var list := get_focusables()
	if not list.is_empty():
		list[0].grab_focus()


## Up and down walk the showing rows and wrap round; left and right belong to
## the rows' own stepping.
func _wire_focus() -> void:
	var list := get_focusables()
	for i in list.size():
		var prev := list[(i - 1 + list.size()) % list.size()]
		var next := list[(i + 1) % list.size()]
		list[i].set_focus_neighbor(SIDE_TOP, list[i].get_path_to(prev))
		list[i].set_focus_neighbor(SIDE_BOTTOM, list[i].get_path_to(next))
		list[i].set_focus_neighbor(SIDE_LEFT, list[i].get_path_to(list[i]))
		list[i].set_focus_neighbor(SIDE_RIGHT, list[i].get_path_to(list[i]))


func _build() -> void:
	var backdrop := ColorRect.new()
	backdrop.name = &"Backdrop"
	backdrop.color = tuning.panel_color
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(backdrop)

	_panel = PanelContainer.new()
	_panel.name = &"Panel"
	var box := StyleBoxFlat.new()
	box.bg_color = tuning.panel_color
	_panel.add_theme_stylebox_override(&"panel", box)
	add_child(_panel)

	var columns := HBoxContainer.new()
	columns.name = &"Columns"
	_panel.add_child(columns)
	_vbox = VBoxContainer.new()
	_vbox.name = &"Layout"
	_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	columns.add_child(_vbox)
	_build_preview(columns)

	_title_label = Label.new()
	_title_label.name = &"Title"
	_title_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_color_override(&"font_color", tuning.accent_color)
	_vbox.add_child(_title_label)
	for row_def: Dictionary in ROWS:
		var key: StringName = row_def["key"]
		var row := OptionRow.new()
		row.name = String(key)
		_style_button(row)
		row.stepped.connect(func(direction: int, wrap: bool) -> void: step(key, direction, wrap))
		_vbox.add_child(row)
		_rows[key] = row
	_randomize_btn = Button.new()
	_randomize_btn.name = &"Randomize"
	_style_button(_randomize_btn)
	UiSfx.bind(_randomize_btn)
	_randomize_btn.pressed.connect(randomize_matchup)
	_vbox.add_child(_randomize_btn)
	_start_btn = Button.new()
	_start_btn.name = &"Start"
	_style_button(_start_btn)
	UiSfx.bind(_start_btn)
	_start_btn.pressed.connect(confirm)
	_vbox.add_child(_start_btn)
	_back_btn = Button.new()
	_back_btn.name = &"Back"
	_style_button(_back_btn)
	UiSfx.bind_focus(_back_btn)
	_back_btn.pressed.connect(_back)
	_vbox.add_child(_back_btn)
	refresh()


## The matchup preview beside the rows: each team's kit colours and four bars.
func _build_preview(parent: Control) -> void:
	_preview = VBoxContainer.new()
	_preview.name = &"Preview"
	_preview.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(_preview)
	var header := HBoxContainer.new()
	header.name = &"PreviewHeader"
	_preview.add_child(header)
	for side in 2:
		var box := VBoxContainer.new()
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(box)
		var label := Label.new()
		label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_color_override(&"font_color", tuning.accent_color)
		box.add_child(label)
		_preview_names.append(label)
		var swatches := HBoxContainer.new()
		swatches.alignment = BoxContainer.ALIGNMENT_CENTER
		box.add_child(swatches)
		var rects: Array = []
		for i in 3:
			var rect := ColorRect.new()
			swatches.add_child(rect)
			rects.append(rect)
		_preview_swatches.append(rects)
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
	_preview_edge_label.add_theme_color_override(&"font_color", tuning.accent_color)
	_preview.add_child(_preview_edge_label)
	_preview_stars_title = Label.new()
	_preview_stars_title.name = &"KeyPlayersTitle"
	_preview_stars_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_preview_stars_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview.add_child(_preview_stars_title)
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
		stars_row.add_child(star)
		_preview_stars.append(star)


func _refresh_preview() -> void:
	if _preview == null:
		return
	var kits := model.kits()
	for side in 2:
		var is_home := side == 0
		var team := model.home_team() if is_home else model.visitor_team()
		_preview_names[side].text = team.team_name
		var colors := [kits[side].primary, kits[side].secondary, kits[side].trim]
		for i in 3:
			(_preview_swatches[side][i] as ColorRect).color = colors[i]
		var summary := model.rating_summary(is_home)
		for entry: Array in (summary.entries() if summary != null else []):
			var stat: Dictionary = _preview_stats[entry[0]]
			(stat["values"][side] as Label).text = str(entry[1])
			var bar: ProgressBar = stat["bars"][side]
			bar.value = entry[1]
			var fill := StyleBoxFlat.new()
			fill.bg_color = kits[side].secondary
			bar.add_theme_stylebox_override(&"fill", fill)
		if summary == null:
			for key: StringName in _preview_stats:
				(_preview_stats[key]["values"][side] as Label).text = "-"
				(_preview_stats[key]["bars"][side] as ProgressBar).value = BAR_MIN
	for key: StringName in _preview_stats:
		(_preview_stats[key]["name"] as Label).text = _t(STAT_KEYS[key])
	_refresh_tale_of_the_tape()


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
	_preview_stars_title.text = _t(&"HUD_MENU_EXH_KEY_PLAYERS")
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


func _apply_preview_sizes(k: float, font_px: int) -> void:
	if _preview == null:
		return
	var small_px := maxi(tuning.min_font_px, roundi(font_px * 0.85))
	_preview.add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * 0.5 * k))
	_preview.custom_minimum_size.x = 300.0 * k
	(_panel.get_child(0) as HBoxContainer).add_theme_constant_override(&"separation", roundi(tuning.content_gap_px * 2.0 * k))
	for label in _preview_names:
		label.add_theme_font_size_override(&"font_size", font_px)
	for rects: Array in _preview_swatches:
		for rect: ColorRect in rects:
			rect.custom_minimum_size = Vector2(26.0, 10.0) * k
	var bar_height := roundi(14.0 * k)
	for key: StringName in _preview_stats:
		var stat: Dictionary = _preview_stats[key]
		(stat["name"] as Label).add_theme_font_size_override(&"font_size", small_px)
		(stat["name"] as Label).custom_minimum_size.x = 84.0 * k
		for side in 2:
			(stat["values"][side] as Label).add_theme_font_size_override(&"font_size", small_px)
			(stat["values"][side] as Label).custom_minimum_size.x = 30.0 * k
			(stat["bars"][side] as ProgressBar).custom_minimum_size = Vector2(60.0 * k, bar_height)
	if _preview_edge_label != null:
		_preview_edge_label.add_theme_font_size_override(&"font_size", small_px)
		_preview_stars_title.add_theme_font_size_override(&"font_size", small_px)
		for star in _preview_stars:
			star.add_theme_font_size_override(&"font_size", small_px)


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
	var normal := StyleBoxFlat.new()
	normal.bg_color = tuning.button_color
	var focused := StyleBoxFlat.new()
	focused.bg_color = tuning.button_focus_color
	btn.add_theme_stylebox_override(&"normal", normal)
	btn.add_theme_stylebox_override(&"hover", focused)
	btn.add_theme_stylebox_override(&"focus", focused)
	btn.add_theme_stylebox_override(&"pressed", focused)
	btn.add_theme_color_override(&"font_color", tuning.text_color)


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
