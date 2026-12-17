# The Franchise draft room (issue #895): the Draft tab while a draft is open.
#
# Three zones on the Molten Steel look:
# - Broadcast bar (top, about 12% of the height): draft kind, round, pick in the
#   round, overall pick, the team on the clock (logo and colour stripe), roster
#   size and scout points.
# - Prospect list (left, 55 parts): rank, a fixed-width archetype pill (offense
#   and defense colour families, split for two-way archetypes), name,
#   archetype, age, potential grade and rating range. No gridlines: rows
#   alternate two shades and only the focused row gets the molten edge.
# - Inspector card (right, 35 parts): follows the focused row. Portrait, height
#   and weight, potential, combine blocks, rating ranges by group as bars, and
#   the scouting status.
#
# The room only shows the draft. FranchiseMenu owns the actions (pick, scout,
# filter, sort) and the pad shortcuts; rows emit `row_pressed` and
# `row_focused`. Everything on screen is built from the shown prospect's
# scouted ranges, so hidden potential never leaks (#272).
class_name FranchiseDraftRoom
extends VBoxContainer

signal row_pressed(prospect_id: int)
signal row_focused(prospect_id: int)

enum Sort { OVERALL, AGE, ARCHETYPE, NAME }
enum Filter { ALL, OFFENSE, DEFENSE }

const SORT_LABELS: Array[StringName] = [&"FR_DRAFT_SORT_OVERALL", &"FR_DRAFT_SORT_AGE",
	&"FR_DRAFT_SORT_ARCHETYPE", &"FR_DRAFT_SORT_NAME"]
const FILTER_LABELS: Array[StringName] = [&"FR_ROOM_FILTER_ALL", &"FR_ROOM_FILTER_OFFENSE",
	&"FR_ROOM_FILTER_DEFENSE"]
## List columns: id, header key, stretch weight.
const COLUMNS: Array[Array] = [
	[&"rank", &"FR_ROOM_COL_RANK", 0.55],
	[&"type", &"FR_ROOM_COL_TYPE", 0.85],
	[&"name", &"FR_ROOM_COL_NAME", 2.8],
	[&"arch", &"FR_ROOM_COL_ARCH", 1.9],
	[&"age", &"FR_ROOM_COL_AGE", 0.6],
	[&"pot", &"FR_ROOM_COL_POT", 0.8],
	[&"rating", &"FR_ROOM_COL_RATING", 1.2],
]
## Rating groups on the inspector card (the Roster tab's groups, #301).
const RATING_GROUPS: Array[Array] = [
	[&"FR_GROUP_ATHLETIC", [&"speed", &"acceleration", &"agility", &"strength", &"jumping", &"stamina"]],
	[&"FR_GROUP_BALL_SKILLS", [&"catching", &"carrying", &"throw_power", &"throw_accuracy"]],
	[&"FR_GROUP_MOVES", [&"elusiveness", &"break_tackle", &"wall_game"]],
	[&"FR_GROUP_LINE_DEFENSE", [&"blocking", &"tackling", &"hit_power", &"coverage", &"pass_rush"]],
	[&"FR_GROUP_MENTAL_FLAIR", [&"awareness", &"style"]],
]
const COMBINE_KEYS: Array[Array] = [
	[&"forty_s", &"FR_COMBINE_CAP_DASH", &"FR_COMBINE_VAL_DASH", "time", "%.2f"],
	[&"vertical_in", &"FR_COMBINE_CAP_VERTICAL", &"FR_COMBINE_VAL_VERTICAL", "height", "%.1f"],
	[&"shuttle_s", &"FR_COMBINE_CAP_SHUTTLE", &"FR_COMBINE_VAL_SHUTTLE", "time", "%.2f"],
	[&"bench_reps", &"FR_COMBINE_CAP_BENCH", &"FR_COMBINE_VAL_BENCH", "reps", "%d"],
]

var tuning: EndOfGameTuning
var room: DraftRoomTuning
var session: FranchiseSession
var sort := Sort.OVERALL
var ascending := false
var filter := Filter.ALL
## The prospect shown on the inspector card (-1: the first row).
var preview_id := -1
## The prospect one more press drafts (-1: none).
var armed_id := -1

var _k := 1.0
var _body_px := 17
var _small_px := 12
var _rows_shown := 0

var _bar: PanelContainer
var _kind: Label
var _season: Label
var _round: Label
var _pick: Label
var _overall: Label
var _clock_plate: PanelContainer
var _clock_logo: TextureRect
var _clock_abbrev: Label
var _clock_name: Label
var _clock_you: Label
var _roster: Label
var _scout_points: Label
var _bar_captions: Array[Label] = []

var _list_panel: PanelContainer
var _filters: HBoxContainer
var _count: Label
var _criterion: OptionRow
var _direction: Button
var _header: HBoxContainer
var _board_scroll: ScrollContainer
var _board: VBoxContainer

