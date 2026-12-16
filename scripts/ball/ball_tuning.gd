# Throwing and catching values for the ball (issue #20). There are no catch rules
# in the GDD yet beyond reach (docs/gdd/04) and the Catching rating
# (docs/gdd/08), so these are starting values for the game-designer to tune.
# The data file is data/rules/ball_tuning.tres.
class_name BallTuning
extends Resource

## A pass button held at least this long, in seconds, throws a bullet; a
## shorter tap throws a lob (docs/gdd/05).
@export var hold_threshold_s: float = 0.0
## Height above the thrower's feet where the ball leaves the hand, in meters.
@export var release_height_m: float = 0.0
## Height above the receiver's feet that passes aim for, in meters.
@export var catch_height_m: float = 0.0
## A player can catch a ball that arrives within this horizontal distance, in meters.
@export var catch_radius_m: float = 0.0
## Chance an open receiver with Catching 0 makes the catch (0 to 1).
@export var catch_base: float = 0.0
## Added to the catch chance at Catching 100, scaled linearly.
@export var catch_rating_weight: float = 0.0
## Taken off the catch chance when a defender can also reach the ball.
@export var contested_catch_penalty: float = 0.0
## Chance a defender with Catching 0 intercepts a contested ball (0 to 1).
@export var interception_base: float = 0.0
## Added to the interception chance at Catching 100, scaled linearly.
@export var interception_rating_weight: float = 0.0
## Added to the interception chance when no receiver can reach the ball.
@export var uncontested_interception_bonus: float = 0.0
## Contested balls (#264): the player closer to where the ball arrives gets up to
## this much (0 to 1) added to their chance and taken off the other's, scaled by
## how much closer, as a share of catch_radius_m. GUESS, GDD silent: for the
## game designer. Bigger than a typical Catching gap, so proximity mostly decides.
@export var contested_proximity_weight: float = 0.0
## Multi-coverage (#417): taken off the receiver's catch chance for each extra
## eligible defender beyond the first inside catch_radius_m.
@export var extra_defender_catch_penalty: float = 0.0
## Multi-coverage (#417): added to interception chance for each extra eligible
## defender beyond the first inside catch_radius_m.
@export var extra_defender_int_bonus: float = 0.0
## Multi-coverage (#417): minimum catch chance when extra defenders contest the
## ball, so miraculous triple-covered catches stay rare rather than impossible.
@export var min_contested_catch_chance: float = 0.0


@export_group("Snap drawing")
## Where the ball lies on the turf before the snap, in the center's axes (+Z
## forward, +X left), meters. From the center_snap clips' ball (#739). Looks only.
@export var snap_ball_local_m := Vector3.ZERO
## How high the snap arcs over a straight line, meters. GUESS.
@export var snap_arc_m: float = 0.0
## Speed of the snap to the QB, m/s. The CPU toss timer waits for it. GUESS.
@export var snap_speed_mps: float = 0.0
@export_group("")


