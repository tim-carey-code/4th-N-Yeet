# Numbers that tie the character animations to ground speed (issue #124).
# The game-designer/technical-artist own data/players/player_visual_tuning.tres.
# Reference speeds were measured from the clips (planted-foot travel in
# Godot 4.7.2) and are estimates: tune them by eye in the capsule demo.
class_name PlayerVisualTuning
extends Resource

## Ground speed in m/s at which the `Jog` clip's planted foot does not slide.
## Measured about 4.0 to 4.5 m/s from the clip.
@export var jog_speed_mps: float = 0.0
## Ground speed in m/s at which the `Sprint` clip does not slide. Measured 6.6 by the handoff drill (#759); estimated
## from the clip's stride and cadence (about 5.8 m/s).
@export var sprint_speed_mps: float = 0.0
## A body touching down slower than this, in m/s, takes the standing landing; at
## this speed and up, the running one (#739). GUESS.
@export var land_stand_max_mps: float = 0.0
## Width in m/s of the swap from the jog legs to the sprint legs, centred between
## the two reference speeds. 0 blends the two evenly across the whole gap (their
## legs are out of step and the foot skates). GUESS, found by the handoff drill (#759).
@export var gait_blend_width_mps: float = 0.0
## The fastest the locomotion blend follows a change of ground speed, in m/s per
## second. 0 follows it at once. A reversal changes the speed by 1.6 m/s a frame, which
## swaps the legs from the sprint to the jog in one frame. GUESS, from the handoff drill (#759).
@export var blend_slew_mps2: float = 0.0
## Slowest and fastest clip playback rate used to match a speed. Above the
## sprint speed the clip speeds up (top speed 9.6 m/s, turbo 13.4 m/s; rating mapping tops out at 10.4 and 14.6, Haymaker #786).
@export var min_time_scale: float = 0.0
@export var max_time_scale: float = 0.0
## Share of the expected stride the planted foot may slide by, as a number. Used
## by the test; the visual cannot do better than the clamp above.
@export var foot_slide_tolerance: float = 0.0
## Wall jump sequence (#259), drawn on the model with no clips yet. How far the
## body leans out from the wall while the feet plant on it, in degrees.
@export var wall_lean_deg: float = 0.0
## Wall steps per second during a wall run, and how far each step lifts the body.
@export var wall_step_hz: float = 0.0
@export var wall_step_bob_m: float = 0.0
## The spring off the wall: the body stretches up by this share and settles back
## over spring_s seconds.
@export var spring_stretch: float = 0.0
@export var spring_s: float = 0.0

@export_group("Run motion (issue #287)")
## Run styles: balanced is the default (and for a body with no player data);
## heavy and agile are picked by the archetype lists below. Guesses.
@export var balanced_style: RunStyleTuning
@export var heavy_style: RunStyleTuning
@export var agile_style: RunStyleTuning
## PlayerData.Archetype values that run heavy (Bruiser, Enforcer, Anchor).
@export var heavy_archetypes: Array[int] = []
## PlayerData.Archetype values that run agile (Speedster, Scrambler, Ballhawk).
@export var agile_archetypes: Array[int] = []
## Height above the feet, in meters, the body leans and rolls about (the hips).
@export var pivot_height_m: float = 0.0
## Steps per second the stride bob follows at a clip rate of 1.
@export var stride_hz: float = 0.0
## How fast lean and bank build up (Hz): fast, so a cut shows at once.
@export var motion_attack_hz: float = 0.0
## How fast lean and bank settle back (Hz): slower, so a cut is a visible swing.
@export var motion_release_hz: float = 0.0

## Throw pose (#263), drawn on the model with no clip yet. At the top of the
## windup the QB has leaned back and twisted away from the throwing hand by
## these degrees; at the release he snaps forward by throw_follow_deg and settles
## back over throw_follow_s seconds. Mirrored for a left-handed QB.
@export var throw_lean_back_deg: float = 0.0
@export var throw_twist_deg: float = 0.0
@export var throw_follow_deg: float = 0.0
@export var throw_follow_s: float = 0.0

