## Resolution-independent player art. The same control can show prospects or roster players.
class_name PlayerPortrait
extends Control

const CANVAS := Vector2(200.0, 224.0)
const BACKDROP := Color("#12252b")
const OUTLINE := Color("#111a25")
const JERSEY := Color("#207d79")
const TRIM := Color("#ffc476")
const INK := Color("#f9f0dc")

var height_in := 72
var weight_lb := 200
var skin_tone := PlayerData.DEFAULT_SKIN_TONE
var hair_style: int = PlayerData.HairStyle.BUZZ
var hair_color := 0
var wears_helmet := false  # no helmets (Haymaker, #793): the portrait ignores the flag
var jersey := 0


func set_player(height: int, weight: int, tone: int, style: int, color: int,
		helmet: bool, number: int) -> void:
	height_in = height
	weight_lb = weight
	skin_tone = clampi(tone, 0, PlayerData.SKIN_TONES.size() - 1)
	hair_style = clampi(style, 0, PlayerData.HairStyle.size() - 1)
	hair_color = clampi(color, 0, PlayerData.HAIR_COLORS.size() - 1)
	wears_helmet = false
	jersey = clampi(number, PlayerData.JERSEY_MIN, PlayerData.JERSEY_MAX)
	queue_redraw()


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var zoom := minf(size.x / CANVAS.x, size.y / CANVAS.y)
	var origin := Vector2((size.x - CANVAS.x * zoom) * 0.5, (size.y - CANVAS.y * zoom) * 0.5)
	draw_set_transform(origin, 0.0, Vector2.ONE * zoom)
	draw_rect(Rect2(Vector2.ZERO, CANVAS), BACKDROP)
	_shape([Vector2(0, 139), Vector2(200, 43), CANVAS, Vector2(0, 224)], Color("#17343a"))
	for y in [40, 80, 120, 160, 200]:
		draw_line(Vector2(8, y), Vector2(192, y), Color("#284749"), 0.6)
		draw_line(Vector2(8, y), Vector2(18, y), Color("#66847a"), 1.4)
	draw_line(Vector2(8, 8), Vector2(31, 8), TRIM, 2)
	draw_line(Vector2(8, 8), Vector2(8, 25), TRIM, 2)
	draw_line(Vector2(169, 216), Vector2(192, 216), TRIM, 2)
	draw_line(Vector2(192, 199), Vector2(192, 216), TRIM, 2)

	var stature := clampf(inverse_lerp(PlayerData.HEIGHT_MIN_IN, PlayerData.HEIGHT_MAX_IN, height_in), 0.0, 1.0)
	var mass := clampf(inverse_lerp(PlayerData.WEIGHT_MIN_LB, PlayerData.WEIGHT_MAX_LB, weight_lb), 0.0, 1.0)
	var build := clampf(mass + (0.5 - stature) * 0.34, 0.0, 1.0)
	var head_top := lerpf(76.0, 42.0, stature)
	var shoulders := lerpf(41.0, 73.0, build)
	var skin := PlayerData.SKIN_TONES[skin_tone]
	var hair := PlayerData.HAIR_COLORS[hair_color]

	draw_set_transform(origin + Vector2(100, 0) * zoom, 0.0, Vector2.ONE * zoom)
	_draw_uniform(head_top + 72.0, shoulders, skin)
	draw_set_transform(origin + Vector2(100, head_top) * zoom, 0.0, Vector2.ONE * zoom)
	if not wears_helmet:
		_draw_hair_behind(hair)
	_draw_face(lerpf(0.0, 4.0, build), skin, hair)
	if wears_helmet:
		_draw_helmet()
	else:
		_draw_hair_front(hair)


