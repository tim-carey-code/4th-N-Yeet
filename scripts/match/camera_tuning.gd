# Camera framing, damping, and wall-clamp values for MatchCamera (issue #86,
# feeds #28 playable capsule match). Values live in data/match/camera_tuning.tres;
# game-designer and CEOs tune by feel at the Week 11 gate.
class_name CameraTuning
extends Resource

@export_group("Carrier and pre-snap framing")
## Distance behind the carrier/focus along -attack_dir, in meters.
@export var follow_back_m: float = 0.0
## Elevation above the turf while following a carrier or scrimmage, in meters.
@export var follow_height_m: float = 0.0
## Distance ahead of the carrier/focus the camera aims downfield, in meters.
@export var look_ahead_m: float = 0.0
## Height above the turf of the look-at point, in meters.
@export var look_height_m: float = 0.0

@export_group("Ball-in-flight framing")
## Distance behind the flying/loose ball, in meters (wider so receivers stay in frame).
@export var flight_back_m: float = 0.0
## Elevation above the turf while tracking a thrown/loose ball, in meters.
@export var flight_height_m: float = 0.0
## Distance ahead of the flying/loose ball the camera aims, in meters.
@export var flight_look_ahead_m: float = 0.0

@export_group("Camera options (#273)")
## Multiplier on the follow and flight back/height distances for the Close preset.
@export var close_scale: float = 1.0
## Multiplier for the Wide preset. Standard is always 1.
@export var wide_scale: float = 1.0
## Field follow mode: the highest the look-at point may rise above the turf in flight, in meters.
@export var field_look_max_y_m: float = 0.0
## Field follow mode: extra distance behind the ball in flight, in meters.
@export var field_flight_pullback_m: float = 0.0
## Field follow mode: extra elevation in flight, in meters.
@export var field_flight_lift_m: float = 0.0
## Wide Action follow mode: extra distance behind the framed point in flight, in meters.
@export var wide_action_pullback_m: float = 0.0
## Wide Action follow mode: extra elevation in flight, in meters.
@export var wide_action_lift_m: float = 0.0

@export_group("Play call shot")
## Distance behind the line of scrimmage on the play-call screen, in meters.
@export var play_call_back_m: float = 0.0
## Elevation above the turf on the play-call screen, in meters (high and wide so
## both formations are in view behind the picker).
@export var play_call_height_m: float = 0.0
## Sideways shift of the shot, in meters: the formations sit left of center so the
## play picker at the lower right does not cover them.
@export var play_call_shift_m: float = 0.0
## Vertical field of view on the play-call screen, in degrees.
@export var play_call_fov_deg: float = 0.0

@export_group("Wall-play swing (#522)")
## How far the shot swings to the side view during a wall run or wall jump, 0 to 1.
## 0 turns the swing off (every other value here is then ignored).
@export_range(0.0, 1.0) var wall_swing_strength: float = 0.0
## Distance out from the wall, toward the field, at full swing, in meters.
@export var wall_swing_side_m: float = 0.0
## Distance behind the carrier, along the attack direction, at full swing, in meters.
@export var wall_swing_back_m: float = 0.0
## Elevation above the turf at full swing, in meters.
@export var wall_swing_height_m: float = 0.0
## Seconds to swing in once the wall run starts.
@export var wall_swing_in_s: float = 0.0
## Seconds to swing back out after the wall play ends.
@export var wall_swing_out_s: float = 0.0

@export_group("Touchdown celebration (#539)")
## How far the shot swings to the low celebration close-up after a touchdown, 0 to 1.
## 0 turns it off (every other value here is then ignored).
@export_range(0.0, 1.0) var celebration_strength: float = 0.0
## Distance in front of the scorer, along the attack direction, in meters.
@export var celebration_front_m: float = 0.0
## Distance to the side of the scorer, toward the middle of the field, in meters.
@export var celebration_side_m: float = 0.0
## Elevation above the turf, in meters.
@export var celebration_height_m: float = 0.0
## Height of the point the camera looks at on the scorer, in meters.
@export var celebration_look_height_m: float = 0.0
## Seconds to ease in once the touchdown is scored.
@export var celebration_in_s: float = 0.0

@export_group("Pocket shot (#704)")
## While the QB holds the ball in the pocket the camera sits lower and closer
## behind him: the follow back and height are scaled by these, eased in and out
## over pocket_in_s. pocket_strength 0 keeps the normal follow framing.
@export_range(0.0, 1.0) var pocket_strength: float = 0.0
@export var pocket_back_scale: float = 1.0
@export var pocket_height_scale: float = 1.0
@export var pocket_in_s: float = 0.4

