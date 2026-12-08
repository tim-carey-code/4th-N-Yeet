# One receiver button icon (issue #27, docs/gdd/05): a colored shape with the
# button label on it. Shape and color together, so colorblind players can tell
# slots apart.
class_name ReceiverIcon
extends Control

var shape: int = HudTuning.Shape.CIRCLE
var color := Color.WHITE
var text := ""
var font_size := 22
var outline_color := Color.BLACK
var text_color := Color.WHITE
var outline_px := 3


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Sets what the icon shows; redraws only when something changed.
func configure(p_shape: int, p_color: Color, p_text: String, size_px: float, p_font_size: int,
		p_outline: Color, p_text_color: Color) -> void:
	var new_size := Vector2(size_px, size_px)
	if p_shape == shape and p_color == color and p_text == text and new_size == size \
			and p_font_size == font_size and p_outline == outline_color and p_text_color == text_color:
		return
	text_color = p_text_color
	shape = p_shape
	color = p_color
	text = p_text
	font_size = p_font_size
	outline_color = p_outline
	outline_px = maxi(2, roundi(size_px / 16.0))
	size = new_size
	queue_redraw()


func _draw() -> void:
	var c := size / 2.0
	var r := minf(size.x, size.y) / 2.0 - outline_px
	if shape == HudTuning.Shape.CIRCLE:
		draw_circle(c, r, color)
		draw_arc(c, r, 0.0, TAU, 32, outline_color, outline_px, true)
	else:
		var pts := points(shape, c, r)
		draw_colored_polygon(pts, color)
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, outline_color, outline_px, true)
	var font := get_theme_default_font()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := c + Vector2(-w / 2.0, font_size * 0.35)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_px * 2, outline_color)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)


## Corner points for a shape around center with radius r (CIRCLE gives none).
static func points(p_shape: int, center: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match p_shape:
		HudTuning.Shape.SQUARE:
			var h := r * 0.85
			pts = PackedVector2Array([center + Vector2(-h, -h), center + Vector2(h, -h),
				center + Vector2(h, h), center + Vector2(-h, h)])
		HudTuning.Shape.TRIANGLE:
			for i in 3:
				pts.append(center + Vector2.from_angle(-PI / 2.0 + TAU * i / 3.0) * r * 1.1 + Vector2(0, r * 0.15))
		HudTuning.Shape.DIAMOND:
			for i in 4:
				pts.append(center + Vector2.from_angle(-PI / 2.0 + TAU * i / 4.0) * r)
		HudTuning.Shape.HEXAGON:
			for i in 6:
				pts.append(center + Vector2.from_angle(TAU * i / 6.0) * r)
	return pts
