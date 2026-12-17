# The main menu (#183, rebuilt on Molten Steel for Haymaker in #795). It is the
# project's main scene; Pause and End-of-Game quit back here.
#
# A live 3D backdrop (MenuBackdrop: the field at dusk, the two teams squared up
# at midfield) sits behind a big chrome title, the two team plates and one
# short list of big choices:
#   PLAY NOW            kicks off the matchup on the plates in one press: the
#                       last Exhibition picks (saved in GameSettings), or the
#                       data default the first time
#   CONTINUE FRANCHISE  only when a run is saved (#295)
#   EXHIBITION          the full setup screen
#   STREET MINI-GAMES   the mini-game picker
#   FRANCHISE           the slot picker
#   TRAINING            Practice, Tutorial and Dev Lab
#   SETTINGS, QUIT
# Y swaps which team you play on PLAY NOW. Up and down wrap round the list;
# B leaves the Training page. Sizes, motion and backdrop numbers come from
# data/ui/front_end_tuning.tres, every word from translations/hud.csv.
class_name MainMenu
extends Control

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
const DEFAULT_FRONT_END := preload("res://data/ui/front_end_tuning.tres")
const MENU_SONG := preload("res://assets/audio/music/main_menu.ogg")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const EXHIBITION_SCENE := preload("res://scenes/menus/exhibition_menu.tscn")
const TUTORIAL_SCENE := preload("res://scenes/tutorial/tutorial.tscn")
const MAIN_MENU_PATH := "res://scenes/menus/main_menu.tscn"
const FRANCHISE_PATH := "res://scenes/menus/franchise_menu.tscn"
const SANDBOX_LAB_PATH := "res://scenes/dev/sandbox_lab.tscn"
const OPTIONS_SCENE := preload("res://scenes/menus/options_menu.tscn")
const DEFAULT_MATCH_SETUP := preload("res://data/match/capsule_match.tres")
const PRACTICE_MODE := preload("res://data/rules/mode_practice.tres")
const JUMP_BALL_MODE := preload("res://data/rules/mode_jump_ball.tres")
const CRUSH_CARRIER_MODE := preload("res://data/rules/mode_crush_carrier.tres")

enum Page { MAIN, TRAINING }

## Mini-game menu sizes (shared with the other overlays).
@export var tuning: EndOfGameTuning = DEFAULT_TUNING
@export var front_end: FrontEndTuning = DEFAULT_FRONT_END
## False builds no 3D backdrop (a plain shade only).
@export var with_backdrop := true
## False plays no menu song (tests).
@export var with_music := true
## The settings store handed to the screens. Null means the GameSettings autoload.
var settings: Node = null
## The save store. Null means the SaveService autoload.
var save_service: Node = null
## Called with the Match node instead of switching scenes (tests).
var launch_handler: Callable = Callable()
## Called with the Tutorial node instead of switching scenes (tests).
var tutorial_handler: Callable = Callable()
## Called instead of switching to the Franchise screens (tests).
var franchise_handler: Callable = Callable()
## Called instead of switching to the Dev Sandbox Lab (tests).
var dev_lab_handler: Callable = Callable()
## Called instead of quitting (tests).
var quit_handler: Callable = Callable()
## Called with a scene path instead of switching to a mini-game's own scene (tests).
var scene_handler: Callable = Callable()

var exhibition: ExhibitionMenu
var mini_game_menu: MiniGameMenu
var options: OptionsMenu
var backdrop: MenuBackdrop
## The matchup PLAY NOW kicks off (the team plates show it).
var quick_setup: ExhibitionSetup
var page: Page = Page.MAIN

var _layout: MarginContainer
var _shade: TextureRect
var _embers: CPUParticles2D
var _title: Label
var _tag: Label
var _home_plate: TeamPlate
var _visitor_plate: TeamPlate
var _main_list: VBoxContainer
var _training_list: VBoxContainer
var _prompt_bar: PromptBar
var _play_now_btn: Button
var _exhibition_btn: Button
var _practice_btn: Button
var _mini_games_btn: Button
var _franchise_btn: Button
var _continue_btn: Button
var _training_btn: Button
var _tutorial_btn: Button
var _settings_btn: Button
var _dev_lab_btn: Button
var _quit_btn: Button
var _training_back_btn: Button
var _continue_summary: Dictionary
var _franchise_session: FranchiseSession


