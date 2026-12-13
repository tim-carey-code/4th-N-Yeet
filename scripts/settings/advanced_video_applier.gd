# Applies the 53 "video_advanced" testing options onto Engine, DisplayServer,
# Viewport, RenderingServer, WorldEnvironment, DirectionalLight3D, MatchCamera,
# and the live FPS/Hz overlay (#692). Headless-safe for CI and unit tests.
class_name AdvancedVideoApplier
extends RefCounted

const SECTION := &"video_advanced"
const OVERLAY_NAME := &"AdvancedFpsOverlay"

const SETTING_DEFS: Array[Dictionary] = [
	# Display, Frame Rate, Hz & FOV (9)
	{"key": &"fps_overlay", "category": "Display, FPS, Hz & FOV", "label": "FPS / Hz Overlay"},
	{"key": &"max_fps", "category": "Display, FPS, Hz & FOV", "label": "Max FPS Cap (0 = Uncapped)"},
	{"key": &"vsync_mode", "category": "Display, FPS, Hz & FOV", "label": "V-Sync Mode"},
	{"key": &"render_scale", "category": "Display, FPS, Hz & FOV", "label": "3D Render Scale"},
	{"key": &"upscaling_mode", "category": "Display, FPS, Hz & FOV", "label": "Upscaling Mode"},
	{"key": &"fsr_sharpness", "category": "Display, FPS, Hz & FOV", "label": "FSR Sharpness"},
	{"key": &"camera_fov", "category": "Display, FPS, Hz & FOV", "label": "Camera FOV (deg)"},
	{"key": &"physics_interp", "category": "Display, FPS, Hz & FOV", "label": "Physics Interpolation"},
	{"key": &"debug_draw", "category": "Display, FPS, Hz & FOV", "label": "Viewport Debug Draw"},
	# Anti-Aliasing & Filtering (6)
	{"key": &"msaa_3d", "category": "Anti-Aliasing & Filtering", "label": "MSAA 3D"},
	{"key": &"screen_space_aa", "category": "Anti-Aliasing & Filtering", "label": "Screen-Space AA (FXAA)"},
	{"key": &"taa", "category": "Anti-Aliasing & Filtering", "label": "Temporal AA (TAA)"},
	{"key": &"debanding", "category": "Anti-Aliasing & Filtering", "label": "Color Debanding"},
	{"key": &"anisotropic_filtering", "category": "Anti-Aliasing & Filtering", "label": "Anisotropic Filtering"},
	{"key": &"mesh_lod_bias", "category": "Anti-Aliasing & Filtering", "label": "Mesh LOD Bias"},
	# Lighting & Shadows (12)
	{"key": &"lighting_preset", "category": "Lighting & Shadows", "label": "Lighting Preset"},
	{"key": &"sun_energy", "category": "Lighting & Shadows", "label": "Sun Light Energy"},
	{"key": &"sun_elevation_deg", "category": "Lighting & Shadows", "label": "Sun Elevation (deg)"},
	{"key": &"sun_azimuth_deg", "category": "Lighting & Shadows", "label": "Sun Azimuth (deg)"},
	{"key": &"ambient_source", "category": "Lighting & Shadows", "label": "Ambient Light Source"},
	{"key": &"ambient_energy", "category": "Lighting & Shadows", "label": "Ambient Light Energy"},
	{"key": &"sky_contribution", "category": "Lighting & Shadows", "label": "Sky Light Contribution"},
	{"key": &"shadows_enabled", "category": "Lighting & Shadows", "label": "Directional Shadows"},
	{"key": &"shadow_quality", "category": "Lighting & Shadows", "label": "Shadow Softness Quality"},
	{"key": &"dir_shadow_size", "category": "Lighting & Shadows", "label": "Directional Shadow Atlas"},
	{"key": &"pos_shadow_size", "category": "Lighting & Shadows", "label": "Positional Shadow Atlas"},
	{"key": &"shadow_max_distance", "category": "Lighting & Shadows", "label": "Shadow Max Distance (m)"},
	# Ambient Occlusion & Global Illumination (10)
	{"key": &"ssao_enabled", "category": "AO & Global Illumination", "label": "SSAO Enabled"},
	{"key": &"ssao_quality", "category": "AO & Global Illumination", "label": "SSAO Quality"},
	{"key": &"ssao_radius", "category": "AO & Global Illumination", "label": "SSAO Radius"},
	{"key": &"ssao_intensity", "category": "AO & Global Illumination", "label": "SSAO Intensity"},
	{"key": &"ssao_power", "category": "AO & Global Illumination", "label": "SSAO Power"},
	{"key": &"ssil_enabled", "category": "AO & Global Illumination", "label": "SSIL (Indirect Lighting)"},
	{"key": &"ssil_intensity", "category": "AO & Global Illumination", "label": "SSIL Intensity"},
	{"key": &"sdfgi_enabled", "category": "AO & Global Illumination", "label": "SDFGI Global Illumination"},
	{"key": &"sdfgi_cascades", "category": "AO & Global Illumination", "label": "SDFGI Cascades"},
	{"key": &"sdfgi_energy", "category": "AO & Global Illumination", "label": "SDFGI Energy"},
	# Reflections & Post-Processing (16)
	{"key": &"ssr_enabled", "category": "Reflections & Post-Processing", "label": "Screen-Space Reflections (SSR)"},
	{"key": &"ssr_max_steps", "category": "Reflections & Post-Processing", "label": "SSR Max Steps"},
	{"key": &"tonemap_mode", "category": "Reflections & Post-Processing", "label": "Tonemap Mode"},
	{"key": &"tonemap_exposure", "category": "Reflections & Post-Processing", "label": "Tonemap Exposure"},
	{"key": &"tonemap_white", "category": "Reflections & Post-Processing", "label": "Tonemap White Point"},
	{"key": &"glow_enabled", "category": "Reflections & Post-Processing", "label": "Glow / Bloom Enabled"},
	{"key": &"glow_intensity", "category": "Reflections & Post-Processing", "label": "Glow Intensity"},
	{"key": &"glow_bloom", "category": "Reflections & Post-Processing", "label": "Glow Bloom"},
	{"key": &"glow_threshold", "category": "Reflections & Post-Processing", "label": "Glow HDR Threshold"},
	{"key": &"glow_blend_mode", "category": "Reflections & Post-Processing", "label": "Glow Blend Mode"},
	{"key": &"color_adjustments", "category": "Reflections & Post-Processing", "label": "Color Adjustments"},
	{"key": &"brightness", "category": "Reflections & Post-Processing", "label": "Brightness"},
	{"key": &"contrast", "category": "Reflections & Post-Processing", "label": "Contrast"},
	{"key": &"saturation", "category": "Reflections & Post-Processing", "label": "Saturation"},
	{"key": &"volumetric_fog", "category": "Reflections & Post-Processing", "label": "Volumetric Fog"},
	{"key": &"fog_density", "category": "Reflections & Post-Processing", "label": "Volumetric Fog Density"},
]

