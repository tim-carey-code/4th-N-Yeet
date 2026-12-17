# Captures the Franchise Draft tab at 1280x800 (issue #895) for the PR's
# Deck-readiness screenshots. Uses its own save folder, never the player's slots.
#
#   godot --path . --resolution 1280x800 res://scenes/dev/draft_room_capture.tscn -- out.png [focus_rows] [scout_steps]
#
# focus_rows moves the focus that many rows down the board; scout_steps scouts
# the focused prospect that many times first; a fourth argument "arm" presses A
# once on the focused row (the pick waits for a second press). Optional fifth
# and sixth arguments set the window size (default 1280 800). Needs a display
# (not --headless).
extends Node

const MENU_SCENE := "res://scenes/menus/franchise_menu.tscn"
const SaveServiceScript := preload("res://scripts/autoload/save_service.gd")
const SAVE_DIR := "user://capture_draft_room_saves"
const CONFIG_FILE := "user://capture_draft_room_config.tres"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "draft_room.png"
	var focus_rows := int(args[1]) if args.size() > 1 else 0
	var scout_steps := int(args[2]) if args.size() > 2 else 0
	var tree := get_tree()
	var root := tree.root
	var arm := args.size() > 3 and args[3] == "arm"
	var window := Vector2i(int(args[4]), int(args[5])) if args.size() > 5 else Vector2i(1280, 800)
	root.size = window
	var cfg := SaveConfig.new()
	cfg.slot_count = 3
	ResourceSaver.save(cfg, CONFIG_FILE)
	var service: Node = SaveServiceScript.new()
	service.config_path = CONFIG_FILE
	service.save_dir = SAVE_DIR
	root.add_child(service)
	service.load_config()
	var menu = (load(MENU_SCENE) as PackedScene).instantiate()
	menu.save_service = service
	menu.new_run_seed = 9
	menu.main_menu_handler = func() -> void: pass
	root.add_child(menu)
	await tree.process_frame
	menu.new_in_slot(0)
	menu.new_in_slot(0)
	menu.start_new_run()
	await tree.process_frame
	for i in focus_rows:
		var ev := InputEventAction.new()
		ev.action = &"ui_down"
		ev.pressed = true
		root.push_input(ev)
		await tree.process_frame
		ev = ev.duplicate()
		ev.pressed = false
		root.push_input(ev)
		await tree.process_frame
	var focused := root.gui_get_focus_owner()
	if scout_steps > 0 and menu.has_method("draft_scout_focused"):
		for i in scout_steps:
			menu.draft_scout_focused()
	focused = root.gui_get_focus_owner()
	if arm and focused is Button:
		(focused as Button).pressed.emit()
	for i in 30:
		await tree.process_frame
	print("focused: ", focused.name if focused != null else "none")
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out, " ", img.get_size())
	service.delete_slot(0)
	tree.quit()
