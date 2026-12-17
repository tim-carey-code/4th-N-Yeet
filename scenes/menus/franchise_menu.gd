# The Franchise screens (issue #195, docs/gdd/09), opened from the Main Menu.
#
# - Slots: the 3 save slots (SaveService). Continue, New (asks before it
#   overwrites) and Delete (asks first).
# - New franchise: team and difficulty, then the run starts and is saved.
# - Hub: header (team, season, phase, level, XP, attribute and scout points),
#   tabs (Schedule with Heat per game, Standings, Playoffs, Draft, Roster) and
#   the next step: play or sim the user's game, sim the other games, go to the
#   draft or move to the next phase. Every change autosaves (FranchiseSession).
#
# Playing a game launches the real match scene with both teams' kits, the
# user's side, both rosters (the user's franchise players, ratings and all), the
# game's Heat and opponent rating bonus; the final score and box score come back
# through Match.finished_handler, and leaving the match returns here
# (resume_slot) instead of to the Main Menu.
#
# Built in code like the other menus. Every string goes through
# translations/franchise.csv; text scales with the screen height so 1280x800
# and 1280x720 both fit, and every control is a focusable Button for a pad.
class_name FranchiseMenu
extends Control

enum View { SLOTS, NEW_RUN, HUB }
enum Tab { SCHEDULE, STANDINGS, PLAYOFFS, DRAFT, ROSTER, FREE_AGENTS, TROPHY, DEPTH }
enum DraftSort { OVERALL, AGE, ARCHETYPE, NAME }

const DEFAULT_TUNING := preload("res://data/ui/end_of_game_tuning.tres")
const OVERALL_WEIGHTS := preload("res://data/players/overall_weights.tres")
const MATCH_SCENE := preload("res://scenes/match/match.tscn")
const MAIN_MENU_PATH := "res://scenes/menus/main_menu.tscn"
const FRANCHISE_PATH := "res://scenes/menus/franchise_menu.tscn"
## The stat table's text is this share of the body size (issue #380).
const TABLE_FONT_SHARE := 0.8
## Columns of the compact rating upgrade grid (#419).
const UPGRADE_COLUMNS := 5
const DRAFT_SORT_LABELS: Array[StringName] = [&"FR_DRAFT_SORT_OVERALL", &"FR_DRAFT_SORT_AGE",
	&"FR_DRAFT_SORT_ARCHETYPE", &"FR_DRAFT_SORT_NAME"]

## Set before this scene loads to open that slot's hub (a match coming back).
static var resume_slot := -1

@export var tuning: EndOfGameTuning = DEFAULT_TUNING
## The save store. Null means the SaveService autoload.
var save_service: Node = null
## Called with the Match node instead of switching scenes (tests).
var launch_handler: Callable = Callable()
## Called instead of going back to the Main Menu scene (tests).
var main_menu_handler: Callable = Callable()
## Seed for a new run. 0: a random one.
var new_run_seed := 0

var session: FranchiseSession
var view: View = View.SLOTS
var tab: Tab = Tab.SCHEDULE
## Player shown on the Roster tab.
var selected_player := 0
var _draft_sort := DraftSort.OVERALL
var _draft_sort_ascending := false
var _draft_preview_id := -1
var _depth_side := Formation.Side.OFFENSE
var _depth_selection := -1

var _new_slot := 0
var _new_team := 0
var _new_difficulty := 0
## Slot whose Delete / New was pressed once and waits for the confirm press.
var _armed_delete := -1
var _armed_new := -1
## Roster action waiting on Confirm / Cancel: "" (none), "cut" or "respec".
var _pending_action := ""
var _pending_index := -1
var _pending_opener := ""
## Game ID waiting on Quick Sim / Watch Game / Cancel (-1 if none).
var _sim_choice_game_id := -1
var _message := ""

var _theme: Theme
var _plate: PanelContainer
var _slammed_view: int = -1
var _title: Label
var _header: Label
var _progress: Label
var _tabs: HBoxContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _draft_preview: PanelContainer
var _portrait: PlayerPortrait
var _portrait_name: Label
var _portrait_measurements: Label
var _combine_results: Label
var _combine_badge: Label
var _status: Label
var _actions: HBoxContainer


func _ready() -> void:
	if save_service == null:
		save_service = get_node_or_null(^"/root/SaveService")
	session = FranchiseSession.new(save_service)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()
	get_viewport().size_changed.connect(_apply_sizes)
	_apply_sizes()
	if resume_slot >= 0:
		var s := resume_slot
		resume_slot = -1
		if session.load_run(s):
			view = View.HUB
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _content != null:
		refresh()


# --- Public actions (buttons call these; tests too) ---

func open_slots() -> void:
	view = View.SLOTS
	_draft_preview_id = -1
	_armed_delete = -1
	_armed_new = -1
	_sim_choice_game_id = -1
	refresh()


func continue_slot(slot: int) -> bool:
	if not session.load_run(slot):
		return false
	view = View.HUB
	tab = Tab.SCHEDULE
	_sim_choice_game_id = -1
	_message = ""
	refresh()
	return true


## New on a slot. An existing save needs a second press to overwrite.
func new_in_slot(slot: int) -> void:
	var summary := session.slot_summary(slot)
	if summary["status"] != FranchiseSession.SLOT_EMPTY and _armed_new != slot:
		_armed_new = slot
		_armed_delete = -1
		refresh()
		return
	_armed_new = -1
	_new_slot = slot
	_new_team = 0
	var diffs := session.difficulty_ids()
	_new_difficulty = maxi(diffs.find(session.tuning.difficulty_levels.default_id), 0)
	view = View.NEW_RUN
	refresh()


## Delete on a slot: the first press arms it, the second deletes.
func delete_slot(slot: int) -> void:
	if _armed_delete != slot:
		_armed_delete = slot
		_armed_new = -1
		refresh()
		return
	_armed_delete = -1
	session.delete_run(slot)
	refresh()


func step_new_team(direction: int) -> void:
	_new_team = posmod(_new_team + direction, session.team_ids().size())
	refresh()


func step_new_difficulty(direction: int) -> void:
	_new_difficulty = posmod(_new_difficulty + direction, session.difficulty_ids().size())
	refresh()


func start_new_run() -> bool:
	var seed_value := new_run_seed if new_run_seed != 0 else randi_range(1, 1 << 30)
	if not session.new_run(_new_slot, session.team_ids()[_new_team],
			session.difficulty_ids()[_new_difficulty], seed_value):
		_message = _t(&"FR_MSG_SAVE_FAILED").format({"err": session.last_save_error})
		refresh()
		return false
	view = View.HUB
	tab = Tab.DRAFT if session.state.active_draft() != null else Tab.SCHEDULE
	_sim_choice_game_id = -1
	_message = ""
	refresh()
	return true