func _ready() -> void:
	if settings == null:
		settings = get_node_or_null(^"/root/GameSettings")
	if save_service == null:
		save_service = get_node_or_null(^"/root/SaveService")
	_franchise_session = FranchiseSession.new(save_service)
	_continue_summary = _franchise_session.latest_slot_summary()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if with_backdrop:
		backdrop = MenuBackdrop.new()
		backdrop.name = &"Backdrop"
		backdrop.tuning = front_end
		add_child(backdrop)
	if with_music:
		var music := MusicLoop.new()
		music.name = &"Music"
		music.stream = MENU_SONG
		add_child(music)
	_build_shade()
	_build_embers()
	_build_layout()

	exhibition = EXHIBITION_SCENE.instantiate() as ExhibitionMenu
	exhibition.settings = settings
	exhibition.visible = false
	exhibition.confirmed.connect(launch)
	exhibition.back_requested.connect(_close_exhibition)
	add_child(exhibition)
	mini_game_menu = MiniGameMenu.new()
	mini_game_menu.name = "MiniGameMenu"
	mini_game_menu.tuning = tuning
	mini_game_menu.mode_selected.connect(start_mini_game)
	mini_game_menu.back_requested.connect(_close_mini_games)
	add_child(mini_game_menu)
	options = OPTIONS_SCENE.instantiate() as OptionsMenu
	options.settings = settings
	options.closed.connect(_refocus.bind(_settings_btn))
	add_child(options)

	quick_setup = exhibition.new_setup()
	quick_setup.load_picks()
	var bus := get_node_or_null(^"/root/Events")
	if bus != null and bus.has_signal(&"input_device_changed"):
		bus.input_device_changed.connect(func(_t: StringName, _id: int) -> void: _refresh_prompts())
	get_viewport().size_changed.connect(_apply_sizes)
	_refresh_text()
	_refresh_matchup()
	_apply_sizes()
	_focus_first()
	UiFx.slam_in(_main_list)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title != null:
		_refresh_text()
		_refresh_matchup()


## Handle the Y keyboard shortcut (Tab) before Viewport GUI focus consumes it as ui_focus_next (#854).
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not _layout.visible or options.is_open() or page != Page.MAIN:
		return
	if event is InputEventKey and MenuPrompts.is_shortcut(event, &"y", front_end):
		swap_sides()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not _layout.visible or options.is_open():
		return
	if page == Page.TRAINING and not event.is_echo() and event.is_action_pressed(&"ui_cancel"):
		close_training()
		get_viewport().set_input_as_handled()
	elif page == Page.MAIN and MenuPrompts.is_shortcut(event, &"y", front_end):
		swap_sides()
		get_viewport().set_input_as_handled()


# --- Accessors (tests and other screens) ---

func get_layout() -> Control:
	return _layout


func get_play_now_button() -> Button:
	return _play_now_btn


## PLAY NOW: the one-press kick off (was Quick Play).
func get_quick_play_button() -> Button:
	return _play_now_btn


func get_exhibition_button() -> Button:
	return _exhibition_btn


func get_franchise_button() -> Button:
	return _franchise_btn


func get_training_button() -> Button:
	return _training_btn


func get_practice_button() -> Button:
	return _practice_btn


func get_mini_games_button() -> Button:
	return _mini_games_btn


func get_continue_franchise_button() -> Button:
	return _continue_btn


func get_tutorial_button() -> Button:
	return _tutorial_btn


func get_settings_button() -> Button:
	return _settings_btn


func get_dev_lab_button() -> Button:
	return _dev_lab_btn


func get_quit_button() -> Button:
	return _quit_btn


func get_training_back_button() -> Button:
	return _training_back_btn


func get_team_plates() -> Array[TeamPlate]:
	return [_home_plate, _visitor_plate]


func get_prompt_text() -> String:
	return "  ".join(_prompt_bar.get_texts())


## The buttons of the page showing, top to bottom (the focus ring).
func get_page_buttons() -> Array[Button]:
	var out: Array[Button] = []
	var list := _main_list if page == Page.MAIN else _training_list
	for c in list.get_children():
		var btn := c as Button
		if btn != null and btn.visible:
			out.append(btn)
	return out