const LIGHTING_PRESETS := {
	&"daylight": {"sun_color": Color(1.0, 0.98, 0.94), "sun_scale": 1.15, "ambient_color": Color(0.75, 0.85, 1.0), "ambient_scale": 1.0},
	&"golden_hour": {"sun_color": Color(1.0, 0.72, 0.42), "sun_scale": 1.35, "ambient_color": Color(0.55, 0.42, 0.58), "ambient_scale": 0.85},
	&"stadium_night": {"sun_color": Color(0.72, 0.82, 1.0), "sun_scale": 0.75, "ambient_color": Color(0.18, 0.24, 0.36), "ambient_scale": 0.6},
	&"overcast": {"sun_color": Color(0.84, 0.88, 0.93), "sun_scale": 0.65, "ambient_color": Color(0.65, 0.7, 0.78), "ambient_scale": 1.2},
	&"neon_high": {"sun_color": Color(0.95, 0.82, 1.0), "sun_scale": 1.1, "ambient_color": Color(0.28, 0.16, 0.48), "ambient_scale": 0.9},
}


static func _read_setting(settings: Node, key: StringName, fallback: Variant) -> Variant:
	if settings == null or not settings.has_method("has_setting") or not settings.has_setting(SECTION, key):
		return fallback
	var val: Variant = settings.get_value(SECTION, key)
	return fallback if val == null else val


static func apply(settings: Node, scene_root: Node = null) -> void:
	if settings == null:
		return
	var headless := DisplayServer.get_name() == "headless"
	Engine.max_fps = maxi(int(_read_setting(settings, &"max_fps", 0)), 0)
	if "physics_interpolation" in Engine:
		Engine.set("physics_interpolation", bool(_read_setting(settings, &"physics_interp", false)))

	if not headless:
		DisplayServer.window_set_vsync_mode(_vsync_mode_for(StringName(_read_setting(settings, &"vsync_mode", &"enabled"))))

	var tree := Engine.get_main_loop() as SceneTree
	var root_vp := tree.root if tree != null else null
	if root_vp != null:
		_apply_viewport(settings, root_vp, headless)
		_sync_fps_overlay(settings, root_vp)

	if not headless:
		_apply_rendering_server(settings)

	var target_root := scene_root if scene_root != null else (tree.current_scene if tree != null else null)
	if target_root != null:
		apply_to_scene(settings, target_root)