func show_tab(p_tab: Tab) -> void:
	var from_depth := tab == Tab.DEPTH
	tab = p_tab
	_pending_action = ""
	_sim_choice_game_id = -1
	_depth_selection = -1
	if from_depth:
		_message = ""
	refresh()
	if tab == Tab.DEPTH:
		_restore_focus(&"DepthOffense" if _depth_side == Formation.Side.OFFENSE else &"DepthDefense")
	elif from_depth and tab == Tab.ROSTER:
		_restore_focus(&"OpenDepthChart")


## Launches the match scene for the user's game. Returns the Match (null if
## the game isn't the user's).
func play_game(game_id: int) -> Match:
	return _launch_game(game_id, false)


## Launches the match scene for the user's game in CPU vs. CPU spectator mode
## (`human_team = -1`). Returns the Match (null if the game isn't the user's).
func watch_game(game_id: int) -> Match:
	return _launch_game(game_id, true)


func _launch_game(game_id: int, watch: bool) -> Match:
	var cfg := session.match_config(game_id)
	if cfg.is_empty():
		return null
	var game := MATCH_SCENE.instantiate() as Match
	game.setup = cfg["setup"]
	game.human_team = -1 if watch else int(cfg["human_team"])
	game.heat_d = cfg["heat_d"]
	game.difficulty = StringName(session.state.difficulty_id)
	var rosters: Array[TeamRoster] = []
	for r: TeamRoster in cfg["rosters"]:
		rosters.append(r)
	game.team_rosters = rosters
	game.franchise_opponent_bonus = cfg["opponent_bonus"]
	game.seed_value = cfg["seed"]
	game.allow_rematch = false
	var run := session
	var slot := session.slot
	game.finished_handler = func(score_0: int, score_1: int, stats: MatchStats) -> void:
		run.record_match(game_id, score_0, score_1, stats)
	resume_slot = slot
	if launch_handler.is_valid():
		launch_handler.call(game)
		return game
	var tree := get_tree()
	game.main_menu_handler = func() -> void:
		FranchiseMenu.resume_slot = slot
		tree.change_scene_to_file.call_deferred(FRANCHISE_PATH)
	tree.root.add_child(game)
	tree.current_scene = game
	queue_free()
	return game


func sim_user_game(game_id: int) -> bool:
	var ok := session.sim_user_game(game_id)
	_after_change(ok)
	return ok


func sim_others() -> int:
	var n := session.sim_others()
	_after_change(n > 0)
	return n


func advance() -> bool:
	var ok := session.advance()
	if ok and session.state.active_draft() != null:
		tab = Tab.DRAFT
	_after_change(ok)
	return ok


func go_to_main_menu() -> void:
	if main_menu_handler.is_valid():
		main_menu_handler.call()
		return
	get_tree().change_scene_to_file.call_deferred(MAIN_MENU_PATH)


func get_content() -> VBoxContainer:
	return _content


func get_actions() -> HBoxContainer:
	return _actions


func get_tabs() -> HBoxContainer:
	return _tabs


## Every Label and Button text on screen (tests read the screen through this).
func visible_texts() -> PackedStringArray:
	var out := PackedStringArray()
	_collect_texts(self, out)
	return out


# --- Building ---

func _build() -> void:
	_theme = Theme.new()
	theme = _theme
	var bg := ColorRect.new()
	bg.name = "Backdrop"
	bg.color = MoltenSteel.TOKENS.soot
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.name = "Margin"
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	var box := VBoxContainer.new()
	box.name = "Box"
	_plate = PanelContainer.new()
	_plate.name = "Plate"
	margin.add_child(_plate)
	_plate.add_child(box)
	_title = _label(&"Title")
	_title.theme_type_variation = MoltenSteel.HEADLINE
	box.add_child(_title)
	_header = _label(&"Header")
	box.add_child(_header)
	_progress = _label(&"Progress")
	box.add_child(_progress)
	_tabs = HBoxContainer.new()
	_tabs.name = "Tabs"
	box.add_child(_tabs)
	var main := HBoxContainer.new()
	main.name = "Main"
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(main)
	_scroll = ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = true
	main.add_child(_scroll)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content)
	_build_draft_preview(main)
	_status = _label(&"Status")
	_status.theme_type_variation = MoltenSteel.MOLTEN
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_actions = HBoxContainer.new()
	_actions.name = "Actions"
	_actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_actions)


func _build_draft_preview(parent: Container) -> void:
	_draft_preview = PanelContainer.new()
	_draft_preview.name = "DraftPreview"
	_draft_preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_draft_preview.hide()
	parent.add_child(_draft_preview)
	var details := VBoxContainer.new()
	_draft_preview.add_child(details)
	_portrait = PlayerPortrait.new()
	_portrait.name = "Portrait"
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_child(_portrait)
	_portrait_name = _label(&"ProspectName")
	_portrait_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_portrait_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(_portrait_name)
	_portrait_measurements = _label(&"Measurements")
	_portrait_measurements.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	details.add_child(_portrait_measurements)
	_combine_results = _label(&"CombineResults")
	_combine_results.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combine_results.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_child(_combine_results)
	_combine_badge = _label(&"CombineBadge")
	_combine_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_combine_badge.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_combine_badge.theme_type_variation = MoltenSteel.MOLTEN
	_combine_badge.hide()
	details.add_child(_combine_badge)


## Rebuilds the screen for the current view, keeping focus on the same button
## when it still exists.
func refresh() -> void:
	if _content == null:
		return
	var focused := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	var focus_name := focused.name if focused != null and is_ancestor_of(focused) else &""
	for c: Container in [_tabs, _content, _actions]:
		for child in c.get_children():
			c.remove_child(child)
			child.queue_free()
	_header.text = ""
	_progress.text = ""
	_draft_preview.hide()
	_portrait_name.text = ""
	_portrait_measurements.text = ""
	match view:
		View.SLOTS:
			_build_slots()
		View.NEW_RUN:
			_build_new_run()
		View.HUB:
			_build_hub()
	_status.text = _message
	_status.visible = _message != ""
	_header.visible = _header.text != ""
	_progress.visible = _progress.text != ""
	_tabs.visible = _tabs.get_child_count() > 0
	_apply_sizes()
	_wrap_focus()
	if is_inside_tree():
		_restore_focus(focus_name)
		if _slammed_view != view:
			_slammed_view = view
			UiFx.slam_in(_plate)


func _build_slots() -> void:
	_title.text = _t(&"FR_TITLE")
	for slot in session.slot_count():
		var summary := session.slot_summary(slot)
		var row := _row(_content, "Slot%d" % slot)
		var info := _label(&"Info")
		info.text = "%s · %s" % [_t(&"FR_SLOT").format({"n": slot + 1}), _slot_text(summary)]
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		if summary["status"] == FranchiseSession.SLOT_FRANCHISE:
			_button(row, "Continue%d" % slot, _t(&"FR_CONTINUE"), continue_slot.bind(slot))
		var new_text := _t(&"FR_CONFIRM_OVERWRITE") if _armed_new == slot else _t(&"FR_NEW")
		_button(row, "New%d" % slot, new_text, new_in_slot.bind(slot))
		if summary["status"] != FranchiseSession.SLOT_EMPTY:
			var del_text := _t(&"FR_CONFIRM_DELETE") if _armed_delete == slot else _t(&"FR_DELETE")
			_button(row, "Delete%d" % slot, del_text, delete_slot.bind(slot))
	_button(_actions, "Back", _t(&"FR_BACK"), go_to_main_menu)


