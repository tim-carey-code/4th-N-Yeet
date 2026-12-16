# Tuning values for offensive Player AI v0 (issue #24, docs/gdd/07).
# Every threshold, time window and potential-field weight lives in data/difficulty/.
class_name OffenseAITuning
extends Resource

## Distance (yards) at which a player considers a waypoint reached.
@export var waypoint_arrival_yd: float = 0.0
## Default running speed (yards/sec) when no player rating overrides it (~8 m/s).
@export var default_player_speed_yd_s: float = 0.0
## Time (seconds) the QB spends evaluating each receiver in read_order.
@export var qb_read_window_s: float = 0.0
## Minimum flat distance (yards) to the nearest defender for a receiver to be open.
@export var qb_open_separation_yd: float = 0.0
## Distance (yards) at which a rusher puts the QB under pressure.
@export var qb_pressure_radius_yd: float = 0.0
## Forward cone clearance (yards) needed for the QB to see an open scramble lane.
@export var qb_scramble_lane_clear_yd: float = 0.0
## Under pressure with no lane, the QB throws to a receiver with at least this
## much room (yards) around him: a checkdown or contested throw (#234). Lower
## than qb_open_separation_yd.
@export var qb_checkdown_separation_yd: float = 0.0
## A boxed-in QB holds off throwing the ball away until this many seconds after
## the snap, so the routes can develop (#234).
@export var qb_min_pocket_time_s: float = 0.0
## Minimum awareness rating (0 to 100) for a boxed-in QB to throw the ball away.
@export var qb_throw_away_awareness_min: float = 0.0
## Throws to receivers at least this far away (yards) are lobs; nearer ones
## are bullets. How far a throw can go comes from PassSolver (data/rules/pass_tuning.tres).
@export var qb_lob_min_distance_yd: float = 0.0
## How close (share of waypoint_arrival_yd) a receiver gets to the landing
## spot when he breaks off his route to attack a thrown ball.
@export var receiver_ball_arrival_factor: float = 0.0
## How far ahead (share of qb_scramble_lane_clear_yd) the QB looks for a lane.
@export var qb_scramble_probe_factor: float = 0.0
## Chance (0 to 1) the QB correctly spots an open receiver on a read (GDD 07).
@export var qb_read_accuracy: float = 0.0
## Pocket presence (issue #432): while reading, the QB slides off a close rusher, steps up
## into a clean pocket and drifts a little toward his read instead of standing still.
## 0 = he stands still (the old behavior), 1 = full movement speed. A GUESS.
@export var qb_pocket_move_share: float = 0.0
## A rusher this close (yards) makes him slide away from it.
@export var qb_pocket_slide_radius_yd: float = 0.0
## How far (yards) he steps up when the pocket is clean, and the closest he gets to the line.
@export var qb_pocket_step_up_yd: float = 0.0
@export var qb_pocket_min_depth_yd: float = 0.0
## Share (0 to 1) of his sideways move that drifts toward the current read's side.
@export var qb_pocket_drift_share: float = 0.0
## Rollout (issue #432): the chance, rolled once per play at the first pressure, that he
## rolls out behind the line and keeps reading and throwing on the run instead of giving
## the play up. Needs a clear lane of qb_rollout_lane_yd on the side away from the rusher;
## it ends after qb_rollout_max_s or when he is within qb_rollout_min_depth_yd of the line.
@export var qb_rollout_chance: float = 0.0
@export var qb_rollout_lane_yd: float = 0.0
@export var qb_rollout_max_s: float = 0.0
@export var qb_rollout_min_depth_yd: float = 0.0
@export_group("Quick release")
## The CPU QB gets the ball out on time. Every field at 0 turns its part off (the
## old strict one-read-at-a-time progression). Guesses, tuned with the CPU offense
## probe (scenes/tools/cpu_offense_probe.tscn).
## Seconds between the QB's looks around the field (a look rolls qb_read_accuracy
## once), and how long a missed read stays missed before he looks at him again.
## 0 = a missed read stays missed for the rest of its read window.
@export var qb_look_interval_s: float = 0.0
## Seconds after the snap before he may throw to a wide open receiver, even mid drop.
@export var qb_first_look_s: float = 0.0
## Any receiver in his read order with this much room (yards) gets the ball, not
## only the read he is on. 0 = off.
@export var qb_wide_open_separation_yd: float = 0.0
## A rusher this close (yards) makes him get rid of it to the best reachable read with
## qb_checkdown_separation_yd of room, before the hit lands mid windup. Larger than
## qb_pressure_radius_yd. 0 = off.
@export var qb_hot_pressure_radius_yd: float = 0.0
## A scrambling QB still behind the line throws on the run to a read with this much
## room (yards). 0 = a scramble never throws.
@export var qb_scramble_throw_separation_yd: float = 0.0
@export_group("")

