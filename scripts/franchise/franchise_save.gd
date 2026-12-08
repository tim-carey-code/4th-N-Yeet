# Franchise saves (issue #181, docs/gdd/09: 3 franchise slots, versioned). The
# file side (slots, crash-safe writes, backups, the file format version and Steam
# Cloud) is SaveService's; this wraps a FranchiseState in it with its own
# franchise_save_version, so the franchise data can change shape without
# touching other saves.
#
# Migrations: when FranchiseState's data changes shape, bump SAVE_VERSION and
# add a step to _builtin_migration (from_version -> a static func taking the
# data at from_version and returning it at from_version + 1). migrations (a
# static var) can override or add steps from outside, mostly for tests.
#
# Version history:
#   2 (issue #194): drafts (street_draft, rookie_draft), the recruit-after-win
#     offer (recruit_team, recruit_player), scout_points on the progress, and
#     look/archetype/boosts/spent_points on roster players. Older saves get
#     empty drafts, 0 scout points and no boosts.
class_name FranchiseSave
extends RefCounted

const SAVE_VERSION := 2
const KEY_VERSION := "franchise_save_version"
const KEY_STATE := "franchise"

## What a v2 roster player has that a v1 player doesn't; a migration fills
## these in. The values match from_dict's defaults.
const V2_PLAYER_DEFAULTS: Dictionary = {
	"archetype": 0,
	"height_in": 72,
	"weight_lb": 200,
	"dominant_hand": 0,
	"wears_helmet": true,
	"boosts": {},
	"spent_points": 0,
}

## from_version -> Callable(Dictionary) -> Dictionary. Overrides for the
## built-in chain below (tests use this to fake steps).
static var migrations: Dictionary = {}


## Writes state to the slot through service (the SaveService autoload, or a test
## instance). Returns the SaveService error.
static func save_state(service: Node, slot: int, state: FranchiseState) -> Error:
	return service.save_slot(slot, {KEY_VERSION: SAVE_VERSION, KEY_STATE: state.to_dict()})


## The franchise in the slot, or null if the slot is empty, not a franchise,
## from a newer game version or can't be migrated.
static func load_state(service: Node, slot: int, tuning: FranchiseTuning) -> FranchiseState:
	var data: Dictionary = service.load_slot(slot)
	if data.is_empty() or not data.has(KEY_VERSION) or not data.has(KEY_STATE):
		return null
	var migrated := migrate(data)
	if migrated.is_empty() or not migrated.get(KEY_STATE) is Dictionary:
		return null
	return FranchiseState.from_dict(migrated[KEY_STATE], tuning)


## data brought up to SAVE_VERSION, or {} if it is newer or a step is missing.
static func migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get(KEY_VERSION, 0))
	if version > SAVE_VERSION:
		push_warning("FranchiseSave: save version %d is newer than %d" % [version, SAVE_VERSION])
		return {}
	var out := data
	while version < SAVE_VERSION:
		var step: Callable = migrations.get(version, Callable())
		if not step.is_valid():
			step = _builtin_migration(version)
		if not step.is_valid():
			push_error("FranchiseSave: no migration from version %d" % version)
			return {}
		out = step.call(out)
		version += 1
		out[KEY_VERSION] = version
	return out


## The shipped migration chain.
static func _builtin_migration(from_version: int) -> Callable:
	if from_version == 1:
		return _migrate_1_to_2
	return Callable()


## v1 -> v2 (issue #194): drafts, the recruit offer and scout points are new
## (older saves never had a draft, so they stay empty and keep playing), and
## every roster player gains the look/archetype and respec fields.
static func _migrate_1_to_2(data: Dictionary) -> Dictionary:
	var state: Dictionary = data.get(KEY_STATE, {})
	if not state.has("progress"):
		state["progress"] = {}
	var progress: Dictionary = state["progress"]
	if not progress.has("scout_points"):
		progress["scout_points"] = 0
	state["progress"] = progress
	for key in ["street_draft", "rookie_draft", "recruit_player"]:
		if not state.has(key):
			state[key] = {}
	if not state.has("recruit_team"):
		state["recruit_team"] = ""
	for player in state.get("roster", []):
		for key in V2_PLAYER_DEFAULTS:
			if not player.has(key):
				player[key] = V2_PLAYER_DEFAULTS[key]
	data[KEY_STATE] = state
	return data
