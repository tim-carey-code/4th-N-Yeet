# The main menu opens Exhibition setup, the Franchise slot picker, Tutorial,
# Settings and Quit. Quick Play starts a default Exhibition match. Continue
# Franchise opens the latest valid run directly in the Franchise hub (#295).
# It is the project's main scene (#183); Pause and End-of-Game quit back here.
class_name MainMenu
extends Control

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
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

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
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

var exhibition: ExhibitionMenu
var mini_game_menu: MiniGameMenu
var options: OptionsMenu
var _buttons: VBoxContainer
var _scroll: ScrollContainer
var _button_list: VBoxContainer
var _title: Label
var _exhibition_btn: Button
var _quick_play_btn: Button
var _practice_btn: Button
var _mini_games_btn: Button
var _franchise_btn: Button
var _continue_btn: Button
var _tutorial_btn: Button
var _settings_btn: Button
var _dev_lab_btn: Button
var _quit_btn: Button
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
	var bg := ColorRect.new()
	bg.color = tuning.panel_color
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_buttons = VBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_buttons.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_buttons.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(_buttons)
	_title = Label.new()
	_title.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_color_override(&"font_color", tuning.accent_color)
	_buttons.add_child(_title)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	_buttons.add_child(_scroll)
	_button_list = VBoxContainer.new()
	_button_list.alignment = BoxContainer.ALIGNMENT_CENTER
	_button_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_button_list)
	_exhibition_btn = _add_button(_open_exhibition)
	_quick_play_btn = _add_button(_quick_play)
	_practice_btn = _add_button(start_practice)
	_mini_games_btn = _add_button(_open_mini_games)
	_franchise_btn = _add_button(open_franchise)
	_continue_btn = _add_button(_continue_franchise)
	_continue_btn.visible = not _continue_summary.is_empty()
	_tutorial_btn = _add_button(_open_tutorial)
	_settings_btn = _add_button(_open_options)
	_dev_lab_btn = _add_button(_open_dev_lab)
	_dev_lab_btn.visible = OS.is_debug_build()
	_quit_btn = _add_button(_quit)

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
	options.closed.connect(_focus_first)
	add_child(options)
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()
	_refresh_text()
	_focus_first()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _title != null:
		_refresh_text()


func get_exhibition_button() -> Button:
	return _exhibition_btn


func get_franchise_button() -> Button:
	return _franchise_btn


func get_quick_play_button() -> Button:
	return _quick_play_btn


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


## Launches Practice sandbox mode inside Match (#482).
func start_practice() -> Match:
	return _launch_mode(PRACTICE_MODE)


## Launches a Street Mini-Game mode inside Match (#482).
func start_mini_game(mode: MatchMode) -> Match:
	return _launch_mode(mode)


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


func _continue_franchise() -> void:
	if not _continue_summary.is_empty():
		open_franchise(_continue_summary["slot"])


func _quick_play() -> void:
	launch(exhibition.quick_play_config())


func _open_tutorial() -> void:
	start_tutorial()


func _open_exhibition() -> void:
	_buttons.visible = false
	exhibition.open()


func _close_exhibition() -> void:
	exhibition.visible = false
	_buttons.visible = true
	_focus_first()


func _open_mini_games() -> void:
	_buttons.visible = false
	mini_game_menu.open([JUMP_BALL_MODE, CRUSH_CARRIER_MODE])


func _close_mini_games() -> void:
	mini_game_menu.visible = false
	_buttons.visible = true
	_focus_first()


func _open_options() -> void:
	options.open()


## Opens the Dev Sandbox Lab (debug builds only).
func open_dev_lab() -> void:
	if dev_lab_handler.is_valid():
		dev_lab_handler.call()
		return
	get_tree().change_scene_to_file.call_deferred(SANDBOX_LAB_PATH)


func _open_dev_lab() -> void:
	open_dev_lab()


func _quit() -> void:
	if quit_handler.is_valid():
		quit_handler.call()
	else:
		get_tree().quit()


func _focus_first() -> void:
	_wire_focus()
	_exhibition_btn.grab_focus()


## Up on the first button goes to the last, down on the last to the first.
func _wire_focus() -> void:
	FocusWrap.wrap_vertical([_exhibition_btn, _quick_play_btn, _practice_btn, _mini_games_btn,
			_franchise_btn, _continue_btn, _tutorial_btn, _settings_btn, _dev_lab_btn, _quit_btn])


func _add_button(on_pressed: Callable) -> Button:
	var btn := Button.new()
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
	UiSfx.bind(btn)
	btn.pressed.connect(on_pressed)
	_button_list.add_child(btn)
	return btn


func _refresh_text() -> void:
	_title.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_TITLE"))
	_exhibition_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_EXHIBITION"))
	_quick_play_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_QUICK_PLAY"))
	_practice_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_PRACTICE"))
	_mini_games_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_MINI_GAMES"))
	_franchise_btn.text = String(TranslationServer.translate(&"FR_MENU_ENTRY"))
	if not _continue_summary.is_empty():
		var record := String(TranslationServer.translate(&"FR_RECORD")).format({
			"w": _continue_summary["wins"], "l": _continue_summary["losses"], "t": _continue_summary["ties"]})
		_continue_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_CONTINUE_FRANCHISE")).format({
			"team": _franchise_session.team_name(_continue_summary["team"]),
			"season": _continue_summary["season"], "record": record})
	_tutorial_btn.text = String(TranslationServer.translate(&"TUT_MENU_ENTRY"))
	_settings_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_SETTINGS"))
	_dev_lab_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_DEV_LAB"))
	_quit_btn.text = String(TranslationServer.translate(&"HUD_MENU_MAIN_QUIT"))


func _apply_sizes() -> void:
	var vp := get_viewport_rect().size
	var k := minf(maxf(vp.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX, maxf(vp.x, 1.0) / 1280.0)
	var title_px := maxi(tuning.min_font_px, roundi(tuning.headline_font_size * 1.4 * k))
	var btn_px := maxi(tuning.min_font_px, roundi(tuning.button_font_size * k))
	var gap := roundi(tuning.content_gap_px * 0.55 * k)
	_title.add_theme_font_size_override(&"font_size", title_px)
	_buttons.add_theme_constant_override(&"separation", gap)
	_button_list.add_theme_constant_override(&"separation", gap)
	var all_buttons: Array[Button] = [_exhibition_btn, _quick_play_btn, _practice_btn, _mini_games_btn,
			_franchise_btn, _continue_btn, _tutorial_btn, _settings_btn, _dev_lab_btn, _quit_btn]
	var visible_count := 0
	for btn: Button in all_buttons:
		if btn.visible:
			visible_count += 1
	var avail_h := maxf(vp.y * 0.90 - _title.get_combined_minimum_size().y - gap, 100.0)
	var btn_w := minf(tuning.button_min_size_px.x * 2.4 * k, vp.x * 0.88)
	var raw_btn_h := tuning.button_min_size_px.y * k
	var fit_btn_h := (avail_h - maxf(visible_count - 1, 0) * gap) / maxf(visible_count, 1)
	var btn_h := minf(raw_btn_h, maxf(float(btn_px) * 1.45, fit_btn_h))
	for btn: Button in all_buttons:
		btn.custom_minimum_size = Vector2(btn_w, btn_h)
		btn.add_theme_font_size_override(&"font_size", btn_px)
	var list_h := visible_count * btn_h + maxf(visible_count - 1, 0) * gap
	_scroll.custom_minimum_size = Vector2(btn_w, minf(list_h, avail_h))
	_buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
