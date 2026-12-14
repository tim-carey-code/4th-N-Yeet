# The comparison maths of the feel-diff tool (issue #618): match our groups to
# reference rows, give each pair a status and sum up the exit code. Pure: no
# files, no scene, so tests feed it small invented groups.
#
# Statuses: PASS, FAIL, MISSING (reference has it, we do not), NO_REF (we have
# it, the reference does not), SKIP (tolerance says skip), ERROR.
class_name FeelDiffCompare
extends RefCounted

## Floats compare with this margin, the CSV's own precision.
const MARGIN := 0.0001
const ARENA_ORDER: Array[String] = ["7v7", "11v11"]
const PRESET_ORDER: Array[String] = ["low", "mid", "high"]


## Compares every group against `ref_rows`. `exact` (baseline mode) means
## reference rows came from our own runs, so min and max are compared too.
## Returns result rows in catalog order, then arena, then preset.
static func compare_all(groups: Array[Dictionary], ref_rows: Array[Dictionary],
		catalog: DrillMetricCatalog, table: FeelDiffToleranceTable, strict: bool = false) -> Array[Dictionary]:
	var order := {}
	for i in catalog.metrics.size():
		order[catalog.metrics[i].key()] = i
	var sorted := groups.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _sort_key(a, order) < _sort_key(b, order))
	# Candidates per drill/metric, each remembered by its index in ref_rows so
	# "used" never depends on how a Dictionary compares.
	var by_metric := {}
	var by_metric_idx := {}
	for i in ref_rows.size():
		var k := "%s/%s" % [ref_rows[i]["drill"], ref_rows[i]["metric"]]
		if not by_metric.has(k):
			by_metric[k] = []
			by_metric_idx[k] = []
		by_metric[k].append(ref_rows[i])
		by_metric_idx[k].append(i)
	var used := {}
	var results: Array[Dictionary] = []
	for g in sorted:
		var spec := catalog.find(g["drill"], g["metric"])
		var k := "%s/%s" % [g["drill"], g["metric"]]
		var pick := find_reference_index(by_metric.get(k, []), g["arena"], g["preset"])
		if pick < 0:
			results.append(_row(g, {}, "NO_REF", "", "", "", "no reference row"))
			continue
		var ref_index: int = by_metric_idx[k][pick]
		used[ref_index] = true
		results.append(compare_group(g, ref_rows[ref_index], spec, table.resolve(spec)))
	# Reference rows nothing matched: we have no number for them.
	var missing: Array[Dictionary] = []
	for i in ref_rows.size():
		if not used.has(i):
			missing.append(ref_rows[i])
	missing.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _sort_key(a, order) < _sort_key(b, order))
	for r in missing:
		results.append(_row({"drill": r["drill"], "metric": r["metric"], "arena": r["arena"],
			"preset": r["preset"], "unit": r["unit"]}, r, "MISSING", "", "", "",
			"we have no rows for this" if not strict else "we have no rows for this (strict)"))
	return results


## The most specific reference row for an arena and preset: exact both, then
## exact preset, then exact arena, then "*" and "*". Empty when none fits.
static func find_reference(candidates: Array, arena: String, preset: String) -> Dictionary:
	var i := find_reference_index(candidates, arena, preset)
	return candidates[i] if i >= 0 else {}


## Same, but returns the index into `candidates`, or -1 when none fits.
static func find_reference_index(candidates: Array, arena: String, preset: String) -> int:
	var best := -1
	var best_score := -1
	for i in candidates.size():
		var r: Dictionary = candidates[i]
		if r["arena"] != "*" and r["arena"] != arena:
			continue
		if r["preset"] != "*" and r["preset"] != preset:
			continue
		var score := (1 if r["arena"] != "*" else 0) + (2 if r["preset"] != "*" else 0)
		if score > best_score:
			best = i
			best_score = score
	return best


