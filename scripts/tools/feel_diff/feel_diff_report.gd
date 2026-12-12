# Writes the feel-diff reports (issue #618) from compare results: a markdown
# summary that is safe to paste in a PR, a full CSV that stays local, and the
# one-line summary. Same inputs give byte-identical text: fixed order, the drill
# CSV's number format and no timestamp.
#
# Reference mode hides the reference numbers: the markdown shows our value, the
# status, which way we are off and a coarse bucket (docs/decisions/0018). The
# CSV always holds them, so it is never pasted. Baseline mode and
# --show-reference show everything.
class_name FeelDiffReport
extends RefCounted

const CSV_COLUMNS: PackedStringArray = [
	"drill", "arena", "preset", "metric", "unit", "status", "ours_mean", "ours_min", "ours_max",
	"ours_n", "ref_mean", "ref_spread", "ref_n", "ref_row", "tolerance", "gap", "direction", "note",
]
## Notes that would tell a reader what the reference holds.
const LEAKY_NOTES: PackedStringArray = ["reference never happens", "never happens on both sides"]


static func summary_line(results: Array[Dictionary], out_path: String) -> String:
	var c := FeelDiffCompare.counts(results)
	var parts := PackedStringArray()
	parts.append("%d pass" % c["PASS"])
	parts.append("%d fail" % c["FAIL"])
	parts.append("%d missing" % c["MISSING"])
	parts.append("%d no reference" % c["NO_REF"])
	if c["SKIP"] > 0:
		parts.append("%d skipped" % c["SKIP"])
	if c["ERROR"] > 0:
		parts.append("%d error" % c["ERROR"])
	return "feel-diff: %s -> %s" % [", ".join(parts), out_path]


## The full local CSV, every number.
static func csv_text(results: Array[Dictionary]) -> String:
	var csv := DrillCsv.new(CSV_COLUMNS)
	for r in results:
		var ours_mean: float = r["ours_mode"] if r["unit"] == &"enum" and r["ours_n"] > 0 else r["ours_mean"]
		csv.add_fields(PackedStringArray([
			String(r["drill"]), r["arena"], r["preset"], String(r["metric"]), String(r["unit"]),
			r["status"], DrillCsv.format_value(ours_mean),
			DrillCsv.format_value(r["ours_min"]), DrillCsv.format_value(r["ours_max"]),
			str(r["ours_n"]), DrillCsv.format_value(r["ref_mean"]), DrillCsv.format_value(r["ref_spread"]),
			str(r["ref_n"]), str(r["ref_line"]) if r["ref_line"] > 0 else "",
			r["tolerance"], DrillCsv.format_value(r["gap"]), r["direction"],
			r["note"],
		]))
	return csv.to_text()


## The markdown report. `mode` is "reference" or "baseline".
static func markdown(results: Array[Dictionary], catalog: DrillMetricCatalog, mode: String,
		show_reference: bool, label: String, strict: bool) -> String:
	var reveal := show_reference or mode == "baseline"
	var c := FeelDiffCompare.counts(results)
	var lines := PackedStringArray()
	lines.append("# Feel diff")
	lines.append("")
	if not label.is_empty():
		lines.append("Label: %s" % label)
	lines.append("Mode: %s%s" % [mode, "" if reveal else " (reference values hidden)"])
	lines.append("")
	lines.append("**%d pass, %d fail, %d missing, %d no reference, %d skipped**%s" % [
		c["PASS"], c["FAIL"], c["MISSING"], c["NO_REF"], c["SKIP"],
		" (strict: missing counts as a fail)" if strict else ""])
	lines.append("")
	var fails := _with_status(results, "FAIL")
	lines.append("## Fails (%d)" % fails.size())
	lines.append("")
	if fails.is_empty():
		lines.append("None.")
	elif reveal:
		lines.append("| Drill | Arena | Preset | Metric | Ours | Reference | Gap | Tolerance | Note |")
		lines.append("|---|---|---|---|---|---|---|---|---|")
		for r in fails:
			lines.append("| %s | %s | %s | %s | %s | %s | %s | %s | %s |" % [
				r["drill"], r["arena"], r["preset"], r["metric"], _ours_text(r, catalog),
				_ref_text(r, catalog), DrillCsv.format_value(r["gap"]), r["tolerance"], _note(r, reveal)])
	else:
		lines.append("| Drill | Arena | Preset | Metric | Ours | Direction | How far | Note |")
		lines.append("|---|---|---|---|---|---|---|---|")
		for r in fails:
			lines.append("| %s | %s | %s | %s | %s | %s | %s | %s |" % [
				r["drill"], r["arena"], r["preset"], r["metric"], _ours_text(r, catalog),
				r["direction"], r["bucket"], _note(r, reveal)])
	for status in ["MISSING", "SKIP"]:
		var rows := _with_status(results, status)
		if rows.is_empty():
			continue
		lines.append("")
		lines.append("## %s (%d)" % [status.capitalize(), rows.size()])
		lines.append("")
		for r in rows:
			var text := "- %s/%s [%s %s]" % [r["drill"], r["metric"], r["arena"], r["preset"]]
			if status == "SKIP" and not r["note"].is_empty():
				text += ": %s" % r["note"]
			lines.append(text)
	lines.append("")
	lines.append("<details><summary>All %d rows</summary>" % results.size())
	lines.append("")
	lines.append("| Drill | Arena | Preset | Metric | Status | Ours | Direction |")
	lines.append("|---|---|---|---|---|---|---|")
	for r in results:
		lines.append("| %s | %s | %s | %s | %s | %s | %s |" % [
			r["drill"], r["arena"], r["preset"], r["metric"], r["status"],
			_ours_text(r, catalog) if r["status"] != "MISSING" else "", r["direction"]])
	lines.append("")
	lines.append("</details>")
	return "\n".join(lines) + "\n"


static func _with_status(results: Array[Dictionary], status: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in results:
		if r["status"] == status:
			out.append(r)
	return out


static func _ours_text(r: Dictionary, catalog: DrillMetricCatalog) -> String:
	if r["unit"] == &"enum":
		var spec := catalog.find(r["drill"], r["metric"])
		return spec.label_of(r["ours_mode"]) if spec != null else str(r["ours_mode"])
	if r["unit"] == &"frames" and r["ours_mean"] == FeelDiffLoader.NEVER:
		return "never"
	return DrillCsv.format_value(r["ours_mean"])


static func _ref_text(r: Dictionary, catalog: DrillMetricCatalog) -> String:
	if r["unit"] == &"enum":
		var spec := catalog.find(r["drill"], r["metric"])
		return spec.label_of(int(r["ref_mean"])) if spec != null else str(r["ref_mean"])
	if r["unit"] == &"frames" and r["ref_mean"] == FeelDiffLoader.NEVER:
		return "never"
	return DrillCsv.format_value(r["ref_mean"])


static func _note(r: Dictionary, reveal: bool) -> String:
	if not reveal and LEAKY_NOTES.has(r["note"]):
		return "never-happens differs" if r["status"] == "FAIL" else ""
	return r["note"]
