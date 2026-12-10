# Tests for DraftCombine (issue #363).
extends GdUnitTestSuite


func _prospect(id: int, spd: int, jmp: int, agi: int, str_r: int, pot: int) -> FranchiseProspects.Prospect:
	var p := FranchiseProspects.Prospect.new()
	p.id = id
	p.potential = pot
	p.ratings = {
		"speed": spd,
		"acceleration": spd,
		"jumping": jmp,
		"agility": agi,
		"strength": str_r,
	}
	return p


func test_combine_is_deterministic_and_does_not_leak_potential() -> void:
	var a := _prospect(10, 95, 80, 82, 70, 60)
	var b := _prospect(10, 95, 80, 82, 70, 99)
	var ca := DraftCombine.evaluate(a, 77)
	var cb := DraftCombine.evaluate(b, 77)
	assert_dict(ca).is_equal(cb)
	assert_float(float(ca["forty_s"])).is_between(4.22, 5.45)
	assert_bool(ca["standout"] == &"BURNER").is_true()


func test_combine_distinguishes_powerhouse_and_evaluates_pool() -> void:
	var lifter := _prospect(20, 65, 65, 65, 95, 85)
	var res := DraftCombine.evaluate_pool([lifter], 12)
	assert_bool(res.has(20)).is_true()
	assert_str(String(res[20]["standout"])).is_equal("POWERHOUSE")