func _build_new_run() -> void:
	_title.text = _t(&"FR_NEW_TITLE")
	_header.text = _t(&"FR_SLOT").format({"n": _new_slot + 1})
	var team_row := OptionRow.new()
	team_row.name = "TeamRow"
	team_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(team_row)
	team_row.set_texts(_t(&"FR_NEW_TEAM"), session.team_name(session.team_ids()[_new_team]))
	team_row.stepped.connect(func(direction: int, _wrap: bool) -> void: step_new_team(direction))
	var diff_row := OptionRow.new()
	diff_row.name = "DifficultyRow"
	diff_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_child(diff_row)
	var diff_id: StringName = session.difficulty_ids()[_new_difficulty]
	diff_row.set_texts(_t(&"FR_NEW_DIFFICULTY"), session.tuning.difficulty_levels.profile(diff_id).display_name)
	diff_row.stepped.connect(func(direction: int, _wrap: bool) -> void: step_new_difficulty(direction))
	_button(_actions, "Start", _t(&"FR_NEW_START"), start_new_run)
	_button(_actions, "Back", _t(&"FR_BACK"), open_slots)


func _build_hub() -> void:
	var s := session.state
	var p := s.progress
	_title.text = _t(&"FR_TITLE")
	_header.text = _t(&"FR_HUB_HEADER").format({"team": session.team_name(s.user_team),
		"season": s.season, "phase": _phase_text(s.phase)})
	_progress.text = _t(&"FR_HUB_PROGRESS").format({"level": p.level, "xp": p.xp_into_level,
		"next": s.tuning.xp_for_level(p.level), "points": p.unspent_points, "scout": p.scout_points})
	for t in [[Tab.SCHEDULE, &"FR_TAB_SCHEDULE"], [Tab.STANDINGS, &"FR_TAB_STANDINGS"],
			[Tab.PLAYOFFS, &"FR_TAB_PLAYOFFS"], [Tab.DRAFT, &"FR_TAB_DRAFT"], [Tab.ROSTER, &"FR_TAB_ROSTER"],
			[Tab.DEPTH, &"FR_DEPTH_TITLE"], [Tab.FREE_AGENTS, &"FR_TAB_FREE_AGENTS"], [Tab.TROPHY, &"FR_TAB_TROPHY"]]:
		var btn := _button(_tabs, "Tab%d" % t[0], _t(t[1]), show_tab.bind(t[0]))
		_mark_current(btn, t[0] == tab)
	match tab:
		Tab.SCHEDULE:
			_build_schedule()
		Tab.STANDINGS:
			_build_standings()
		Tab.PLAYOFFS:
			_build_playoffs()
		Tab.DRAFT:
			_build_draft()
		Tab.ROSTER:
			_build_roster()
		Tab.DEPTH:
			_title.text = _t(&"FR_DEPTH_TITLE")
			var last := _build_depth_chart()
			var back := _button(_actions, "Back", _t(&"FR_BACK"), show_tab.bind(Tab.ROSTER))
			last.focus_neighbor_bottom = last.get_path_to(back)
			back.focus_neighbor_top = back.get_path_to(last)
			return
		Tab.FREE_AGENTS:
			_build_free_agents()
		Tab.TROPHY:
			_build_trophy()
	_build_hub_actions()


func _build_hub_actions() -> void:
	match session.next_action():
		FranchiseSession.Action.DRAFT_PICK:
			_button(_actions, "GoDraft", _t(&"FR_ACT_DRAFT"), show_tab.bind(Tab.DRAFT))
		FranchiseSession.Action.DRAFT_CUT:
			_button(_actions, "GoCut", _t(&"FR_ACT_CUT"), show_tab.bind(Tab.ROSTER))
		FranchiseSession.Action.PLAY:
			var g := session.next_user_game()
			var gid := int(g["id"])
			if _sim_choice_game_id == gid:
				var prompt := _label(&"SimChoicePrompt")
				prompt.text = _t(&"FR_SIM_CHOICE")
				_actions.add_child(prompt)
				_button(_actions, "QuickSim", _t(&"FR_QUICK_SIM"), func() -> void:
					_sim_choice_game_id = -1
					sim_user_game(gid))
				_button(_actions, "WatchGame", _t(&"FR_WATCH_GAME"), func() -> void:
					_sim_choice_game_id = -1
					watch_game(gid))
				_button(_actions, "SimCancel", _t(&"FR_CANCEL"), _close_sim_choice)
				return
			_button(_actions, "Play", _t(&"FR_ACT_PLAY").format({"game": _game_title(g).to_upper()}),
				func() -> void: play_game(gid))
			_button(_actions, "SimMine", _t(&"FR_ACT_SIM_MINE"), _open_sim_choice.bind(gid))
		FranchiseSession.Action.SIM_OTHERS:
			_button(_actions, "SimOthers", _t(&"FR_ACT_SIM_OTHERS"), sim_others)
		FranchiseSession.Action.ADVANCE:
			var key: String = "FR_ACT_ADVANCE_%s" % FranchiseState.Phase.keys()[session.state.phase]
			_button(_actions, "Advance", _t(key), advance)
	_button(_actions, "MainMenu", _t(&"FR_ACT_MAIN_MENU"), go_to_main_menu)


func _build_schedule() -> void:
	var s := session.state
	for g in session.user_games():
		var row := _row(_content, "Game%d" % int(g["id"]))
		var when := _label(&"When")
		when.text = _kind_text(g)
		row.add_child(when)
		var opp := _label(&"Opponent")
		opp.text = _game_title(g)
		opp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(opp)
		var heat := _label(&"Heat")
		var d := s.heat_d(g)
		heat.text = "%s · %s" % [_t(&"FR_HEAT").format({"heat": roundi(d * 100.0),
			"level": session.heat_level_name(d)}),
			_t(&"FR_OPP_BONUS").format({"bonus": s.opponent_rating_bonus(g)})]
		row.add_child(heat)
		var result := _label(&"Result")
		result.text = _result_text(g)
		row.add_child(result)
		# A focusable cell so a pad can scroll the list.
		when.focus_mode = Control.FOCUS_NONE
		_focus_stub(row, "Focus%d" % int(g["id"]))


func _build_standings() -> void:
	var head := _row(_content, "Head")
	for text in [_t(&"FR_COL_TEAM"), _t(&"FR_COL_RECORD"), _t(&"FR_COL_PF"), _t(&"FR_COL_PA")]:
		var l := _label(&"Col")
		l.text = text
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(l)
	var i := 0
	for r in session.state.standings():
		i += 1
		var row := _row(_content, "Team%d" % i)
		var cells := ["%d. %s" % [i, session.team_name(r["team"])],
			_t(&"FR_RECORD").format({"w": r["wins"], "l": r["losses"], "t": r["ties"]}),
			str(r["points_for"]), str(r["points_against"])]
		for text in cells:
			var l := _label(&"Cell")
			l.text = text
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if r["team"] == session.state.user_team:
				l.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.molten_amber)
			row.add_child(l)


