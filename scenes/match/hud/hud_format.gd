# Text for the match HUD (issue #27, docs/gdd/11). Pure static functions; every
# word goes through the hud translation table (translations/hud.csv).
class_name HudFormat
extends RefCounted


## Game clock as M:SS. Rounds up, so 0.4 s left shows 0:01 and 0:00 means done.
static func clock_text(sec: float) -> String:
	var s := ceili(maxf(sec, 0.0) - 0.0001)
	return "%d:%02d" % [s / 60, s % 60]


## Play clock as whole seconds, rounded up.
static func play_clock_text(sec: float) -> String:
	return str(ceili(maxf(sec, 0.0) - 0.0001))


## "1st".."4th", or "OT" past the last quarter.
static func quarter_text(quarter: int, quarters_per_game: int) -> String:
	if quarters_per_game > 0 and quarter > quarters_per_game:
		return _t(&"HUD_OVERTIME")
	return _t(StringName("HUD_QUARTER_%d" % clampi(quarter, 1, 4)))


## What the quarter slot of the board says: "OT" in overtime, "FIRST TO 21" in a
## "First to X" game (first_to_points above 0), else the quarter.
static func period_text(quarter: int, quarters_per_game: int, overtime: bool,
		first_to_points: int) -> String:
	if overtime:
		return _t(&"HUD_OVERTIME")
	if first_to_points > 0:
		return _t(&"HUD_FIRST_TO_FMT").format({"points": first_to_points})
	return quarter_text(quarter, quarters_per_game)


## "3rd & 7", "1st & Goal" when the line to gain is at or past the goal line,
## "4th & Inches" under half a yard. Yards are from the offense's own goal line.
static func down_distance_text(down: int, spot_yd: float, line_to_gain_yd: float,
		field_length_yd: float) -> String:
	var distance: String
	var to_go := line_to_gain_yd - spot_yd
	if line_to_gain_yd >= field_length_yd:
		distance = _t(&"HUD_GOAL")
	elif to_go < 0.5:
		distance = _t(&"HUD_INCHES")
	else:
		distance = str(roundi(to_go))
	return _t(&"HUD_DOWN_AND_DISTANCE").format({
		"down": _t(StringName("HUD_DOWN_%d" % clampi(down, 1, 4))), "distance": distance})


## Ball spot from the offense's view: "OWN 23", "OPP 12" or "MIDFIELD".
static func spot_text(spot_yd: float, field_length_yd: float) -> String:
	var spot := clampf(spot_yd, 0.0, field_length_yd)
	var half := field_length_yd / 2.0
	if absf(spot - half) < 0.5:
		return _t(&"HUD_MIDFIELD")
	if spot < half:
		return _t(&"HUD_SPOT_OWN").format({"yards": maxi(1, roundi(spot))})
	return _t(&"HUD_SPOT_OPP").format({"yards": maxi(1, roundi(field_length_yd - spot))})


static func _t(key: StringName) -> String:
	return String(TranslationServer.translate(key))
