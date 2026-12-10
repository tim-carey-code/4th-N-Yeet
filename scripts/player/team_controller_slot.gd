# Who controls one team: a local input slot, or the CPU (issue #356).
# A 2P local versus game has two of these, one per team, so Home and Away can
# each be bound to their own pad or keyboard (InputService slot 0, 1, ...) or to
# the AI, with nothing shared between them: each slot has its own HumanControl,
# its own GameplayInputBuffer and its own switch_defender button state.
# A CPU slot never marks a body human_controlled and never reads any input.
# Match does not use this yet (it still has one human_team / human_slot); the
# wiring is its own follow-up issue.
class_name TeamControllerSlot
extends RefCounted

## input_slot value for a CPU team.
const CPU := -1

## The team this slot controls (index into the match's rosters).
var team := 0
## The InputService slot of the human, or CPU.
var input_slot := CPU
## Picks which body of the team the human plays. Null for a CPU slot.
var control: HumanControl = null
## This slot's pending action (snap, tackle, ...). Not shared with the other team.
var input: GameplayInputBuffer = null

var _switch_was_down := false


func _init(p_team := 0, p_input_slot := CPU, p_switch_margin_m := 0.0) -> void:
	team = p_team
	input_slot = p_input_slot
	if is_human():
		control = HumanControl.new(team, p_switch_margin_m, input_slot)
		input = GameplayInputBuffer.new()


## Builds the two slots (index 0 = team 0, index 1 = team 1) from each team's
## input slot (CPU = -1). A slot outside 0 to InputService.MAX_SLOTS - 1, or one
## both teams would share, is refused: that team plays as the CPU instead.
static func bindings(home_slot := CPU, away_slot := CPU, p_switch_margin_m := 0.0) -> Array[TeamControllerSlot]:
	var slots: Array[int] = [home_slot, away_slot]
	for team_index in slots.size():
		var s := slots[team_index]
		if s != CPU and (s < 0 or s >= InputService.MAX_SLOTS):
			push_error("TeamControllerSlot: input slot %d is out of range (0 to %d); team %d plays as CPU" \
					% [s, InputService.MAX_SLOTS - 1, team_index])
			slots[team_index] = CPU
	if slots[0] != CPU and slots[0] == slots[1]:
		push_error("TeamControllerSlot: both teams cannot share input slot %d; team 1 plays as CPU" % slots[0])
		slots[1] = CPU
	var out: Array[TeamControllerSlot] = []
	for team_index in slots.size():
		out.append(TeamControllerSlot.new(team_index, slots[team_index], p_switch_margin_m))
	return out


func is_human() -> bool:
	return input_slot != CPU


## The InputMap action name for this slot ("switch_defender", "p2_switch_defender").
## An empty name for a CPU slot, which reads nothing.
func action(name: StringName) -> StringName:
	return &"" if not is_human() else StringName(InputService.slot_prefix(input_slot) + str(name))


## True on the frame this slot's switch_defender button goes down. Each slot keeps
## its own held state, so one player's button never switches the other team.
func read_switch_edge() -> bool:
	var name := action(&"switch_defender")
	var down := is_human() and InputMap.has_action(name) and Input.is_action_pressed(name)
	var edge := down and not _switch_was_down
	_switch_was_down = down
	return edge


## Reads this slot's gameplay buttons into its own buffer (no-op for the CPU).
func sample_input(actions: Array[StringName]) -> void:
	if is_human():
		input.sample(input_slot, actions)


## Points every body of the team at this slot: its buffer and its action prefix
## for a human, nothing for the CPU. Call once when the rosters are built.
func bind_roster(roster: Array) -> void:
	for b: PlayerController in roster:
		if not is_instance_valid(b):
			continue
		b.human_controlled = false
		if is_human():
			b.gameplay_input = input
			b.action_prefix = InputService.slot_prefix(input_slot)
		else:
			b.gameplay_input = null
			b.action_prefix = ""


## Live play: picks and applies the body the human plays (see HumanControl.choose).
## A CPU slot leaves every body to the AI.
func choose_and_apply(ball: Ball, roster: Array, manual_switch := false) -> PlayerController:
	if not is_human():
		return null
	var chosen := control.choose(ball, roster, manual_switch)
	control.apply(chosen, roster)
	return chosen


## Pre-snap on defense: the next defender takes the stick.
func cycle_and_apply(roster: Array) -> PlayerController:
	if not is_human():
		return null
	var chosen := control.cycle(roster)
	control.apply(chosen, roster)
	return chosen


## Between plays: forget the last body and give the stick to nobody.
func release(roster: Array) -> void:
	if not is_human():
		return
	control.reset()
	control.apply(null, roster)