func _build_playoffs() -> void:
	var s := session.state
	if s.seeds.is_empty():
		_text_line(_t(&"FR_PLAYOFFS_NONE").format({"n": s.tuning.playoff_teams}))
		return
	var bracket := _bracket_view()
	bracket.build_bracket(s, session.team_name)


## The Trophy Room tab: all-time record, titles and past seasons (issue #302).
func _build_trophy() -> void:
	_bracket_view().build_trophy_room(session.state, session.team_name)


func _bracket_view() -> FranchiseBracket:
	var view := FranchiseBracket.new()
	view.name = "Bracket"
	view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view.accent_color = MoltenSteel.TOKENS.molten_amber
	_content.add_child(view)
	return view


func _build_draft() -> void:
	var s := session.state
	var draft := s.active_draft()
	if draft == null:
		_text_line(_t(&"FR_DRAFT_NONE"))
		return
	var kind_key := &"FR_DRAFT_STREET" if draft.kind == FranchiseDraft.STREET else &"FR_DRAFT_ROOKIE"
	_text_line(_t(kind_key).format({"pick": draft.picks.size() + 1, "total": draft.total_picks()}))
	var full := s.roster.size() >= s.tuning.roster_cap
	_text_line(_t(&"FR_DRAFT_NEED_CUT").format({"cap": s.tuning.roster_cap}) if full
		else _t(&"FR_DRAFT_ON_CLOCK").format({"size": s.roster.size(), "cap": s.tuning.roster_cap}))
	var sorting := _row(_content, "DraftSort")
	var criterion := OptionRow.new()
	criterion.name = "DraftSortCriterion"
	sorting.add_child(criterion)
	criterion.set_texts(_t(&"FR_DRAFT_SORT_BY"), _t(DRAFT_SORT_LABELS[_draft_sort]))
	criterion.stepped.connect(func(direction: int, _wrap: bool) -> void:
		_draft_sort = posmod(int(_draft_sort) + direction, DraftSort.size()) as DraftSort
		refresh())
	var direction_key := &"FR_DRAFT_SORT_ASC" if _draft_sort_ascending else &"FR_DRAFT_SORT_DESC"
	_button(sorting, "DraftSortDirection", _t(direction_key), func() -> void:
		_draft_sort_ascending = not _draft_sort_ascending
		refresh())
	var board := _draft_board(draft.unpicked())
	var preview: FranchiseProspects.Prospect = null
	for entry in board:
		var p: FranchiseProspects.Prospect = entry["prospect"]
		var row := _row(_content, "Prospect%d" % p.id)
		var lo_hi: Array[int] = entry["range"]
		var grade := p.estimated_grade_range(s.tuning)
		var description := _t(&"FR_DRAFT_PROSPECT").format({"name": p.display_name(),
			"arch": entry["archetype"], "age": p.age, "lo": lo_hi[0], "hi": lo_hi[1],
			"grade": grade if grade != "" else _t(&"FR_GRADE_UNKNOWN")})
		var show := _show_draft_prospect.bind(p)
		var info := _button(row, "Preview%d" % p.id, description, show)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = HORIZONTAL_ALIGNMENT_LEFT
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.focus_entered.connect(show)
		var scout := _button(row, "Scout%d" % p.id, _t(&"FR_SCOUT").format({"cost": s.tuning.scout_cost_per_step}),
			func() -> void: _after_change(session.draft_scout(p.id)))
		scout.disabled = s.progress.scout_points < s.tuning.scout_cost_per_step or not p.can_scout(s.tuning)
		scout.focus_entered.connect(show)
		var pick := _button(row, "Pick%d" % p.id, _t(&"FR_PICK"),
			func() -> void: _after_change(session.draft_pick(p.id)))
		pick.disabled = full
		pick.focus_entered.connect(show)
		if preview == null or p.id == _draft_preview_id:
			preview = p
	if preview != null:
		_show_draft_prospect(preview)


func _show_draft_prospect(prospect: FranchiseProspects.Prospect) -> void:
	_draft_preview_id = prospect.id
	_portrait_name.text = prospect.display_name().strip_edges()
	_portrait_measurements.text = _t(&"FR_DRAFT_MEASUREMENTS").format({
		"feet": floori(prospect.height_in / 12.0), "inches": prospect.height_in % 12,
		"weight": prospect.weight_lb})
	var combine_seed := session.state.seed_value if session != null and session.state != null else 1
	var combine := DraftCombine.evaluate(prospect, combine_seed)
	_combine_results.text = "\n".join([
		_t(&"FR_COMBINE_DASH").format({"time": "%.2f" % combine["forty_s"]}),
		_t(&"FR_COMBINE_VERTICAL").format({"height": "%.1f" % combine["vertical_in"]}),
		_t(&"FR_COMBINE_SHUTTLE").format({"time": "%.2f" % combine["shuttle_s"]}),
		_t(&"FR_COMBINE_BENCH").format({"reps": combine["bench_reps"]}),
	])
	var badge: StringName = combine["standout"]
	_combine_badge.text = _t(&"FR_COMBINE_BADGE_%s" % badge) if badge != &"" else ""
	_combine_badge.visible = badge != &""
	_portrait.set_player(prospect.height_in, prospect.weight_lb, prospect.skin_tone, prospect.hair_style,
		prospect.hair_color, prospect.wears_helmet, prospect.jersey)
	_draft_preview.show()


## Order by information already shown on the board. Overall uses twice the
## midpoint of the displayed rating range so half points compare exactly.
func _draft_board(prospects: Array[FranchiseProspects.Prospect]) -> Array[Dictionary]:
	var board: Array[Dictionary] = []
	for p in prospects:
		var rating_range := _range_summary(p)
		var archetype := _t(&"FR_ARCH_%d" % p.archetype)
		var player_name := p.display_name().to_lower()
		var key: Variant = rating_range[0] + rating_range[1]
		match _draft_sort:
			DraftSort.AGE: key = p.age
			DraftSort.ARCHETYPE: key = archetype.to_lower()
			DraftSort.NAME: key = player_name
		board.append({"prospect": p, "range": rating_range, "archetype": archetype,
			"sort_key": key, "name": player_name, "id": p.id})
	board.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["sort_key"] != b["sort_key"]:
			return a["sort_key"] < b["sort_key"] if _draft_sort_ascending else a["sort_key"] > b["sort_key"]
		return a["name"] < b["name"] if a["name"] != b["name"] else a["id"] < b["id"])
	return board


