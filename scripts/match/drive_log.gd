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

var drives: Array[Dictionary] = []
var _active: Dictionary = {}


func reset() -> void:
	drives.clear()
	_active = {}


## Read-only snapshot of the active drive; mutating it never touches the log.
func active_drive() -> Dictionary:
	return _active.duplicate(true)


func drive_count() -> int:
	return drives.size() + (0 if _active.is_empty() else 1)


func start_drive(team: int, start_yd: float, quarter: int, clock_s: float) -> void:
	if not _active.is_empty():
		finish_drive(Result.INTERRUPTED, clock_s)
	var next_number := drives.size() + 1
	for d in drives:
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
	drives.append(completed)
	_active = {}
	# Hand out a copy so the caller can't mutate stored history.
	return completed.duplicate(true)


## Returns all completed drives for a specific team.
func drives_for_team(team: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in drives:
		if int(d["team"]) == team:
			out.append(d)
	return out


## Total plays logged across all completed and active drives.
func total_plays() -> int:
	var n := 0
	for d in drives:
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
		"drives": drives.duplicate(true),
		"active": _active.duplicate(true),
	}


static func from_dict(d: Dictionary) -> DriveLog:
	var out := DriveLog.new()
	var saved_drives: Variant = d.get("drives", [])
	if saved_drives is Array:
		for item in saved_drives:
			if item is Dictionary:
				out.drives.append((item as Dictionary).duplicate(true))
	var saved_active: Variant = d.get("active", {})
	if saved_active is Dictionary and not (saved_active as Dictionary).is_empty():
		out._active = (saved_active as Dictionary).duplicate(true)
	return out