@export_group("Low chase shot (#784)")
## Haymaker: while a non-pocket carrier runs (and after a catch) the camera drops
## in low and close behind him, eased in over run_in_s and out over run_out_s.
## 0 keeps the normal follow framing (every other value here is then ignored).
@export_range(0.0, 1.0) var run_strength: float = 0.0
## Distance behind the carrier at the full chase shot, in meters.
@export var run_back_m: float = 0.0
## Elevation above the turf at the full chase shot, in meters.
@export var run_height_m: float = 0.0
## Vertical field of view at the full chase shot, in degrees (wider than fov_deg).
@export var run_fov_deg: float = 0.0
## Seconds to ease in once a carrier runs with the ball.
@export var run_in_s: float = 0.0
## Seconds to ease back out when the carrier stops carrying.
@export var run_out_s: float = 0.0
## Extra field of view while the carrier holds turbo, in degrees. 0 turns the kick off.
@export var turbo_fov_kick_deg: float = 0.0
## Seconds for the turbo field-of-view kick to ramp in.
@export var turbo_fov_in_s: float = 0.0
## Seconds for the kick to ease back out after turbo ends.
@export var turbo_fov_out_s: float = 0.0

@export_group("Post-play whistle shot (#679)")
## How far the shot pushes in during the post-play WHISTLE hold, 0 to 1.
## 0 keeps today's follow framing (every other value here is then ignored).
@export_range(0.0, 1.0) var whistle_strength: float = 0.0
## Scale on the follow/flight back distance at the full push-in.
@export var whistle_back_scale: float = 0.0
## Scale on the follow/flight height at the full push-in.
@export var whistle_height_scale: float = 0.0
## Seconds to ease in once the whistle blows.
@export var whistle_in_s: float = 0.0

@export_group("Near body hide (Haymaker)")
## A player whose body (feet to body_hide_height_m) comes within this many
## metres of the lens is hidden, so nobody fills the frame up close (a team-mate
## walking through the celebration shot). 0 turns it off.
@export var body_hide_m: float = 0.0
## Extra metres a hidden body must move off before it shows again, so it does
## not flicker on the edge.
@export var body_hide_hysteresis_m: float = 0.0
## Height of the body segment checked against the lens, in metres.
@export var body_hide_height_m: float = 0.0
@export_group("Grab shot (Haymaker)")
## How far the shot pushes in while a defender holds the carrier in a grab
## (and any pile on him), 0 to 1. 0 keeps the follow framing.
@export_range(0.0, 1.0) var grab_strength: float = 0.0
## Scale on the follow back distance at the full push-in.
@export var grab_back_scale: float = 0.0
## Scale on the follow height at the full push-in.
@export var grab_height_scale: float = 0.0
## Scale on the look-ahead at the full push-in: 0 aims right at the scrum.
@export var grab_look_ahead_scale: float = 0.0
## Seconds to ease in once the grab starts.
@export var grab_in_s: float = 0.0
## Seconds to ease back out once it ends.
@export var grab_out_s: float = 0.0

@export_group("Smoothing and bounds")
## Exponential position damping rate (Hz). Higher = snappier follow.
@export var position_smooth_hz: float = 0.0
## Exponential look-target damping rate (Hz).
@export var look_smooth_hz: float = 0.0
## Minimum inset inside the arena walls so the camera never clips outside, in meters.
@export var wall_margin_m: float = 0.0
## Minimum camera elevation above the turf, in meters.
@export var min_height_m: float = 0.0
## Vertical field of view in degrees (tuned for 1280x800 Steam Deck and 1080p+).
@export var fov_deg: float = 0.0


