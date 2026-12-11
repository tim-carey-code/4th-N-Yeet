# The full-width player stat table's columns and cell values (issue #380), shared
# by the Franchise Roster and Depth Chart tabs. Node-free so it is tested without
# a scene. Column order is the issue's:
#   NAME | POS | AGE | TYPE | SPD | AGI | ACC | STR | STM | JMP | CTH | THP |
#   THA | CAR | ELU | BRK | WG | BLK | TKL
# Headers are translated (FR_COL_*); `ratio` is the column's share of the row's
# width, so every row and the header line up at any screen size.
class_name PlayerStatTable
extends RefCounted

const NAME := &"name"
const POS := &"pos"
const AGE := &"age"
const TYPE := &"type"

## Leading column of the Depth Chart (the slot's role) and its trailing one (the
## player's overall at that slot); the Roster tab has neither.
const ROLE_COLUMN := {"id": &"role", "key": &"FR_COL_ROLE", "ratio": 2.2}
const OVERALL_COLUMN := {"id": &"ovr", "key": &"FR_COL_OVR", "ratio": 1.7}

## Share of the width per column, and the rating a column shows (stat columns).
const COLUMNS: Array[Dictionary] = [
	{"id": &"name", "key": &"FR_COL_NAME", "ratio": 5.0},
	{"id": &"pos", "key": &"FR_COL_POS", "ratio": 2.6},
	{"id": &"age", "key": &"FR_COL_AGE", "ratio": 1.5},
	{"id": &"type", "key": &"FR_COL_TYPE", "ratio": 1.6},
	{"id": &"spd", "key": &"FR_COL_SPD", "ratio": 1.5, "rating": &"speed"},
	{"id": &"agi", "key": &"FR_COL_AGI", "ratio": 1.5, "rating": &"agility"},
	{"id": &"acc", "key": &"FR_COL_ACC", "ratio": 1.5, "rating": &"acceleration"},
	{"id": &"str", "key": &"FR_COL_STR", "ratio": 1.5, "rating": &"strength"},
	{"id": &"stm", "key": &"FR_COL_STM", "ratio": 1.5, "rating": &"stamina"},
	{"id": &"jmp", "key": &"FR_COL_JMP", "ratio": 1.5, "rating": &"jumping"},
	{"id": &"cth", "key": &"FR_COL_CTH", "ratio": 1.5, "rating": &"catching"},
	{"id": &"thp", "key": &"FR_COL_THP", "ratio": 1.5, "rating": &"throw_power"},
	{"id": &"tha", "key": &"FR_COL_THA", "ratio": 1.5, "rating": &"throw_accuracy"},
	{"id": &"car", "key": &"FR_COL_CAR", "ratio": 1.5, "rating": &"carrying"},
	{"id": &"elu", "key": &"FR_COL_ELU", "ratio": 1.5, "rating": &"elusiveness"},
	{"id": &"brk", "key": &"FR_COL_BRK", "ratio": 1.5, "rating": &"break_tackle"},
	{"id": &"wg", "key": &"FR_COL_WG", "ratio": 1.5, "rating": &"wall_game"},
	{"id": &"blk", "key": &"FR_COL_BLK", "ratio": 1.5, "rating": &"blocking"},
	{"id": &"tkl", "key": &"FR_COL_TKL", "ratio": 1.5, "rating": &"tackling"},
]


## True when a rating has a column in the table (so it needs no other readout).
static func shows_rating(rating: StringName) -> bool:
	for column in COLUMNS:
		if rating_of(column) == rating:
			return true
	return false


## The columns to show: the shared ones, with the Depth Chart's role first and
## overall last when `depth` is true.
static func columns(depth: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if depth:
		out.append(ROLE_COLUMN)
	out.append_array(COLUMNS)
	if depth:
		out.append(OVERALL_COLUMN)
	return out


## The rating a stat column shows, or &"" for a column that is not a rating.
static func rating_of(column: Dictionary) -> StringName:
	return column.get("rating", &"")


## A player's position on a side, as the table's POS column shows it.
static func position_text(player: PlayerData, side: int) -> String:
	if side == Formation.Side.OFFENSE:
		return String(player.offense_position)
	if side == Formation.Side.DEFENSE:
		return String(player.defense_position)
	return "%s/%s" % [player.offense_position, player.defense_position]


## The text of one cell for a player. Stat columns show the rating; `type` is an
## icon, so its text is empty (its name is the tooltip).
static func cell_text(player: PlayerData, column: Dictionary, side: int) -> String:
	var rating := rating_of(column)
	if rating != &"":
		return str(player.get_rating(rating))
	match column["id"]:
		NAME:
			return "#%d %s" % [player.jersey, player.display_name().strip_edges()]
		POS:
			return position_text(player, side)
		AGE:
			return str(player.age)
	return ""