static func apply_to_scene(settings: Node, scene_root: Node) -> void:
	if settings == null or scene_root == null:
		return
	var preset_name := StringName(_read_setting(settings, &"lighting_preset", &"default"))
	var preset: Dictionary = LIGHTING_PRESETS.get(preset_name, {})

	var world := _find_first(scene_root, "WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null:
		_apply_environment(settings, world.environment, preset)

	var sun := _find_first(scene_root, "DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		_apply_sun(settings, sun, preset)

	var cam := _find_first(scene_root, "MatchCamera") as Camera3D
	if cam != null:
		var is_play_call: Variant = cam.get("play_call_shot")
		if not (is_play_call is bool and is_play_call):
			cam.fov = float(_read_setting(settings, &"camera_fov", 60))


static func reset_all(settings: Node) -> void:
	if settings == null or not settings.has_method("reset_section"):
		return
	settings.reset_section(SECTION)


static func _apply_viewport(settings: Node, vp: Viewport, headless: bool) -> void:
	vp.msaa_3d = _msaa_for(StringName(_read_setting(settings, &"msaa_3d", &"off")))
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA \
			if StringName(_read_setting(settings, &"screen_space_aa", &"off")) == &"fxaa" \
			else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = bool(_read_setting(settings, &"taa", false))
	vp.use_debanding = bool(_read_setting(settings, &"debanding", false))
	vp.scaling_3d_mode = _upscale_for(StringName(_read_setting(settings, &"upscaling_mode", &"bilinear")))
	vp.scaling_3d_scale = clampf(float(_read_setting(settings, &"render_scale", 1.0)), 0.25, 2.0)
	vp.fsr_sharpness = clampf(float(_read_setting(settings, &"fsr_sharpness", 0.2)), 0.0, 2.0)
	vp.anisotropic_filtering_level = _aniso_for(StringName(_read_setting(settings, &"anisotropic_filtering", &"4x")))
	vp.mesh_lod_threshold = maxf(float(_read_setting(settings, &"mesh_lod_bias", 1.0)), 0.0)
	vp.positional_shadow_atlas_size = clampi(int(_read_setting(settings, &"pos_shadow_size", 2048)), 512, 8192)
	if not headless:
		vp.debug_draw = _debug_draw_for(StringName(_read_setting(settings, &"debug_draw", &"normal")))


static func _apply_rendering_server(settings: Node) -> void:
	RenderingServer.directional_shadow_atlas_set_size(
			clampi(int(_read_setting(settings, &"dir_shadow_size", 2048)), 512, 8192), true)
	var sq := _shadow_quality_for(StringName(_read_setting(settings, &"shadow_quality", &"soft_medium")))
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(sq)
	RenderingServer.environment_set_ssao_quality(
			_ssao_quality_for(StringName(_read_setting(settings, &"ssao_quality", &"medium"))),
			true, 0.5, 2, 50.0, 300.0)


static func _apply_environment(settings: Node, env: Environment, preset: Dictionary) -> void:
	env.ambient_light_source = _ambient_source_for(StringName(_read_setting(settings, &"ambient_source", &"background")))
	var amb_scale: float = float(preset.get("ambient_scale", 1.0))
	env.ambient_light_energy = float(_read_setting(settings, &"ambient_energy", 1.0)) * amb_scale
	if preset.has("ambient_color"):
		env.ambient_light_color = preset["ambient_color"] as Color
	env.ambient_light_sky_contribution = float(_read_setting(settings, &"sky_contribution", 1.0))

	env.ssao_enabled = bool(_read_setting(settings, &"ssao_enabled", false))
	env.ssao_radius = float(_read_setting(settings, &"ssao_radius", 1.0))
	env.ssao_intensity = float(_read_setting(settings, &"ssao_intensity", 2.0))
	env.ssao_power = float(_read_setting(settings, &"ssao_power", 1.5))

	env.ssil_enabled = bool(_read_setting(settings, &"ssil_enabled", false))
	env.ssil_intensity = float(_read_setting(settings, &"ssil_intensity", 1.0))

	env.sdfgi_enabled = bool(_read_setting(settings, &"sdfgi_enabled", false))
	env.sdfgi_cascades = int(_read_setting(settings, &"sdfgi_cascades", 4))
	env.sdfgi_energy = float(_read_setting(settings, &"sdfgi_energy", 1.0))

	env.ssr_enabled = bool(_read_setting(settings, &"ssr_enabled", false))
	env.ssr_max_steps = int(_read_setting(settings, &"ssr_max_steps", 64))

	env.tonemap_mode = _tonemap_for(StringName(_read_setting(settings, &"tonemap_mode", &"filmic")))
	env.tonemap_exposure = float(_read_setting(settings, &"tonemap_exposure", 1.0))
	env.tonemap_white = float(_read_setting(settings, &"tonemap_white", 1.0))

	env.glow_enabled = bool(_read_setting(settings, &"glow_enabled", false))
	env.glow_intensity = float(_read_setting(settings, &"glow_intensity", 0.8))
	env.glow_bloom = float(_read_setting(settings, &"glow_bloom", 0.1))
	env.glow_hdr_threshold = float(_read_setting(settings, &"glow_threshold", 1.0))
	env.glow_blend_mode = _glow_blend_for(StringName(_read_setting(settings, &"glow_blend_mode", &"softlight")))

	env.adjustment_enabled = bool(_read_setting(settings, &"color_adjustments", false))
	env.adjustment_brightness = float(_read_setting(settings, &"brightness", 1.0))
	env.adjustment_contrast = float(_read_setting(settings, &"contrast", 1.0))
	env.adjustment_saturation = float(_read_setting(settings, &"saturation", 1.0))

	env.volumetric_fog_enabled = bool(_read_setting(settings, &"volumetric_fog", false))
	env.volumetric_fog_density = float(_read_setting(settings, &"fog_density", 0.01))


static func _apply_sun(settings: Node, sun: DirectionalLight3D, preset: Dictionary) -> void:
	var sun_scale: float = float(preset.get("sun_scale", 1.0))
	sun.light_energy = float(_read_setting(settings, &"sun_energy", 1.0)) * sun_scale
	if preset.has("sun_color"):
		sun.light_color = preset["sun_color"] as Color
	var elev := float(_read_setting(settings, &"sun_elevation_deg", 45))
	var azim := float(_read_setting(settings, &"sun_azimuth_deg", 45))
	sun.rotation_degrees = Vector3(-elev, azim, 0.0)
	sun.shadow_enabled = bool(_read_setting(settings, &"shadows_enabled", true))
	sun.directional_shadow_max_distance = float(_read_setting(settings, &"shadow_max_distance", 100))


static func _sync_fps_overlay(settings: Node, root_vp: Viewport) -> void:
	var mode := StringName(_read_setting(settings, &"fps_overlay", &"off"))
	var existing := root_vp.get_node_or_null(NodePath(OVERLAY_NAME))
	if mode == &"off":
		if existing != null:
			existing.queue_free()
		return
	var overlay: _FpsOverlay
	if existing is _FpsOverlay:
		overlay = existing as _FpsOverlay
	else:
		overlay = _FpsOverlay.new()
		overlay.name = OVERLAY_NAME
		root_vp.add_child(overlay)
	overlay.mode = mode


static func _find_first(root: Node, type_name: String) -> Node:
	if root.is_class(type_name) or (root.get_script() != null and String(root.get_script().get_global_name()) == type_name):
		return root
	for child in root.get_children():
		var found := _find_first(child, type_name)
		if found != null:
			return found
	return null


static func _vsync_mode_for(mode: StringName) -> DisplayServer.VSyncMode:
	match mode:
		&"disabled": return DisplayServer.VSYNC_DISABLED
		&"adaptive": return DisplayServer.VSYNC_ADAPTIVE
		&"mailbox": return DisplayServer.VSYNC_MAILBOX
		_: return DisplayServer.VSYNC_ENABLED


static func _msaa_for(mode: StringName) -> Viewport.MSAA:
	match mode:
		&"2x": return Viewport.MSAA_2X
		&"4x": return Viewport.MSAA_4X
		&"8x": return Viewport.MSAA_8X
		_: return Viewport.MSAA_DISABLED


static func _upscale_for(mode: StringName) -> Viewport.Scaling3DMode:
	match mode:
		&"fsr": return Viewport.SCALING_3D_MODE_FSR
		&"fsr2": return Viewport.SCALING_3D_MODE_FSR2
		_: return Viewport.SCALING_3D_MODE_BILINEAR


static func _aniso_for(mode: StringName) -> Viewport.AnisotropicFiltering:
	match mode:
		&"off": return Viewport.ANISOTROPY_DISABLED
		&"2x": return Viewport.ANISOTROPY_2X
		&"8x": return Viewport.ANISOTROPY_8X
		&"16x": return Viewport.ANISOTROPY_16X
		_: return Viewport.ANISOTROPY_4X


static func _debug_draw_for(mode: StringName) -> Viewport.DebugDraw:
	match mode:
		&"wireframe": return Viewport.DEBUG_DRAW_WIREFRAME
		&"overdraw": return Viewport.DEBUG_DRAW_OVERDRAW
		&"lighting": return Viewport.DEBUG_DRAW_LIGHTING
		&"unshaded": return Viewport.DEBUG_DRAW_UNSHADED
		_: return Viewport.DEBUG_DRAW_DISABLED


static func _shadow_quality_for(mode: StringName) -> RenderingServer.ShadowQuality:
	match mode:
		&"hard": return RenderingServer.SHADOW_QUALITY_HARD
		&"soft_very_low": return RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW
		&"soft_low": return RenderingServer.SHADOW_QUALITY_SOFT_LOW
		&"soft_high": return RenderingServer.SHADOW_QUALITY_SOFT_HIGH
		&"soft_ultra": return RenderingServer.SHADOW_QUALITY_SOFT_ULTRA
		_: return RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM


static func _ssao_quality_for(mode: StringName) -> RenderingServer.EnvironmentSSAOQuality:
	match mode:
		&"very_low": return RenderingServer.ENV_SSAO_QUALITY_VERY_LOW
		&"low": return RenderingServer.ENV_SSAO_QUALITY_LOW
		&"high": return RenderingServer.ENV_SSAO_QUALITY_HIGH
		&"ultra": return RenderingServer.ENV_SSAO_QUALITY_ULTRA
		_: return RenderingServer.ENV_SSAO_QUALITY_MEDIUM


static func _ambient_source_for(mode: StringName) -> Environment.AmbientSource:
	match mode:
		&"color": return Environment.AMBIENT_SOURCE_COLOR
		&"sky": return Environment.AMBIENT_SOURCE_SKY
		_: return Environment.AMBIENT_SOURCE_BG


static func _tonemap_for(mode: StringName) -> Environment.ToneMapper:
	match mode:
		&"linear": return Environment.TONE_MAPPER_LINEAR
		&"reinhard": return Environment.TONE_MAPPER_REINHARDT
		&"aces": return Environment.TONE_MAPPER_ACES
		&"agx": return Environment.TONE_MAPPER_AGX
		_: return Environment.TONE_MAPPER_FILMIC


static func _glow_blend_for(mode: StringName) -> Environment.GlowBlendMode:
	match mode:
		&"additive": return Environment.GLOW_BLEND_MODE_ADDITIVE
		&"screen": return Environment.GLOW_BLEND_MODE_SCREEN
		&"replace": return Environment.GLOW_BLEND_MODE_REPLACE
		_: return Environment.GLOW_BLEND_MODE_SOFTLIGHT


class _FpsOverlay extends CanvasLayer:
	var mode: StringName = &"fps"
	var _label: Label

	func _ready() -> void:
		layer = 120
		process_mode = Node.PROCESS_MODE_ALWAYS
		_label = Label.new()
		_label.position = Vector2(12, 12)
		_label.add_theme_font_size_override("font_size", 14)
		_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.55))
		_label.add_theme_color_override("font_outline_color", Color.BLACK)
		_label.add_theme_constant_override("outline_size", 4)
		add_child(_label)

	func _process(_delta: float) -> void:
		if _label == null:
			return
		var fps := Engine.get_frames_per_second()
		var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 60.0
		var hz_str := "%d Hz" % int(round(hz)) if hz > 0.0 else "-- Hz"
		if mode == &"fps":
			_label.text = "%d FPS  (%s)" % [fps, hz_str]
		elif mode == &"fps_ms":
			var ms := 1000.0 / maxf(float(fps), 1.0)
			_label.text = "%d FPS | %.1f ms | %s" % [fps, ms, hz_str]
		else:
			var ms := 1000.0 / maxf(float(fps), 1.0)
			var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
			var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / (1024.0 * 1024.0)
			_label.text = "%d FPS | %.1f ms | %s | Draws: %d | VRAM: %.0f MB" % [fps, ms, hz_str, draws, vram_mb]