## Roster detail sections, matching the PlayerData export groups (issue #301).
const RATING_GROUPS: Array[Dictionary] = [
	{"id": &"athletic", "ratings": [&"speed", &"acceleration", &"agility", &"strength", &"jumping", &"stamina"]},
	{"id": &"ball_skills", "ratings": [&"catching", &"carrying", &"throw_power", &"throw_accuracy"]},
	{"id": &"moves", "ratings": [&"elusiveness", &"break_tackle", &"wall_game"]},
	{"id": &"line_defense", "ratings": [&"blocking", &"tackling", &"hit_power", &"coverage", &"pass_rush"]},
	{"id": &"mental_flair", "ratings": [&"awareness", &"style"]},
]


func _build_roster() -> void:
	var s := session.state
	selected_player = clampi(selected_player, 0, maxi(s.roster.size() - 1, 0))
	if s.roster.is_empty():
		_text_line(_t(&"FR_ROSTER_EMPTY"))
		return
	_button(_content, "OpenDepthChart", _t(&"FR_DEPTH_TITLE"), show_tab.bind(Tab.DEPTH))
	if not s.last_retired.is_empty():
		_text_line(_t(&"FR_RETIRED").format({"names": ", ".join(s.last_retired)}))
	if s.recruit_player != null:
		_text_line(_t(&"FR_RECRUIT_OFFER").format({"name": s.recruit_player.display_name(),
			"team": session.team_name(s.recruit_team), "avg": FranchiseSession.player_average(s.recruit_player)}))
		var offer := _row(_content, "Recruit")
		for i in range(s.starters_count(), s.roster.size()):
			_button(offer, "Swap%d" % i, _t(&"FR_RECRUIT_SWAP").format({"out": s.roster[i].display_name(),
					"name": s.recruit_player.display_name()}),
				func() -> void: _after_change(session.recruit_swap(i)))
		_button(offer, "Decline", _t(&"FR_RECRUIT_DECLINE"), func() -> void:
			session.decline_recruit()
			_after_change(true))
	_build_confirm_row(s)
	_stat_header(false, true)
	# The same players as PlayerData, in roster order, so rows can show positions.
	var table_players := session.depth_roster().players
	for i in s.roster.size():
		var p := s.roster[i]
		var row := _row(_content, "Player%d" % i)
		var tip := _t(&"FR_ROSTER_PLAYER").format({"jersey": p.jersey, "name": p.display_name(),
			"age": p.age, "avg": FranchiseSession.player_average(p)})
		var bench := i >= s.starters_count()
		if bench:
			tip += " · " + _t(&"FR_BENCH")
		if p.final_season:
			tip += " · " + _t(&"FR_FINAL_SEASON")
		var best := maxi(table_players[i].overall_offense(OVERALL_WEIGHTS), table_players[i].overall_defense(OVERALL_WEIGHTS))
		var btn := _stat_row(row, "Select%d" % i, table_players[i], -1, "", str(best), i == selected_player, bench, func() -> void:
			selected_player = i
			refresh())
		btn.tooltip_text = tip
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cut := _button(row, "Cut%d" % i, _t(&"FR_CUT"), _ask_confirm.bind("cut", i, "Cut%d" % i))
		cut.custom_minimum_size.x = _cut_column_px()
		cut.disabled = s.roster.size() <= s.starters_count()
	if s.roster.is_empty():
		return
	var sel := s.roster[selected_player]
	_text_line(_t(&"FR_PLAYER_DETAIL").format({"name": sel.display_name(), "avg": FranchiseSession.player_average(sel),
		"potential": sel.potential, "spent": sel.spent_points, "unspent": s.progress.unspent_points}))
	var status := PackedStringArray()
	if selected_player >= s.starters_count():
		status.append(_t(&"FR_BENCH"))
	if sel.final_season:
		status.append(_t(&"FR_FINAL_SEASON"))
	status.append(_t(&"FR_HAND_LEFT" if sel.dominant_hand == PlayerData.Hand.LEFT else &"FR_HAND_RIGHT"))
	_text_line(" · ".join(status))
	# The table above shows 15 ratings; the other few go in one line (#419), so
	# the old grouped dump is gone.
	var hidden := PackedStringArray()
	for r in PlayerData.RATING_NAMES:
		if not PlayerStatTable.shows_rating(r):
			hidden.append(_t(&"FR_RATING_LINE").format({
				"rating": _t(&"FR_RATING_%s" % String(r).to_upper()), "value": sel.get_rating(r)}))
	_text_line(" · ".join(hidden))
	# Raising a rating needs team points: the controls appear only while there are
	# points to spend, in one compact grid, in the old group order.
	if s.progress.unspent_points > 0:
		var grid := GridContainer.new()
		grid.name = "Upgrades"
		grid.columns = UPGRADE_COLUMNS
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_content.add_child(grid)
		for group in RATING_GROUPS:
			for r in group["ratings"]:
				var cost := FranchiseProgression.raise_cost(sel.get_rating(r), s.tuning)
				var raise := _button(grid, "Raise_%s" % r, _t(&"FR_RAISE_RATING").format({
						"rating": _t(&"FR_RATING_%s" % String(r).to_upper()), "value": sel.get_rating(r),
						"cost": cost}), func() -> void: _after_change(session.raise_rating(selected_player, r)))
				raise.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				raise.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				raise.disabled = s.progress.unspent_points < cost \
					or sel.get_rating(r) + 1 > FranchiseProgression.rating_ceiling(sel, s.tuning)
	# Respec only matters once points are spent on this player.
	if sel.spent_points > 0:
		var respec := _button(_content, "Respec", _t(&"FR_RESPEC").format({"levels": s.tuning.respec_level_cost}),
			_ask_confirm.bind("respec", selected_player, "Respec"))
		respec.disabled = s.progress.level - s.tuning.respec_level_cost < 1


## The Free Agents pool (issue #266): cut players, undrafted prospects and
## low-tier depth, each with a Sign button while the roster has room.
func _build_depth_chart() -> Button:
	var sides := _row(_content, "DepthSides")
	var offense := _button(sides, "DepthOffense", _t(&"FR_DEPTH_OFFENSE"),
			_select_depth_side.bind(Formation.Side.OFFENSE))
	var defense := _button(sides, "DepthDefense", _t(&"FR_DEPTH_DEFENSE"),
			_select_depth_side.bind(Formation.Side.DEFENSE))
	offense.focus_neighbor_right = offense.get_path_to(defense)
	defense.focus_neighbor_left = defense.get_path_to(offense)
	var active := offense if _depth_side == Formation.Side.OFFENSE else defense
	_mark_current(offense, active == offense)
	_mark_current(defense, active == defense)
	offense.focus_neighbor_left = offense.get_path_to(defense)
	defense.focus_neighbor_right = defense.get_path_to(offense)
	var roster := session.depth_roster()
	if roster.players.is_empty():
		_text_line(_t(&"FR_DEPTH_EMPTY"))
		return active
	_text_line(_t(&"FR_DEPTH_PICK_FIRST" if _depth_selection < 0 else &"FR_DEPTH_PICK_SECOND"))

	var formation := session.depth_formation(_depth_side)
	if formation == null:
		return active
	var order := roster.depth_order(formation)
	var previous: Button = active
	_stat_header(true, false, _depth_side)
	var roles: Array = []
	for i in order.size():
		roles.append(String(formation.slots[i].role) if i < formation.slot_count() else "")
	# Starters list in the issue's order (#437); `i` stays the real slot index.
	for i in PlayerStatTable.display_order(roles, _depth_side):
		if order[i] < 0:
			continue
		var player := roster.players[order[i]]
		var role := String(formation.slots[i].role) if i < formation.slot_count() else ""
		var selected := i == _depth_selection
		var row := _stat_row(_content, "DepthSlot%d" % i, player, _depth_side, _depth_role_text(role, selected),
				str(_depth_overall(role, player)), selected, i >= formation.slot_count(),
				_select_depth_slot.bind(i, formation.slot_count()))
		row.tooltip_text = _depth_row_text(role, player)
		previous.focus_neighbor_bottom = previous.get_path_to(row)
		row.focus_neighbor_top = row.get_path_to(previous)
		if previous == active:
			var other := defense if active == offense else offense
			other.focus_neighbor_bottom = other.get_path_to(row)
		previous = row
	return previous


