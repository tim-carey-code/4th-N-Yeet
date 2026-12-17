# Look and controls of the Franchise draft room (issue #895): zone sizes, row
# shades, archetype pill families, rating colour tiers and the keyboard keys
# for the pad's shoulder and View buttons. Values live in
# data/ui/draft_room_tuning.tres.
class_name DraftRoomTuning
extends Resource

@export_group("Layout")
## Height of the broadcast bar, as a share of the screen height.
@export_range(0.08, 0.2, 0.005) var bar_height_share: float = 0.12
## Width weights of the prospect list and the inspector card (55 : 35).
@export var list_weight: float = 55.0
@export var inspector_weight: float = 35.0
## Row height in body-text heights (doubled padding: text plus a full line of air).
@export_range(1.5, 4.0, 0.1) var row_height_lines: float = 2.3
## Side padding inside a row, in pixels at 720 p.
@export var row_padding_px: float = 20.0
## Width of the accent edge on the focused row, in pixels at 720 p.
@export var focus_edge_px: float = 5.0
## Portrait width on the inspector card, in pixels at 720 p.
@export var portrait_px: float = 150.0

@export_group("Colours")
## Alternating row shades (no gridlines).
@export var row_shade_a: Color = Color("#181C24")
@export var row_shade_b: Color = Color("#1E242E")
## The focused row: a lighter shade with the molten accent edge.
@export var row_focus_shade: Color = Color("#2A2620")
@export var row_focus_edge: Color = Color("#FF6A13")
## A row armed to draft (one more A drafts it).
@export var row_armed_shade: Color = Color("#5A2A0C")
## Pill colours: offense family, defense family (two-way archetypes get both halves).
@export var offense_pill: Color = Color("#FFB000")
@export var defense_pill: Color = Color("#5FA8E0")
@export var pill_text: Color = Color("#0D0E10")
## Rating colour tiers: at or above elite_min, at or above good_min, below.
@export var elite_min: int = 90
@export var good_min: int = 80
@export var elite_color: Color = Color("#FFC83D")
@export var good_color: Color = Color("#F4F6F8")
@export var low_color: Color = Color("#8C9399")
## Track behind a rating range bar.
@export var bar_track: Color = Color("#2B2F33")

@export_group("Archetypes")
## PlayerData.Archetype values in each pill family. An archetype in both lists is
## two-way and shows a split pill.
@export var offense_archetypes: Array[int] = [0, 1, 2, 3, 4, 8]
@export var defense_archetypes: Array[int] = [2, 5, 6, 7, 8]
## Lowest and highest rating a range bar spans.
@export var bar_min: int = 40
@export var bar_max: int = 99

@export_group("Keyboard")
## Keyboard twins of the pad's LB, RB and View buttons on this screen. X and Y use
## FrontEndTuning's keys like every other menu.
@export var key_filter_prev: Key = KEY_Q
@export var key_filter_next: Key = KEY_E
@export var key_flip_order: Key = KEY_F


## The colour a rating value reads in.
func tier_color(value: int) -> Color:
	if value >= elite_min:
		return elite_color
	if value >= good_min:
		return good_color
	return low_color


func is_offense(archetype: int) -> bool:
	return offense_archetypes.has(archetype)


func is_defense(archetype: int) -> bool:
	return defense_archetypes.has(archetype)


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if good_min > elite_min:
		errors.append("good_min must not be above elite_min")
	if bar_min >= bar_max:
		errors.append("bar_min must be below bar_max")
	for a in PlayerData.Archetype.values():
		if not is_offense(a) and not is_defense(a):
			errors.append("archetype %d is in no pill family" % a)
	return errors