var _inspector: PanelContainer
var _portrait: PlayerPortrait
var _name: Label
var _pill: ArchetypePill
var _arch: Label
var _age: Label
var _measurements: Label
var _potential_caption: Label
var _potential: Label
var _combine_caption: Label
var _combine: GridContainer
var _combine_badge: Label
var _ratings_caption: Label
var _ratings: GridContainer
var _scout_status: Label
var _scout_button: Button
var _pick_button: Button

var _prompts: PromptBar


func _init() -> void:
	name = &"DraftRoom"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build_bar()
	var body := HBoxContainer.new()
	body.name = &"Body"
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	_build_list(body)
	_build_inspector(body)
	_prompts = PromptBar.new()
	_prompts.docked = false
	add_child(_prompts)


# --- Public ---

## Rebuilds the room for `p_session`'s open draft. Returns the row buttons in
## board order.
func show_draft(p_session: FranchiseSession) -> Array[Button]:
	session = p_session
	var s := session.state
	var draft := s.active_draft()
	_fill_bar(draft)
	_criterion.set_texts(_t(&"FR_DRAFT_SORT_BY"), _t(SORT_LABELS[sort]))
	_direction.text = _t(&"FR_DRAFT_SORT_ASC" if ascending else &"FR_DRAFT_SORT_DESC")
	_fill_filters()
	for child in _board.get_children():
		_board.remove_child(child)
		child.queue_free()
	var board := board_entries()
	var ranks := _ranks(draft.unpicked())
	var rows: Array[Button] = []
	var shown: FranchiseProspects.Prospect = null
	for entry in board:
		var p: FranchiseProspects.Prospect = entry["prospect"]
		var btn := _row(p, entry, int(ranks[p.id]), rows.size())
		rows.append(btn)
		if shown == null or p.id == preview_id:
			shown = p
	_rows_shown = rows.size()
	_count.text = _t(&"FR_ROOM_COUNT").format({"n": rows.size()})
	FocusWrap.wrap_vertical(rows)
	if shown != null:
		inspect(shown)
	else:
		preview_id = -1
		armed_id = -1
		_inspector.hide()
	_set_prompts()
	apply_sizes(_k, _body_px)
	return rows


## Shows `prospect` on the inspector card.
func inspect(prospect: FranchiseProspects.Prospect) -> void:
	preview_id = prospect.id
	_inspector.show()
	var t := session.tuning
	_name.text = prospect.display_name().strip_edges().to_upper()
	_pill.set_archetype(prospect.archetype, _t(StringName("FR_ARCH_SHORT_%d" % prospect.archetype)), room)
	_arch.text = _t(StringName("FR_ARCH_%d" % prospect.archetype))
	_age.text = _t(&"FR_ROOM_AGE").format({"age": prospect.age})
	_measurements.text = _t(&"FR_DRAFT_MEASUREMENTS").format({
		"feet": floori(prospect.height_in / 12.0), "inches": prospect.height_in % 12,
		"weight": prospect.weight_lb})
	var grade := prospect.estimated_grade_range(t)
	_potential.text = grade if grade != "" else _t(&"FR_GRADE_UNKNOWN")
	var combine_seed := session.state.seed_value if session.state != null else 1
	var combine := DraftCombine.evaluate(prospect, combine_seed)
	for i in COMBINE_KEYS.size():
		var spec: Array = COMBINE_KEYS[i]
		var block := _combine.get_child(i)
		(block.get_node(^"Value") as Label).text = _t(spec[2]).format({spec[3]: spec[4] % combine[spec[0]]})
		(block.get_node(^"Caption") as Label).text = _t(spec[1])
	var badge: StringName = combine["standout"]
	_combine_badge.text = _t(StringName("FR_COMBINE_BADGE_%s" % badge)).to_upper() if badge != &"" else ""
	_combine_badge.visible = badge != &""
	var ranges := prospect.ranges(t)
	for i in RATING_GROUPS.size():
		var group: Array = RATING_GROUPS[i]
		var lo_hi := _group_range(ranges, group[1])
		(_ratings.get_child(i * 3) as Label).text = _t(group[0])
		var bar := _ratings.get_child(i * 3 + 1) as RangeBar
		bar.set_range(lo_hi[0], lo_hi[1], room)
		var value := _ratings.get_child(i * 3 + 2) as Label
		value.text = _t(&"FR_ROOM_RANGE").format({"lo": lo_hi[0], "hi": lo_hi[1]})
		value.add_theme_color_override(&"font_color", room.tier_color(roundi((lo_hi[0] + lo_hi[1]) / 2.0)))
	var points := session.state.progress.scout_points
	var cost := t.scout_cost_per_step
	_scout_status.text = _t(&"FR_ROOM_SCOUT_STATUS").format({"points": points, "cost": cost}) \
		if prospect.can_scout(t) else _t(&"FR_ROOM_SCOUT_DONE").format({"points": points})
	_scout_button.text = _t(&"FR_SCOUT").format({"cost": cost})
	_scout_button.disabled = points < cost or not prospect.can_scout(t)
	_pick_button.text = _t(&"FR_PROMPT_CONFIRM" if armed_id == prospect.id else &"FR_PICK")
	_pick_button.disabled = session.state.roster.size() >= t.roster_cap
	_portrait.set_player(prospect.height_in, prospect.weight_lb, prospect.skin_tone, prospect.hair_style,
		prospect.hair_color, prospect.wears_helmet, prospect.jersey)
	_set_prompts()


