# Yeet Meter tuning (issue #164). The GDD (03 Rules, 05 Controls, 11 HUD) says
# what fills the meter and what the cash-in does (+10% speed, break-tackle and
# catch ratings, one unstoppable move or a guaranteed strip) but gives no
# numbers except the +10%. Every value marked "Guess" is the gameplay
# programmer's starting point for the game-designer to tune; the data file is
# data/rules/yeet_meter_tuning.tres.
class_name YeetMeterTuning
extends Resource

## Meter size. Meters run 0 to this value (the issue says 0..100).
@export var max_value: float = 100.0

@export_group("Fill per big play (guesses)")
## Fill, in meter points, for the team that makes the play.
## Guess: a touchdown is the biggest swing; about four big plays fill the meter.
@export var fill_touchdown: float = 30.0
## Guess.
@export var fill_wall_catch: float = 20.0
## Guess: a move that makes the tackler whiff (juke, spin, stiff arm).
@export var fill_move_beat_tackle: float = 12.0
## A wall jump's i-frames beat a tackle (issue #277). Guess.
@export var fill_wall_juke: float = 15.0
## Guess: hurdles and trucks are the riskier moves, so they pay more.
@export var fill_hurdle_or_truck: float = 18.0
## Guess.
@export var fill_big_hit: float = 20.0
## Guess.
@export var fill_forced_fumble: float = 25.0
## Guess.
@export var fill_interception: float = 30.0
## Guess. Filled by SackDetector.sacked (#226) for the sacker's team.
@export var fill_sack: float = 20.0
## Successful lateral pitch catch (#270). Guess.
@export var fill_lateral: float = 10.0
## Completed open-field taunt (#270). Guess.
@export var fill_taunt: float = 12.0
## A tackle that drives the carrier into a sideline wall, credited to the tackler (#475). Guess.
@export var fill_wall_slam: float = 15.0
## Touching a wall-run hotspot (issue #516): a big fill, paid once per play.
## Between a wall catch and a touchdown: a hotspot wall run is a deliberate risk.
## Guess.
@export var fill_hotspot: float = 0.0
## Maximum taunt Yeet awards a team can earn in a single play (#270). Prevents
## farming the meter by taunting repeatedly on one play.
@export var max_taunts_per_play: int = 1
## Style moves (hold LT + move) fill faster (GDD 05). Multiplies a move's fill.
## Guess.
@export var style_fill_multiplier: float = 1.5
## Chained carrier moves (CarrierMoves.combo_count, #452) fill faster: each move
## in a chain after the first adds this much to the fill multiplier. 0 turns
## the combo bonus off. Guess.
@export var combo_fill_step: float = 0.25
## The most the combo bonus can multiply a move's fill by. Stacks with
## style_fill_multiplier. Guess.
@export var combo_fill_max_multiplier: float = 2.0
## Meter points a carrier move that beats a tackle inside the hotspot combo
## window pays on top of its own fill (issue #516). 0 turns the bonus off.
## Guess.
@export var hotspot_combo_bonus: float = 0.0

@export_group("Decay (guesses)")
## Points a team's meter loses at the end of a play in which it gained nothing
## (not while the meter is full or active). Guess: slow, so a drive of dull
## plays costs a move or two, not the whole meter.
@export var decay_per_idle_play: float = 4.0

@export_group("Cash-in (GDD 03 and 05)")
## Meter needed to cash in. 100% of max_value: "when full" (GDD 03).
@export_range(0.0, 1.0) var activation_share: float = 1.0
## Added to speed, break-tackle and catching while active (GDD 03: +10%).
@export var rating_bonus: float = 0.10
## Extra speed bonus for user-controlled players while Yeet Mode is active (#450).
@export var human_speed_bonus: float = 0.0
## The cash-in lasts one possession (GDD 03). It also ends after this many
## plays, in case a possession never changes hands. Guess.
@export var max_active_plays: int = 8

