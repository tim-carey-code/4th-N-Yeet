extends Node
## Molten Steel UI motion and sound, project-wide (autoload "UiFx", issue #794,
## art bible section 6).
##
## Every focus move in the game window plays the focus clank and throws
## sparks off the newly focused item; every button press squashes the button
## and springs it back. Nothing has to be wired per screen. Screens call
## UiFx.slam_in(panel) when they open so their plates slam in and shake.
## Values live in data/ui/ui_fx_tuning.tres. The focus sound goes through
## UiSfx, which drops a cue played twice in the same instant, so screens that
## still bind their own focus sound do not double it.

const TUNING_PATH := "res://data/ui/ui_fx_tuning.tres"
## Draw sparks above every HUD and menu layer.
const SPARK_LAYER := 120
const PUNCH_META := &"_ui_fx_punch"

var tuning: UiFxTuning
var _layer: CanvasLayer
var _emitters: Array[CPUParticles2D] = []
var _next_emitter := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if tuning == null:
		tuning = load(TUNING_PATH) as UiFxTuning
	if tuning == null:
		push_error("UiFx: could not load %s" % TUNING_PATH)
		tuning = UiFxTuning.new()
	_layer = CanvasLayer.new()
	_layer.name = &"Sparks"
	_layer.layer = SPARK_LAYER
	add_child(_layer)
	for i in tuning.spark_pool:
		_emitters.append(_make_emitter())
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	get_tree().node_added.connect(_on_node_added)


## Sparks off the top edge of `control`, in screen space. Returns the emitter
## used, or null when sparks are off or the control is not on screen.
func spark_at(control: Control) -> CPUParticles2D:
	if not tuning.sparks or _emitters.is_empty() or not control.is_visible_in_tree():
		return null
	var xform := control.get_global_transform_with_canvas()
	var top_left := xform * Vector2.ZERO
	var top_right := xform * Vector2(control.size.x, 0.0)
	var emitter := _emitters[_next_emitter]
	_next_emitter = (_next_emitter + 1) % _emitters.size()
	emitter.position = (top_left + top_right) * 0.5
	emitter.emission_rect_extents = Vector2(maxf(absf(top_right.x - top_left.x) * 0.5, 1.0), 2.0)
	emitter.restart()
	emitter.emitting = true
	return emitter


## Slams `control` in: it starts big and see-through, lands at full size, then
## shakes a little (no shake when the player turned Screen shake off). Uses
## scale and rotation only, so containers keep their layout.
func slam_in(control: Control) -> Tween:
	control.pivot_offset = control.size * 0.5
	control.scale = Vector2.ONE * tuning.slam_from_scale
	control.modulate.a = 0.0
	var tw := control.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.set_parallel(true)
	tw.tween_property(control, ^"scale", Vector2.ONE, tuning.slam_sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(control, ^"modulate:a", 1.0, tuning.slam_sec * 0.6)
	tw.set_parallel(false)
	if _shake_allowed() and tuning.slam_shake_deg > 0.0 and tuning.slam_shake_sec > 0.0:
		var step := tuning.slam_shake_sec / 4.0
		tw.tween_property(control, ^"rotation_degrees", tuning.slam_shake_deg, step)
		tw.tween_property(control, ^"rotation_degrees", -tuning.slam_shake_deg * 0.6, step)
		tw.tween_property(control, ^"rotation_degrees", tuning.slam_shake_deg * 0.3, step)
		tw.tween_property(control, ^"rotation_degrees", 0.0, step)
	return tw


## Squashes a pressed button and springs it back.
func punch(button: Control) -> void:
	if not button.is_inside_tree() or tuning.press_sec <= 0.0:
		return
	if button.has_meta(PUNCH_META):
		var old := button.get_meta(PUNCH_META) as Tween
		if old != null and old.is_valid():
			old.kill()
	button.pivot_offset = button.size * 0.5
	button.scale = Vector2.ONE * tuning.press_scale
	var tw := button.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(button, ^"scale", Vector2.ONE, tuning.press_sec).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	button.set_meta(PUNCH_META, tw)


func _on_focus_changed(control: Control) -> void:
	if control == null or not control.is_visible_in_tree():
		return
	if tuning.focus_sound:
		UiSfx.play(tuning.focus_cue)
	# Wait a frame: a screen that grabs focus while it builds has not laid out
	# its containers yet, so the control is not where it will be drawn.
	await get_tree().process_frame
	if is_instance_valid(control) and control.has_focus():
		spark_at(control)


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button != null and not button.pressed.is_connected(punch):
		button.pressed.connect(punch.bind(button))


func _make_emitter() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = tuning.spark_count
	p.lifetime = tuning.spark_lifetime_sec
	# Local: with world coordinates the first burst after a move would spawn
	# at the emitter's old spot, since its transform updates a frame late.
	p.local_coords = true
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.direction = Vector2.UP
	p.spread = 70.0
	p.initial_velocity_min = tuning.spark_speed_min
	p.initial_velocity_max = tuning.spark_speed_max
	p.gravity = Vector2(0.0, tuning.spark_gravity)
	p.scale_amount_min = tuning.spark_size_px * 0.6
	p.scale_amount_max = tuning.spark_size_px * 1.3
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	ramp.colors = PackedColorArray([tuning.spark_hot_color, tuning.spark_mid_color, tuning.spark_cold_color])
	p.color_ramp = ramp
	_layer.add_child(p)
	return p


func _shake_allowed() -> bool:
	var settings := get_node_or_null(^"/root/GameSettings")
	if settings == null or not settings.has_method(&"get_value"):
		return true
	var on: Variant = settings.call(&"get_value", &"gameplay", &"screen_shake")
	return on != false