## The board in display order: the open draft's unpicked prospects through the
## filter, sorted by what the board shows. Overall uses twice the midpoint of
## the shown rating range so half points compare exactly.
func board_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in session.state.active_draft().unpicked():
		if filter == Filter.OFFENSE and not room.is_offense(p.archetype):
			continue
		if filter == Filter.DEFENSE and not room.is_defense(p.archetype):
			continue
		var rating_range := range_summary(p)
		var archetype := _t(StringName("FR_ARCH_%d" % p.archetype))
		var player_name := p.display_name().to_lower()
		var key: Variant = rating_range[0] + rating_range[1]
		match sort:
			Sort.AGE: key = p.age
			Sort.ARCHETYPE: key = archetype.to_lower()
			Sort.NAME: key = player_name
		out.append({"prospect": p, "range": rating_range, "archetype": archetype,
			"sort_key": key, "name": player_name, "id": p.id})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a["sort_key"] != b["sort_key"]:
			return a["sort_key"] < b["sort_key"] if ascending else a["sort_key"] > b["sort_key"]
		return a["name"] < b["name"] if a["name"] != b["name"] else a["id"] < b["id"])
	return out


## The average shown low and high over all of a prospect's ratings.
func range_summary(p: FranchiseProspects.Prospect) -> Array[int]:
	return _group_range(p.ranges(session.tuning), [])


## Clears an armed pick and restyles `rows` without rebuilding them (focus
## stays where it is).
func disarm(rows: Array[Button]) -> void:
	armed_id = -1
	_pick_button.text = _t(&"FR_PICK")
	_set_prompts()
	var pad := roundi(room.row_padding_px * _k)
	var row_h := roundi(_body_px * room.row_height_lines)
	for row in rows:
		if is_instance_valid(row):
			var shade := room.row_shade_a if int(row.get_meta(&"index")) % 2 == 0 else room.row_shade_b
			_style_row(row, shade, false)
			_size_row(row, row_h, pad)


func get_sort_criterion() -> OptionRow:
	return _criterion


func get_sort_direction() -> Button:
	return _direction


func get_inspector() -> PanelContainer:
	return _inspector


func get_prompts() -> PromptBar:
	return _prompts


func get_board() -> VBoxContainer:
	return _board