@export_group("QB throw motion (issue #388)")
## Share of the windup spent planting and turning the front shoulder toward the
## target; the rest cocks the arm back.
@export var throw_plant_share: float = 0.0
## How far the front (non-throwing) shoulder is turned off the target line, in
## degrees, so the chest and bone twist combine without over-twisting (#418).
@export var throw_shoulder_offset_deg: float = 0.0
## Roll away from the throwing hand as the elbow cocks up by the ear, in degrees.
@export var throw_cock_roll_deg: float = 0.0
## Style trick throws: behind-the-back wraps the chest and rolls; through-the-legs
## folds forward by this pitch. All in degrees.
@export var behind_back_twist_deg: float = 0.0
@export var behind_back_roll_deg: float = 0.0
@export var through_legs_pitch_deg: float = 0.0

@export_group("Line play (issue #393)")
## Lockup while a block is held: seconds to ease in and out.
@export var lockup_ease_s: float = 0.0
## The blocker pitches forward this many degrees and punches this far (metres).
@export var lockup_blocker_pitch_deg: float = 0.0
@export var lockup_punch_m: float = 0.0
## The defender drives at pad level: pitches forward and drops this far.
@export var lockup_defender_pitch_deg: float = 0.0
@export var lockup_defender_drop_m: float = 0.0
## The blocker's hands on the held defender (#730): how far in front of his chest
## bone the wrists sit and how far to each side, how far the arm may straighten
## (share of its length), and the chest height used for a model without a skeleton.
@export var lockup_hand_depth_m: float = 0.0
@export var lockup_hand_spread_m: float = 0.0
@export_range(0.5, 1.0) var lockup_hand_stretch: float = 1.0
@export var lockup_hand_fallback_height_m: float = 0.0
## The hands only reach for a defender this far in front (cosine of the angle off the
## blocker's facing) and no further than this from him (flat, metres).
@export var lockup_hand_front_dot: float = 0.0
@export var lockup_hand_max_gap_m: float = 0.0
## Seconds the hand pin takes to ease fully on or off.
@export var lockup_hand_ease_s: float = 0.0
## Swim: seconds, degrees of twist and roll over the blocker's shoulder, and metres shifted.
@export var swim_s: float = 0.0
@export var swim_yaw_deg: float = 0.0
@export var swim_roll_deg: float = 0.0
@export var swim_shift_m: float = 0.0
## Rip: seconds, pitch, drop and shift past the blocker.
@export var rip_s: float = 0.0
@export var rip_pitch_deg: float = 0.0
@export var rip_drop_m: float = 0.0
@export var rip_shift_m: float = 0.0
## Power: seconds, pitch and forward lunge through the blocker.
@export var power_s: float = 0.0
@export var power_pitch_deg: float = 0.0
@export var power_lunge_m: float = 0.0
## Knocked down by a Power move: seconds to fall and to get up, the backward pitch
## on the ground, and how far he drops and slides back (metres).
@export var knockdown_fall_s: float = 0.0
@export var knockdown_getup_s: float = 0.0
@export var knockdown_pitch_deg: float = 0.0
@export var knockdown_drop_m: float = 0.0
@export var knockdown_back_m: float = 0.0
## Where the hurdled_fall clip starts, in clip seconds, for a tackler who was in a dive
## tackle when the hurdle beat him (#737): the clip's pose at that time matches
## tackle_dive_air. An upright tackler starts it from 0.
@export var hurdled_fall_diver_entry_s: float = 0.0
## Cross-fade out of the through-the-legs trick throw (#745), which ends facing away
## from the aim: long enough that the turn back round reads as a turn, not a snap.
@export var trick_turn_back_s: float = 0.0

@export_group("Action poses (issue #288)")
## Dive layout (#288): forward pitch close to the turf, vertical drop and reach.
@export var dive_pitch_deg: float = 0.0
@export var dive_drop_m: float = 0.0
@export var dive_reach_m: float = 0.0
## Tackle / big-hit lunge (#288): duration, forward pitch and surge distance.
@export var tackle_lunge_s: float = 0.0
@export var tackle_pitch_deg: float = 0.0
@export var tackle_lunge_m: float = 0.0
@export var big_hit_pitch_deg: float = 0.0
@export var big_hit_lunge_m: float = 0.0
## Strip-ball swipe (#288): duration, forward lean, torso twist and reach.
@export var strip_swipe_s: float = 0.0
@export var strip_pitch_deg: float = 0.0
@export var strip_twist_deg: float = 0.0
@export var strip_reach_m: float = 0.0
## Carrier hit-react / stumble recoil (#288).
@export var hit_react_s: float = 0.0
@export var hit_react_pitch_deg: float = 0.0
@export var big_hit_react_pitch_deg: float = 0.0