## Radius (yards) around a blocker to scan for threatening rushers.
@export var blocker_zone_radius_yd: float = 0.0
## Distance (yards) at which a blocker engages a rusher.
@export var blocker_engage_distance_yd: float = 0.0
## Rusher danger score weight for distance to the protected player.
@export var blocker_anchor_weight: float = 0.0
## Rusher danger score weight for distance to the blocker.
@export var blocker_self_weight: float = 0.0
## Escort-blocking (#481) weight for distance from the blocker to the pursuing defender.
@export var escort_pursuit_blocker_weight: float = 0.0
## How far (yards) in front of the protected player an idle blocker waits.
@export var blocker_guard_depth_yd: float = 0.0
## Where a blocker meets a rusher, as a share of the engage distance toward
## the protected player.
@export var blocker_seal_factor: float = 0.0
## Radius (yards) a receiver who pivoted to downfield blocking (#256) scans for a
## defender threatening the carrier. Wider than blocker_zone_radius_yd: he starts
## far from the pack. A guess for the game-designer.
@export var downfield_block_zone_radius_yd: float = 0.0
## Potential-field pull weight toward the opponent's end zone.
@export var carrier_goal_pull: float = 0.0
## Potential-field repulsion strength pushing a carrier away from defenders.
@export var carrier_defender_repulsion: float = 0.0
## Maximum distance (yards) at which defenders affect the carrier potential field.
@export var carrier_defender_range_yd: float = 0.0
## Softening (yards squared) added to the defender repulsion falloff so a
## defender right on top of the carrier doesn't give an infinite push.
@export var carrier_repulsion_softening: float = 0.0
## How much defender avoidance blends into a designed run path (0 = follow
## the path exactly).
@export var carrier_path_avoid_blend: float = 0.0
## Distance (yards) from a wall where soft inward repulsion starts.
@export var carrier_wall_margin_yd: float = 0.0
## Repulsion weight keeping AI carriers from getting stuck against walls.
@export var carrier_wall_repulsion: float = 0.0
## Maximum handoff distance (yards) between QB and ball carrier on run plays.
@export var handoff_distance_yd: float = 0.0
## The QB slows to a stop this close (share of handoff_distance_yd) to the carrier.
@export var handoff_approach_factor: float = 0.0
## Where the QB and the back meet for a handoff (#230): 0 is the QB's spot at the
## snap, 1 the back's, 0.5 halfway between them.
@export_range(0.0, 1.0) var handoff_mesh_share: float = 0.5
## Option run (#477), all GUESSES for the game-designer: how far outside the QB the
## pitch back trails, and how far behind him, in yards.
@export var option_pitch_width_yd: float = 3.5
@export var option_pitch_depth_yd: float = 1.5
## The pitch back runs this much faster than his usual speed while he gets into the pitch
## spot, so he can swing outside a QB who is already running the edge. A GUESS.
@export var option_back_speed_scale: float = 1.3
## Only a defender this close to the QB counts as the edge defender he reads.
@export var option_read_radius_yd: float = 8.0
## A defender this close to the QB (or to the back) has committed to him.
@export var option_commit_yd: float = 2.5
## The QB decides by this many seconds after the snap, read or no read.
@export var option_max_read_s: float = 1.6
## GUESS (game-designer to confirm): seconds after the snap before the QB pitches a designed toss sweep (#384).
@export var toss_release_delay_s: float = 0.15
## Run plays (#382): the back walks to the mesh point at this multiple of his
## normal speed so the handoff lands before the rush arrives. 1 = no change.
@export var handoff_carrier_speed_scale: float = 1.0

