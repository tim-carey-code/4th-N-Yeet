# Tests for HitTier (issue #470): the tier boundaries, the wrap cap, the big-hit
# floor, the advantage bonus and the closing speed. Also that a real Tackle
# reports the tier on hit_landed.
extends GdUnitTestSuite

const EventsScript := preload("res://scripts/autoload/events.gd")

var _t: HitTierTuning


func before_test() -> void:
	_t = load("res://data/match/hit_tier_tuning.tres") as HitTierTuning


func test_shipped_tuning_is_valid() -> void:
	assert_array(Array(_t.validate())).is_empty()


func test_bad_tuning_is_reported() -> void:
	var bad := HitTierTuning.new()
	assert_int(bad.validate().size()).is_greater(0)


func test_boundaries_between_tiers_for_a_big_hit() -> void:
	var edges := _t.tier_min_closing_mps
	# A big hit is never below big_hit_min_tier, so check the tiers above it.
	assert_int(HitTier.classify(edges[2] - 0.01, 0.0, Tackle.Outcome.BIG_HIT, _t)).is_equal(
			maxi(HitTier.Tier.HEAVY, _t.big_hit_min_tier))
	assert_int(HitTier.classify(edges[2], 0.0, Tackle.Outcome.BIG_HIT, _t)).is_equal(HitTier.Tier.MONSTER)
	assert_int(HitTier.classify(0.0, 0.0, Tackle.Outcome.BIG_HIT, _t)).is_equal(_t.big_hit_min_tier)


func test_boundaries_between_tiers_for_a_wrap() -> void:
	var edges := _t.tier_min_closing_mps
	assert_int(HitTier.classify(edges[0] - 0.01, 0.0, Tackle.Outcome.WRAP, _t)).is_equal(HitTier.Tier.LIGHT)
	assert_int(HitTier.classify(edges[0], 0.0, Tackle.Outcome.WRAP, _t)).is_equal(HitTier.Tier.SOLID)
	# A wrap is capped, however fast.
	assert_int(HitTier.classify(99.0, 1.0, Tackle.Outcome.WRAP, _t)).is_equal(_t.wrap_max_tier)


func test_advantage_moves_a_hit_across_a_boundary() -> void:
	var edge := _t.tier_min_closing_mps[2]
	var just_under := edge - _t.advantage_bonus_mps * 0.5
	assert_int(HitTier.classify(just_under, 0.0, Tackle.Outcome.BIG_HIT, _t)).is_less(HitTier.Tier.MONSTER)
	assert_int(HitTier.classify(just_under, 1.0, Tackle.Outcome.BIG_HIT, _t)).is_equal(HitTier.Tier.MONSTER)


func test_other_outcomes_are_light() -> void:
	for outcome in [Tackle.Outcome.NONE, Tackle.Outcome.BROKEN_TACKLE, Tackle.Outcome.STUMBLE,
			Tackle.Outcome.FUMBLE]:
		assert_int(HitTier.classify(20.0, 1.0, outcome, _t)).is_equal(HitTier.Tier.LIGHT)


func test_missing_tuning_is_light() -> void:
	assert_int(HitTier.classify(20.0, 1.0, Tackle.Outcome.BIG_HIT, null)).is_equal(HitTier.Tier.LIGHT)


func test_closing_speed_from_bodies_and_from_contest_speeds() -> void:
	var a: CharacterBody3D = auto_free(CharacterBody3D.new())
	var b: CharacterBody3D = auto_free(CharacterBody3D.new())
	a.velocity = Vector3(0, 0, 7)
	b.velocity = Vector3(0, 0, -6)
	assert_float(HitTier.closing_speed(a, b, 1.0, 1.0)).is_equal_approx(13.0, 0.001)
	b.velocity = Vector3(0, 0, 7)
	assert_float(HitTier.closing_speed(a, b, 1.0, 1.0)).is_equal_approx(0.0, 0.001)
	assert_float(HitTier.closing_speed(null, null, 3.0, 4.0)).is_equal(7.0)


func test_a_real_tackle_reports_the_tier() -> void:
	var bus: Node = EventsScript.new()
	var tackle: Tackle = Tackle.new()
	tackle.events = bus
	add_child(tackle)
	bus.match_phase_changed.emit(MatchStateMachine.Phase.LIVE, MatchStateMachine.Phase.PRE_SNAP, false)
	tackle.tuning = tackle.tuning.duplicate()
	tackle.tuning.broken_tackle_base = 0.0
	tackle.tuning.stumble_base = 0.0
	tackle.tuning.wrap_base = 1.0
	tackle.tuning.big_hit_base = 0.0
	# The carrier outweighs the tackler here, so the shifts would give broken tackle and
	# stumble a random share of the roll (no hit_landed). Zero them: only WRAP can happen.
	tackle.tuning.broken_tackle_shift = 0.0
	tackle.tuning.stumble_shift = 0.0
	tackle.tuning.big_hit_shift = 0.0
	tackle.tuning.wrap_fumble_chance = 0.0
	var got: Array = []
	tackle.hit_landed.connect(func(_c: Node3D, _t2: Node3D, outcome: int, tier: int, closing: float) -> void:
		got.append([outcome, tier, closing]))
	var records: Array[ContactEvent] = []
	tackle.contact_made.connect(func(e: ContactEvent) -> void: records.append(e))
	var carrier: CharacterBody3D = auto_free(CharacterBody3D.new())
	var tackler: CharacterBody3D = auto_free(CharacterBody3D.new())
	carrier.velocity = Vector3(0, 0, 8)
	tackler.velocity = Vector3(0, 0, -7)
	var c := TackleParticipant.create(95.0, 8.0)
	var d := TackleParticipant.create(95.0, 7.0)
	tackle.attempt_tackle(carrier, c, tackler, d)
	assert_int(got.size()).is_equal(1)
	assert_int(got[0][0]).is_equal(Tackle.Outcome.WRAP)
	assert_int(got[0][1]).is_equal(_t.wrap_max_tier)
	assert_float(got[0][2]).is_equal_approx(15.0, 0.001)
	# The shared record (#554) rides along with the same numbers.
	assert_int(records.size()).is_equal(1)
	assert_int(records[0].kind).is_equal(ContactEvent.Kind.TACKLE)
	assert_int(records[0].outcome).is_equal(got[0][0])
	assert_int(records[0].tier).is_equal(got[0][1])
	assert_float(records[0].closing_speed_mps).is_equal_approx(15.0, 0.001)
	assert_object(records[0].actor).is_same(tackler)
	assert_object(records[0].target).is_same(carrier)
	remove_child(tackle)
	tackle.free()
	bus.free()