func _draw_uniform(neck: float, shoulders: float, skin: Color) -> void:
	var pad := neck + 22.0
	_shape([Vector2(-shoulders - 7, pad + 7), Vector2(shoulders + 7, pad + 7),
		Vector2(shoulders + 15, 217), Vector2(-shoulders - 15, 217)], OUTLINE)
	_shape([Vector2(-shoulders - 5, pad + 20), Vector2(shoulders + 5, pad + 20),
		Vector2(shoulders + 11, 216), Vector2(-shoulders - 11, 216)], skin.darkened(0.19))
	_shape([Vector2(-shoulders, pad), Vector2(-18, neck - 2), Vector2(18, neck - 2),
		Vector2(shoulders, pad), Vector2(shoulders + 7, pad + 28), Vector2(shoulders - 9, pad + 33),
		Vector2(shoulders - 9, 219), Vector2(-shoulders + 9, 219),
		Vector2(-shoulders + 9, pad + 33), Vector2(-shoulders - 7, pad + 28)], JERSEY)
	_shape([Vector2(3, neck), Vector2(shoulders, pad), Vector2(shoulders + 7, pad + 28),
		Vector2(shoulders - 9, pad + 33), Vector2(shoulders - 9, 219), Vector2(1, 219)], JERSEY.darkened(0.24))
	for side in [-1, 1]:
		var outer := Vector2(side * (shoulders + 1), pad + 12)
		var inner := Vector2(side * (shoulders - 17), pad + 3)
		draw_line(outer, inner, TRIM, 3, true)
		draw_line(outer + Vector2(0, 5), inner + Vector2(0, 5), INK, 1.5, true)
	_shape([Vector2(-19, neck - 4), Vector2(19, neck - 4), Vector2(15, neck + 8),
		Vector2(0, neck + 16), Vector2(-15, neck + 8)], OUTLINE)
	_shape([Vector2(-13, neck - 14), Vector2(13, neck - 14), Vector2(13, neck + 4),
		Vector2(0, neck + 10), Vector2(-13, neck + 4)], skin.darkened(0.20))
	var number_y := lerpf(neck, 219.0, 0.83)
	draw_string(ThemeDB.fallback_font, Vector2(-46, number_y + 1), str(jersey),
		HORIZONTAL_ALIGNMENT_CENTER, 92, 28, OUTLINE)
	draw_string(ThemeDB.fallback_font, Vector2(-46, number_y), str(jersey),
		HORIZONTAL_ALIGNMENT_CENTER, 92, 28, INK)


func _draw_face(w: float, skin: Color, hair: Color) -> void:
	var shadow := skin.darkened(0.22)
	for side in [-1, 1]:
		draw_circle(Vector2(side * (24.0 + w), 36), 7, OUTLINE, true, -1, true)
		draw_circle(Vector2(side * (24.0 + w), 36), 5.5, shadow, true, -1, true)
	_shape([Vector2(-24 - w, 16), Vector2(-17, 5), Vector2(17, 5), Vector2(24 + w, 16),
		Vector2(24 + w, 46), Vector2(17 + w, 61), Vector2(7, 69), Vector2(-7, 69),
		Vector2(-17 - w, 61), Vector2(-24 - w, 46)], skin)
	_shape([Vector2(10, 10), Vector2(24 + w, 16), Vector2(24 + w, 46), Vector2(17 + w, 61),
		Vector2(7, 69), Vector2(-3, 69), Vector2(13, 54), Vector2(16, 38)], shadow)
	draw_line(Vector2(-17, 29), Vector2(-6, 30), hair.darkened(0.22), 2, true)
	draw_line(Vector2(6, 30), Vector2(17, 29), hair.darkened(0.22), 2, true)
	draw_circle(Vector2(-11, 35), 2.3, OUTLINE, true, -1, true)
	draw_circle(Vector2(11, 35), 2.3, OUTLINE, true, -1, true)
	draw_polyline(PackedVector2Array([Vector2(1, 35), Vector2(-2, 45), Vector2(4, 45)]), shadow, 1.7, true)
	draw_line(Vector2(-6, 55), Vector2(6, 54), skin.darkened(0.5), 1.6, true)