@export_group("Carrier moves (issue #179)")
## Chance (0 to 1) an AI carrier uses a juke, spin or truck at each decision
## while a defender is inside carrier_move_trigger_yd. DifficultyRamp sets it
## from the level's move usage; 0 means the AI carrier never uses moves.
@export_range(0.0, 1.0) var carrier_move_chance: float = 0.0
## Smart usage: pick the move that best counters the defender's likely tackle.
@export var carrier_move_smart: bool = false
## A defender this close (yards) makes the carrier think about a move. Guess.
@export var carrier_move_trigger_yd: float = 0.0
## Seconds between move decisions. Guess.
@export var carrier_move_interval_s: float = 0.0
## Relative odds of juke, spin and truck when the move is not Smart. Guess.
@export var carrier_move_juke_weight: float = 0.0
@export var carrier_move_spin_weight: float = 0.0
@export var carrier_move_truck_weight: float = 0.0
## Plain stiff arm (no turbo) and hurdle odds, used like the weights above. Guess.
@export var carrier_move_stiff_arm_weight: float = 0.0
@export var carrier_move_hurdle_weight: float = 0.0
## Chance (0 to 1) a move is the style version (style modifier held), for the Yeet
## Meter and the bigger animation. Guess.
@export_range(0.0, 1.0) var carrier_move_style_chance: float = 0.0
## Chance (0 to 1), rolled once a carry, that a carrier with nobody within
## carrier_style_run_clear_yd style-runs (turbo + style) the open field. Guess.
@export_range(0.0, 1.0) var carrier_style_run_chance: float = 0.0
@export var carrier_style_run_clear_yd: float = 0.0

@export_group("Scramble drill (issue #474)")
## How receivers get open once a route is over or the QB scrambles. Null is off.
@export var scramble_drill: ScrambleDrillTuning = null