## Problems with this tuning data, one line each. Empty means valid.
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	for key: String in ["follow_back_m", "follow_height_m", "flight_back_m", "flight_height_m",
			"position_smooth_hz", "look_smooth_hz", "min_height_m"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	for key: String in ["play_call_back_m", "play_call_height_m", "play_call_fov_deg"]:
		if float(get(key)) <= 0.0:
			errors.append("%s must be positive" % key)
	if play_call_shift_m < 0.0:
		errors.append("play_call_shift_m cannot be negative")
	if play_call_fov_deg > 120.0:
		errors.append("play_call_fov_deg cannot be above 120")
	for key: String in ["look_ahead_m", "look_height_m", "flight_look_ahead_m", "wall_margin_m"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if close_scale <= 0.0 or close_scale >= 1.0:
		errors.append("close_scale must be above 0 and below 1")
	if wide_scale <= 1.0:
		errors.append("wide_scale must be above 1")
	for key: String in ["field_look_max_y_m", "field_flight_pullback_m", "field_flight_lift_m",
			"wide_action_pullback_m", "wide_action_lift_m"]:
		if float(get(key)) < 0.0:
			errors.append("%s cannot be negative" % key)
	if field_look_max_y_m < look_height_m:
		errors.append("field_look_max_y_m cannot be below look_height_m")
	if fov_deg < 20.0 or fov_deg > 120.0:
		errors.append("fov_deg must be between 20 and 120")
	for key: String in ["wall_swing_side_m", "wall_swing_back_m", "wall_swing_height_m",
			"wall_swing_in_s", "wall_swing_out_s"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if wall_swing_strength < 0.0 or wall_swing_strength > 1.0:
		errors.append("wall_swing_strength must be between 0 and 1")
	if wall_swing_strength > 0.0 and (wall_swing_side_m <= 0.0 or wall_swing_height_m <= 0.0
			or wall_swing_in_s <= 0.0 or wall_swing_out_s <= 0.0):
		errors.append("a wall swing needs positive side, height, in and out values")
	for key: String in ["celebration_front_m", "celebration_side_m", "celebration_height_m",
			"celebration_look_height_m", "celebration_in_s"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if celebration_strength < 0.0 or celebration_strength > 1.0:
		errors.append("celebration_strength must be between 0 and 1")
	if celebration_strength > 0.0 and (celebration_front_m <= 0.0 or celebration_height_m <= 0.0
			or celebration_in_s <= 0.0):
		errors.append("a celebration shot needs positive front, height and in values")
	for key: String in ["whistle_back_scale", "whistle_height_scale", "whistle_in_s"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	for key: String in ["body_hide_m", "body_hide_hysteresis_m", "body_hide_height_m"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if body_hide_m > 0.0 and body_hide_height_m <= 0.0:
		errors.append("a near body hide needs a positive body height")
	if grab_strength < 0.0 or grab_strength > 1.0:
		errors.append("grab_strength must be between 0 and 1")
	for key: String in ["grab_back_scale", "grab_height_scale", "grab_look_ahead_scale", "grab_in_s", "grab_out_s"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if grab_strength > 0.0 and (grab_back_scale <= 0.0 or grab_height_scale <= 0.0
			or grab_in_s <= 0.0 or grab_out_s <= 0.0):
		errors.append("a grab shot needs positive back, height, in and out values")
	if pocket_strength < 0.0 or pocket_strength > 1.0:
		errors.append("pocket_strength must be between 0 and 1")
	if pocket_strength > 0.0 and (pocket_back_scale <= 0.0 or pocket_height_scale <= 0.0
			or pocket_in_s <= 0.0):
		errors.append("a pocket shot needs positive back, height and in values")
	for key: String in ["run_back_m", "run_height_m", "run_fov_deg", "run_in_s", "run_out_s",
			"turbo_fov_kick_deg", "turbo_fov_in_s", "turbo_fov_out_s"]:
		var v := float(get(key))
		if not is_finite(v) or v < 0.0:
			errors.append("%s must be finite and not negative" % key)
	if run_strength < 0.0 or run_strength > 1.0:
		errors.append("run_strength must be between 0 and 1")
	if run_strength > 0.0 and (run_back_m <= 0.0 or run_height_m <= 0.0 or run_in_s <= 0.0
			or run_out_s <= 0.0 or run_fov_deg < 20.0 or run_fov_deg > 120.0):
		errors.append("a chase shot needs positive back, height, in and out values and a 20 to 120 fov")
	if turbo_fov_kick_deg > 0.0 and (turbo_fov_in_s <= 0.0 or turbo_fov_out_s <= 0.0):
		errors.append("a turbo fov kick needs positive in and out seconds")
	if whistle_strength < 0.0 or whistle_strength > 1.0:
		errors.append("whistle_strength must be between 0 and 1")
	if whistle_strength > 0.0 and (whistle_back_scale <= 0.0 or whistle_height_scale <= 0.0
			or whistle_in_s <= 0.0):
		errors.append("a whistle shot needs positive back, height and in values")
	return errors
