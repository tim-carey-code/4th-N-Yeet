# Riveted steel plate for the Molten Steel UI look (issue #794, art bible section 6).
# One style box draws every plate, button, molten focus bar and focus outline:
# a chamfered, forward-slanted shape filled with a vertical gradient, a dark
# edge, a light top bevel, optional rivets, an optional team stripe under the
# plate and an optional glow around it. Values come from the theme resource
# (assets/ui/theme/molten_steel_theme.tres), built from data/ui/molten_steel_tokens.tres.
@tool
class_name SteelPlateStyle
extends StyleBox

## Fill from top (offset 0) to bottom (offset 1). Null draws no fill.
@export var fill: Gradient
## Dark rim around the plate. Width 0 draws none.
@export var edge_color: Color = Color(0.05, 0.05, 0.06, 1.0)
@export var edge_px: float = 2.0
## Light line along the top edge (the bevel). Width 0 draws none.
@export var bevel_color: Color = Color(1.0, 1.0, 1.0, 0.22)
@export var bevel_px: float = 2.0
## Corner cut, in pixels. Cuts the top-left and bottom-right corners, or all four.
@export var chamfer_px: float = 10.0
@export var chamfer_all_corners: bool = false
## Forward slant: how far the top edge leans right of the bottom edge, per
## pixel of height (tan of the slant angle; 8 degrees is about 0.14).
@export var slant: float = 0.0
## Rivet heads at the two top corners.
@export var rivets: bool = false
@export var rivet_color: Color = Color(0.65, 0.68, 0.7, 1.0)
@export var rivet_px: float = 3.0
## Team colour stripe that peeks out under the plate. Height 0 draws none.
@export var stripe_color: Color = Color(0, 0, 0, 0)
@export var stripe_px: float = 0.0
## Hard shadow under the plate. Alpha 0 draws none.
@export var shadow_color: Color = Color(0, 0, 0, 0)
@export var shadow_offset: Vector2 = Vector2(0, 4)
## Soft glow around the plate (the molten heat). Size 0 draws none.
@export var glow_color: Color = Color(1.0, 0.42, 0.07, 0.0)
@export var glow_px: float = 0.0
## Rings used to fake the glow falloff; more is smoother and costs more draws.
@export_range(1, 8) var glow_steps: int = 4


## Lets screens that scale their corners with the window keep working: the
## chamfer follows the size they ask for.
func set_corner_radius_all(radius: int) -> void:
	chamfer_px = float(radius)
	emit_changed()


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	var rs := RenderingServer
	var inset_x := absf(slant) * rect.size.y * 0.5
	var body := Rect2(rect.position + Vector2(inset_x, 0.0), rect.size - Vector2(inset_x * 2.0, 0.0))
	if body.size.x <= 1.0 or body.size.y <= 1.0:
		return
	var center_y := body.get_center().y
	if glow_px > 0.0 and glow_color.a > 0.0:
		for i in glow_steps:
			var grow := glow_px * float(glow_steps - i) / float(glow_steps)
			var c := glow_color
			c.a = glow_color.a * (float(i + 1) / float(glow_steps)) * 0.5
			rs.canvas_item_add_polygon(to_canvas_item, _outline(body.grow(grow), center_y), PackedColorArray([c]))
	if shadow_color.a > 0.0:
		var shadow := body
		shadow.position += shadow_offset
		rs.canvas_item_add_polygon(to_canvas_item, _outline(shadow, center_y), PackedColorArray([shadow_color]))
	if stripe_px > 0.0 and stripe_color.a > 0.0:
		var stripe := body
		stripe.position.y += stripe_px
		rs.canvas_item_add_polygon(to_canvas_item, _outline(stripe, center_y), PackedColorArray([stripe_color]))
	var inner := body
	if edge_px > 0.0 and edge_color.a > 0.0:
		rs.canvas_item_add_polygon(to_canvas_item, _outline(body, center_y), PackedColorArray([edge_color]))
		inner = body.grow(-edge_px)
	if fill != null and inner.size.x > 0.0 and inner.size.y > 0.0:
		_draw_gradient(to_canvas_item, _outline(inner, center_y), inner)
	if bevel_px > 0.0 and bevel_color.a > 0.0 and inner.size.y > bevel_px * 2.0:
		var top := _outline(inner, center_y)
		var line := PackedVector2Array()
		var y := inner.position.y + bevel_px * 0.5
		for p: Vector2 in top:
			if p.y <= inner.position.y + 0.01:
				line.append(Vector2(p.x, y))
		if line.size() == 2:
			rs.canvas_item_add_line(to_canvas_item, line[0], line[1], bevel_color, bevel_px, true)
	if rivets and rivet_px > 0.0:
		var off := maxf(chamfer_px, rivet_px * 2.0) * 0.5 + rivet_px * 1.6
		for corner: Vector2 in [Vector2(inner.position.x + off, inner.position.y + off),
				Vector2(inner.end.x - off, inner.position.y + off)]:
			var at := _skew(corner, center_y)
			rs.canvas_item_add_circle(to_canvas_item, at + Vector2(0, 1), rivet_px, Color(0, 0, 0, 0.55), true)
			rs.canvas_item_add_circle(to_canvas_item, at, rivet_px, rivet_color, true)
			rs.canvas_item_add_circle(to_canvas_item, at - Vector2(rivet_px, rivet_px) * 0.3,
					rivet_px * 0.4, Color(1, 1, 1, 0.75), true)