func _draw_hair_behind(hair: Color) -> void:
	if hair_style == PlayerData.HairStyle.AFRO:
		for i in 10:
			var angle := PI + i * PI / 9.0
			draw_circle(Vector2(cos(angle) * 26, 16 + sin(angle) * 23), 11, hair, true, -1, true)
	elif hair_style == PlayerData.HairStyle.DREADS:
		for side in [-1, 1]:
			for i in 4:
				var root := Vector2(side * (15 + i * 3), 6 + i * 2)
				var tip := Vector2(side * (25 + i * 2), 67 - i * 3)
				draw_line(root, tip, hair.darkened(i * 0.08), 7, true)
				draw_circle(tip, 3.5, hair.darkened(i * 0.08), true, -1, true)


func _draw_hair_front(hair: Color) -> void:
	if hair_style == PlayerData.HairStyle.BALD:
		return
	if hair_style == PlayerData.HairStyle.MOHAWK:
		_shape([Vector2(-11, 16), Vector2(-7, -13), Vector2(14, -23),
			Vector2(10, -11), Vector2(16, -9), Vector2(10, 14)], hair)
		return
	if hair_style == PlayerData.HairStyle.FLAT_TOP:
		_shape([Vector2(-24, 24), Vector2(-23, -6), Vector2(20, -10), Vector2(25, 22),
			Vector2(17, 15), Vector2(-17, 15)], hair)
		return
	if hair_style == PlayerData.HairStyle.SPIKY:
		_shape([Vector2(-24, 26), Vector2(-28, 0), Vector2(-18, 6), Vector2(-18, -10),
			Vector2(-7, 0), Vector2(-1, -15), Vector2(5, -3), Vector2(16, -11),
			Vector2(15, 0), Vector2(26, -6), Vector2(23, 24), Vector2(15, 16), Vector2(-16, 17)], hair)
		return
	_shape([Vector2(-25, 26), Vector2(-23, 10), Vector2(-16, 1), Vector2(17, 1), Vector2(24, 9),
		Vector2(25, 26), Vector2(17, 16), Vector2(-17, 16)], hair)
	if hair_style == PlayerData.HairStyle.CURLY or hair_style == PlayerData.HairStyle.AFRO:
		for i in 7:
			var curl := Vector2(-19 + i * 6, 5 + absf(i - 3) * 1.8)
			draw_circle(curl, 5.5, hair.lightened(0.10), true, -1, true)
	elif hair_style == PlayerData.HairStyle.DREADS:
		for i in 5:
			draw_line(Vector2(-20 + i * 8, 10), Vector2(-14 + i * 8, 3), hair.lightened(0.15), 2, true)


func _draw_helmet() -> void:
	_shape([Vector2(-29, 47), Vector2(-31, 13), Vector2(-25, 1), Vector2(-12, -9),
		Vector2(13, -9), Vector2(26, 0), Vector2(31, 13), Vector2(29, 47),
		Vector2(21, 46), Vector2(21, 29), Vector2(-21, 29), Vector2(-21, 46)], OUTLINE)
	_shape([Vector2(-27, 43), Vector2(-28, 14), Vector2(-22, 2), Vector2(-11, -6),
		Vector2(12, -6), Vector2(23, 2), Vector2(28, 14), Vector2(26, 43),
		Vector2(23, 42), Vector2(23, 26), Vector2(-23, 26), Vector2(-23, 42)], JERSEY)
	_shape([Vector2(-4, -6), Vector2(4, -6), Vector2(7, 26), Vector2(-7, 26)], TRIM)
	draw_line(Vector2(-24, 24), Vector2(24, 24), INK, 2, true)
	draw_polyline(PackedVector2Array([Vector2(-26, 42), Vector2(-22, 60), Vector2(-15, 64),
		Vector2(15, 64), Vector2(22, 60), Vector2(26, 42)]), OUTLINE, 5, true)
	draw_line(Vector2(-23, 50), Vector2(23, 50), INK.darkened(0.28), 2, true)
	draw_line(Vector2(-17, 61), Vector2(17, 61), INK.darkened(0.28), 2, true)


func _shape(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
