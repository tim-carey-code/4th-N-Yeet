# One receiver button icon (issue #27, docs/gdd/05): a shape with the button label
# on it. Shape and color together, so colorblind players can tell slots apart.
# Molten Steel look (#796, art bible section 6): a steel plate in the slot's shape
# with a thick rim and the button letter in the slot's colour.
class_name ReceiverIcon
extends Control

## Steel plate colours (art bible section 6: #4A5057 to #2B2F33 to #1E2124).
const STEEL_LIGHT := Color(0.29, 0.314, 0.341)
const STEEL_MID := Color(0.169, 0.184, 0.2)
const STEEL_DARK := Color(0.118, 0.129, 0.141)

var shape: int = HudTuning.Shape.CIRCLE
var color := Color.WHITE
var text := ""
var font_size := 22
var outline_color := Color.BLACK
var text_color := Color.WHITE
var outline_px := 3
## PassWindow flags (#479) and the tuning that colors them. 0: no cue.
var window := 0
var cues: HudTuning = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Sets the pass window cues (#479): PassWindow flags, and the tuning for their
## colors. Redraws only when the flags change.
func set_window(flags: int, p_cues: HudTuning) -> void:
	cues = p_cues
	if flags == window:
		return
	window = flags
	queue_redraw()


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
	var rim := color
	if window & PassWindow.OUT_OF_RANGE:
		# Out of range: grey, and thinner outline cues below stay faint.
		var grey := rim.get_luminance()
		rim = Color(grey, grey, grey, rim.a)
	if cues != null and window & PassWindow.COVERED:
		rim = rim.lerp(cues.covered_color, 0.55)
	if cues != null and window & PassWindow.OPEN:
		# A bright halo outside the icon: open is a bigger, glowing icon.
		draw_arc(c, r + outline_px * 1.8, 0.0, TAU, 40, cues.open_color, outline_px * 1.6, true)
	var rim_px := outline_px * 1.4
	if shape == HudTuning.Shape.CIRCLE:
		draw_circle(c, r, outline_color)
		draw_circle(c, r - outline_px * 0.5, STEEL_DARK)
		draw_circle(c - Vector2(0, r * 0.12), r * 0.78, STEEL_LIGHT)
		draw_circle(c, r * 0.78, STEEL_MID)
		draw_arc(c, r - rim_px * 0.5 - outline_px * 0.5, 0.0, TAU, 32, rim, rim_px, true)
	else:
		var pts := points(shape, c, r)
		draw_colored_polygon(pts, STEEL_DARK)
		# A lighter top bevel: the same shape, smaller and nudged up, then the plate.
		draw_colored_polygon(_scaled(pts, c - Vector2(0, r * 0.1), 0.72), STEEL_LIGHT)
		draw_colored_polygon(_scaled(pts, c, 0.72), STEEL_MID)
		var inner := _scaled(pts, c, 1.0 - (rim_px * 0.5 + outline_px * 0.5) / r)
		inner.append(inner[0])
		draw_polyline(inner, rim, rim_px, true)
		var ring := pts.duplicate()
		ring.append(pts[0])
		draw_polyline(ring, outline_color, outline_px, true)
	if cues != null:
		_draw_cues(c, r)
	var font := get_theme_default_font()
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var at := c + Vector2(-w / 2.0, font_size * 0.35)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_px * 2, outline_color)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, rim.lightened(0.25))


static func _scaled(pts: PackedVector2Array, center: Vector2, k: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(center + (p - center) * k)
	return out


## The shape cues: each one says its state without color, so none is color-only.
## Out of range: a dashed ring. Wall window: a brick bar under the icon. Covered:
## a "!" badge in the top corner.
func _draw_cues(c: Vector2, r: float) -> void:
	if window & PassWindow.OUT_OF_RANGE:
		var dashes := 10
		for i in dashes:
			var a0 := TAU * float(i) / dashes
			draw_arc(c, r + outline_px, a0, a0 + TAU / dashes * 0.5, 4, outline_color, outline_px * 0.8, true)
	if window & PassWindow.WALL:
		var half := r * 0.8
		var y := size.y - outline_px * 1.5
		draw_rect(Rect2(c.x - half, y - outline_px * 1.4, half * 2.0, outline_px * 2.2), outline_color)
		draw_rect(Rect2(c.x - half + 1.0, y - outline_px * 1.4 + 1.0, half * 2.0 - 2.0, outline_px * 2.2 - 2.0), cues.wall_color)
		# Brick joints.
		for i in 3:
			var x := c.x - half + half * 2.0 * (i + 1) / 4.0
			draw_line(Vector2(x, y - outline_px * 1.4), Vector2(x, y + outline_px * 0.8), outline_color, 1.0)
	if window & PassWindow.COVERED:
		var badge := Vector2(size.x - r * 0.35, r * 0.4)
		var br := maxf(r * 0.38, 6.0)
		var tri := PackedVector2Array([badge + Vector2(0, -br), badge + Vector2(br, br * 0.8), badge + Vector2(-br, br * 0.8)])
		draw_colored_polygon(tri, cues.covered_color)
		var ring := tri.duplicate()
		ring.append(tri[0])
		draw_polyline(ring, outline_color, maxf(1.0, outline_px * 0.6), true)
		var font := get_theme_default_font()
		var bf := maxi(9, roundi(br * 1.1))
		draw_string(font, badge + Vector2(-bf * 0.18, bf * 0.4), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, bf, outline_color)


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
