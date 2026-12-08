# Franchise saves (issue #181, docs/gdd/09: 3 franchise slots, versioned). The
# file side (slots, crash-safe writes, backups, the file format version and Steam
# Cloud) is SaveService's; this wraps a FranchiseState in it with its own
# franchise_save_version, so the franchise data can change shape without
# touching other saves.
#
# Migrations: when FranchiseState's data changes shape, bump SAVE_VERSION and
# add a step to migrations (from_version -> a static func taking the data at
# from_version and returning it at from_version + 1).
class_name FranchiseSave
extends RefCounted

const SAVE_VERSION := 1
const KEY_VERSION := "franchise_save_version"
const KEY_STATE := "franchise"

## from_version -> Callable(Dictionary) -> Dictionary. None yet (version 1).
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
		if not migrations.has(version):
			push_error("FranchiseSave: no migration from version %d" % version)
			return {}
		out = (migrations[version] as Callable).call(out)
		version += 1
		out[KEY_VERSION] = version
	return out