# --- Launching ---

## Starts the match for an Exhibition config (see ExhibitionMenu.confirmed).
func launch(config: Dictionary) -> Match:
	var game := MATCH_SCENE.instantiate() as Match
	game.setup = config["setup"]
	game.human_team = config["human_team"]
	if config.has("rosters"):
		var rosters: Array[TeamRoster] = []
		rosters.assign(config["rosters"])
		game.team_rosters = rosters
	if launch_handler.is_valid():
		launch_handler.call(game)
		return game
	var tree := get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	queue_free()
	return game


## PLAY NOW: kicks off the matchup on the plates, playing the YOU side.
func play_now() -> Match:
	return launch(quick_setup.launch_config())


## Y on the main page: play the other team on PLAY NOW.
func swap_sides() -> void:
	quick_setup.side = (ExhibitionSetup.Role.VISITOR if quick_setup.side == ExhibitionSetup.Role.HOME
			else ExhibitionSetup.Role.HOME) as ExhibitionSetup.Role
	quick_setup.save_picks()
	UiSfx.play(&"ui_focus")
	_refresh_matchup()


## Launches Practice sandbox mode inside Match (#482).
func start_practice() -> Match:
	return _launch_mode(PRACTICE_MODE)


## Launches a Street Mini-Game mode inside Match (#482). A mode with its own
## scene (scene_path, e.g. Crush the Carrier) opens that scene instead and
## returns null.
func start_mini_game(mode: MatchMode) -> Match:
	if mode != null and mode.scene_path != "":
		_launch_scene(mode.scene_path)
		return null
	return _launch_mode(mode)


func _launch_scene(path: String) -> void:
	if scene_handler.is_valid():
		scene_handler.call(path)
		return
	get_tree().change_scene_to_file.call_deferred(path)


func _launch_mode(mode: MatchMode) -> Match:
	var game := MATCH_SCENE.instantiate() as Match
	game.setup = DEFAULT_MATCH_SETUP
	game.human_team = 0
	game.match_mode = mode
	if launch_handler.is_valid():
		launch_handler.call(game)
		return game
	var tree := get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	queue_free()
	return game


## Starts the tutorial drills; exit or completion comes back to this menu.
func start_tutorial() -> Tutorial:
	var tutorial := TUTORIAL_SCENE.instantiate() as Tutorial
	tutorial.return_scene = MAIN_MENU_PATH
	if tutorial_handler.is_valid():
		tutorial_handler.call(tutorial)
		return tutorial
	var tree := get_tree()
	tree.root.add_child(tutorial)
	tree.current_scene = tutorial
	queue_free()
	return tutorial


## Opens Franchise in the slot picker or directly in a saved run's hub.
func open_franchise(resume_slot := -1) -> void:
	FranchiseMenu.resume_slot = resume_slot
	if franchise_handler.is_valid():
		franchise_handler.call()
		return
	get_tree().change_scene_to_file.call_deferred(FRANCHISE_PATH)


## Opens the Dev Sandbox Lab (debug builds only).
func open_dev_lab() -> void:
	if dev_lab_handler.is_valid():
		dev_lab_handler.call()
		return
	get_tree().change_scene_to_file.call_deferred(SANDBOX_LAB_PATH)


# --- Pages and overlays ---

func open_training() -> void:
	_show_page(Page.TRAINING)


func close_training() -> void:
	UiSfx.play(&"ui_cancel")
	_show_page(Page.MAIN)
	_training_btn.grab_focus()


func _show_page(p: Page) -> void:
	page = p
	_main_list.visible = p == Page.MAIN
	_training_list.visible = p == Page.TRAINING
	_refresh_prompts()
	_apply_sizes()
	_wire_focus()
	var buttons := get_page_buttons()
	if not buttons.is_empty():
		buttons[0].grab_focus()
	UiFx.slam_in(_main_list if p == Page.MAIN else _training_list)


func _continue_franchise() -> void:
	if not _continue_summary.is_empty():
		open_franchise(_continue_summary["slot"])


func _open_exhibition() -> void:
	_set_menu_visible(false)
	exhibition.open()


