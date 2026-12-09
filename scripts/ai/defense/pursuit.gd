# Pursuit angles (issue #25, docs/gdd/07): a pursuer aims at the carrier's
# predicted intercept point, not where the carrier is now. Pure math.
class_name Pursuit
extends RefCounted


## Earliest time (seconds, up to max_t) when a pursuer at pursuer_pos running at
## speed can reach a carrier at carrier_pos moving at carrier_vel. Returns max_t
## when the carrier can't be caught.
static func intercept_time(pursuer_pos: Vector2, speed: float, carrier_pos: Vector2,
		carrier_vel: Vector2, max_t: float) -> float:
	var r := carrier_pos - pursuer_pos
	var a := carrier_vel.dot(carrier_vel) - speed * speed
	var b := 2.0 * r.dot(carrier_vel)
	var c := r.dot(r)
	if c <= 1e-9:
		return 0.0
	var t := max_t
	if absf(a) < 1e-9:
		if b < 0.0:
			t = -c / b
	else:
		var disc := b * b - 4.0 * a * c
		if disc >= 0.0:
			var root := sqrt(disc)
			var t1 := (-b - root) / (2.0 * a)
			var t2 := (-b + root) / (2.0 * a)
			var best := INF
			for candidate in [t1, t2]:
				if candidate > 0.0 and candidate < best:
					best = candidate
			if best < INF:
				t = best
	return clampf(t, 0.0, max_t)


## Where to run: quality 0 is the spot given for the carrier (DefenderAI moves
## it up to where he is now first), 1 the true intercept point (GDD 07 "pursuit
## angle quality").
static func intercept_point(pursuer_pos: Vector2, speed: float, carrier_pos: Vector2,
		carrier_vel: Vector2, quality: float, max_t: float) -> Vector2:
	var t := intercept_time(pursuer_pos, speed, carrier_pos, carrier_vel, max_t)
	return carrier_pos.lerp(carrier_pos + carrier_vel * t, clampf(quality, 0.0, 1.0))
