# Whole-body poses for the arcade flair motions (issue #394), drawn about the hips on
# the capsule model like the tackle and line-play poses. Pure functions: PlayerVisual
# owns the clocks and multiplies the result into its transform chain.
class_name FlairPose
extends RefCounted

## Signature style runs, played while Turbo and Style are held on the run.
enum StyleRun { THROUGH_LEGS, BACKWARDS, DANCE }
## Taunt motions, played over a CarrierMoves taunt.
enum Taunt { HIGH_STEP, CHEST_THUMP, BALL_SPIN }
## Touchdown and defensive celebrations.
enum Celebration {
	SPIKE, BACKFLIP, ARCADE_POSE,
	SHIMMY, BOW, DOUBLE_FLEX, KNEE_SLIDE, POINT_SKY,
	SACK, PICK, BIG_HIT, FORCED_FUMBLE,
}


## A style-run pose. phase is the stride phase in radians (0 to 4 PI), blend 0 to 1.
static func style_run_pose(kind: int, phase: float, blend: float, t: FlairTuning, pivot_m: float) -> Transform3D:
	var k := clampf(blend, 0.0, 1.0)
	if k <= 0.0:
		return Transform3D.IDENTITY
	var beat := 0.5 - 0.5 * cos(phase)
	match kind:
		StyleRun.THROUGH_LEGS:
			return _about(pivot_m, deg_to_rad(t.through_legs_pitch_deg) * beat * k, 0.0, 0.0,
					Vector3(0.0, -t.through_legs_drop_m * beat * k, 0.0))
		StyleRun.BACKWARDS:
			return _about(pivot_m, -deg_to_rad(t.backwards_lean_deg) * k, PI * k, 0.0, Vector3.ZERO)
		StyleRun.DANCE:
			return _about(pivot_m, 0.0, 0.0, sin(phase) * deg_to_rad(t.dance_sway_deg) * k,
					Vector3(0.0, t.dance_bob_m * beat * k, 0.0))
	return Transform3D.IDENTITY


## A taunt pose at progress 0 to 1 through the taunt.
static func taunt_pose(kind: int, progress: float, t: FlairTuning, pivot_m: float) -> Transform3D:
	if progress <= 0.0 or progress >= 1.0:
		return Transform3D.IDENTITY
	var env := sin(PI * progress)
	match kind:
		Taunt.HIGH_STEP:
			return _about(pivot_m, 0.0, 0.0, 0.0,
					Vector3(0.0, t.high_step_bob_m * absf(sin(progress * TAU * 2.0)) * env, 0.0))
		Taunt.CHEST_THUMP:
			# Two beats: lean back, thump, lean back, thump.
			var thump := 0.5 + 0.5 * cos(progress * TAU * 2.0)
			return _about(pivot_m, -deg_to_rad(t.chest_thump_pitch_deg) * thump * env, 0.0, 0.0, Vector3.ZERO)
		Taunt.BALL_SPIN:
			return _about(pivot_m, 0.0, TAU * t.ball_spin_turns * _smooth(progress), 0.0, Vector3.ZERO)
	return Transform3D.IDENTITY


## A celebration pose at progress 0 to 1 through the celebration.
static func celebration_pose(kind: int, progress: float, t: FlairTuning, pivot_m: float) -> Transform3D:
	if progress <= 0.0 or progress >= 1.0:
		return Transform3D.IDENTITY
	match kind:
		Celebration.SPIKE:
			# Wind up (lean back), slam down, recoil and settle.
			var wind := clampf(progress / 0.35, 0.0, 1.0)
			var slam := clampf((progress - 0.35) / 0.15, 0.0, 1.0)
			var settle := clampf((progress - 0.5) / 0.5, 0.0, 1.0)
			var pitch := deg_to_rad(t.spike_pitch_deg) * (slam - wind * 0.4 * (1.0 - slam)) * (1.0 - settle)
			var drop := -t.spike_drop_m * slam * (1.0 - settle)
			return _about(pivot_m, pitch, 0.0, 0.0, Vector3(0.0, drop, 0.0))
		Celebration.BACKFLIP:
			var flip := clampf(progress / 0.7, 0.0, 1.0)
			var hop := sin(PI * clampf(progress / 0.8, 0.0, 1.0)) * t.backflip_hop_m
			return _about(pivot_m, -TAU * _smooth(flip), 0.0, 0.0, Vector3(0.0, hop, 0.0))
		Celebration.ARCADE_POSE:
			var hold := minf(1.0, minf(progress / 0.2, (1.0 - progress) / 0.2))
			return _about(pivot_m, -deg_to_rad(t.arcade_pose_lean_deg) * hold, 0.0,
					deg_to_rad(t.arcade_pose_roll_deg) * hold, Vector3.ZERO)
		Celebration.SHIMMY:
			var env := sin(PI * progress)
			var sway := sin(progress * TAU * 4.0) * env
			return _about(pivot_m, 0.0, deg_to_rad(12.0) * sway, deg_to_rad(8.0) * sway, Vector3.ZERO)
		Celebration.BOW:
			var bow := sin(PI * clampf((progress - 0.1) / 0.75, 0.0, 1.0))
			return _about(pivot_m, deg_to_rad(38.0) * bow, 0.0, 0.0, Vector3.ZERO)
		Celebration.DOUBLE_FLEX, Celebration.POINT_SKY, Celebration.SACK, Celebration.PICK:
			var lift := sin(PI * clampf((progress - 0.08) / 0.84, 0.0, 1.0))
			return _about(pivot_m, -deg_to_rad(10.0) * lift, 0.0, 0.0, Vector3(0.0, 0.05 * lift, 0.0))
		Celebration.KNEE_SLIDE:
			var drop := sin(PI * clampf((progress - 0.06) / 0.88, 0.0, 1.0))
			return _about(pivot_m, -deg_to_rad(6.0) * drop, 0.0, 0.0, Vector3(0.0, -0.45 * drop, 0.0))
		Celebration.BIG_HIT, Celebration.FORCED_FUMBLE:
			var slam := sin(PI * clampf((progress - 0.1) / 0.75, 0.0, 1.0))
			return _about(pivot_m, deg_to_rad(20.0) * slam, 0.0, 0.0, Vector3(0.0, -0.14 * slam, 0.0))
	return Transform3D.IDENTITY


static func _smooth(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


## A rotation about the hips (pivot) plus an offset, like PlayerVisual's other poses.
static func _about(pivot_m: float, pitch: float, yaw: float, roll: float, offset: Vector3) -> Transform3D:
	var basis := Basis.from_euler(Vector3(pitch, yaw, roll))
	var pivot := Vector3(0.0, pivot_m, 0.0)
	return Transform3D(basis, pivot - basis * pivot + offset)