func _close_exhibition() -> void:
	exhibition.visible = false
	quick_setup.load_picks()
	_refresh_matchup()
	_set_menu_visible(true)
	_refocus(_exhibition_btn)


func _open_mini_games() -> void:
	_set_menu_visible(false)
	mini_game_menu.open([JUMP_BALL_MODE, CRUSH_CARRIER_MODE])


func _close_mini_games() -> void:
	mini_game_menu.visible = false
	_set_menu_visible(true)
	_refocus(_mini_games_btn)


func _open_options() -> void:
	options.open()


func _quit() -> void:
	if quit_handler.is_valid():
		quit_handler.call()
	else:
		get_tree().quit()


func _set_menu_visible(on: bool) -> void:
	_layout.visible = on


## Focus the first item of the page showing (PLAY NOW on the main page).
func _focus_first() -> void:
	_wire_focus()
	var buttons := get_page_buttons()
	if not buttons.is_empty():
		buttons[0].grab_focus()


## Back from an overlay: focus the button that opened it.
func _refocus(btn: Button) -> void:
	_wire_focus()
	if btn.is_visible_in_tree():
		btn.grab_focus()
	else:
		_focus_first()


## Up on the first button goes to the last, down on the last to the first.
## Left and right stay put (the plates are not focusable).
func _wire_focus() -> void:
	var buttons := get_page_buttons()
	FocusWrap.wrap_vertical(buttons)
	for btn: Button in buttons:
		btn.focus_neighbor_left = btn.get_path_to(btn)
		btn.focus_neighbor_right = btn.get_path_to(btn)


# --- Building ---

func _build_shade() -> void:
	var g := Gradient.new()
	var soot := MoltenSteel.TOKENS.soot
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	var edge := Color(soot, front_end.shade_edge_alpha)
	var mid := Color(soot, front_end.shade_mid_alpha)
	if not with_backdrop:
		edge.a = 1.0
		mid.a = 1.0
	g.colors = PackedColorArray([edge, mid, mid, edge])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	tex.width = 4
	tex.height = 128
	_shade = TextureRect.new()
	_shade.name = &"Shade"
	_shade.texture = tex
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.stretch_mode = TextureRect.STRETCH_SCALE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shade)


## Molten embers drifting up from the bottom edge.
func _build_embers() -> void:
	_embers = CPUParticles2D.new()
	_embers.name = &"Embers"
	_embers.amount = maxi(front_end.ember_amount, 1)
	_embers.lifetime = front_end.ember_lifetime_s
	_embers.preprocess = front_end.ember_lifetime_s
	_embers.local_coords = true
	_embers.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_embers.direction = Vector2(0.0, -1.0)
	_embers.spread = 25.0
	_embers.gravity = Vector2(0.0, -6.0)
	_embers.initial_velocity_min = front_end.ember_speed_px.x
	_embers.initial_velocity_max = front_end.ember_speed_px.y
	_embers.scale_amount_min = front_end.ember_size_px.x
	_embers.scale_amount_max = front_end.ember_size_px.y
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	ramp.colors = PackedColorArray([Color(front_end.ember_color, 0.0), front_end.ember_color, Color(front_end.ember_color, 0.0)])
	_embers.color_ramp = ramp
	_embers.emitting = front_end.ember_amount > 0
	add_child(_embers)


