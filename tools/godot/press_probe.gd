# Press probe: a CPU v CPU match through the real match scene, to see what the
# press jam does to the pass game. Runs a fixed number of game frames and prints
# plays, completion rate, sacks, yards and how many jams happened.
#
# Run (Godot on PATH, project imported; one job at a time, they share the cores):
#   godot --headless --fixed-fps 60 --path . res://tools/godot/press_probe.tscn \
#       -- --press 0.5 --frames 36000 --seed 3
# --press sets the CPU press chance (0 turns the jam off) for both defenses.
extends Node

const MATCH_SCENE := "res://scenes/match/match.tscn"


func _ready() -> void:
	var args := _args()
	var chance := float(args.get("press", "0.5"))
	var frames := int(args.get("frames", "36000"))
	var seed_value := int(args.get("seed", "3"))
	seed(seed_value)
	var m := (load(MATCH_SCENE) as PackedScene).instantiate() as Match
	m.human_team = -1
	m.seed_value = seed_value
	m.difficulty = StringName(args.get("difficulty", "pro"))
	add_child(m)
	await get_tree().physics_frame
	var counts := {"jams": 0, "beaten": 0}
	var hooked: Array = []
	for i in frames:
		await get_tree().physics_frame
		if i % 6000 == 0:
			print("press_probe frame %d phase %d" % [i, m.get_phase()])
		for drv: AIDefenseDriver in m.defense_drivers:
			if drv != null and not hooked.has(drv):
				hooked.append(drv)
				drv.press.tuning = drv.press.tuning.duplicate()
				drv.press.tuning.press_chance = chance
				drv.press.jam_started.connect(func(_d, _r, _h) -> void: counts["jams"] += 1)
				drv.press.jam_ended.connect(func(_d, _r, b: bool) -> void: counts["beaten"] += 1 if b else 0)
	var seen := 0
	var planned := 0
	for drv: AIDefenseDriver in hooked:
		seen += drv.press.men_seen
		planned += drv.press.plans_made
	var att := 0
	var comp := 0
	var sacks := 0
	var yd := 0
	var ints := 0
	for t in 2:
		att += m.stats_feed.stats.team_total(t, MatchStats.PASS_ATT)
		comp += m.stats_feed.stats.team_total(t, MatchStats.PASS_COMP)
		sacks += m.stats_feed.stats.team_total(t, MatchStats.SACK)
		yd += m.stats_feed.stats.team_total_yd(t)
		ints += m.stats_feed.stats.team_total(t, MatchStats.PASS_INT)
	var line := "press_probe press=%.2f seed=%d frames=%d: attempts %d completions %d (%.0f%%) sacks %d ints %d total yards %d men %d planned %d jams %d beaten %d score %s" % [
			chance, seed_value, frames, att, comp, 100.0 * comp / maxf(att, 1), sacks, ints, yd, seen, planned, counts["jams"], counts["beaten"],
			str([m.rules.get_score(0), m.rules.get_score(1)]) if m.rules != null else "?"]
	print(line)
	get_tree().quit(0)


func _args() -> Dictionary:
	var out := {}
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		if a[i].begins_with("--"):
			out[a[i].substr(2)] = a[i + 1] if i + 1 < a.size() else "1"
			i += 1
		i += 1
	return out