## Sizes for the screen: `k` is pixels per 720 p unit, `body_px` the body text.
func apply_sizes(k: float, body_px: int) -> void:
	_k = k
	_body_px = body_px
	var min_px := tuning.min_font_px if tuning != null else 9
	_small_px = maxi(min_px, roundi(body_px * 0.72))
	var big_px := maxi(min_px, roundi(body_px * 1.6))
	var view_h := maxf(get_viewport_rect().size.y, 1.0) if is_inside_tree() else 720.0 * k
	add_theme_constant_override(&"separation", roundi(8.0 * k))
	(get_node(^"Body") as HBoxContainer).add_theme_constant_override(&"separation", roundi(14.0 * k))
	# Broadcast bar.
	_bar.custom_minimum_size.y = roundi(view_h * room.bar_height_share)
	_list_panel.size_flags_stretch_ratio = room.list_weight
	_inspector.size_flags_stretch_ratio = room.inspector_weight
	for l in _bar_captions:
		l.add_theme_font_size_override(&"font_size", _small_px)
	for l: Label in [_round, _pick, _overall, _roster, _scout_points]:
		l.add_theme_font_size_override(&"font_size", big_px)
	_kind.add_theme_font_size_override(&"font_size", roundi(body_px * 1.35))
	_season.add_theme_font_size_override(&"font_size", _small_px)
	var bar_h := view_h * room.bar_height_share
	var logo_px := maxf(bar_h * 0.42, 12.0)
	_clock_logo.custom_minimum_size = Vector2(logo_px, logo_px)
	_clock_abbrev.add_theme_font_size_override(&"font_size", maxi(min_px, roundi(logo_px * 0.6)))
	_clock_name.add_theme_font_size_override(&"font_size", body_px)
	_clock_you.add_theme_font_size_override(&"font_size", _small_px)
	(_clock_plate.get_node(^"Row") as HBoxContainer).add_theme_constant_override(&"separation", roundi(8.0 * k))
	var bar_style := MoltenSteel.panel_style(true)
	MoltenSteel.set_padding(bar_style, 22.0 * k, 4.0 * k)
	_bar.add_theme_stylebox_override(&"panel", bar_style)
	(_bar.get_node(^"Row") as HBoxContainer).add_theme_constant_override(&"separation", roundi(26.0 * k))
	var list_style := MoltenSteel.panel_style(false)
	MoltenSteel.set_padding(list_style, 10.0 * k, 8.0 * k)
	_list_panel.add_theme_stylebox_override(&"panel", list_style)
	var card_style := MoltenSteel.panel_style(true)
	MoltenSteel.set_padding(card_style, 16.0 * k, 10.0 * k)
	_inspector.add_theme_stylebox_override(&"panel", card_style)
	# List.
	for c in _filters.get_children():
		if c is Label:
			(c as Label).add_theme_font_size_override(&"font_size", _small_px)
	_count.add_theme_font_size_override(&"font_size", _small_px)
	for b: Button in [_criterion, _direction]:
		b.add_theme_font_size_override(&"font_size", _small_px)
	var pad := roundi(room.row_padding_px * k)
	_header.add_theme_constant_override(&"separation", roundi(8.0 * k))
	(_header.get_parent() as MarginContainer).add_theme_constant_override(&"margin_left", pad)
	(_header.get_parent() as MarginContainer).add_theme_constant_override(&"margin_right", pad)
	for l in _header.get_children():
		(l as Label).add_theme_font_size_override(&"font_size", _small_px)
	var row_h := roundi(body_px * room.row_height_lines)
	for i in _board.get_child_count():
		var row := _board.get_child(i)
		if row.is_queued_for_deletion():
			continue
		_size_row(row.get_child(0) as Button, row_h, pad)
	# Inspector.
	_portrait.custom_minimum_size = Vector2(room.portrait_px * k,
		room.portrait_px * k * PlayerPortrait.CANVAS.y / PlayerPortrait.CANVAS.x)
	_name.add_theme_font_size_override(&"font_size", roundi(body_px * 1.2))
	for l: Label in [_arch, _age, _measurements, _scout_status, _combine_badge]:
		l.add_theme_font_size_override(&"font_size", _small_px + 1)
	for l: Label in [_potential_caption, _combine_caption, _ratings_caption]:
		l.add_theme_font_size_override(&"font_size", _small_px)
	_potential.add_theme_font_size_override(&"font_size", big_px)
	_pill.custom_minimum_size = Vector2(_small_px * 3.6, _small_px * 1.5)
	_pill.font_px = _small_px
	for block in _combine.get_children():
		(block.get_node(^"Value") as Label).add_theme_font_size_override(&"font_size", roundi(body_px * 1.15))
		(block.get_node(^"Caption") as Label).add_theme_font_size_override(&"font_size", _small_px)
	_combine.add_theme_constant_override(&"h_separation", roundi(6.0 * k))
	_ratings.add_theme_constant_override(&"h_separation", roundi(10.0 * k))
	_ratings.add_theme_constant_override(&"v_separation", roundi(5.0 * k))
	for i in _ratings.get_child_count():
		var c := _ratings.get_child(i)
		if c is Label:
			(c as Label).add_theme_font_size_override(&"font_size", _small_px)
		elif c is RangeBar:
			(c as Control).custom_minimum_size = Vector2(40.0 * k, roundi(_small_px * 0.9))
	for b: Button in [_scout_button, _pick_button]:
		b.add_theme_font_size_override(&"font_size", _small_px)
	_prompts.apply_size(k)


# --- Building ---

func _build_bar() -> void:
	_bar = PanelContainer.new()
	_bar.name = &"BroadcastBar"
	add_child(_bar)
	var row := HBoxContainer.new()
	row.name = &"Row"
	row.add_theme_constant_override(&"separation", 28)
	_bar.add_child(row)
	var title := VBoxContainer.new()
	title.name = &"Title"
	title.alignment = BoxContainer.ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	_kind = _label(title, &"Kind", MoltenSteel.HEADLINE)
	_season = _label(title, &"Season", MoltenSteel.PROMPT)
	_round = _stat_block(row, &"Round", &"FR_ROOM_ROUND")
	_pick = _stat_block(row, &"PickInRound", &"FR_ROOM_PICK")
	_overall = _stat_block(row, &"Overall", &"FR_ROOM_OVERALL")
	var clock := VBoxContainer.new()
	clock.name = &"OnTheClock"
	clock.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(clock)
	var clock_caption := _label(clock, &"Caption", MoltenSteel.MOLTEN)
	clock_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bar_captions.append(clock_caption)
	_clock_plate = PanelContainer.new()
	_clock_plate.name = &"ClockTeam"
	clock.add_child(_clock_plate)
	var team_row := HBoxContainer.new()
	team_row.name = &"Row"
	team_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_clock_plate.add_child(team_row)
	_clock_logo = TextureRect.new()
	_clock_logo.name = &"Logo"
	_clock_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_clock_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_clock_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	team_row.add_child(_clock_logo)
	_clock_abbrev = _label(team_row, &"Abbreviation", MoltenSteel.SCORE)
	var names := VBoxContainer.new()
	names.name = &"Names"
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override(&"separation", 0)
	team_row.add_child(names)
	_clock_name = _label(names, &"TeamName", MoltenSteel.HEADLINE)
	_clock_you = _label(names, &"You", MoltenSteel.MOLTEN)
	_roster = _stat_block(row, &"Roster", &"FR_ROOM_ROSTER")
	_scout_points = _stat_block(row, &"ScoutPoints", &"FR_ROOM_SCOUT_POINTS")


