# Short procedural reaction when a runner hits a chain-link fence or a hard wall
# (issue #551). Pure functions, drawn about the hips like the other whole-body poses;
# PlayerVisual owns the clock and multiplies the result into its transform chain. It
# is a visual only: nothing here touches movement, hitboxes or tackles.
class_name WallReactPose
extends RefCounted

enum Kind { FENCE, WALL }


## Strength 0 to 1 for an impact speed: 0 under the minimum, 1 at the full speed.
static func strength(impact_mps: float, t: WallReactTuning) -> float:
	if impact_mps < t.min_impact_mps:
		return 0.0
	return clampf((impact_mps - t.min_impact_mps) / maxf(t.full_impact_mps - t.min_impact_mps, 0.001), 0.0, 1.0) * 0.8 + 0.2


## Envelope 0 to 1 to 0: snaps in over attack_fraction, then eases back out.
static func envelope(progress: float, t: WallReactTuning) -> float:
	if progress <= 0.0 or progress >= 1.0:
		return 0.0
	var a := clampf(t.attack_fraction, 0.05, 0.95)
	if progress < a:
		return progress / a
	var u := (progress - a) / (1.0 - a)
	return 1.0 - u * u * (3.0 - 2.0 * u)


## The pose at progress 0 to 1 through the reaction. away_local is the wall's normal in
## the body's own axes (pointing away from the wall); scale is strength().
static func pose(kind: int, progress: float, scale: float, away_local: Vector3,
		t: WallReactTuning, pivot_m: float) -> Transform3D:
	var k := envelope(progress, t) * clampf(scale, 0.0, 1.0)
	var away := Vector3(away_local.x, 0.0, away_local.z)
	if k <= 0.0 or away.length_squared() < 0.000001:
		return Transform3D.IDENTITY
	away = away.normalized()
	var axis := Vector3.UP.cross(away)
	var pivot := Vector3(0.0, pivot_m, 0.0)
	match kind:
		Kind.FENCE:
			# Rattled back off the fence: top whips away from it and the body shifts away.
			var basis := Basis(axis, deg_to_rad(t.fence_whip_deg) * k)
			return Transform3D(basis, pivot - basis * pivot + away * t.fence_shift_m * k)
		Kind.WALL:
			# Slammed into the wall: folds toward it, squashes and drops.
			var basis := Basis(axis, -deg_to_rad(t.wall_brace_deg) * k) \
					* Basis.IDENTITY.scaled(Vector3(1.0, 1.0 - t.wall_squash * k, 1.0))
			return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, -t.wall_drop_m * k, 0.0))
	return Transform3D.IDENTITY
