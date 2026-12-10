# Structured Drive Chart & Play-by-Play Log (issue #344).
# Pure RefCounted, read-only, JSON-safe: records every play and completed drive
# in a match (start spot, play count, net yards, elapsed time, drive result,
# and per-play records with play name, down/distance, yards, and big-play flags).
class_name DriveLog
extends RefCounted

enum Result { IN_PROGRESS, TOUCHDOWN, TURNOVER_ON_DOWNS, INTERCEPTION, FUMBLE, SAFETY, END_OF_HALF, GAME_END, INTERRUPTED }

## Named play flags so callers never pass a typo'd StringName silently.
const FLAG_FIRST_DOWN := &"first_down"
const FLAG_TOUCHDOWN := &"touchdown"
const FLAG_WALL_CATCH := &"wall_catch"
const FLAG_INTERCEPTION := &"interception"
const FLAG_FUMBLE := &"forced_fumble"
const FLAG_BIG_HIT := &"big_hit"
const FLAG_SACK := &"sack"
const FLAG_FOURTH_DOWN := &"fourth_down"

## Backing history is private: every read goes through a copying accessor, so
## no caller can mutate a completed drive (which would corrupt total_plays()
## and the next to_dict() save).
var _drives: Array[Dictionary] = []
var _active: Dictionary = {}


func reset() -> void:
	_drives.clear()
	_active = {}


## Read-only snapshot of the active drive; mutating it never touches the log.
func active_drive() -> Dictionary:
	return _active.duplicate(true)


## Read-only snapshots of the completed drives, in drive order.
func drives_snapshot() -> Array[Dictionary]:
	return _duplicate_drives(_drives)


func drive_count() -> int:
	return _drives.size() + (0 if _active.is_empty() else 1)


## prev_end_clock_s closes a still-open drive with its real end clock. Pass it
## when that drive spans a quarter break: the inferred clock (start - elapsed)
## clamps to 0:00 there. -1.0 keeps the inferred value. clock_s itself belongs
## to the new drive's quarter and is never used for the old one.
func start_drive(team: int, start_yd: float, quarter: int, clock_s: float,
		prev_end_clock_s: float = -1.0) -> void:
	if not _active.is_empty():
		finish_drive(Result.INTERRUPTED, prev_end_clock_s)
	var next_number := _drives.size() + 1
	for d in _drives:
		next_number = maxi(next_number, int(d.get("drive_number", 0)) + 1)
	_active = {
		"drive_number": next_number,
		"team": team,
		"start_yd": start_yd,
		"quarter": quarter,
		"start_clock_s": clock_s,
		"end_clock_s": clock_s,
		"elapsed_s": 0.0,
		"net_yards": 0.0,
		"result": Result.IN_PROGRESS,
		"plays": [],
	}


func record_play(down: int, to_go_yd: float, play_name: String, yards_gained: float,
		elapsed_s: float, flags: Array[StringName] = []) -> void:
	if _active.is_empty():
		return
	var flag_strings: Array[String] = []
	for f in flags:
		flag_strings.append(String(f))
	(_active["plays"] as Array).append({
		"down": down,
		"to_go_yd": to_go_yd,
		"play_name": play_name,
		"yards": yards_gained,
		"elapsed_s": maxf(elapsed_s, 0.0),
		"flags": flag_strings,
	})
	_active["net_yards"] = float(_active["net_yards"]) + yards_gained
	var clamped := maxf(elapsed_s, 0.0)
	_active["elapsed_s"] = float(_active.get("elapsed_s", 0.0)) + clamped
	# end_clock_s is a convenience for same-quarter drives; the clock resets each
	# quarter, so callers spanning a quarter break pass an explicit end_clock_s
	# to finish_drive() (elapsed_s stays correct across resets).
	_active["end_clock_s"] = maxf(float(_active["end_clock_s"]) - clamped, 0.0)


func finish_drive(result: Result, end_clock_s: float = -1.0) -> Dictionary:
	if _active.is_empty():
		return {}
	_active["result"] = result
	if end_clock_s >= 0.0:
		_active["end_clock_s"] = end_clock_s
	var completed := _active.duplicate(true)
	_drives.append(completed)
	_active = {}
	# Hand out a copy so the caller can't mutate stored history.
	return completed.duplicate(true)