## A caption over a big Black Ops One number. Returns the number label.
func _stat_block(parent: Container, block_name: StringName, caption_key: StringName) -> Label:
	var box := VBoxContainer.new()
	box.name = block_name
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override(&"separation", 0)
	parent.add_child(box)
	var caption := _label(box, &"Caption", MoltenSteel.PROMPT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.set_meta(&"key", caption_key)
	_bar_captions.append(caption)
	var value := _label(box, &"Value", MoltenSteel.SCORE)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return value


func _build_list(parent: Container) -> void:
	_list_panel = PanelContainer.new()
	_list_panel.name = &"ListPanel"
	_list_panel.theme_type_variation = MoltenSteel.PLAIN_PANEL
	_list_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_panel.size_flags_stretch_ratio = 55.0
	parent.add_child(_list_panel)
	var col := VBoxContainer.new()
	col.name = &"Column"
	_list_panel.add_child(col)
	var tools := HBoxContainer.new()
	tools.name = &"Tools"
	col.add_child(tools)
	_filters = HBoxContainer.new()
	_filters.name = &"Filters"
	tools.add_child(_filters)
	_count = _label(tools, &"Count", MoltenSteel.PROMPT)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_criterion = OptionRow.new()
	_criterion.name = &"DraftSortCriterion"
	tools.add_child(_criterion)
	_criterion.focus_mode = Control.FOCUS_NONE
	_direction = Button.new()
	_direction.name = &"DraftSortDirection"
	_direction.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_direction.focus_mode = Control.FOCUS_NONE
	tools.add_child(_direction)
	var header_pad := MarginContainer.new()
	header_pad.name = &"HeaderPad"
	col.add_child(header_pad)
	_header = HBoxContainer.new()
	_header.name = &"Header"
	header_pad.add_child(_header)
	for c in COLUMNS:
		var l := _label(_header, StringName(c[0]), MoltenSteel.PROMPT)
		l.set_meta(&"key", c[1])
		_column(l, c)
	_board_scroll = ScrollContainer.new()
	_board_scroll.name = &"BoardScroll"
	_board_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_board_scroll.follow_focus = true
	col.add_child(_board_scroll)
	_board = VBoxContainer.new()
	_board.name = &"Board"
	_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board.add_theme_constant_override(&"separation", 0)
	_board_scroll.add_child(_board)


func _build_inspector(parent: Container) -> void:
	_inspector = PanelContainer.new()
	_inspector.name = &"DraftPreview"
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.size_flags_stretch_ratio = 35.0
	parent.add_child(_inspector)
	var col := VBoxContainer.new()
	col.name = &"Column"
	_inspector.add_child(col)
	var top := HBoxContainer.new()
	top.name = &"Top"
	col.add_child(top)
	_portrait = PlayerPortrait.new()
	_portrait.name = &"Portrait"
	_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_portrait)
	var id := VBoxContainer.new()
	id.name = &"Identity"
	id.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(id)
	_name = _label(id, &"ProspectName", MoltenSteel.HEADLINE)
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var arch_row := HBoxContainer.new()
	arch_row.name = &"ArchetypeRow"
	id.add_child(arch_row)
	_pill = ArchetypePill.new()
	_pill.name = &"Pill"
	_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	arch_row.add_child(_pill)
	_arch = _label(arch_row, &"Archetype", &"")
	_age = _label(id, &"Age", &"")
	_measurements = _label(id, &"Measurements", &"")
	var pot := HBoxContainer.new()
	pot.name = &"PotentialRow"
	id.add_child(pot)
	_potential_caption = _label(pot, &"Caption", MoltenSteel.PROMPT)
	_potential_caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_potential = _label(pot, &"Potential", MoltenSteel.SCORE)
	_potential.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.molten_amber)
	_combine_badge = _label(id, &"CombineBadge", MoltenSteel.MOLTEN)
	_combine_badge.hide()
	_combine_caption = _label(col, &"CombineCaption", MoltenSteel.PROMPT)
	_combine = GridContainer.new()
	_combine.name = &"CombineResults"
	_combine.columns = COMBINE_KEYS.size()
	col.add_child(_combine)
	for spec in COMBINE_KEYS:
		var block := VBoxContainer.new()
		block.name = String(spec[0])
		block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		block.add_theme_constant_override(&"separation", 0)
		_combine.add_child(block)
		var value := _label(block, &"Value", MoltenSteel.SCORE)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var caption := _label(block, &"Caption", MoltenSteel.PROMPT)
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ratings_caption = _label(col, &"RatingsCaption", MoltenSteel.PROMPT)
	_ratings = GridContainer.new()
	_ratings.name = &"Ratings"
	_ratings.columns = 3
	col.add_child(_ratings)
	for group in RATING_GROUPS:
		_label(_ratings, StringName(String(group[0]) + "_name"), MoltenSteel.PROMPT)
		var bar := RangeBar.new()
		bar.name = StringName(String(group[0]) + "_bar")
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_ratings.add_child(bar)
		var value := _label(_ratings, StringName(String(group[0]) + "_value"), &"")
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)
	_scout_status = _label(col, &"ScoutStatus", &"")
	_scout_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Mouse twins of X and A. A pad never lands on them: it scouts with X and
	# drafts with A on the row.
	var buttons := HBoxContainer.new()
	buttons.name = &"Buttons"
	buttons.alignment = BoxContainer.ALIGNMENT_END
	col.add_child(buttons)
	_scout_button = Button.new()
	_scout_button.name = &"DraftScout"
	_pick_button = Button.new()
	_pick_button.name = &"DraftPick"
	for b: Button in [_scout_button, _pick_button]:
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.focus_mode = Control.FOCUS_NONE
		buttons.add_child(b)