## The Depth Chart's ROLE cell: the slot's name, or Bench, with a marker on the
## row picked for a swap.
func _depth_role_text(role: String, selected: bool) -> String:
	var text := _t(&"FR_BENCH")
	if role != "":
		var key := StringName("FR_DEPTH_ROLE_" + role)
		text = _t(key)
		if text == String(key):
			text = role
	return ("> " if selected else "") + text


## A player's overall at a Depth Chart slot (the side's position when benched).
func _depth_overall(role: String, player: PlayerData) -> int:
	var position := player.offense_position if _depth_side == Formation.Side.OFFENSE else player.defense_position
	if role != "":
		var slot_position := StringName(role.rstrip("0123456789"))
		if player.overall(slot_position, OVERALL_WEIGHTS) > 0:
			position = slot_position
	return player.overall(position, OVERALL_WEIGHTS)


func _depth_row_text(role: String, player: PlayerData) -> String:
	var role_name := _t(&"FR_BENCH")
	var position := player.offense_position if _depth_side == Formation.Side.OFFENSE else player.defense_position
	if role != "":
		var key := StringName("FR_DEPTH_ROLE_" + role)
		role_name = _t(key)
		if role_name == String(key):
			role_name = role
		position = StringName(role.rstrip("0123456789"))
	var overall := player.overall(position, OVERALL_WEIGHTS)
	if overall == 0:
		position = player.offense_position if _depth_side == Formation.Side.OFFENSE else player.defense_position
		overall = player.overall(position, OVERALL_WEIGHTS)
	var weights: Dictionary = OVERALL_WEIGHTS.weights.get(position, {})
	var stats := weights.keys()
	stats.sort_custom(func(a: StringName, b: StringName) -> bool: return weights[a] > weights[b])
	var details := PackedStringArray()
	for rating: StringName in stats.slice(0, 2):
		details.append(_t(&"FR_RATING_LINE").format({
			"rating": _t(StringName("FR_RATING_" + String(rating).to_upper())),
			"value": player.get_rating(rating)}))
	return _t(&"FR_DEPTH_ROW").format({"role": role_name, "jersey": player.jersey,
		"name": player.display_name().strip_edges(), "overall": overall, "stats": " · ".join(details)})


func _select_depth_side(side: Formation.Side) -> void:
	_depth_side = side
	_depth_selection = -1
	_message = ""
	refresh()


func _select_depth_slot(index: int, field_slots: int) -> void:
	_message = ""
	if _depth_selection == index:
		_depth_selection = -1
	elif _depth_selection < 0:
		_depth_selection = index
	elif mini(_depth_selection, index) >= field_slots:
		_depth_selection = index
	else:
		if not session.swap_depth(_depth_side, _depth_selection, index):
			_message = _t(&"FR_DEPTH_SAVE_FAILED")
		_depth_selection = -1
	refresh()


func _build_free_agents() -> void:
	var s := session.state
	var full := s.roster.size() >= s.tuning.roster_cap
	var drafting := s.active_draft() != null
	if s.free_agents.is_empty():
		_text_line(_t(&"FR_FA_DRAFT") if drafting else _t(&"FR_FA_NONE"))
		return
	_text_line(_t(&"FR_FA_DRAFT") if drafting
		else _t(&"FR_FA_FULL").format({"cap": s.tuning.roster_cap}) if full
		else _t(&"FR_FA_ROOM").format({"size": s.roster.size(), "cap": s.tuning.roster_cap}))
	for i in s.free_agents.size():
		var p := s.free_agents[i]
		var row := _row(_content, "FreeAgent%d" % i)
		var info := _label(&"Info")
		info.text = _t(&"FR_FA_PLAYER").format({"name": p.display_name(),
			"arch": _t(&"FR_ARCH_%d" % p.archetype), "age": p.age,
			"avg": FranchiseSession.player_average(p), "best": _best_ratings_text(p)})
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var sign_btn := _button(row, "Sign%d" % i, _t(&"FR_SIGN"),
			func() -> void: _after_change(session.sign_free_agent(i)))
		sign_btn.disabled = full or drafting


## "Speed 78, Agility 74, Catching 71": a player's three best ratings.
func _best_ratings_text(p: FranchisePlayer) -> String:
	var names: Array = PlayerData.RATING_NAMES.duplicate()
	names.sort_custom(func(a: StringName, b: StringName) -> bool:
		return p.get_rating(a) > p.get_rating(b))
	var parts: Array[String] = []
	for r in names.slice(0, 3):
		parts.append(_t(&"FR_RATING_LINE").format({"rating": _t(&"FR_RATING_%s" % String(r).to_upper()),
			"value": p.get_rating(r)}))
	return ", ".join(parts)


# --- Cut / Respec confirmation ---

## Opens the Confirm / Cancel row for a roster action. Nothing executes yet.
func _ask_confirm(action: String, index: int, opener: String) -> void:
	_pending_action = action
	_pending_index = index
	_pending_opener = opener
	refresh()
	var cancel := find_child("ConfirmCancel", true, false) as Button
	if cancel != null and is_inside_tree():
		cancel.grab_focus()  # Cancel is the safe default.


func _confirm_pending() -> void:
	var action := _pending_action
	var index := _pending_index
	_pending_action = ""
	if action == "cut":
		_after_change(session.cut_player(index))
	elif action == "respec":
		_after_change(session.respec(index))


func _cancel_pending() -> void:
	_pending_action = ""
	refresh()
	var opener := find_child(_pending_opener, true, false) as Button
	if opener != null and is_inside_tree() and not opener.disabled:
		opener.grab_focus()


func _build_confirm_row(s: FranchiseState) -> void:
	if _pending_action == "" or _pending_index < 0 or _pending_index >= s.roster.size():
		_pending_action = ""
		return
	var who := s.roster[_pending_index].display_name()
	var key := &"FR_CONFIRM_CUT_PLAYER" if _pending_action == "cut" else &"FR_CONFIRM_RESPEC_PLAYER"
	_text_line(_t(key).format({"name": who, "levels": s.tuning.respec_level_cost}))
	var row := _row(_content, "ConfirmRow")
	_button(row, "ConfirmYes", _t(&"FR_CONFIRM"), _confirm_pending)
	_button(row, "ConfirmCancel", _t(&"FR_CANCEL"), _cancel_pending)