## Problems with these values, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if hold_threshold_s <= 0.0:
		errors.append("hold threshold must be positive")
	if release_height_m <= 0.0 or catch_height_m <= 0.0:
		errors.append("release and catch heights must be positive")
	if catch_radius_m <= 0.0:
		errors.append("catch radius must be positive")
	for chance: float in [catch_base, catch_rating_weight, contested_catch_penalty,
			interception_base, interception_rating_weight, uncontested_interception_bonus,
			contested_proximity_weight, extra_defender_catch_penalty,
			extra_defender_int_bonus, min_contested_catch_chance]:
		if chance < 0.0 or chance > 1.0:
			errors.append("chances must be between 0 and 1, got %s" % chance)
	if not snap_ball_local_m.is_finite() or snap_arc_m < 0.0 or snap_speed_mps <= 0.0:
		errors.append("the snap needs a finite ball spot, an arc of 0 or more and a speed above 0")
	if spiral_spin_rad_per_s < 0.0:
		errors.append("spiral spin rate cannot be negative")
	if clean_catch_radius_m < 0.0 or clean_catch_chance < 0.0 or clean_catch_chance > 1.0:
		errors.append("clean catch radius cannot be negative and its chance must be 0 to 1")
	if hands_reach_m < 0.0 or hands_check_after < 0.0 or hands_check_after > 1.0:
		errors.append("hands reach cannot be negative and hands_check_after must be 0 to 1")
	if dead_ball_speed_keep < 0.0 or dead_ball_speed_keep > 1.0:
		errors.append("dead_ball_speed_keep must be 0 to 1")
	if throw_windup_s < 0.0 or throw_windup_s > 1.0:
		errors.append("throw windup must be between 0 and 1 second")
	if throw_windup_set_s < 0.0 or throw_windup_set_s > 1.0:
		errors.append("set-stance throw windup must be between 0 and 1 second")
	if carry_grip_m < 0.0 or not carry_offset_m.is_finite() or carry_offset_m.x <= 0.0:
		errors.append("carry grip and offset must put the ball on the holder's side")
	if not carry_seat_nose.is_finite() or carry_seat_nose.length() < 0.001:
		errors.append("carry seat nose must be a direction")
	if ball_radius_m <= 0.0 or ball_half_length_m < ball_radius_m or carry_palm_skin_m < 0.0 \
			or grip_finger_radius_m < 0.0 or grip_max_curl_deg < 0.0 or grip_thumb_curl_deg < 0.0 \
			or grip_reach_m < 0.0 or grip_fade_m < 0.0 or grip_palm_centre_m < 0.0 or grip_palm_probe_m < 0.0 \
			or grip_tip_m < 0.0 or grip_min_curl_deg > 0.0 or grip_thumb_open_deg > 0.0 or grip_miss_fade_m < 0.0 or grip_step_deg <= 0.0 or grip_fade_in_s < 0.0 \
			or grip_max_turn_dps < 0.0 or absf(grip_lace_roll_deg) > 90.0 \
			or absf(carry_seat_lace_roll_deg) > 90.0:
		errors.append("ball size and grip values must be positive (min curl not), long axis at least the radius, lace roll within 90 degrees")
	if carry_palm_along_m < 0.0 or carry_palm_out_m < 0.0 or carry_grip_blend_s < 0.0:
		errors.append("carry palm offsets and the grip blend must not be negative")
	if carry_hold_twist_deg < -90.0 or carry_hold_twist_deg > 90.0:
		errors.append("carry hold twist must be between -90 and 90 degrees")
	if carry_ready_angle_deg < 0.0 or carry_ready_angle_deg > 90.0:
		errors.append("carry ready angle must be between 0 and 90 degrees")
	if spike_bounce_height_m < 0.0 or spike_roll_m < 0.0 or spike_roll_s <= 0.0 \
			or spike_gravity_mps2 <= 0.0:
		errors.append("spike draw values must be non-negative (roll time and gravity positive)")
	return errors

## Seconds the QB's fake motion lasts after a pump fake (#113). He can throw or
## fake again during it. GUESS: GDD silent, for the game designer.
@export var pump_fake_s: float = 0.0
## Cosmetic spiral spin on a throw in flight (#216): radians per second the ball
## model turns about its long axis while the pass is in the air. Visual only:
## the flight path, landing point and catch rolls never see it. GUESS: the GDD
## has no rate, so a value that reads as a spiral at 60 fps, for the designer.
@export var spiral_spin_rad_per_s: float = 0.0

## Sure hands (2026-12 passing rework). An open receiver (no defender can reach
## the ball) with the ball arriving this close to him, flat, in meters, catches
## it at least clean_catch_chance of the time, whatever his Catching. GUESS: a
## thrown ball on the numbers should almost never be dropped.
@export var clean_catch_radius_m: float = 0.0
## Lowest catch chance (0 to 1) for an open, on-target ball (clean_catch_radius_m).
@export var clean_catch_chance: float = 0.0
## Hands on the path: a pass that flies this close to its receiver's hands
## (flat, in meters) late in its flight is played there and then, not only where
## it was aimed, so a receiver who cuts or slows still meets a bullet. 0 turns it off.
@export var hands_reach_m: float = 0.0
## The hands check only runs after this share of the flight (0 to 1), so the
## ball never "arrives" right off the thrower's hand.
@export var hands_check_after: float = 0.5
## An incomplete pass keeps falling, bounces and tumbles to rest (cosmetic, the
## play is already over). Share of its speed it keeps as it hands over to the
## loose-ball body; 0 freezes it where it came down (the old look).
@export var dead_ball_speed_keep: float = 0.0
## Throw windup (#263): seconds between starting a throw and the ball leaving the
## hand. The QB winds up (a readable cue for defenders) and a tackle or sack in
## that time cancels the throw. 0 releases at once. GUESS: GDD silent, for the
## game designer (0.12 to 0.18 s reads as snappy).
@export var throw_windup_s: float = 0.0
## The windup from a set stance after a QB dropback (issue #439); 0 uses throw_windup_s.
@export var throw_windup_set_s: float = 0.0