func _fill_bar(draft: FranchiseDraft.Session) -> void:
	var s := session.state
	var teams := maxi(draft.teams.size(), 1)
	var index := draft.picks.size()
	_kind.text = _t(&"FR_ROOM_STREET" if draft.kind == FranchiseDraft.STREET else &"FR_ROOM_ROOKIE")
	_season.text = _t(&"FR_ROOM_SEASON").format({"team": session.team_name(s.user_team).to_upper(),
		"season": s.season})
	_round.text = str(mini(index / teams + 1, draft.rounds))
	_pick.text = str(index % teams + 1)
	_overall.text = _t(&"FR_ROOM_OVERALL_VALUE").format({"pick": index + 1, "total": draft.total_picks()})
	_roster.text = _t(&"FR_ROOM_ROSTER_VALUE").format({"size": s.roster.size(), "cap": s.tuning.roster_cap})
	_scout_points.text = str(s.progress.scout_points)
	var on_clock := draft.current_team()
	var team := session.league.uniforms(on_clock)
	var color := TeamPlate.team_text_color(team.home if team != null else null)
	_clock_logo.texture = team.logo if team != null else null
	_clock_logo.visible = _clock_logo.texture != null
	_clock_abbrev.text = team.abbreviation if team != null else ""
	_clock_abbrev.visible = not _clock_logo.visible
	_clock_abbrev.add_theme_color_override(&"font_color", color)
	_clock_name.text = session.team_name(on_clock).to_upper()
	_clock_name.add_theme_color_override(&"font_color", color)
	_clock_you.text = _t(&"HUD_MENU_YOU")
	_clock_you.visible = on_clock == s.user_team
	var plate := MoltenSteel.team_plate_style(color)
	MoltenSteel.set_padding(plate, 14.0 * _k, 3.0 * _k)
	_clock_plate.add_theme_stylebox_override(&"panel", plate)
	for l in _bar_captions:
		l.text = _t(l.get_meta(&"key", &"FR_ROOM_ON_CLOCK"))
	for l in _header.get_children():
		(l as Label).text = _t(l.get_meta(&"key"))
	_potential_caption.text = _t(&"FR_ROOM_POTENTIAL")
	_combine_caption.text = _t(&"FR_ROOM_COMBINE")
	_ratings_caption.text = _t(&"FR_ROOM_RATINGS")


## ALL / OFFENSE / DEFENSE chips; the current one is molten.
func _fill_filters() -> void:
	for c in _filters.get_children():
		_filters.remove_child(c)
		c.queue_free()
	for i in FILTER_LABELS.size():
		var l := _label(_filters, StringName("Filter%d" % i),
			MoltenSteel.MOLTEN if i == int(filter) else MoltenSteel.PROMPT)
		l.text = _t(FILTER_LABELS[i])
		if i != int(filter):
			l.modulate.a = 0.6
		l.add_theme_font_size_override(&"font_size", _small_px)
	_filters.add_theme_constant_override(&"separation", roundi(14.0 * _k))