func _build_layout() -> void:
	_layout = MarginContainer.new()
	_layout.name = &"Layout"
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_layout)
	var column := VBoxContainer.new()
	column.name = &"Column"
	_layout.add_child(column)

	var title_box := VBoxContainer.new()
	title_box.name = &"TitleBox"
	title_box.add_theme_constant_override(&"separation", 4)
	column.add_child(title_box)
	_title = Label.new()
	_title.name = &"Title"
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.theme_type_variation = MoltenSteel.HEADLINE
	title_box.add_child(_title)
	_tag = Label.new()
	_tag.name = &"Tag"
	_tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tag.theme_type_variation = MoltenSteel.MOLTEN
	title_box.add_child(_tag)

	var middle := HBoxContainer.new()
	middle.name = &"Middle"
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)
	_home_plate = TeamPlate.new()
	_home_plate.name = &"HomePlate"
	_home_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	middle.add_child(_home_plate)
	var lists := Control.new()
	lists.name = &"Lists"
	middle.add_child(lists)
	_main_list = _make_list(&"MainList", lists)
	_training_list = _make_list(&"TrainingList", lists)
	_training_list.visible = false
	_visitor_plate = TeamPlate.new()
	_visitor_plate.name = &"VisitorPlate"
	_visitor_plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	middle.add_child(_visitor_plate)

	_play_now_btn = _add_button(_main_list, play_now)
	_play_now_btn.name = &"PlayNow"
	_continue_btn = _add_button(_main_list, _continue_franchise)
	_continue_btn.name = &"ContinueFranchise"
	_continue_btn.visible = not _continue_summary.is_empty()
	_exhibition_btn = _add_button(_main_list, _open_exhibition)
	_exhibition_btn.name = &"Exhibition"
	_mini_games_btn = _add_button(_main_list, _open_mini_games)
	_mini_games_btn.name = &"MiniGames"
	_franchise_btn = _add_button(_main_list, open_franchise)
	_franchise_btn.name = &"Franchise"
	_training_btn = _add_button(_main_list, open_training)
	_training_btn.name = &"Training"
	_settings_btn = _add_button(_main_list, _open_options)
	_settings_btn.name = &"Settings"
	_quit_btn = _add_button(_main_list, _quit)
	_quit_btn.name = &"Quit"

	_practice_btn = _add_button(_training_list, start_practice)
	_practice_btn.name = &"Practice"
	_tutorial_btn = _add_button(_training_list, start_tutorial)
	_tutorial_btn.name = &"Tutorial"
	_dev_lab_btn = _add_button(_training_list, open_dev_lab)
	_dev_lab_btn.name = &"DevLab"
	_dev_lab_btn.visible = OS.is_debug_build()
	_training_back_btn = _add_button(_training_list, close_training, true)
	_training_back_btn.name = &"Back"

	_prompt_bar = PromptBar.new()
	_prompt_bar.docked = false
	column.add_child(_prompt_bar)


func _make_list(list_name: StringName, parent: Control) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.name = list_name
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(list)
	return list


## `cancel` buttons play their own cancel sound, so they only get the focus cue.
func _add_button(list: VBoxContainer, on_pressed: Callable, cancel := false) -> Button:
	var btn := Button.new()
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_text = true
	btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	MoltenSteel.style_button(btn)
	if cancel:
		UiSfx.bind_focus(btn)
	else:
		UiSfx.bind(btn)
	btn.pressed.connect(func() -> void: on_pressed.call())
	list.add_child(btn)
	return btn


# --- Text and matchup ---

func _refresh_text() -> void:
	_title.text = _t(&"HUD_MENU_MAIN_TITLE")
	_tag.text = _t(&"HUD_MENU_MAIN_TAG")
	_play_now_btn.text = _t(&"HUD_MENU_MAIN_PLAY_NOW")
	_exhibition_btn.text = _t(&"HUD_MENU_MAIN_EXHIBITION")
	_franchise_btn.text = _t(&"FR_MENU_ENTRY")
	_training_btn.text = _t(&"HUD_MENU_MAIN_TRAINING")
	_practice_btn.text = _t(&"HUD_MENU_MAIN_PRACTICE")
	_mini_games_btn.text = _t(&"HUD_MENU_MAIN_MINI_GAMES")
	if not _continue_summary.is_empty():
		var record := _t(&"FR_RECORD").format({
			"w": _continue_summary["wins"], "l": _continue_summary["losses"], "t": _continue_summary["ties"]})
		_continue_btn.text = _t(&"HUD_MENU_MAIN_CONTINUE_FRANCHISE").format({
			"team": _franchise_session.team_name(_continue_summary["team"]),
			"season": _continue_summary["season"], "record": record})
	_tutorial_btn.text = _t(&"TUT_MENU_ENTRY")
	_settings_btn.text = _t(&"HUD_MENU_MAIN_SETTINGS")
	_dev_lab_btn.text = _t(&"HUD_MENU_MAIN_DEV_LAB")
	_quit_btn.text = _t(&"HUD_MENU_MAIN_QUIT")
	_training_back_btn.text = _t(&"HUD_MENU_EXH_BACK")
	_refresh_prompts()


