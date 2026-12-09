# A team's players (issue #168). Starters come first, then the bench. The array
# is any length: 7v7 now, 11v11 later (docs/decisions/0008).
class_name TeamRoster
extends Resource

@export var team_name: String = ""
@export var players: Array[PlayerData] = []
## Formation role (String) -> jersey number, separately for each side.
## Jerseys are unique within a roster and survive cuts to other roster spots.
@export var offense_depth: Dictionary = {}
@export var defense_depth: Dictionary = {}


## Roster indices for the formation, followed by the remaining bench players.
## Missing or stale assignments use the same slot order as an unedited roster.
func depth_order(formation: Formation) -> PackedInt32Array:
	var chart := offense_depth if formation.side == Formation.Side.OFFENSE else defense_depth
	var order := PackedInt32Array()
	order.resize(formation.slots.size())
	order.fill(-1)
	var used := {}
	for i in formation.slots.size():
		var role := String(formation.slots[i].role)
		if chart.has(role):
			var player := find_by_jersey(int(chart[role]))
			var index := players.find(player) if player != null else -1
			if index >= 0 and not used.has(index):
				order[i] = index
				used[index] = true
	# Keep the default player in every unclaimed slot where still available.
	for i in mini(order.size(), players.size()):
		if order[i] == -1 and players[i] != null and not used.has(i):
			order[i] = i
			used[i] = true
	var next_slot := 0
	for i in players.size():
		if players[i] == null or used.has(i):
			continue
		while next_slot < order.size() and order[next_slot] >= 0:
			next_slot += 1
		if next_slot == order.size():
			order.append(i)
		else:
			order[next_slot] = i
		next_slot += 1
	return order


## Swaps one formation spot with another spot or a bench player on this side.
func swap_depth(formation: Formation, from_slot: int, to_slot: int) -> bool:
	var order := depth_order(formation)
	if from_slot == to_slot or mini(from_slot, to_slot) < 0 \
			or maxi(from_slot, to_slot) >= order.size() \
			or mini(from_slot, to_slot) >= formation.slots.size() \
			or order[from_slot] < 0 or order[to_slot] < 0:
		return false
	var first := order[from_slot]
	order[from_slot] = order[to_slot]
	order[to_slot] = first
	var chart := offense_depth if formation.side == Formation.Side.OFFENSE else defense_depth
	for i in formation.slots.size():
		if order[i] >= 0:
			chart[String(formation.slots[i].role)] = players[order[i]].jersey
	return true


## The first `count` players (the starters for a format).
func starters(count: int) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for i in mini(count, players.size()):
		out.append(players[i])
	return out


## Everyone after the first `count` players.
func bench(count: int) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	for i in range(count, players.size()):
		out.append(players[i])
	return out


func find_by_jersey(number: int) -> PlayerData:
	for p in players:
		if p != null and p.jersey == number:
			return p
	return null


## Problems with the roster, one line each. Empty means valid. Pass the format's
## roster size (TeamConfig.roster_size()) to also check the player count.
func validate(expected_size: int = -1) -> PackedStringArray:
	var errors := PackedStringArray()
	if team_name.strip_edges() == "":
		errors.append("team name is required")
	if expected_size >= 0 and players.size() != expected_size:
		errors.append("roster has %d players, expected %d" % [players.size(), expected_size])
	var seen := {}
	for p in players:
		if p == null:
			errors.append("roster has an empty slot")
			continue
		for e in p.validate():
			errors.append("%s: %s" % [p.display_name(), e])
		if seen.has(p.jersey):
			errors.append("jersey %d used twice" % p.jersey)
		seen[p.jersey] = true
	return errors