## One board row: a focusable button with the cells laid over it.
func _row(p: FranchiseProspects.Prospect, entry: Dictionary, rank: int, index: int) -> Button:
	var holder := MarginContainer.new()
	holder.name = "Prospect%d" % p.id
	_board.add_child(holder)
	var btn := Button.new()
	btn.name = "Preview%d" % p.id
	btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	btn.focus_mode = Control.FOCUS_ALL
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.set_meta(&"prospect_id", p.id)
	btn.set_meta(&"index", index)
	UiSfx.bind(btn, &"ui_confirm")
	holder.add_child(btn)
	var cells := HBoxContainer.new()
	cells.name = &"Cells"
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	btn.add_child(cells)
	var lo_hi: Array[int] = entry["range"]
	var mid := roundi((lo_hi[0] + lo_hi[1]) / 2.0)
	var grade := p.estimated_grade_range(session.tuning)
	for c in COLUMNS:
		var id: StringName = c[0]
		var cell: Control
		if id == &"type":
			var pill := ArchetypePill.new()
			pill.set_archetype(p.archetype, _t(StringName("FR_ARCH_SHORT_%d" % p.archetype)), room)
			pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var wrap := CenterContainer.new()
			wrap.add_child(pill)
			cell = wrap
		else:
			var l := Label.new()
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			match id:
				&"rank":
					l.text = str(rank)
					l.theme_type_variation = MoltenSteel.SCORE
					l.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.rivet_silver)
				&"name":
					l.text = p.display_name().strip_edges()
					l.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.chrome_white)
				&"arch":
					l.text = entry["archetype"]
					l.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.rivet_silver)
				&"age":
					l.text = str(p.age)
					l.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.rivet_silver)
				&"pot":
					l.text = grade if grade != "" else _t(&"FR_GRADE_UNKNOWN")
					l.add_theme_color_override(&"font_color", MoltenSteel.TOKENS.molten_amber if grade != ""
						else room.low_color)
				&"rating":
					l.text = _t(&"FR_ROOM_RANGE").format({"lo": lo_hi[0], "hi": lo_hi[1]})
					l.add_theme_color_override(&"font_color", room.tier_color(mid))
			cell = l
		cell.name = String(id)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_column(cell, c)
		cells.add_child(cell)
	var shade := room.row_shade_a if index % 2 == 0 else room.row_shade_b
	_style_row(btn, shade, p.id == armed_id)
	btn.pressed.connect(func() -> void: row_pressed.emit(p.id))
	btn.focus_entered.connect(func() -> void: row_focused.emit(p.id))
	return btn


