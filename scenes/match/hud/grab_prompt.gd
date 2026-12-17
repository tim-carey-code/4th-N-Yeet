# The grab prompt (Haymaker): while a defender holds the ball carrier in a grab
# (Tackle.grab_started .. grab_ended), the human in it is told what he can do. Over a
# grabbed human carrier: "MASH TO BREAK FREE!" with the moves that count and a bar
# that fills with each press. Over a human grabber: "TACKLE AGAIN TO THROW HIM!" with
# a bar of the time left. Nothing shows for a grab between two CPU players.
# Every word goes through the hud translation table. Numbers: data/ui/grab_prompt_tuning.tres.
class_name GrabPrompt
extends Control

enum Kind { NONE, MASH, THROW }

@export var tuning: GrabPromptTuning = preload("res://data/ui/grab_prompt_tuning.tres")

## The match's Tackle. Null shows nothing.
var tackle: Tackle = null
## The match camera, to put the prompt over the carrier. Null centres it.
var camera: Camera3D = null
## The defense drivers: a human receiver stuck in a press jam gets the same mash prompt.
var press_drivers: Array = []

var _kind := Kind.NONE
var _anchor := Vector2.ZERO
var _fill := 0.0
var _age_s := 0.0
var _scale_k := 1.0


func _ready() -> void:
	for problem in tuning.validate():
		push_error("grab_prompt_tuning: %s" % problem)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	step(delta)


## Which prompt shows now (Kind).
func kind() -> Kind:
	return _kind


## The big line of the prompt showing now, "" with none.
func text() -> String:
	match _kind:
		Kind.MASH:
			return tr(&"HUD_GRAB_MASH")
		Kind.THROW:
			return tr(&"HUD_GRAB_THROW")
	return ""


## How full the bar is (0..1): the presses made toward breaking free, or the share of
## the grab window left to throw in.
func fill() -> float:
	return _fill


## Reads the grab from the Tackle and places the prompt. Public for tests.
func step(delta: float) -> void:
	var was := _kind
	_kind = Kind.NONE
	var grab := tackle.grab_bodies() if is_instance_valid(tackle) else []
	if grab.size() == 2:
		var carrier: Node3D = grab[0]
		var tackler: Node3D = grab[1]
		if _is_human(carrier):
			_kind = Kind.MASH
			_fill = tackle.grab_progress()
		elif _is_human(tackler):
			_kind = Kind.THROW
			var window := tackle.tuning.grab_window_s if tackle.tuning != null else 0.0
			_fill = clampf(tackle.grab_left_s() / window, 0.0, 1.0) if window > 0.0 else 0.0
		if _kind != Kind.NONE:
			_anchor = _screen_point(carrier)
	if _kind == Kind.NONE:
		for drv in press_drivers:
			var jam: Dictionary = drv.press.human_jam() if is_instance_valid(drv) and drv.press != null else {}
			if not jam.is_empty():
				_kind = Kind.MASH
				_fill = float(jam["progress"])
				_anchor = _screen_point(jam["receiver"])
				break
	_age_s = _age_s + delta if _kind == was else 0.0
	visible = _kind != Kind.NONE
	queue_redraw()


func _is_human(body: Node3D) -> bool:
	return is_instance_valid(body) and bool(body.get(&"human_controlled"))


func _screen_point(body: Node3D) -> Vector2:
	var view := get_viewport_rect().size
	_scale_k = view.y / 800.0 if view.y > 0.0 else 1.0
	var centre := Vector2(view.x * 0.5, view.y * 0.4)
	if camera == null or not is_instance_valid(body):
		return centre
	var point := body.global_position + Vector3.UP * tuning.anchor_height_m
	if camera.is_position_behind(point):
		return centre
	var p := camera.unproject_position(point)
	var margin := 40.0 * _scale_k
	return Vector2(clampf(p.x, margin, view.x - margin), clampf(p.y, margin * 2.0, view.y - margin))


func _draw() -> void:
	if _kind == Kind.NONE:
		return
	var font := get_theme_default_font()
	var k := _scale_k
	var pulse := 1.0 + tuning.pulse_scale * absf(sin(_age_s * TAU * tuning.pulse_hz * 0.5))
	var size_px := maxi(9, roundi(tuning.font_px * k * pulse))
	var line := text()
	var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	var y := _anchor.y
	var pos := Vector2(_anchor.x - w * 0.5, y)
	var outline := maxi(0, roundi(tuning.outline_px * k))
	if outline > 0:
		draw_string_outline(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, outline,
				tuning.outline_color)
	draw_string(font, pos, line, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, tuning.text_color)
	if _kind == Kind.MASH:
		var hint := tr(&"HUD_GRAB_MASH_HINT")
		var hint_px := maxi(9, roundi(tuning.hint_font_px * k))
		var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_px).x
		y += hint_px * 1.3
		var hpos := Vector2(_anchor.x - hw * 0.5, y)
		if outline > 0:
			draw_string_outline(font, hpos, hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_px,
					maxi(1, outline / 2), tuning.outline_color)
		draw_string(font, hpos, hint, HORIZONTAL_ALIGNMENT_LEFT, -1, hint_px, tuning.hint_color)
	var bar := Vector2(tuning.bar_width_px, tuning.bar_height_px) * k
	var top := Vector2(_anchor.x - bar.x * 0.5, y + tuning.bar_gap_px * k)
	draw_rect(Rect2(top, bar), tuning.bar_back_color)
	draw_rect(Rect2(top, Vector2(bar.x * _fill, bar.y)), tuning.bar_fill_color)
