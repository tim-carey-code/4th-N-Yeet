# The 0..1 difficulty ramp (issue #169): the season formula from docs/gdd/09 and
# the blend between difficulty levels (docs/gdd/07). Node-free; all numbers come
# from DifficultyLevels and its profiles.
#
# blend(levels, d) copies the base tunings and sets each GDD knob by straight
# lines between the two levels around d (by their ramp_d), so d = a level's
# ramp_d gives exactly that level. tendency_window is rounded; audible_enabled
# comes from the nearer level. The #179 extras blend the same way: the rating
# bonus is rounded, the move chance is a straight line between the two levels'
# usage chances, and move usage Smart and the comeback assist come from the
# nearer level. The defense playmaking levels (#464) blend straight too, and
# DefenseAITuning scales its numbers by them.
class_name DifficultyRamp
extends RefCounted


## The three tunings the AI for one team reads.
class Tunings:
	var offense: OffenseAITuning
	var defense: DefenseAITuning
	var coach: CoachAITuning
	## Rating points added to the AI team's players (DifficultyProfile).
	var opponent_rating_bonus := 0
	## The level's comeback assist (DifficultyProfile.ComebackAssist) and its
	## nudge sizes, for ComebackAssist.nudge().
	var comeback_assist := DifficultyProfile.ComebackAssist.OFF
	var comeback_strong_nudge := 0
	var comeback_light_nudge := 0
	var comeback_trigger_points := 0


## d for game g of a season of G games (GDD 09):
## d_g = d_start + (d_end - d_start) * g / (G - 1). Game 0 is the first
## regular-season game (the preseason game also plays at d_start). Clamped to 0..1.
static func season_d(d_start: float, d_end: float, game_index: int, games_in_season: int) -> float:
	if games_in_season <= 1:
		return clampf(d_start, 0.0, 1.0)
	var t := clampf(float(game_index) / float(games_in_season - 1), 0.0, 1.0)
	return clampf(d_start + (d_end - d_start) * t, 0.0, 1.0)


## The next season's [d_start, d_end]: both ends go up by levels.season_step,
## capped at levels.d_max.
static func next_season(d_start: float, d_end: float, levels: DifficultyLevels) -> Array[float]:
	return [minf(d_start + levels.season_step, levels.d_max), minf(d_end + levels.season_step, levels.d_max)]


## Tunings for the level with this id. An unknown id uses levels.default_id.
static func for_id(levels: DifficultyLevels, id: StringName) -> Tunings:
	var p := levels.profile(id)
	if p == null:
		push_warning("DifficultyRamp: unknown difficulty '%s', using %s" % [id, levels.default_id])
		p = levels.profile(levels.default_id)
	return blend(levels, p.ramp_d)


## Tunings at d (0..1) on the ramp. The base resources are never changed.
static func blend(levels: DifficultyLevels, d: float) -> Tunings:
	var ps := levels.profiles
	d = clampf(d, ps[0].ramp_d, ps[ps.size() - 1].ramp_d)
	var lo: DifficultyProfile = ps[0]
	var hi: DifficultyProfile = ps[0]
	for i in ps.size():
		hi = ps[i]
		if ps[i].ramp_d >= d:
			break
		lo = ps[i]
	var span := hi.ramp_d - lo.ramp_d
	var t := (d - lo.ramp_d) / span if span > 0.0 else 0.0
	var near := hi if t >= 0.5 else lo
	var out := Tunings.new()
	out.offense = levels.base_offense.duplicate() as OffenseAITuning
	out.defense = levels.base_defense.duplicate() as DefenseAITuning
	out.coach = levels.base_coach.duplicate() as CoachAITuning
	out.defense.reaction_delay_s = lerpf(lo.reaction_delay_s, hi.reaction_delay_s, t)
	out.defense.pursuit_angle_quality = lerpf(lo.pursuit_angle_quality, hi.pursuit_angle_quality, t)
	out.defense.hunt_level = lerpf(lo.hunt_level, hi.hunt_level, t)
	out.defense.contain_level = lerpf(lo.contain_level, hi.contain_level, t)
	out.defense.wall_cutoff_level = lerpf(lo.wall_cutoff_level, hi.wall_cutoff_level, t)
	out.defense.iq_level = lerpf(lo.defense_iq, hi.defense_iq, t)
	out.offense.qb_read_accuracy = lerpf(lo.qb_read_accuracy, hi.qb_read_accuracy, t)
	out.offense.qb_pocket_move_share = lerpf(lo.qb_pocket_move_share, hi.qb_pocket_move_share, t)
	out.offense.qb_rollout_chance = lerpf(lo.qb_rollout_chance, hi.qb_rollout_chance, t)
	out.coach.tendency_window = roundi(lerpf(float(lo.tendency_window), float(hi.tendency_window), t))
	out.coach.audible_enabled = near.audible_enabled
	out.opponent_rating_bonus = roundi(lerpf(float(lo.opponent_rating_bonus), float(hi.opponent_rating_bonus), t))
	out.offense.carrier_move_chance = lerpf(levels.move_chance(lo.move_usage), levels.move_chance(hi.move_usage), t)
	out.offense.carrier_move_smart = near.move_usage == DifficultyProfile.MoveUsage.SMART
	out.comeback_assist = near.comeback_assist
	out.comeback_strong_nudge = levels.comeback_strong_nudge
	out.comeback_light_nudge = levels.comeback_light_nudge
	out.comeback_trigger_points = levels.comeback_trigger_points
	return out
