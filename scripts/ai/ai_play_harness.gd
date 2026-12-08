# One AI-vs-AI play, headless (issue #25): an OffenseCoordinator (#24) against a
# DefenseCoordinator. The base the 500-game sim (#26) builds on. Live play goes
# through Ball and MatchStateMachine instead (#72).
class_name AIPlayHarness
extends RefCounted

enum Result { NONE, TACKLED, TOUCHDOWN, INCOMPLETE, INTERCEPTED, THROW_AWAY, TIMEOUT }

var offense := OffenseCoordinator.new()
var defense := DefenseCoordinator.new()
var result: Result = Result.NONE
## Yards gained toward the offense's goal (where the carrier went down).
var yards_gained: float = 0.0
var elapsed_s: float = 0.0


## Sets up both sides. The offense attacks offense_attack_dir from los_yd.
func setup(offense_play: Play, defense_play: Play, arena: ArenaData,
		offense_tuning: OffenseAITuning, defense_tuning: DefenseAITuning,
		los_yd: float, offense_attack_dir: int = 1, seed_value: int = 1) -> bool:
	result = Result.NONE
	yards_gained = 0.0
	elapsed_s = 0.0
	if not offense.setup(offense_play, arena, offense_tuning, los_yd, offense_attack_dir, 0.0, seed_value):
		return false
	# A different stream for the defense, still fixed by the seed.
	if not defense.setup(defense_play, arena, defense_tuning, los_yd, offense_attack_dir, 0.0, seed_value * 7919 + 1):
		return false
	defense.match_up(offense)
	return true


## Plays it out in fixed steps, up to max_s seconds. Returns the result.
func run(step_s: float = 1.0 / 30.0, max_s: float = 15.0) -> Result:
	offense.snap()
	defense.snap()
	while result == Result.NONE:
		if elapsed_s >= max_s:
			result = Result.TIMEOUT
			break
		elapsed_s += step_s
		var o := offense.step(step_s, defense.defender_positions())
		if o in OffenseCoordinator.TERMINAL:
			result = _result_for(o)
			break
		if defense.step(step_s, offense) == DefenseCoordinator.Status.TACKLED:
			result = Result.TACKLED
			yards_gained = (defense.tackle_spot_yd.y - offense.los_yd) * offense.attack_dir
	return result


static func _result_for(o: OffenseCoordinator.PlayStatus) -> Result:
	match o:
		OffenseCoordinator.PlayStatus.TOUCHDOWN:
			return Result.TOUCHDOWN
		OffenseCoordinator.PlayStatus.INCOMPLETE:
			return Result.INCOMPLETE
		OffenseCoordinator.PlayStatus.INTERCEPTED:
			return Result.INTERCEPTED
		_:
			return Result.THROW_AWAY