func _column(c: Control, spec: Array) -> void:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_stretch_ratio = spec[2]
	if c is Label:
		var id: StringName = spec[0]
		(c as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if id == &"name" or id == &"arch" \
			else HORIZONTAL_ALIGNMENT_CENTER


func _size_row(btn: Button, row_h: int, pad: int) -> void:
	btn.custom_minimum_size.y = row_h
	var cells := btn.get_node(^"Cells") as HBoxContainer
	cells.offset_left = pad
	cells.offset_right = -pad
	cells.add_theme_constant_override(&"separation", roundi(8.0 * _k))
	for cell in cells.get_children():
		if cell is Label:
			(cell as Label).add_theme_font_size_override(&"font_size",
				_body_px if cell.name == &"name" else _small_px + 2)
		else:
			var pill := cell.get_child(0) as ArchetypePill
			pill.custom_minimum_size = Vector2(_small_px * 3.6, _small_px * 1.5)
			pill.font_px = _small_px
	var edge := roundi(room.focus_edge_px * _k)
	var focus := btn.get_theme_stylebox(&"focus") as StyleBoxFlat
	if focus != null:
		focus.border_width_left = edge
		focus.border_width_top = maxi(1, roundi(edge * 0.4))
		focus.border_width_bottom = maxi(1, roundi(edge * 0.4))
		focus.border_width_right = maxi(1, roundi(edge * 0.4))


## Flat row shades, no borders; only focus adds the molten edge.
func _style_row(btn: Button, shade: Color, armed: bool) -> void:
	var base := StyleBoxFlat.new()
	base.bg_color = room.row_armed_shade if armed else shade
	for state: StringName in [&"normal", &"hover", &"pressed", &"disabled", &"hover_pressed"]:
		var sb := base.duplicate() as StyleBoxFlat
		if state == &"hover":
			sb.bg_color = shade.lightened(0.06) if not armed else base.bg_color
		btn.add_theme_stylebox_override(state, sb)
	var focus := StyleBoxFlat.new()
	focus.bg_color = room.row_armed_shade if armed else room.row_focus_shade
	focus.border_color = room.row_focus_edge
	focus.border_width_left = 5
	focus.border_width_top = 2
	focus.border_width_bottom = 2
	focus.border_width_right = 2
	btn.add_theme_stylebox_override(&"focus", focus)


func _set_prompts() -> void:
	var tune: FrontEndTuning = preload("res://data/ui/front_end_tuning.tres")
	var armed := armed_id >= 0 and armed_id == preview_id
	_prompts.set_prompts([
		PromptBar.button(&"a", &"FR_PROMPT_CONFIRM" if armed else &"FR_PROMPT_DRAFT"),
		PromptBar.button(&"x", &"FR_PROMPT_SCOUT", MenuPrompts.key_label(&"x", tune)),
		PromptBar.button(&"y", &"FR_PROMPT_SORT", MenuPrompts.key_label(&"y", tune)),
		PromptBar.button(&"back", &"FR_PROMPT_ORDER", OS.get_keycode_string(room.key_flip_order)),
		PromptBar.button(&"left_shoulder", &"FR_PROMPT_FILTER",
			"%s %s" % [OS.get_keycode_string(room.key_filter_prev), OS.get_keycode_string(room.key_filter_next)]),
		PromptBar.button(&"b", &"FR_PROMPT_BACK"),
	])


## Board rank by shown overall, whatever the sort or filter.
func _ranks(prospects: Array[FranchiseProspects.Prospect]) -> Dictionary:
	var keyed: Array[Array] = []
	for p in prospects:
		var r := range_summary(p)
		keyed.append([r[0] + r[1], p.display_name().to_lower(), p.id])
	keyed.sort_custom(func(a: Array, b: Array) -> bool:
		if a[0] != b[0]:
			return a[0] > b[0]
		return a[1] < b[1] if a[1] != b[1] else a[2] < b[2])
	var out := {}
	for i in keyed.size():
		out[keyed[i][2]] = i + 1
	return out


## Average shown low and high over `names` (all ratings when empty).
func _group_range(ranges: Dictionary, names: Array) -> Array[int]:
	var lo := 0
	var hi := 0
	var n := 0
	for r in ranges:
		if not names.is_empty() and not names.has(StringName(r)) and not names.has(String(r)):
			continue
		lo += int(ranges[r][0])
		hi += int(ranges[r][1])
		n += 1
	n = maxi(n, 1)
	return [roundi(float(lo) / n), roundi(float(hi) / n)]


func _label(parent: Node, label_name: StringName, variation: StringName) -> Label:
	var l := Label.new()
	l.name = label_name
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if variation != &"":
		l.theme_type_variation = variation
	parent.add_child(l)
	return l


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))


## A fixed-width archetype pill: offense colour, defense colour, or split.
class ArchetypePill:
	extends Control

	var text := ""
	var font_px := 12
	var left := Color.WHITE
	var right := Color.WHITE
	var ink := Color.BLACK

	func set_archetype(archetype: int, short: String, tune: DraftRoomTuning) -> void:
		text = short
		var off := tune.is_offense(archetype)
		var def := tune.is_defense(archetype)
		left = tune.offense_pill if off else tune.defense_pill
		right = tune.defense_pill if def else tune.offense_pill
		ink = tune.pill_text
		tooltip_text = short
		queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var slant := size.y * 0.25
		var half := size.x * 0.5
		draw_colored_polygon(PackedVector2Array([Vector2(slant, 0), Vector2(half + slant * 0.5, 0),
			Vector2(half - slant * 0.5, r.size.y), Vector2(0, r.size.y)]), left)
		draw_colored_polygon(PackedVector2Array([Vector2(half + slant * 0.5, 0), Vector2(r.size.x, 0),
			Vector2(r.size.x - slant, r.size.y), Vector2(half - slant * 0.5, r.size.y)]), right)
		var font := get_theme_font(&"font", &"Label")
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x
		var base := (size.y + font.get_ascent(font_px) - font.get_descent(font_px)) * 0.5
		draw_string(font, Vector2((size.x - w) * 0.5, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px, ink)


## A rating range drawn on a track: the shown low to high, in its tier colour.
class RangeBar:
	extends Control

	var lo := 0
	var hi := 0
	var _tune: DraftRoomTuning

	func set_range(p_lo: int, p_hi: int, tune: DraftRoomTuning) -> void:
		lo = p_lo
		hi = p_hi
		_tune = tune
		queue_redraw()

	func _draw() -> void:
		if _tune == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), _tune.bar_track)
		var span := float(_tune.bar_max - _tune.bar_min)
		var x0 := clampf((lo - _tune.bar_min) / span, 0.0, 1.0) * size.x
		var x1 := clampf((hi - _tune.bar_min) / span, 0.0, 1.0) * size.x
		var color := _tune.tier_color(roundi((lo + hi) / 2.0))
		draw_rect(Rect2(x0, 0, maxf(x1 - x0, 2.0), size.y), color)