## Draws the fill as horizontal bands, one per gradient segment, so each band
## is a straight blend and the vertex colours stay exact.
func _draw_gradient(ci: RID, poly: PackedVector2Array, area: Rect2) -> void:
	var offsets := fill.offsets
	if offsets.size() == 1:
		RenderingServer.canvas_item_add_polygon(ci, poly, PackedColorArray([fill.colors[0]]))
		return
	for i in offsets.size() - 1:
		var y0 := area.position.y + area.size.y * offsets[i]
		var y1 := area.position.y + area.size.y * offsets[i + 1]
		if y1 - y0 < 0.01:
			continue
		var band := PackedVector2Array([Vector2(area.position.x - 4096.0, y0), Vector2(area.end.x + 4096.0, y0),
				Vector2(area.end.x + 4096.0, y1), Vector2(area.position.x - 4096.0, y1)])
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(poly, band):
			var colors := PackedColorArray()
			for p: Vector2 in piece:
				colors.append(fill.sample(clampf((p.y - area.position.y) / area.size.y, 0.0, 1.0)))
			RenderingServer.canvas_item_add_polygon(ci, piece, colors)


## The plate outline for `r`: chamfered corners, then the forward slant.
func _outline(r: Rect2, center_y: float) -> PackedVector2Array:
	var c := minf(chamfer_px, minf(r.size.x, r.size.y) * 0.45)
	var pts := PackedVector2Array()
	if c <= 0.0:
		pts = PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	else:
		var x0 := r.position.x
		var y0 := r.position.y
		var x1 := r.end.x
		var y1 := r.end.y
		pts.append(Vector2(x0, y0 + c))
		pts.append(Vector2(x0 + c, y0))
		if chamfer_all_corners:
			pts.append(Vector2(x1 - c, y0))
			pts.append(Vector2(x1, y0 + c))
		else:
			pts.append(Vector2(x1, y0))
		pts.append(Vector2(x1, y1 - c))
		pts.append(Vector2(x1 - c, y1))
		if chamfer_all_corners:
			pts.append(Vector2(x0 + c, y1))
			pts.append(Vector2(x0, y1 - c))
		else:
			pts.append(Vector2(x0, y1))
	for i in pts.size():
		pts[i] = _skew(pts[i], center_y)
	return pts


func _skew(p: Vector2, center_y: float) -> Vector2:
	return Vector2(p.x + slant * (center_y - p.y), p.y)