## The plates and the backdrop players show the PLAY NOW matchup.
func _refresh_matchup() -> void:
	if quick_setup == null:
		return
	var kits := quick_setup.kits()
	var you := quick_setup.human_team()
	for side in 2:
		var is_home := side == 0
		var plate := _home_plate if is_home else _visitor_plate
		var team := quick_setup.home_team() if is_home else quick_setup.visitor_team()
		var summary := quick_setup.rating_summary(is_home)
		var side_text := _t(&"HUD_MENU_EXH_SIDE_HOME" if is_home else &"HUD_MENU_EXH_SIDE_VISITOR").to_upper()
		var info := side_text
		if summary != null:
			info = _t(&"HUD_MENU_PLATE_INFO").format({"side": side_text, "ovr": summary.overall})
		plate.set_team(team, kits[side], info, you == side)
	if backdrop != null:
		backdrop.set_kits(kits[0], kits[1])


func _refresh_prompts() -> void:
	if _prompt_bar == null:
		return
	var prompts := [PromptBar.button(&"a", &"HUD_MENU_PROMPT_SELECT")]
	if page == Page.TRAINING:
		prompts.append(PromptBar.button(&"b", &"HUD_MENU_PROMPT_BACK"))
	else:
		prompts.append(PromptBar.button(&"y", &"HUD_MENU_PROMPT_SWAP", MenuPrompts.key_label(&"y", front_end)))
	_prompt_bar.set_prompts(prompts)


func _apply_sizes() -> void:
	if _layout == null:
		return
	var vp := get_viewport_rect().size
	var fe := front_end
	var k := FrontEndTuning.scale_for(vp)
	var margin := roundi(fe.edge_margin_px * k)
	for side: String in ["left", "right", "top"]:
		_layout.add_theme_constant_override("margin_" + side, margin)
	_layout.add_theme_constant_override(&"margin_bottom", 0)
	_title.add_theme_font_size_override(&"font_size", fe.font(fe.title_font_px, k))
	_tag.add_theme_font_size_override(&"font_size", fe.font(fe.tag_font_px, k))
	var gap := roundi(fe.list_gap_px * k)
	var plate_size := fe.plate_size_px * k
	for plate: TeamPlate in [_home_plate, _visitor_plate]:
		plate.apply_sizes(plate_size, fe.plate_logo_px * k, fe.font(fe.plate_name_font_px, k),
				fe.font(fe.plate_info_font_px, k), fe.min_font_px)
	(_home_plate.get_parent() as HBoxContainer).add_theme_constant_override(&"separation", roundi(fe.list_gap_px * 3.0 * k))
	var list_w := maxf(fe.primary_button_size_px.x, fe.button_size_px.x) * k
	var tallest := 0.0
	for list: VBoxContainer in [_main_list, _training_list]:
		list.add_theme_constant_override(&"separation", gap)
		var h := 0.0
		var count := 0
		for c in list.get_children():
			var btn := c as Button
			if btn == null:
				continue
			var size_px := fe.button_size_px
			var font_px := fe.button_font_px
			if btn == _play_now_btn:
				size_px = fe.primary_button_size_px
				font_px = fe.primary_font_px
			elif btn == _quit_btn or btn == _training_back_btn or btn == _continue_btn:
				size_px = fe.small_button_size_px
				font_px = fe.small_font_px
			if btn == _continue_btn:
				size_px.x = fe.button_size_px.x
			btn.custom_minimum_size = size_px * k
			btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			btn.add_theme_font_size_override(&"font_size", fe.font(font_px, k))
			if btn.visible:
				h += size_px.y * k
				count += 1
		h += maxf(count - 1, 0) * gap
		tallest = maxf(tallest, h)
		list.position = Vector2.ZERO
		list.size = Vector2(list_w, h)
	var lists := _main_list.get_parent() as Control
	lists.custom_minimum_size = Vector2(list_w, tallest)
	for list: VBoxContainer in [_main_list, _training_list]:
		list.position.y = (tallest - list.size.y) * 0.5
	_prompt_bar.apply_size(MenuPrompts.prompt_bar_scale(k))
	if _embers != null:
		_embers.position = Vector2(vp.x * 0.5, vp.y + 10.0)
		_embers.emission_rect_extents = Vector2(vp.x * 0.5, 10.0)


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
