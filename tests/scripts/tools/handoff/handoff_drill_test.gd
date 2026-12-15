# Tests for the handoff drill (issue #759): it runs headless, writes its summary, and
# the shipped tuning keeps the two things it found fixed: a reversal no longer
# snaps the legs from sprint to jog in one frame, and the jog-to-sprint blend zone no
# longer skates the planted foot.
extends GdUnitTestSuite

const DrillScript := preload("res://scripts/tools/handoff/handoff_drill.gd")
const TUNING := preload("res://data/players/player_visual_tuning.tres")


func test_the_shipped_tuning_is_valid() -> void:
	assert_array(Array(TUNING.validate())).is_empty()
	assert_float(TUNING.gait_blend_width_mps).is_greater(0.0)
	assert_float(TUNING.blend_slew_mps2).is_greater(0.0)


func test_a_bad_gait_blend_or_slew_is_refused() -> void:
	var t := TUNING.duplicate() as PlayerVisualTuning
	t.gait_blend_width_mps = t.sprint_speed_mps
	t.blend_slew_mps2 = -1.0
	assert_int(t.validate().size()).is_greater_equal(2)


func test_the_blend_follows_a_sudden_stop_no_faster_than_the_slew() -> void:
	var body := auto_free(preload("res://scenes/match/player_capsule.tscn").instantiate()) as PlayerController
	body.human_controlled = false
	add_child(body)
	var v := body.get_node("Visual") as PlayerVisual
	v.apply(6.0, false, false, 1.0 / 60.0)
	v.blend_position = 6.0
	v.apply(0.0, false, false, 1.0 / 60.0)
	assert_float(v.blend_position).is_equal_approx(6.0 - TUNING.blend_slew_mps2 / 60.0, 0.001)
	# No delta: the blend is exact, as the older callers expect.
	v.apply(2.0, false, false)
	assert_float(v.blend_position).is_equal(2.0)


func test_the_drill_runs_one_handoff_and_writes_its_summary() -> void:
	var drill: Node = auto_free(DrillScript.new())
	add_child(drill)
	var out := "user://handoff_test"
	var code: int = await drill.run_from_args(PackedStringArray(["--only", "run_to_reverse", "--out", ProjectSettings.globalize_path(out)]))
	assert_int(code).is_equal(0)
	var f := FileAccess.open(out + "/handoff_summary.csv", FileAccess.READ)
	assert_object(f).is_not_null()
	var text := f.get_as_text()
	assert_str(text).contains("handoff,frame,speed,pop_deg")
	assert_str(text).contains("run_to_reverse")


## The reviewer's finding on PR 776: swapping the jog and sprint legs inside a hard
## stop doubled the stop pop (27 deg to 47-94). Held, it stays near the old 21-39.
func test_a_hard_stop_from_a_run_does_not_pop_at_any_stride_phase() -> void:
	var drill: Node = auto_free(DrillScript.new())
	add_child(drill)
	var out := ProjectSettings.globalize_path("user://handoff_stop_test")
	await drill.run_from_args(PackedStringArray(["--only", "run_to_stop", "--out", out]))
	var f := FileAccess.open(out + "/handoff_summary.csv", FileAccess.READ)
	f.get_line()
	var rows := 0
	while not f.eof_reached():
		var cols := f.get_csv_line()
		if cols.size() < 6 or cols[0] == "":
			continue
		rows += 1
		assert_float(float(cols[3])).is_less(45.0)
	assert_int(rows).is_greater_equal(5)