# --- Helpers ---

func _after_change(changed: bool) -> void:
	_sim_choice_game_id = -1
	_message = ""
	if changed and session.last_save_error != OK:
		_message = _t(&"FR_MSG_SAVE_FAILED").format({"err": session.last_save_error})
	refresh()


func _open_sim_choice(game_id: int) -> void:
	_sim_choice_game_id = game_id
	refresh()
	var quick := find_child("QuickSim", true, false) as Button
	if quick != null and is_inside_tree():
		quick.grab_focus()


func _close_sim_choice() -> void:
	_sim_choice_game_id = -1
	refresh()
	var sim_btn := find_child("SimMine", true, false) as Button
	if sim_btn != null and is_inside_tree() and not sim_btn.disabled:
		sim_btn.grab_focus()


func _slot_text(summary: Dictionary) -> String:
	match summary["status"]:
		FranchiseSession.SLOT_EMPTY:
			return _t(&"FR_SLOT_EMPTY")
		FranchiseSession.SLOT_UNREADABLE:
			return _t(&"FR_SLOT_UNREADABLE")
	return _t(&"FR_SLOT_SUMMARY").format({"team": session.team_name(summary["team"]),
		"season": summary["season"], "phase": _phase_text(summary["phase"]),
		"record": _t(&"FR_RECORD").format({"w": summary["wins"], "l": summary["losses"], "t": summary["ties"]})})


func _phase_text(phase: int) -> String:
	return _t(&"FR_PHASE_%s" % FranchiseState.Phase.keys()[phase])


func _kind_text(g: Dictionary) -> String:
	match g["kind"]:
		FranchiseSchedule.PRESEASON:
			return _t(&"FR_KIND_PRESEASON")
		FranchiseSchedule.SEMIFINAL:
			return _t(&"FR_KIND_SEMIFINAL")
		FranchiseSchedule.CHAMPIONSHIP:
			return _t(&"FR_KIND_CHAMPIONSHIP")
	return _t(&"FR_KIND_REGULAR").format({"week": g["week"]})


## "vs Bandits" at home, "at Bandits" away.
func _game_title(g: Dictionary) -> String:
	var key := &"FR_VS" if g["home"] == session.state.user_team else &"FR_AT"
	return _t(key).format({"team": session.team_name(session.opponent(g))})


func _result_text(g: Dictionary) -> String:
	if not g["played"]:
		return _t(&"FR_UPCOMING")
	var home: bool = g["home"] == session.state.user_team
	var us := int(g["home_pts"]) if home else int(g["away_pts"])
	var them := int(g["away_pts"]) if home else int(g["home_pts"])
	var key := &"FR_RESULT_WIN" if us > them else (&"FR_RESULT_LOSS" if us < them else &"FR_RESULT_TIE")
	return _t(key).format({"us": us, "them": them})


## The mean low and high of a prospect's visible rating windows.
func _range_summary(p: FranchiseProspects.Prospect) -> Array[int]:
	var lo := 0
	var hi := 0
	var ranges := p.ranges(session.tuning)
	for r in ranges:
		lo += int(ranges[r][0])
		hi += int(ranges[r][1])
	var n := maxi(ranges.size(), 1)
	return [roundi(float(lo) / n), roundi(float(hi) / n)]


