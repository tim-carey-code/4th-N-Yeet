# The full-width player stat table's columns and cell values (issue #380), shared
# by the Franchise Roster and Depth Chart tabs. Node-free so it is tested without
# a scene. Column order is the issue's:
#   NAME | POS | OVR | AGE | TYPE | SPD | AGI | ACC | STR | STM | JMP | CTH | THP |
#   THA | CAR | ELU | BRK | WG | BLK | TKL
# The Depth Chart adds ROLE first, and its Defense side shows HIT | COV | RSH | AWR
# in place of THP | THA | CAR | ELU | BRK (issue #437).
# Headers are translated (FR_COL_*); `ratio` is the column's share of the row's
# width, so every row and the header line up at any screen size.
class_name PlayerStatTable
extends RefCounted

const NAME := &"name"
const POS := &"pos"
const AGE := &"age"
const TYPE := &"type"

## Leading column of the Depth Chart (the slot's role); the Roster tab has none.
## OVR sits between POS and AGE on both tabs.
const ROLE_COLUMN := {"id": &"role", "key": &"FR_COL_ROLE", "ratio": 2.2}
const OVERALL_COLUMN := {"id": &"ovr", "key": &"FR_COL_OVR", "ratio": 1.7}

## Offense starter roles in the order the Depth Chart lists them.
const OFFENSE_ROLE_ORDER: Array[String] = ["QB", "HB", "C", "G", "SL", "WR1", "WR2"]

## Offense-only columns the Depth Chart's Defense side swaps out, and the defensive
## ones that take their place.
const OFFENSE_ONLY_IDS: Array[StringName] = [&"thp", &"tha", &"car", &"elu", &"brk"]
const DEFENSE_COLUMNS: Array[Dictionary] = [
	{"id": &"hit", "key": &"FR_COL_HIT", "ratio": 1.5, "rating": &"hit_power"},
	{"id": &"cov", "key": &"FR_COL_COV", "ratio": 1.5, "rating": &"coverage"},
	{"id": &"rsh", "key": &"FR_COL_RSH", "ratio": 1.5, "rating": &"pass_rush"},
	{"id": &"awr", "key": &"FR_COL_AWR", "ratio": 1.5, "rating": &"awareness"},
]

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


## The columns to show: the shared ones, OVR after POS, and the Depth Chart's role
## first when `depth` is true. On the Depth Chart's Defense side the offense-only
## ratings give way to the defensive ones.
static func columns(depth: bool, side: int = -1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if depth:
		out.append(ROLE_COLUMN)
	var defense := depth and side == Formation.Side.DEFENSE
	for column in COLUMNS:
		if defense and OFFENSE_ONLY_IDS.has(column["id"]):
			if column["id"] == OFFENSE_ONLY_IDS[0]:
				out.append_array(DEFENSE_COLUMNS)
			continue
		out.append(column)
		if column["id"] == POS:
			out.append(OVERALL_COLUMN)
	return out


## The slot indices of a Depth Chart in the order to list them. `roles` holds each
## slot's role, with "" for a bench slot. Offense starters follow OFFENSE_ROLE_ORDER
## (a role not in it keeps its place after those); the bench stays last, and
## Defense keeps the formation's order.
static func display_order(roles: Array, side: int) -> Array[int]:
	var out: Array[int] = []
	if side == Formation.Side.OFFENSE:
		for role in OFFENSE_ROLE_ORDER:
			var at := roles.find(role)
			if at >= 0:
				out.append(at)
	for i in roles.size():
		if roles[i] != "" and not out.has(i):
			out.append(i)
	for i in roles.size():
		if roles[i] == "":
			out.append(i)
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