@export_group("Held ball visual")
## Offset from the hand bone toward the fingers, in meters.
@export var carry_grip_m := 0.055
## The model's size: it is seated on the palm and gripped by these (#734).
@export var ball_radius_m := 0.0856
@export var ball_half_length_m := 0.14
## The ball's nose in an open carry, in the right hand bone's space (mirrored
## for the left): where a runner's facing sits in his hand through the run clip,
## so the ball is locked to the hand and still points upfield (#734).
@export var carry_seat_nose := Vector3(0.5, 0.7, 0.5)
## Flesh between the hand bone and the ball's surface in an open carry.
@export var carry_palm_skin_m := 0.015
## Fingers stop this far (their own half-thickness) short of the ball's surface,
## curl no further than these, and only a hand this close to the ball takes hold.
@export var grip_finger_radius_m := 0.01
@export var grip_max_curl_deg := 65.0
@export var grip_thumb_curl_deg := 35.0
@export var grip_reach_m := 0.05
## The grip fades out over this much more distance past the reach.
@export var grip_fade_m := 0.05
## The middle of the palm, along the hand bone toward the fingers, and how far off
## the palm the hand's distance to the ball is measured.
@export var grip_palm_centre_m := 0.07
@export var grip_palm_probe_m := 0.02
## A fingertip's length past its last joint (no bone marks it).
@export var grip_tip_m := 0.022
## A joint that starts inside the ball straightens back at most this far (negative).
@export var grip_min_curl_deg := -10.0
## The thumb's base may swing this far away from the ball (negative).
@export var grip_thumb_open_deg := -40.0
## A finger that misses the ball at full curl lets go over this much miss.
@export var grip_miss_fade_m := 0.02
## The curl search's step; each hit is refined to about a sixteenth of it.
@export var grip_step_deg := 4.0
## A new hold fades the fingers in over this long, and no finger joint turns faster.
@export var grip_fade_in_s := 0.1
@export var grip_max_turn_dps := 900.0
## The laces roll this far round the nose from the palm toward the finger pads:
## in the QB's palms, and in an open carry, where the fingers wrap further round.
@export var grip_lace_roll_deg := 50.0
@export var carry_seat_lace_roll_deg := 75.0
## Without a hand bone, offset from the neutral held-ball position. Positive X
## is the side distance and is mirrored for the right hand.
@export var carry_offset_m := Vector3(0.36, -0.22, 0.22)
## The body a seated ball must stay out of (#741): torso and thigh radii round the
## bone lines; the carry arm swings out until the ball seated on the palm clears them.
@export var carry_torso_radius_m := 0.15
@export var carry_thigh_radius_m := 0.085
## A tucked ball (#704) has its nose this far past the palm's middle along the
## forearm (#740) and its middle this far off the forearm toward the ribs.
@export var carry_tuck_nose_in_m := 0.0
@export var carry_tuck_in_m := 0.085
## Tip of the football rises when the holder can pass.
@export var carry_ready_angle_deg := 40.0
## A QB's two-hand hold and his throw clips (#704) are posed with the ball against
## the palm: its centre this far from the wrist toward the fingers, and this far
## out of the palm.
@export var carry_palm_along_m := 0.095
@export var carry_palm_out_m := 0.10
## In the two-hand hold the ball turns with the hand: its nose lies along the
## fingers, turned this many degrees across the palm toward the little finger.
@export var carry_hold_twist_deg := 30.0
## Seconds the ball takes to move between one grip and another (hand, palm, tuck).
@export var carry_grip_blend_s := 0.1
## The drawn spike celebration (#738, Decision 1, visual only): once the holder's
## spike celebration passes flair.spike_release_s, the ball mesh leaves the hand,
## drops to the turf, bounces once to this height, then rolls this far over this
## many seconds to rest. Possession never changes; the drawing resets on
## give_to() or the next play.
@export var spike_bounce_height_m := 1.5
@export var spike_roll_m := 0.6
@export var spike_roll_s := 0.7
## The gravity the drawn drop and bounce are drawn with (movement tuning's).
@export var spike_gravity_mps2 := 20.0