## Returns read-only snapshots of all completed drives for a specific team.
func drives_for_team(team: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in _drives:
		if int(d["team"]) == team:
			out.append(d.duplicate(true))
	return out


## Total plays logged across all completed and active drives.
func total_plays() -> int:
	var n := 0
	for d in _drives:
		n += (d["plays"] as Array).size()
	if not _active.is_empty():
		n += (_active["plays"] as Array).size()
	return n


## Short human-readable recap string for one drive via HUD translations.
static func summarize_drive(drive: Dictionary) -> String:
	if drive.is_empty():
		return ""
	var count := (drive.get("plays", []) as Array).size()
	var yds := roundi(float(drive.get("net_yards", 0.0)))
	var res := String(TranslationServer.translate(result_key(int(drive.get("result", Result.IN_PROGRESS)))))
	var fmt_key := &"HUD_DRIVE_SUMMARY_ONE" if count == 1 else &"HUD_DRIVE_SUMMARY"
	return String(TranslationServer.translate(fmt_key)).format({"count": count, "yards": yds, "result": res})


static func result_key(result: int) -> StringName:
	match result:
		Result.TOUCHDOWN: return &"HUD_DRIVE_RES_TD"
		Result.TURNOVER_ON_DOWNS: return &"HUD_DRIVE_RES_DOWNS"
		Result.INTERCEPTION: return &"HUD_DRIVE_RES_INT"
		Result.FUMBLE: return &"HUD_DRIVE_RES_FUMBLE"
		Result.SAFETY: return &"HUD_DRIVE_RES_SAFETY"
		Result.END_OF_HALF: return &"HUD_DRIVE_RES_HALF"
		Result.GAME_END: return &"HUD_DRIVE_RES_END"
		Result.INTERRUPTED: return &"HUD_DRIVE_RES_INTERRUPTED"
	return &"HUD_DRIVE_RES_LIVE"


func to_dict() -> Dictionary:
	return {
		"drives": _drives.duplicate(true),
		"active": _active.duplicate(true),
	}


static func from_dict(d: Dictionary) -> DriveLog:
	var out := DriveLog.new()
	var saved_drives: Variant = d.get("drives", [])
	if saved_drives is Array:
		for item in saved_drives:
			if item is Dictionary:
				out._drives.append(_normalize_drive(item))
	var saved_active: Variant = d.get("active", {})
	if saved_active is Dictionary and not (saved_active as Dictionary).is_empty():
		out._active = _normalize_drive(saved_active)
	return out


static func _duplicate_drives(source: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in source:
		out.append(d.duplicate(true))
	return out


## Rebuilds a stored drive record with defaults for every missing key, so a
## partial record from an old save can never break a read or a continued drive.
## Every field is type-checked (a saved null or string never reaches a
## constructor) and finite-checked (a JSON "1e999" overflow never survives
## as inf), and missing drive totals are derived from the retained plays.
static func _normalize_drive(d: Dictionary) -> Dictionary:
	var plays := _normalize_plays(d.get("plays", []))
	var play_yards := 0.0
	var play_elapsed := 0.0
	for p in plays:
		play_yards += float(p["yards"])
		play_elapsed += float(p["elapsed_s"])
	var start_clock := _num(d.get("start_clock_s"), 0.0)
	var elapsed := maxf(_num(d.get("elapsed_s"), play_elapsed), 0.0)
	return {
		"drive_number": int(_num(d.get("drive_number"), 0.0)),
		"team": int(_num(d.get("team"), 0.0)),
		"start_yd": _num(d.get("start_yd"), 0.0),
		"quarter": int(_num(d.get("quarter"), 1.0)),
		"start_clock_s": start_clock,
		"end_clock_s": _num(d.get("end_clock_s"), maxf(start_clock - elapsed, 0.0)),
		"elapsed_s": elapsed,
		"net_yards": _num(d.get("net_yards"), play_yards),
		"result": int(_num(d.get("result"), float(Result.IN_PROGRESS))),
		"plays": plays,
	}


## A saved number as a float, or the fallback when it is missing, not a
## number, or non-finite. A JSON overflow like "1e999" restores as inf, and
## SaveService refuses any non-finite number on the next save_slot() with
## ERR_INVALID_DATA, so a non-finite value is treated like every other bad
## field: replaced with the fallback.
static func _num(v: Variant, fallback: float) -> float:
	if v is int or (v is float and is_finite(v)):
		return float(v)
	return fallback


## Rebuilds stored play records the same way; flags always come back typed.
static func _normalize_plays(saved: Variant) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if saved is Array:
		for item in saved:
			if item is Dictionary:
				var p: Dictionary = item
				var flags: Array[String] = []
				var saved_flags: Variant = p.get("flags", [])
				if saved_flags is Array:
					for f in saved_flags:
						if f is String or f is StringName:
							flags.append(String(f))
				var saved_name: Variant = p.get("play_name")
				out.append({
					"down": int(_num(p.get("down"), 0.0)),
					"to_go_yd": _num(p.get("to_go_yd"), 0.0),
					"play_name": String(saved_name) if saved_name is String or saved_name is StringName else "",
					"yards": _num(p.get("yards"), 0.0),
					"elapsed_s": maxf(_num(p.get("elapsed_s"), 0.0), 0.0),
					"flags": flags,
				})
	return out