## Pixels per screen-height unit, as the sizes below use it.
func _screen_scale() -> float:
	return maxf(get_viewport_rect().size.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX


## Font size of the stat table: smaller than the body text so 19 columns fit a
## 1280-wide screen, never under the minimum.
func _table_font_px() -> int:
	return maxi(tuning.min_font_px, roundi(tuning.stats_font_size * _screen_scale() * TABLE_FONT_SHARE))


## Side padding of a table row: matches a button's content margin, so the header
## cells sit over the row cells.
func _table_pad_px() -> int:
	return roundi(10.0 * _screen_scale())


func _cut_column_px() -> float:
	return 92.0 * _screen_scale()


## The header of the player stat table (issue #380). `depth` adds the Depth
## Chart's role column and `side` picks its offense or defense ratings (#437);
## `cut_space` leaves room for the Cut button.
func _stat_header(depth: bool, cut_space: bool, side: int = -1) -> HBoxContainer:
	var head := _row(_content, "StatHeader")
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override(&"margin_left", _table_pad_px())
	pad.add_theme_constant_override(&"margin_right", _table_pad_px())
	head.add_child(pad)
	var cells := HBoxContainer.new()
	cells.name = "Cells"
	pad.add_child(cells)
	_stat_cells(cells, null, depth, side, "", "", true, false, false)
	if cut_space:
		var spacer := Control.new()
		spacer.custom_minimum_size.x = _cut_column_px()
		head.add_child(spacer)
	return head


## One focusable table row: a button with the cells laid over it, so a pad moves
## from row to row as before. `lead` fills the Depth Chart's role cell (empty on
## the Roster tab, which has no role column); `tail` fills the OVR cell on both.
func _stat_row(parent: Node, button_name: String, player: PlayerData, side: int, lead: String, tail: String,
		selected: bool, dim: bool, on_pressed: Callable) -> Button:
	var btn := _button(parent, button_name, "", on_pressed)
	btn.custom_minimum_size.y = roundi(_table_font_px() * 2.0)
	var cells := HBoxContainer.new()
	cells.name = "Cells"
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = _table_pad_px()
	cells.offset_right = -_table_pad_px()
	btn.add_child(cells)
	_stat_cells(cells, player, lead != "", side, lead, tail, false, selected, dim)
	return btn


func _stat_cells(parent: HBoxContainer, player: PlayerData, depth: bool, side: int, lead: String,
		tail: String, header: bool, selected: bool, dim: bool) -> void:
	var color := MoltenSteel.TOKENS.molten_amber if header or selected else MoltenSteel.TOKENS.rivet_silver
	if dim:
		color.a = 0.65
	for column in PlayerStatTable.columns(depth, side):
		var id: StringName = column["id"]
		var cell: Control
		if id == PlayerStatTable.TYPE and not header:
			var icon := ArchetypeIcon.new()
			icon.archetype = player.archetype
			icon.color = color
			icon.custom_minimum_size = Vector2(0.0, _table_font_px())
			icon.tooltip_text = _t(StringName("FR_ARCH_%d" % player.archetype))
			icon.tip_font_px = maxi(tuning.min_font_px, roundi(tuning.stats_font_size * _screen_scale()))
			icon.tip_background = MoltenSteel.TOKENS.steel_mid
			icon.tip_text_color = MoltenSteel.TOKENS.chrome_white
			cell = icon
		else:
			var label := Label.new()
			label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			label.clip_text = true
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if id == PlayerStatTable.NAME \
					or id == &"role" else HORIZONTAL_ALIGNMENT_CENTER
			label.add_theme_font_size_override(&"font_size", _table_font_px())
			label.add_theme_color_override(&"font_color", color)
			if header:
				label.text = _t(column["key"])
			elif id == &"role":
				label.text = lead
			elif id == &"ovr":
				label.text = tail
			else:
				label.text = PlayerStatTable.cell_text(player, column, side)
			cell = label
		cell.name = String(id)
		# The archetype icon must see the mouse for its hover box (#419); PASS hands
		# the click on to the row's button. Every other cell ignores the mouse.
		cell.mouse_filter = Control.MOUSE_FILTER_PASS if cell is ArchetypeIcon else Control.MOUSE_FILTER_IGNORE
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_stretch_ratio = column["ratio"]
		parent.add_child(cell)


func _row(parent: Container, row_name: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	return row


func _text_line(text: String) -> Label:
	var l := _label(&"Line")
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(l)
	return l


func _label(label_name: StringName) -> Label:
	var l := Label.new()
	l.name = label_name
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return l


func _button(parent: Node, button_name: String, text: String, on_pressed: Callable) -> Button:
	var btn := Button.new()
	btn.name = button_name
	btn.text = text
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	UiSfx.bind(btn, &"ui_cancel" if button_name == "Back" else &"ui_confirm")
	btn.pressed.connect(on_pressed)
	parent.add_child(btn)
	return btn


## A flat, focusable spacer at the end of a schedule row, so a pad can scroll
## through a list of plain text.
func _focus_stub(row: HBoxContainer, stub_name: String) -> void:
	var stub := Button.new()
	stub.name = stub_name
	stub.flat = true
	stub.focus_mode = Control.FOCUS_ALL
	stub.text = ""
	stub.custom_minimum_size = Vector2(8, 0)
	row.add_child(stub)


func _restore_focus(focus_name: StringName) -> void:
	if focus_name != &"":
		var again := _find_named(self, focus_name)
		if again is Control and (again as Control).focus_mode != Control.FOCUS_NONE \
				and (again as Control).is_visible_in_tree() and not (again is BaseButton and again.disabled):
			(again as Control).grab_focus()
			return
	if view == View.HUB and tab == Tab.DRAFT and session.state != null \
			and session.state.active_draft() != null and String(focus_name).begins_with("Pick"):
		var next_pick := _first_pick_button(_content)
		if next_pick != null:
			next_pick.grab_focus()
			return
	# The hub starts on its next step; the slot and new-run screens on their list.
	var order: Array = [_actions, _content, _tabs] if view == View.HUB \
		else [_content, _actions, _tabs]
	for c in order:
		var first := _first_focusable(c)
		if first != null:
			first.grab_focus()
			return


func _find_named(node: Node, wanted: StringName) -> Node:
	for child in node.get_children():
		if child.name == wanted and not child.is_queued_for_deletion():
			return child
		var found := _find_named(child, wanted)
		if found != null:
			return found
	return null


func _first_pick_button(node: Node) -> Control:
	for child in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is BaseButton and String(child.name).begins_with("Pick") \
				and not (child as BaseButton).disabled and (child as Control).visible \
				and (child as Control).focus_mode == Control.FOCUS_ALL:
			return child
		var found := _first_pick_button(child)
		if found != null:
			return found
	return null


func _first_focusable(node: Node) -> Control:
	for child in node.get_children():
		if child is BaseButton and not (child as BaseButton).disabled and (child as Control).visible \
				and (child as Control).focus_mode == Control.FOCUS_ALL and not (child as Button).flat:
			return child
		var found := _first_focusable(child)
		if found != null:
			return found
	return null


func _collect_texts(node: Node, out: PackedStringArray) -> void:
	for child in node.get_children():
		if child.is_queued_for_deletion():
			continue
		if child is Label and (child as Label).text != "":
			out.append((child as Label).text)
		elif child is Button and (child as Button).text != "":
			out.append((child as Button).text)
		_collect_texts(child, out)


## Text sizes and button styles for the screen height (1280x800 and 1280x720
## both read; nothing drops under tuning.min_font_px).
func _apply_sizes() -> void:
	if _theme == null:
		return
	var k := maxf(get_viewport_rect().size.y, 1.0) / EndOfGameTuning.REFERENCE_HEIGHT_PX
	var body := maxi(tuning.min_font_px, roundi(tuning.stats_font_size * k))
	# Sizes only: colours, plates and focus bars come from the project's
	# Molten Steel theme. Type-level sizes beat the project theme's own.
	_theme.default_font_size = body
	for type_name: StringName in [&"Label", &"Button"]:
		_theme.set_font_size(&"font_size", type_name, body)
	_theme.set_constant(&"separation", &"HBoxContainer", roundi(tuning.button_gap_px * 0.5 * k))
	_theme.set_constant(&"separation", &"VBoxContainer", roundi(tuning.content_gap_px * 0.3 * k))
	_title.add_theme_font_size_override(&"font_size", maxi(tuning.min_font_px, roundi(tuning.headline_font_size * k)))
	var margin := get_node(^"Margin") as MarginContainer
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override(&"margin_%s" % side, roundi(tuning.panel_padding_px.x * k * 0.5))
	var preview_width := minf(224.0 * k, get_viewport_rect().size.x * 0.24)
	_portrait.custom_minimum_size = Vector2(preview_width, preview_width * PlayerPortrait.CANVAS.y / PlayerPortrait.CANVAS.x)
	_portrait_name.add_theme_font_size_override(&"font_size", roundi(body * 1.15))


## The current tab or side reads as chrome (pressed), never molten: only the
## focused control glows. Pressing it still just reopens that tab.
func _mark_current(btn: Button, current: bool) -> void:
	btn.toggle_mode = true
	btn.set_pressed_no_signal(current)


## Wrap-around focus (#779): hub tabs, the action row and the depth sides loop
## left and right; up on the top of the screen goes to the bottom and back.
func _wrap_focus() -> void:
	FocusWrap.wrap_horizontal(_tabs.get_children())
	FocusWrap.wrap_horizontal(_actions.get_children())
	var top: Array = _tabs.get_children() if _tabs.visible else _first_content_row()
	var bottom: Array = _actions.get_children()
	if bottom.is_empty():
		bottom = _last_content_row()
	FocusWrap.wrap_between(top, bottom)


func _focusable_children(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is Control and (child as Control).visible and (child as Control).focus_mode != Control.FOCUS_NONE \
				and not (child is Button and (child as Button).flat):
			out.append(child)
	return out


## The controls of the first content row that has any (a slot's buttons, the
## Team option row).
func _first_content_row() -> Array:
	for row in _content.get_children():
		var found := _focusable_children(row) if not (row is Button or row is OptionRow) else [row]
		if not found.is_empty():
			return found
	return []


func _last_content_row() -> Array:
	var rows := _content.get_children()
	rows.reverse()
	for row in rows:
		var found := _focusable_children(row) if not (row is Button or row is OptionRow) else [row]
		if not found.is_empty():
			return found
	return []


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