@export_group("Dive and wall polish (issues #389, #392)")
## Turf slide after a dive (#389): seconds the body stays laid out and skids before
## it gets up. 0 gets up at once.
@export var dive_slide_s: float = 0.0
## Quick high-knee wall steps (#392): degrees the body rolls to alternate sides on
## each step, standing in for the knees driving up the wall.
@export var wall_knee_roll_deg: float = 0.0
## One-foot wall kick-off (#392): degrees the body tips away from the wall as the
## kicking foot pushes off, and meters it shifts away. Both settle over spring_s.
@export var spring_kick_deg: float = 0.0
@export var spring_kick_m: float = 0.0

@export_group("Yeet mode trail (issue #450)")
## Seconds between spawning afterimage ghosts while running in Yeet Mode.
@export var yeet_trail_interval_s: float = 0.0
## Seconds each afterimage ghost takes to fade out and free itself.
@export var yeet_trail_lifetime_s: float = 0.0
## Minimum ground speed (m/s) before afterimage ghosts spawn.
@export var yeet_trail_min_speed_mps: float = 0.0
## Maximum simultaneous afterimage ghosts per player.
@export var yeet_trail_max_ghosts: int = 0
## Starting opacity (0..1) of each afterimage ghost.
@export var yeet_trail_alpha: float = 0.0
## Color of the afterimage ghosts (#789: a hot color so the trail reads from the chase cam).
@export var yeet_trail_color: Color = Color(0.08, 0.06, 0.14)
## The ball carrier leaves a trail too, CPU or human (#789).
@export var yeet_trail_carrier: bool = false
## Rim glow over every player of a team in Yeet mode (#789): color and strength.
## 0 strength turns the glow off.
@export var yeet_glow_color: Color = Color(1.0, 0.45, 0.05)
@export var yeet_glow_strength: float = 0.0


