# The Franchise playoff bracket and Trophy Room (issue #302), built in code for
# the Franchise hub's Playoffs and Trophy tabs. Pure view: give it the
# FranchiseState and a team-name callable and call build_bracket() or
# build_trophy_room(). Every string goes through translations/franchise.csv.
class_name FranchiseBracket
extends VBoxContainer

## Colors; the menu passes its tuning's.
var accent_color := Color(1.0, 0.8, 0.2)
var card_color := Color(0.12, 0.14, 0.18)
var winner_color := Color(0.4, 0.9, 0.5)

var _state: FranchiseState
var _name_of: Callable


## The 4-team bracket: seeds 1 v 4 and 2 v 3, the championship, the champion.
func build_bracket(state: FranchiseState, name_of: Callable) -> void:
	_state = state
	_name_of = name_of
	_clear()
	var semis: Array[Dictionary] = _games(FranchiseSchedule.SEMIFINAL)
	var final: Array[Dictionary] = _games(FranchiseSchedule.CHAMPIONSHIP)
	var columns := HBoxContainer.new()
	columns.name = "BracketColumns"
	columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(columns)
	var round_one := _column(columns, "SemifinalColumn", &"FR_KIND_SEMIFINAL")
	for i in 2:
		round_one.add_child(_game_card("Semifinal%d" % (i + 1), semis[i] if i < semis.size() else {},
			_seed_pair(i)))
	var round_two := _column(columns, "FinalColumn", &"FR_KIND_CHAMPIONSHIP")
	var home_tbd := _winner_of(semis, 0)
	var away_tbd := _winner_of(semis, 1)
	round_two.add_child(_game_card("Final", final[0] if not final.is_empty() else {},
		[home_tbd, away_tbd]))
	var round_three := _column(columns, "ChampionColumn", &"FR_BRACKET_CHAMPION")
	var champ := _card("Champion", [[_team_text(_state.champion) if _state.champion != "" else _t(&"FR_BRACKET_TBD"),
		"", _state.champion != "", _state.champion == _state.user_team and _state.champion != ""]])
	round_three.add_child(champ)


## All-time record, titles and one line per past season.
func build_trophy_room(state: FranchiseState, name_of: Callable) -> void:
	_state = state
	_name_of = name_of
	_clear()
	var h := state.history
	if h.is_empty():
		_line(_t(&"FR_TROPHY_NONE"))
		return
	var rec := FranchiseHistory.all_time_record(h)
	var totals := _line(_t(&"FR_TROPHY_TOTALS").format({"record": _t(&"FR_RECORD").format(
		{"w": rec[0], "l": rec[1], "t": rec[2]}), "titles": FranchiseHistory.championships(h),
		"seasons": h.size()}))
	totals.name = "Totals"
	totals.add_theme_color_override(&"font_color", accent_color)
	for i in range(h.size() - 1, -1, -1):
		var e := h[i]
		var row := _line(_t(&"FR_TROPHY_SEASON").format({"season": e["season"],
			"record": _t(&"FR_RECORD").format({"w": e["wins"], "l": e["losses"], "t": e["ties"]}),
			"finish": _t(StringName("FR_FINISH_%s" % String(e["finish"]).to_upper())),
			"champion": str(_name_of.call(e["champion"])) if e["champion"] != "" else "-"}))
		row.name = "Season%d" % e["season"]
		if e["finish"] == FranchiseHistory.CHAMPION:
			row.add_theme_color_override(&"font_color", accent_color)


func _clear() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()


func _games(kind: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in _state.games:
		if g["kind"] == kind:
			out.append(g)
	return out


## The two seeds of semifinal i (1 v 4 then 2 v 3), as team ids; "" before the seeds exist.
func _seed_pair(i: int) -> Array[String]:
	if _state.seeds.size() < 4:
		return ["", ""]
	return [_state.seeds[i], _state.seeds[3 - i]]


func _winner_of(semis: Array[Dictionary], i: int) -> String:
	return FranchiseSchedule.winner(semis[i]) if i < semis.size() else ""


func _column(parent: Container, col_name: String, title_key: StringName) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.name = col_name
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(col)
	var title := _label(&"Title")
	title.text = _t(title_key)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override(&"font_color", accent_color)
	col.add_child(title)
	return col


## A game's card: two team rows with score, the winner marked. teams are the
## fallback ids when the game does not exist yet ("" shows TBD).
func _game_card(card_name: String, g: Dictionary, teams: Array) -> PanelContainer:
	var played := not g.is_empty() and bool(g["played"])
	var ids: Array = [g["home"], g["away"]] if not g.is_empty() else teams
	var winner := FranchiseSchedule.winner(g) if played else ""
	var rows: Array = []
	for i in 2:
		var id := str(ids[i])
		var score := str(g["home_pts" if i == 0 else "away_pts"]) if played else ""
		rows.append([_team_text(id) if id != "" else _t(&"FR_BRACKET_TBD"), score,
			winner != "" and winner == id, id != "" and id == _state.user_team])
	return _card(card_name, rows)


## rows: [text, score, is_winner, is_user].
func _card(card_name: String, rows: Array) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = card_name
	var box := StyleBoxFlat.new()
	box.bg_color = card_color
	box.set_content_margin_all(8)
	box.set_corner_radius_all(4)
	panel.add_theme_stylebox_override(&"panel", box)
	var vb := VBoxContainer.new()
	panel.add_child(vb)
	for r in rows:
		var hb := HBoxContainer.new()
		var team := _label(&"Team")
		team.text = ("> " if r[3] else "") + str(r[0])
		team.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var score := _label(&"Score")
		score.text = str(r[1])
		for l: Label in [team, score]:
			if r[2]:
				l.add_theme_color_override(&"font_color", winner_color)
			hb.add_child(l)
		vb.add_child(hb)
	return panel


## "#1 Wreckers" for a seeded team, plain name otherwise.
func _team_text(id: String) -> String:
	if id == "":
		return "-"
	var seed_n := _state.seeds.find(id) + 1
	var team_name := str(_name_of.call(id))
	return _t(&"FR_SEED").format({"n": seed_n, "team": team_name}) if seed_n > 0 else team_name


func _line(text: String) -> Label:
	var l := _label(&"Line")
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(l)
	return l


func _label(label_name: StringName) -> Label:
	var l := Label.new()
	l.name = label_name
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return l


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