@export_group("Default ratings")
## Ratings (0 to 100) for players with none of their own until player data (#8)
## arrives. setup() can override them per role.
@export var default_awareness: float = 0.0
@export var default_catching: float = 0.0
## Catching rating of defenders contesting a pass in the harness.
@export var default_defender_catching: float = 0.0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if waypoint_arrival_yd <= 0.0:
		errors.append("waypoint arrival distance must be positive")
	if default_player_speed_yd_s <= 0.0:
		errors.append("default player speed must be positive")
	if qb_read_window_s <= 0.0:
		errors.append("QB read window must be positive")
	if qb_open_separation_yd <= 0.0:
		errors.append("QB open separation must be positive")
	if qb_pressure_radius_yd <= 0.0 or qb_scramble_lane_clear_yd <= 0.0:
		errors.append("QB pressure and scramble lane radii must be positive")
	if qb_checkdown_separation_yd < 0.0 or qb_checkdown_separation_yd > qb_open_separation_yd:
		errors.append("QB checkdown separation must be between 0 and the open separation")
	if qb_min_pocket_time_s < 0.0:
		errors.append("QB minimum pocket time cannot be negative")
	if qb_throw_away_awareness_min < 0.0 or qb_throw_away_awareness_min > 100.0:
		errors.append("QB throw-away awareness must be between 0 and 100")
	if qb_lob_min_distance_yd < 0.0:
		errors.append("QB lob distance must be 0 or more")
	for key: String in ["qb_scramble_probe_factor", "blocker_anchor_weight", "blocker_self_weight",
			"blocker_guard_depth_yd", "blocker_seal_factor", "downfield_block_zone_radius_yd",
			"receiver_ball_arrival_factor", "carrier_repulsion_softening",
			"handoff_approach_factor"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if scramble_drill != null:
		errors.append_array(scramble_drill.validate())
	if carrier_path_avoid_blend < 0.0:
		errors.append("carrier_path_avoid_blend must be 0 or more")
	for key: String in ["default_awareness", "default_catching", "default_defender_catching"]:
		var v := float(get(key))
		if v < 0.0 or v > 100.0:
			errors.append("%s must be between 0 and 100" % key)
	if qb_read_accuracy < 0.0 or qb_read_accuracy > 1.0:
		errors.append("QB read accuracy must be between 0 and 1")
	for key: String in ["qb_pocket_move_share", "qb_pocket_drift_share", "qb_rollout_chance"]:
		var share := float(get(key))
		if share < 0.0 or share > 1.0:
			errors.append("%s must be between 0 and 1" % key)
	for key: String in ["qb_pocket_slide_radius_yd", "qb_pocket_step_up_yd", "qb_pocket_min_depth_yd",
			"qb_rollout_lane_yd", "qb_rollout_max_s", "qb_rollout_min_depth_yd"]:
		if float(get(key)) < 0.0:
			errors.append("%s must be 0 or more" % key)
	for key: String in ["qb_look_interval_s", "qb_first_look_s", "qb_wide_open_separation_yd",
			"qb_hot_pressure_radius_yd", "qb_scramble_throw_separation_yd", "carrier_style_run_clear_yd"]:
		if float(get(key)) < 0.0:
			errors.append("%s must be 0 or more" % key)
	if carrier_style_run_chance > 0.0 and carrier_style_run_clear_yd <= 0.0:
		errors.append("a style run needs a clear distance")
	if qb_rollout_chance > 0.0 and (qb_rollout_lane_yd <= 0.0 or qb_rollout_max_s <= 0.0):
		errors.append("a QB rollout needs a positive lane and maximum time")
	if blocker_zone_radius_yd <= 0.0 or blocker_engage_distance_yd <= 0.0:
		errors.append("blocker zone and engage distances must be positive")
	if escort_pursuit_blocker_weight < 0.0:
		errors.append("escort_pursuit_blocker_weight cannot be negative")
	if carrier_goal_pull <= 0.0 or carrier_defender_repulsion < 0.0 or carrier_defender_range_yd <= 0.0:
		errors.append("carrier potential field parameters must be valid")
	if carrier_wall_margin_yd <= 0.0 or carrier_wall_repulsion < 0.0:
		errors.append("carrier wall margin and repulsion must be valid")
	if carrier_move_chance < 0.0 or carrier_move_chance > 1.0:
		errors.append("carrier_move_chance must be between 0 and 1")
	if carrier_move_trigger_yd < 0.0 or carrier_move_interval_s < 0.0:
		errors.append("carrier move trigger and interval cannot be negative")
	if carrier_move_chance > 0.0 and (carrier_move_trigger_yd <= 0.0 or carrier_move_interval_s <= 0.0):
		errors.append("carrier moves need a trigger distance and an interval")
	if carrier_move_juke_weight < 0.0 or carrier_move_spin_weight < 0.0 or carrier_move_truck_weight < 0.0 \
			or carrier_move_stiff_arm_weight < 0.0 or carrier_move_hurdle_weight < 0.0:
		errors.append("carrier move weights cannot be negative")
	if carrier_move_chance > 0.0 and not carrier_move_smart \
			and carrier_move_juke_weight + carrier_move_spin_weight + carrier_move_truck_weight \
			+ carrier_move_stiff_arm_weight + carrier_move_hurdle_weight <= 0.0:
		errors.append("carrier move weights need one above 0")
	if handoff_distance_yd <= 0.0:
		errors.append("handoff distance must be positive")
	if handoff_mesh_share < 0.0 or handoff_mesh_share > 1.0:
		errors.append("handoff_mesh_share must be between 0 and 1")
	if toss_release_delay_s < 0.0:
		errors.append("toss_release_delay_s cannot be negative")
	for key: String in ["option_pitch_width_yd", "option_read_radius_yd", "option_commit_yd", "option_max_read_s"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if option_back_speed_scale < 1.0 or option_back_speed_scale > 3.0:
		errors.append("option_back_speed_scale must be between 1 and 3")
	if option_pitch_depth_yd < 0.0:
		errors.append("option_pitch_depth_yd cannot be negative")
	if handoff_carrier_speed_scale < 1.0 or handoff_carrier_speed_scale > 3.0:
		errors.append("handoff_carrier_speed_scale must be between 1 and 3")
	return errors