func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if land_stand_max_mps < 0.0:
		errors.append("land_stand_max_mps must not be negative")
	if blend_slew_mps2 < 0.0:
		errors.append("blend_slew_mps2 must not be negative")
	if gait_blend_width_mps < 0.0 or gait_blend_width_mps >= sprint_speed_mps - jog_speed_mps:
		errors.append("gait_blend_width_mps must be 0 up to less than the gap between jog and sprint")
	if jog_speed_mps <= 0.0:
		errors.append("jog_speed_mps must be above 0")
	if sprint_speed_mps <= jog_speed_mps:
		errors.append("sprint_speed_mps must be above jog_speed_mps")
	if min_time_scale <= 0.0 or max_time_scale < 1.0 or min_time_scale > 1.0:
		errors.append("time scale limits need 0 < min <= 1 <= max")
	for style_name: String in ["balanced_style", "heavy_style", "agile_style"]:
		var style := get(style_name) as RunStyleTuning
		if style == null:
			errors.append("%s is missing" % style_name)
		else:
			for e in style.validate():
				errors.append("%s: %s" % [style_name, e])
	if pivot_height_m < 0.0:
		errors.append("pivot_height_m cannot be negative")
	if stride_hz <= 0.0 or motion_attack_hz <= 0.0 or motion_release_hz <= 0.0:
		errors.append("stride_hz and the motion rates must be above 0")
	for id in heavy_archetypes:
		if agile_archetypes.has(id):
			errors.append("archetype %d is both heavy and agile" % id)
	if wall_lean_deg < 0.0 or wall_lean_deg >= 90.0:
		errors.append("wall_lean_deg must be 0 to under 90")
	if wall_step_hz <= 0.0 or wall_step_bob_m < 0.0:
		errors.append("wall steps need a positive rate and a bob of 0 or more")
	if spring_stretch < 0.0 or spring_s <= 0.0:
		errors.append("spring needs a stretch of 0 or more and a positive time")
	if throw_lean_back_deg < 0.0 or throw_follow_deg < 0.0 or throw_twist_deg < 0.0 \
			or throw_lean_back_deg >= 90.0 or throw_follow_deg >= 90.0 or throw_twist_deg >= 90.0:
		errors.append("throw pose angles must be 0 to under 90")
	if throw_follow_s <= 0.0:
		errors.append("throw_follow_s must be above 0")
	for deg: float in [dive_pitch_deg, tackle_pitch_deg, big_hit_pitch_deg,
			strip_pitch_deg, strip_twist_deg, hit_react_pitch_deg, big_hit_react_pitch_deg]:
		if deg < 0.0 or deg >= 90.0:
			errors.append("action pose angles must be 0 to under 90")
	for dur: float in [tackle_lunge_s, strip_swipe_s, hit_react_s]:
		if dur <= 0.0:
			errors.append("action pose durations must be above 0")
	for dist: float in [dive_drop_m, dive_reach_m, tackle_lunge_m, big_hit_lunge_m, strip_reach_m]:
		if dist < 0.0:
			errors.append("action pose distances cannot be negative")
	if dive_slide_s < 0.0 or spring_kick_m < 0.0:
		errors.append("dive_slide_s and spring_kick_m cannot be negative")
	if wall_knee_roll_deg < 0.0 or wall_knee_roll_deg >= 45.0 or spring_kick_deg < 0.0 or spring_kick_deg >= 90.0:
		errors.append("wall knee roll must be 0 to under 45 and spring kick 0 to under 90 degrees")
	if throw_shoulder_offset_deg < 0.0 or throw_shoulder_offset_deg >= 90.0:
		errors.append("throw_shoulder_offset_deg must be between 0 and 90")
	if throw_plant_share <= 0.0 or throw_plant_share >= 1.0:
		errors.append("throw_plant_share must be between 0 and 1")
	for deg: float in [throw_cock_roll_deg, behind_back_twist_deg,
			behind_back_roll_deg, through_legs_pitch_deg]:
		if deg < 0.0 or deg >= 90.0:
			errors.append("throw motion angles must be 0 to under 90")
	for deg: float in [lockup_blocker_pitch_deg, lockup_defender_pitch_deg, swim_yaw_deg, swim_roll_deg,
			rip_pitch_deg, power_pitch_deg, knockdown_pitch_deg]:
		if deg < 0.0 or deg >= 90.0:
			errors.append("line play angles must be 0 to under 90")
	for dur: float in [lockup_ease_s, swim_s, rip_s, power_s, knockdown_fall_s, knockdown_getup_s]:
		if dur <= 0.0:
			errors.append("line play durations must be above 0")
	for dist: float in [lockup_punch_m, lockup_defender_drop_m, lockup_hand_depth_m, lockup_hand_spread_m, lockup_hand_fallback_height_m, lockup_hand_max_gap_m, lockup_hand_ease_s, swim_shift_m, rip_drop_m, rip_shift_m,
			power_lunge_m, knockdown_drop_m, knockdown_back_m]:
		if dist < 0.0:
			errors.append("line play distances cannot be negative")
	if hurdled_fall_diver_entry_s < 0.0:
		errors.append("hurdled_fall_diver_entry_s cannot be negative")
	if trick_turn_back_s <= 0.0:
		errors.append("trick_turn_back_s must be above 0")
	if yeet_trail_interval_s <= 0.0:
		errors.append("yeet_trail_interval_s must be above 0")
	if yeet_trail_lifetime_s <= 0.0:
		errors.append("yeet_trail_lifetime_s must be above 0")
	if yeet_trail_min_speed_mps < 0.0:
		errors.append("yeet_trail_min_speed_mps cannot be negative")
	if yeet_trail_max_ghosts <= 0:
		errors.append("yeet_trail_max_ghosts must be above 0")
	if yeet_trail_alpha <= 0.0 or yeet_trail_alpha > 1.0:
		errors.append("yeet_trail_alpha must be above 0 and at most 1")
	return errors
