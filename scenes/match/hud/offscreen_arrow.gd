# An arrow at the screen edge pointing at the human-controlled player while he is
# off screen (issue #524), so you always know where you are after the camera
# follows a pass or a wall throw. Hidden while he is in view.
# - The player comes from target_provider (Match hands it HumanControl's body), so
#   the arrow follows a control switch with no extra wiring.
# - Shape and colour: an outlined arrowhead, so it does not rely on colour alone.
class_name OffscreenArrow
extends Control

@export var tuning: HudTuning = preload("res://data/ui/hud_tuning.tres")

## The match camera the player is seen through.
var camera: Camera3D = null
## Returns the Node3D to point at, or null for nobody. Called every frame.
var target_provider: Callable = Callable()

var _arrow: Control
var _shown := false
var _angle := 0.0


func _ready() -> void:
	for problem in tuning.validate_offscreen_arrow():
		push_error("hud_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow = Control.new()
	_arrow.name = "Arrow"
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	_arrow.visible = false
	add_child(_arrow)


func _process(_delta: float) -> void:
	refresh()


## True while the arrow is up.
func is_arrow_shown() -> bool:
	return _arrow != null and _arrow.visible


## Where the arrow is, in screen pixels (its tip points along arrow_angle()).
func arrow_position() -> Vector2:
	return _arrow.position if _arrow != null else Vector2.ZERO


## The direction the arrow points, in radians (0 is right, clockwise on screen).
func arrow_angle() -> float:
	return _arrow.rotation if _arrow != null else 0.0


## Shows, places and aims the arrow for this frame.
func refresh() -> void:
	if _arrow == null:
		return
	var target := _target()
	if target == null or camera == null or not is_instance_valid(camera) or not camera.is_inside_tree() \
			or tuning.offscreen_arrow_size_px <= 0:
		_arrow.visible = false
		return
	var screen := get_viewport_rect().size
	var k := screen.y / HudTuning.REFERENCE_HEIGHT_PX
	var point := target.global_position + Vector3.UP * tuning.offscreen_arrow_target_height_m
	var placed := place(screen, Vector2(tuning.offscreen_arrow_margin_px) * k, camera.unproject_position(point),
			camera.is_position_behind(point))
	_arrow.visible = placed["show"]
	if not _arrow.visible:
		return
	_arrow.position = placed["pos"]
	_arrow.rotation = placed["angle"]
	_arrow.queue_redraw()


## Where the arrow goes for a target at screen position `p` on a screen this size,
## kept `margin` pixels (x for left and right, y for top and bottom) inside the edges. Returns {show, pos, angle}: show is false
## while the target is in view. A target behind the camera is mirrored through the
## screen centre, so the arrow points the way to turn.
static func place(screen: Vector2, margin: Vector2, p: Vector2, behind: bool) -> Dictionary:
	var safe_screen := screen.max(Vector2.ZERO)
	var center := safe_screen * 0.5
	var clamped_margin := margin.clamp(Vector2.ZERO, center)
	var inset := Rect2(clamped_margin, (safe_screen - clamped_margin * 2.0).max(Vector2.ZERO))
	var q := center - (p - center) if behind else p
	if not behind and inset.size.x > 0.0 and inset.size.y > 0.0 and inset.has_point(q):
		return {"show": false, "pos": Vector2.ZERO, "angle": 0.0}
	var d := q - center
	if d.length() < 0.001:
		d = Vector2.DOWN  # straight behind the camera: point down the screen
	var half := inset.size * 0.5
	var sx := half.x / absf(d.x) if absf(d.x) > 0.0001 else INF
	var sy := half.y / absf(d.y) if absf(d.y) > 0.0001 else INF
	return {"show": true, "pos": center + d * minf(sx, sy), "angle": d.angle()}


func _target() -> Node3D:
	if not target_provider.is_valid():
		return null
	var t: Variant = target_provider.call()
	if t == null or not is_instance_valid(t) or not (t is Node3D) or not (t as Node3D).is_inside_tree():
		return null
	return t as Node3D


# The arrow is drawn around its own origin, pointing right; the node is moved and rotated.
func _draw_arrow() -> void:
	var k := get_viewport_rect().size.y / HudTuning.REFERENCE_HEIGHT_PX
	var s := tuning.offscreen_arrow_size_px * k
	var head := PackedVector2Array([Vector2(0, 0), Vector2(-s, -s * 0.6), Vector2(-s * 0.7, 0),
			Vector2(-s, s * 0.6)])
	_arrow.draw_colored_polygon(head, tuning.offscreen_arrow_color)
	var outline := head.duplicate()
	outline.append(head[0])
	_arrow.draw_polyline(outline, tuning.offscreen_arrow_outline_color, maxf(2.0 * k, 1.0), true)