## Status for one group against one reference row.
static func compare_group(g: Dictionary, ref: Dictionary, spec: DrillMetricSpec,
		tol: FeelDiffTolerance) -> Dictionary:
	if tol == null:
		return _row(g, ref, "ERROR", "", "", "", "no tolerance for unit '%s'" % spec.unit)
	var tol_text := tol.describe(spec.unit)
	if tol.mode == "skip":
		return _row(g, ref, "SKIP", tol_text, "", "", tol.note)
	if spec.unit == &"enum":
		return _compare_enum(g, ref, spec, tol_text)
	var baseline := not is_nan(ref["min"])
	var frames := spec.unit == &"frames"
	var never: int = g["never"]
	# Reps that disagree on whether it happens: only a baseline with the same split can pass.
	if frames and never > 0 and never < g["n"]:
		var split := "%d of %d never" % [never, g["n"]]
		if not baseline or ref.get("never_n", -1) != never or ref.get("n", -1) != g["n"]:
			return _row(g, ref, "FAIL", tol_text, "", "", split)
	var ours_never: bool = frames and never == g["n"]
	if ours_never or ref["never"]:
		if ours_never and ref["never"]:
			return _row(g, ref, "PASS", tol_text, "", "", "never happens on both sides")
		var side := "ours never happens" if ours_never else "reference never happens"
		return _row(g, ref, "FAIL", tol_text, "", "", side)
	var gap: float = g["mean"] - ref["mean"]
	var band := tol.band(ref["mean"])
	var ok := absf(gap) <= band + MARGIN
	if baseline:
		ok = ok and absf(g["min"] - ref["min"]) <= band + MARGIN \
			and absf(g["max"] - ref["max"]) <= band + MARGIN
	var direction := "" if absf(gap) <= MARGIN else ("higher" if gap > 0.0 else "lower")
	if ok:
		return _row(g, ref, "PASS", tol_text, direction, "", "", gap)
	var worst := absf(gap)
	if baseline:
		worst = maxf(worst, maxf(absf(g["min"] - ref["min"]), absf(g["max"] - ref["max"])))
	return _row(g, ref, "FAIL", tol_text, direction, bucket(worst, band),
		"min or max moved" if baseline and absf(gap) <= band + MARGIN else "", gap)


static func _compare_enum(g: Dictionary, ref: Dictionary, spec: DrillMetricSpec, tol_text: String) -> Dictionary:
	var ours_label := "%s %d/%d" % [spec.label_of(g["mode"]), g["mode_n"], g["n"]]
	if g["mode"] == int(ref["mean"]):
		return _row(g, ref, "PASS", tol_text, "", "", ours_label)
	return _row(g, ref, "FAIL", tol_text, "", "", ours_label)


## How far past the tolerance: "within 2x", "2 to 5x" or "over 5x" of the band.
static func bucket(gap: float, band: float) -> String:
	if band <= 0.0:
		return "over 5x"
	var ratio := absf(gap) / band
	if ratio <= 2.0:
		return "within 2x"
	if ratio <= 5.0:
		return "2 to 5x"
	return "over 5x"


## Counts per status.
static func counts(results: Array[Dictionary]) -> Dictionary:
	var c := {"PASS": 0, "FAIL": 0, "MISSING": 0, "NO_REF": 0, "SKIP": 0, "ERROR": 0}
	for r in results:
		c[r["status"]] += 1
	return c


## 1 for any ERROR, else 2 for any FAIL (or MISSING with `strict`), else 0.
static func exit_code(results: Array[Dictionary], strict: bool = false) -> int:
	var c := counts(results)
	if c["ERROR"] > 0:
		return 1
	if c["FAIL"] > 0 or (strict and c["MISSING"] > 0):
		return 2
	return 0


static func _row(g: Dictionary, ref: Dictionary, status: String, tol_text: String,
		direction: String, bucket_text: String, note: String, gap: float = NAN) -> Dictionary:
	return {
		"drill": g["drill"], "metric": g["metric"], "arena": g["arena"], "preset": g["preset"],
		"unit": g["unit"], "status": status,
		"ours_mean": g.get("mean", NAN), "ours_min": g.get("min", NAN), "ours_max": g.get("max", NAN),
		"ours_n": g.get("n", 0), "ours_mode": g.get("mode", 0),
		"ref_mean": ref.get("mean", NAN), "ref_spread": ref.get("spread", NAN), "ref_n": ref.get("n", 0),
		"ref_line": ref.get("line", 0),
		"tolerance": tol_text, "gap": gap, "direction": direction, "bucket": bucket_text, "note": note,
	}


static func _sort_key(g: Dictionary, order: Dictionary) -> int:
	var metric_idx: int = order.get("%s/%s" % [g["drill"], g["metric"]], 9999)
	var arena_idx := ARENA_ORDER.find(g["arena"])
	var preset_idx := PRESET_ORDER.find(g["preset"])
	# "*" and unknown names sort first.
	return metric_idx * 100 + (arena_idx + 1) * 10 + (preset_idx + 1)