@export_group("Yeet mode payoff (#789, decision 0021, guesses)")
## Share of meter fills a team still earns while its own Yeet mode is on. 0 stops
## a hot team from banking the next cash-in during this one, so the spike stays
## a window and does not chain into the next drive.
@export_range(0.0, 1.0) var active_fill_share: float = 1.0
## Share a style play (a style move, style pass, wall slam...) still earns while
## its own team's Yeet mode is on, when above active_fill_share (decision 0022):
## only style banks toward the next cash-in.
@export_range(0.0, 1.0) var style_active_fill_share: float = 0.0
## The active team's turbo bars never drain.
@export var unlimited_turbo: bool = false
## Cashing in while the other team is in Yeet mode cancels both: the cash-in is
## spent and the other team's mode ends (decision 0021).
@export var cancel_when_both_active: bool = false

@export_group("Tier 2 Super Yeet (#478)")
## Enables holding past 100% up to max_value * tier2_max_multiplier.
@export var tier2_enabled: bool = false
## Cap multiplier on max_value for Tier 2 (2.0 = 200%).
@export var tier2_max_multiplier: float = 1.0
## Added to speed, break-tackle and catching while Super Yeet is active.
@export var tier2_rating_bonus: float = 0.0
## Extra speed bonus for user-controlled players while Super Yeet is active.
@export var tier2_human_speed_bonus: float = 0.0
## Play cap for Super Yeet (0 falls back to max_active_plays).
@export var tier2_max_active_plays: int = 0
## Fraction of Tier-2 overcharge (>100%) drained on an INT or lost fumble.
@export_range(0.0, 1.0) var tier2_turnover_drain_share: float = 0.0
## Bonus meter points awarded to the opponent when a team turns it over while overcharged.
@export var tier2_turnover_opponent_bonus: float = 0.0

## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if max_value <= 0.0:
		errors.append("max value must be positive")
	for key: String in ["fill_touchdown", "fill_wall_catch", "fill_move_beat_tackle",
			"fill_hurdle_or_truck", "fill_big_hit", "fill_forced_fumble", "fill_interception",
			"fill_sack", "fill_wall_juke", "fill_lateral", "fill_taunt", "fill_wall_slam",
			"fill_hotspot", "hotspot_combo_bonus", "decay_per_idle_play"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if style_fill_multiplier < 1.0:
		errors.append("style fill multiplier must be at least 1")
	if combo_fill_step < 0.0:
		errors.append("combo fill step cannot be negative")
	if combo_fill_max_multiplier < 1.0:
		errors.append("combo fill max multiplier must be at least 1")
	if activation_share <= 0.0 or activation_share > 1.0:
		errors.append("activation share must be above 0 and at most 1")
	if rating_bonus < 0.0:
		errors.append("rating bonus cannot be negative")
	if human_speed_bonus < 0.0 or human_speed_bonus > 1.0:
		errors.append("human speed bonus must be between 0 and 1")
	if max_active_plays <= 0:
		errors.append("max active plays must be positive")
	if max_taunts_per_play <= 0:
		errors.append("max taunts per play must be positive")
	if tier2_max_multiplier < 1.0:
		errors.append("tier2 max multiplier must be at least 1")
	elif tier2_enabled and tier2_max_multiplier <= 1.0:
		errors.append("tier2 max multiplier must be above 1 when tier2 is enabled")
	if tier2_rating_bonus < 0.0:
		errors.append("tier2 rating bonus cannot be negative")
	if tier2_human_speed_bonus < 0.0 or tier2_human_speed_bonus > 1.0:
		errors.append("tier2 human speed bonus must be between 0 and 1")
	if tier2_max_active_plays < 0:
		errors.append("tier2 max active plays cannot be negative")
	elif tier2_enabled and tier2_max_active_plays <= 0:
		errors.append("tier2 max active plays must be positive when tier2 is enabled")
	if tier2_turnover_drain_share < 0.0 or tier2_turnover_drain_share > 1.0:
		errors.append("tier2 turnover drain share must be between 0 and 1")
	if tier2_turnover_opponent_bonus < 0.0:
		errors.append("tier2 turnover opponent bonus cannot be negative")
	return errors
