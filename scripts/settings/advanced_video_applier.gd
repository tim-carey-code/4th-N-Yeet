# Applies the 52 "video_advanced" options onto Engine, SceneTree,
# Viewport, RenderingServer, WorldEnvironment, DirectionalLight3D, MatchCamera,
# and the live FPS/Hz overlay (#692). Headless-safe for CI and unit tests.
class_name AdvancedVideoApplier
extends RefCounted

const SECTION := &"video_advanced"
const OVERLAY_NAME := &"AdvancedFpsOverlay"
const META_BASELINE := &"_adv_video_baseline"

const SETTING_DEFS: Array[Dictionary] = [
	# Display, Frame Rate, Hz & FOV (8)
	{"key": &"quality_preset", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_QUALITY_PRESET"},
	{"key": &"fps_overlay", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_FPS_OVERLAY"},
	{"key": &"max_fps", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_MAX_FPS"},
	{"key": &"render_scale", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_RENDER_SCALE"},
	{"key": &"upscaling_mode", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_UPSCALING_MODE"},
	{"key": &"fsr_sharpness", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_FSR_SHARPNESS"},
	{"key": &"camera_fov", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_CAMERA_FOV"},
	{"key": &"physics_interp", "category_key": &"HUD_ADV_CAT_DISPLAY", "label_key": &"HUD_ADV_OPT_PHYSICS_INTERP"},
	# Anti-Aliasing & Filtering (6)
	{"key": &"msaa_3d", "category_key": &"HUD_ADV_CAT_AA", "label_key": &"HUD_ADV_OPT_MSAA_3D"},
	{"key": &"screen_space_aa", "category_key": &"HUD_ADV_CAT_AA", "label_key": &"HUD_ADV_OPT_SCREEN_SPACE_AA"},
	{"key": &"taa", "category_key": &"HUD_ADV_CAT_AA", "label_key": &"HUD_ADV_OPT_TAA"},
	{"key": &"debanding", "category_key": &"HUD_ADV_CAT_AA", "label_key": &"HUD_ADV_OPT_DEBANDING"},
	{"key": &"anisotropic_filtering", "category_key": &"HUD_ADV_CAT_AA", "label_key": &"HUD_ADV_OPT_ANISOTROPIC_FILTERING"},
	{"key": &"mesh_lod_bias", "category_key": &"HUD_ADV_CAT_AA", "label_key": &"HUD_ADV_OPT_MESH_LOD_BIAS"},
	# Lighting & Shadows (12)
	{"key": &"lighting_preset", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_LIGHTING_PRESET"},
	{"key": &"sun_energy", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SUN_ENERGY"},
	{"key": &"sun_elevation_deg", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SUN_ELEVATION_DEG"},
	{"key": &"sun_azimuth_deg", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SUN_AZIMUTH_DEG"},
	{"key": &"ambient_source", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_AMBIENT_SOURCE"},
	{"key": &"ambient_energy", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_AMBIENT_ENERGY"},
	{"key": &"sky_contribution", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SKY_CONTRIBUTION"},
	{"key": &"shadows_enabled", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SHADOWS_ENABLED"},
	{"key": &"shadow_quality", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SHADOW_QUALITY"},
	{"key": &"dir_shadow_size", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_DIR_SHADOW_SIZE"},
	{"key": &"pos_shadow_size", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_POS_SHADOW_SIZE"},
	{"key": &"shadow_max_distance", "category_key": &"HUD_ADV_CAT_LIGHTING", "label_key": &"HUD_ADV_OPT_SHADOW_MAX_DISTANCE"},
	# Ambient Occlusion & Global Illumination (10)
	{"key": &"ssao_enabled", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSAO_ENABLED"},
	{"key": &"ssao_quality", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSAO_QUALITY"},
	{"key": &"ssao_radius", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSAO_RADIUS"},
	{"key": &"ssao_intensity", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSAO_INTENSITY"},
	{"key": &"ssao_power", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSAO_POWER"},
	{"key": &"ssil_enabled", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSIL_ENABLED"},
	{"key": &"ssil_intensity", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SSIL_INTENSITY"},
	{"key": &"sdfgi_enabled", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SDFGI_ENABLED"},
	{"key": &"sdfgi_cascades", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SDFGI_CASCADES"},
	{"key": &"sdfgi_energy", "category_key": &"HUD_ADV_CAT_AO_GI", "label_key": &"HUD_ADV_OPT_SDFGI_ENERGY"},
	# Reflections & Post-Processing (16)
	{"key": &"ssr_enabled", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_SSR_ENABLED"},
	{"key": &"ssr_max_steps", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_SSR_MAX_STEPS"},
	{"key": &"tonemap_mode", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_TONEMAP_MODE"},
	{"key": &"tonemap_exposure", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_TONEMAP_EXPOSURE"},
	{"key": &"tonemap_white", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_TONEMAP_WHITE"},
	{"key": &"glow_enabled", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_GLOW_ENABLED"},
	{"key": &"glow_intensity", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_GLOW_INTENSITY"},
	{"key": &"glow_bloom", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_GLOW_BLOOM"},
	{"key": &"glow_threshold", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_GLOW_THRESHOLD"},
	{"key": &"glow_blend_mode", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_GLOW_BLEND_MODE"},
	{"key": &"color_adjustments", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_COLOR_ADJUSTMENTS"},
	{"key": &"brightness", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_BRIGHTNESS"},
	{"key": &"contrast", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_CONTRAST"},
	{"key": &"saturation", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_SATURATION"},
	{"key": &"volumetric_fog", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_VOLUMETRIC_FOG"},
	{"key": &"fog_density", "category_key": &"HUD_ADV_CAT_POST", "label_key": &"HUD_ADV_OPT_FOG_DENSITY"},
]

const LIGHTING_PRESETS := {
	&"daylight": {"sun_color": Color(1.0, 0.98, 0.94), "sun_scale": 1.15, "ambient_color": Color(0.75, 0.85, 1.0), "ambient_scale": 1.0},
	&"golden_hour": {"sun_color": Color(1.0, 0.72, 0.42), "sun_scale": 1.35, "ambient_color": Color(0.55, 0.42, 0.58), "ambient_scale": 0.85},
	&"stadium_night": {"sun_color": Color(0.72, 0.82, 1.0), "sun_scale": 0.75, "ambient_color": Color(0.18, 0.24, 0.36), "ambient_scale": 0.6},
	&"overcast": {"sun_color": Color(0.84, 0.88, 0.93), "sun_scale": 0.65, "ambient_color": Color(0.65, 0.7, 0.78), "ambient_scale": 1.2},
	&"neon_high": {"sun_color": Color(0.95, 0.82, 1.0), "sun_scale": 1.1, "ambient_color": Color(0.28, 0.16, 0.48), "ambient_scale": 0.9},
}

const QUALITY_PRESETS := {
	&"very_low": {
		&"render_scale": 0.7,
		&"upscaling_mode": &"fsr2",
		&"fsr_sharpness": 0.4,
		&"msaa_3d": &"off",
		&"screen_space_aa": &"off",
		&"taa": false,
		&"debanding": false,
		&"anisotropic_filtering": &"off",
		&"mesh_lod_bias": 0.5,
		&"shadows_enabled": false,
		&"shadow_quality": &"hard",
		&"dir_shadow_size": 1024,
		&"pos_shadow_size": 1024,
		&"shadow_max_distance": 40.0,
		&"ssao_enabled": false,
		&"ssao_quality": &"very_low",
		&"ssil_enabled": false,
		&"sdfgi_enabled": false,
		&"sdfgi_cascades": 2,
		&"ssr_enabled": false,
		&"ssr_max_steps": 16,
		&"glow_enabled": false,
		&"volumetric_fog": false,
	},
	&"low": {
		&"render_scale": 0.85,
		&"upscaling_mode": &"fsr2",
		&"fsr_sharpness": 0.3,
		&"msaa_3d": &"off",
		&"screen_space_aa": &"fxaa",
		&"taa": false,
		&"debanding": false,
		&"anisotropic_filtering": &"2x",
		&"mesh_lod_bias": 0.8,
		&"shadows_enabled": true,
		&"shadow_quality": &"hard",
		&"dir_shadow_size": 1024,
		&"pos_shadow_size": 1024,
		&"shadow_max_distance": 60.0,
		&"ssao_enabled": false,
		&"ssao_quality": &"very_low",
		&"ssil_enabled": false,
		&"sdfgi_enabled": false,
		&"sdfgi_cascades": 2,
		&"ssr_enabled": false,
		&"ssr_max_steps": 16,
		&"glow_enabled": false,
		&"volumetric_fog": false,
	},
	&"medium": {
		&"render_scale": 1.0,
		&"upscaling_mode": &"bilinear",
		&"fsr_sharpness": 0.2,
		&"msaa_3d": &"off",
		&"screen_space_aa": &"fxaa",
		&"taa": false,
		&"debanding": false,
		&"anisotropic_filtering": &"4x",
		&"mesh_lod_bias": 1.0,
		&"shadows_enabled": true,
		&"shadow_quality": &"soft_low",
		&"dir_shadow_size": 2048,
		&"pos_shadow_size": 2048,
		&"shadow_max_distance": 80.0,
		&"ssao_enabled": false,
		&"ssao_quality": &"medium",
		&"ssil_enabled": false,
		&"sdfgi_enabled": false,
		&"sdfgi_cascades": 4,
		&"ssr_enabled": false,
		&"ssr_max_steps": 32,
		&"glow_enabled": true,
		&"volumetric_fog": false,
	},
	&"high": {
		&"render_scale": 1.0,
		&"upscaling_mode": &"bilinear",
		&"fsr_sharpness": 0.2,
		&"msaa_3d": &"2x",
		&"screen_space_aa": &"fxaa",
		&"taa": false,
		&"debanding": true,
		&"anisotropic_filtering": &"8x",
		&"mesh_lod_bias": 1.2,
		&"shadows_enabled": true,
		&"shadow_quality": &"soft_medium",
		&"dir_shadow_size": 2048,
		&"pos_shadow_size": 2048,
		&"shadow_max_distance": 100.0,
		&"ssao_enabled": true,
		&"ssao_quality": &"medium",
		&"ssil_enabled": false,
		&"sdfgi_enabled": false,
		&"sdfgi_cascades": 4,
		&"ssr_enabled": false,
		&"ssr_max_steps": 32,
		&"glow_enabled": true,
		&"volumetric_fog": false,
	},
	&"very_high": {
		&"render_scale": 1.0,
		&"upscaling_mode": &"bilinear",
		&"fsr_sharpness": 0.2,
		&"msaa_3d": &"4x",
		&"screen_space_aa": &"fxaa",
		&"taa": true,
		&"debanding": true,
		&"anisotropic_filtering": &"16x",
		&"mesh_lod_bias": 1.5,
		&"shadows_enabled": true,
		&"shadow_quality": &"soft_high",
		&"dir_shadow_size": 4096,
		&"pos_shadow_size": 4096,
		&"shadow_max_distance": 120.0,
		&"ssao_enabled": true,
		&"ssao_quality": &"high",
		&"ssil_enabled": true,
		&"sdfgi_enabled": false,
		&"sdfgi_cascades": 6,
		&"ssr_enabled": true,
		&"ssr_max_steps": 64,
		&"glow_enabled": true,
		&"volumetric_fog": true,
	},
	&"ultra": {
		&"render_scale": 1.0,
		&"upscaling_mode": &"bilinear",
		&"fsr_sharpness": 0.2,
		&"msaa_3d": &"4x",
		&"screen_space_aa": &"fxaa",
		&"taa": true,
		&"debanding": true,
		&"anisotropic_filtering": &"16x",
		&"mesh_lod_bias": 2.0,
		&"shadows_enabled": true,
		&"shadow_quality": &"soft_high",
		&"dir_shadow_size": 4096,
		&"pos_shadow_size": 4096,
		&"shadow_max_distance": 150.0,
		&"ssao_enabled": true,
		&"ssao_quality": &"ultra",
		&"ssil_enabled": true,
		&"sdfgi_enabled": true,
		&"sdfgi_cascades": 8,
		&"ssr_enabled": true,
		&"ssr_max_steps": 128,
		&"glow_enabled": true,
		&"volumetric_fog": true,
	},
}


static func is_preset_key(key: StringName) -> bool:
	var medium_preset: Dictionary = QUALITY_PRESETS.get(&"medium", {})
	return medium_preset.has(key)


static func apply_quality_preset(settings: Node, preset_name: Variant) -> bool:
	var key := StringName(str(preset_name))
	if not QUALITY_PRESETS.has(key):
		return false
	var updates: Dictionary = QUALITY_PRESETS[key].duplicate()
	updates[&"quality_preset"] = key
	if settings != null and settings.has_method("set_values_bulk"):
		settings.set_values_bulk(SECTION, updates)
		return true
	return false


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

	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.physics_interpolation = bool(_read_setting(settings, &"physics_interp", true))

	var root_vp := tree.root if tree != null else null
	if root_vp != null:
		_apply_viewport(settings, root_vp)
		_sync_fps_overlay(settings, root_vp)

	if not headless:
		_apply_rendering_server(settings)

	var target_root := scene_root
	if target_root == null and tree != null:
		target_root = tree.current_scene
		if target_root == null or _find_first(target_root, "WorldEnvironment") == null:
			target_root = tree.root
	if target_root != null:
		apply_to_scene(settings, target_root)


static func apply_to_scene(settings: Node, scene_root: Node) -> void:
	if settings == null or scene_root == null:
		return
	var preset_name := StringName(_read_setting(settings, &"lighting_preset", &"default"))
	var preset: Dictionary = LIGHTING_PRESETS.get(preset_name, {})

	var world := _find_first(scene_root, "WorldEnvironment") as WorldEnvironment
	if world != null and world.environment != null:
		_apply_environment(settings, world, preset)

	var sun := _find_first(scene_root, "DirectionalLight3D") as DirectionalLight3D
	if sun != null:
		_apply_sun(settings, sun, preset)

	var cam := _find_first(scene_root, "MatchCamera") as Camera3D
	if cam != null:
		var fov_val := int(_read_setting(settings, &"camera_fov", 0))
		if cam.has_method("set_fov_override"):
			cam.call("set_fov_override", 0.0 if fov_val <= 0 else float(fov_val))
		elif fov_val > 0:
			var is_play_call: Variant = cam.get("play_call_shot")
			if not (is_play_call is bool and is_play_call):
				cam.fov = float(fov_val)


static func reset_all(settings: Node) -> void:
	if settings == null or not settings.has_method("reset_section"):
		return
	settings.reset_section(SECTION)


static func _apply_viewport(settings: Node, vp: Viewport) -> void:
	vp.msaa_3d = _msaa_for(StringName(_read_setting(settings, &"msaa_3d", &"off")))
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA \
			if StringName(_read_setting(settings, &"screen_space_aa", &"off")) == &"fxaa" \
			else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.use_taa = bool(_read_setting(settings, &"taa", false))
	vp.use_debanding = bool(_read_setting(settings, &"debanding", false))
	var upscale_mode := StringName(_read_setting(settings, &"upscaling_mode", &"bilinear"))
	vp.scaling_3d_mode = _upscale_for(upscale_mode)
	var scale := clampf(float(_read_setting(settings, &"render_scale", 1.0)), 0.25, 2.0)
	if upscale_mode in [&"fsr", &"fsr2"] and scale > 1.0:
		scale = 1.0
	vp.scaling_3d_scale = scale
	vp.fsr_sharpness = clampf(float(_read_setting(settings, &"fsr_sharpness", 0.2)), 0.0, 2.0)
	vp.anisotropic_filtering_level = _aniso_for(StringName(_read_setting(settings, &"anisotropic_filtering", &"4x")))
	vp.mesh_lod_threshold = maxf(float(_read_setting(settings, &"mesh_lod_bias", 1.0)), 0.0)
	vp.positional_shadow_atlas_size = clampi(int(_read_setting(settings, &"pos_shadow_size", 2048)), 512, 8192)


static func _apply_rendering_server(settings: Node) -> void:
	RenderingServer.directional_shadow_atlas_set_size(
			clampi(int(_read_setting(settings, &"dir_shadow_size", 2048)), 512, 8192), true)
	var sq := _shadow_quality_for(StringName(_read_setting(settings, &"shadow_quality", &"soft_medium")))
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	RenderingServer.positional_soft_shadow_filter_set_quality(sq)

	var ssao_on := bool(_read_setting(settings, &"ssao_enabled", false))
	var ssao_q := StringName(_read_setting(settings, &"ssao_quality", &"medium"))
	if ssao_on or ssao_q != &"medium":
		RenderingServer.environment_set_ssao_quality(
				_ssao_quality_for(ssao_q),
				bool(ProjectSettings.get_setting("rendering/environment/ssao/half_size", true)),
				float(ProjectSettings.get_setting("rendering/environment/ssao/adaptive_target", 0.5)),
				int(ProjectSettings.get_setting("rendering/environment/ssao/blur_passes", 2)),
				float(ProjectSettings.get_setting("rendering/environment/ssao/fadeout_from", 50.0)),
				float(ProjectSettings.get_setting("rendering/environment/ssao/fadeout_to", 300.0)))


static func _ensure_env_baseline(world: WorldEnvironment) -> Dictionary:
	if world.has_meta(META_BASELINE):
		return world.get_meta(META_BASELINE) as Dictionary
	var env := world.environment
	var base := {
		"ambient_light_source": env.ambient_light_source,
		"ambient_light_color": env.ambient_light_color,
		"ambient_light_energy": env.ambient_light_energy,
		"ambient_light_sky_contribution": env.ambient_light_sky_contribution,
		"tonemap_mode": env.tonemap_mode,
		"tonemap_exposure": env.tonemap_exposure,
		"tonemap_white": env.tonemap_white,
		"ssao_enabled": env.ssao_enabled,
		"ssao_radius": env.ssao_radius,
		"ssao_intensity": env.ssao_intensity,
		"ssao_power": env.ssao_power,
		"ssil_enabled": env.ssil_enabled,
		"ssil_intensity": env.ssil_intensity,
		"sdfgi_enabled": env.sdfgi_enabled,
		"sdfgi_cascades": env.sdfgi_cascades,
		"sdfgi_energy": env.sdfgi_energy,
		"ssr_enabled": env.ssr_enabled,
		"ssr_max_steps": env.ssr_max_steps,
		"glow_enabled": env.glow_enabled,
		"glow_intensity": env.glow_intensity,
		"glow_bloom": env.glow_bloom,
		"glow_hdr_threshold": env.glow_hdr_threshold,
		"glow_blend_mode": env.glow_blend_mode,
		"adjustment_enabled": env.adjustment_enabled,
		"adjustment_brightness": env.adjustment_brightness,
		"adjustment_contrast": env.adjustment_contrast,
		"adjustment_saturation": env.adjustment_saturation,
		"volumetric_fog_enabled": env.volumetric_fog_enabled,
		"volumetric_fog_density": env.volumetric_fog_density,
	}
	world.set_meta(META_BASELINE, base)
	return base


static func _apply_environment(settings: Node, world: WorldEnvironment, preset: Dictionary) -> void:
	var env := world.environment
	var base := _ensure_env_baseline(world)

	var amb_src := StringName(_read_setting(settings, &"ambient_source", &"default"))
	if amb_src == &"default":
		env.ambient_light_source = base["ambient_light_source"]
	else:
		env.ambient_light_source = _ambient_source_for(amb_src)

	if preset.has("ambient_color"):
		env.ambient_light_color = preset["ambient_color"] as Color
	else:
		env.ambient_light_color = base["ambient_light_color"] as Color

	var amb_scale: float = float(preset.get("ambient_scale", 1.0))
	var amb_mult := float(_read_setting(settings, &"ambient_energy", 1.0))
	env.ambient_light_energy = float(base["ambient_light_energy"]) * amb_mult * amb_scale

	var sky_contrib := float(_read_setting(settings, &"sky_contribution", 1.0))
	env.ambient_light_sky_contribution = float(base["ambient_light_sky_contribution"]) \
			if is_equal_approx(sky_contrib, 1.0) else sky_contrib

	if bool(_read_setting(settings, &"ssao_enabled", false)):
		env.ssao_enabled = true
		env.ssao_radius = float(_read_setting(settings, &"ssao_radius", 1.0))
		env.ssao_intensity = float(_read_setting(settings, &"ssao_intensity", 2.0))
		env.ssao_power = float(_read_setting(settings, &"ssao_power", 1.5))
	else:
		env.ssao_enabled = bool(base["ssao_enabled"])
		env.ssao_radius = float(base["ssao_radius"])
		env.ssao_intensity = float(base["ssao_intensity"])
		env.ssao_power = float(base["ssao_power"])

	if bool(_read_setting(settings, &"ssil_enabled", false)):
		env.ssil_enabled = true
		env.ssil_intensity = float(_read_setting(settings, &"ssil_intensity", 1.0))
	else:
		env.ssil_enabled = bool(base["ssil_enabled"])
		env.ssil_intensity = float(base["ssil_intensity"])

	if bool(_read_setting(settings, &"sdfgi_enabled", false)):
		env.sdfgi_enabled = true
		env.sdfgi_cascades = int(_read_setting(settings, &"sdfgi_cascades", 4))
		env.sdfgi_energy = float(_read_setting(settings, &"sdfgi_energy", 1.0))
	else:
		env.sdfgi_enabled = bool(base["sdfgi_enabled"])
		env.sdfgi_cascades = int(base["sdfgi_cascades"])
		env.sdfgi_energy = float(base["sdfgi_energy"])

	if bool(_read_setting(settings, &"ssr_enabled", false)):
		env.ssr_enabled = true
		env.ssr_max_steps = int(_read_setting(settings, &"ssr_max_steps", 64))
	else:
		env.ssr_enabled = bool(base["ssr_enabled"])
		env.ssr_max_steps = int(base["ssr_max_steps"])

	var tm_mode := StringName(_read_setting(settings, &"tonemap_mode", &"default"))
	env.tonemap_mode = base["tonemap_mode"] if tm_mode == &"default" else _tonemap_for(tm_mode)

	var tm_exp := float(_read_setting(settings, &"tonemap_exposure", 0.0))
	env.tonemap_exposure = float(base["tonemap_exposure"]) if tm_exp <= 0.0 else tm_exp

	if env.tonemap_mode in [Environment.TONE_MAPPER_REINHARDT, Environment.TONE_MAPPER_FILMIC, Environment.TONE_MAPPER_ACES]:
		var tm_white := float(_read_setting(settings, &"tonemap_white", 1.0))
		env.tonemap_white = float(base["tonemap_white"]) if is_equal_approx(tm_white, 1.0) else tm_white

	if bool(_read_setting(settings, &"glow_enabled", false)):
		env.glow_enabled = true
		env.glow_intensity = float(_read_setting(settings, &"glow_intensity", 0.8))
		env.glow_bloom = float(_read_setting(settings, &"glow_bloom", 0.1))
		env.glow_hdr_threshold = float(_read_setting(settings, &"glow_threshold", 1.0))
		env.glow_blend_mode = _glow_blend_for(StringName(_read_setting(settings, &"glow_blend_mode", &"softlight")))
	else:
		env.glow_enabled = bool(base["glow_enabled"])
		env.glow_intensity = float(base["glow_intensity"])
		env.glow_bloom = float(base["glow_bloom"])
		env.glow_hdr_threshold = float(base["glow_hdr_threshold"])
		env.glow_blend_mode = base["glow_blend_mode"]

	if bool(_read_setting(settings, &"color_adjustments", false)):
		env.adjustment_enabled = true
		env.adjustment_brightness = float(_read_setting(settings, &"brightness", 1.0))
		env.adjustment_contrast = float(_read_setting(settings, &"contrast", 1.0))
		env.adjustment_saturation = float(_read_setting(settings, &"saturation", 1.0))
	else:
		env.adjustment_enabled = bool(base["adjustment_enabled"])
		env.adjustment_brightness = float(base["adjustment_brightness"])
		env.adjustment_contrast = float(base["adjustment_contrast"])
		env.adjustment_saturation = float(base["adjustment_saturation"])

	if bool(_read_setting(settings, &"volumetric_fog", false)):
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = float(_read_setting(settings, &"fog_density", 0.01))
	else:
		env.volumetric_fog_enabled = bool(base["volumetric_fog_enabled"])
		env.volumetric_fog_density = float(base["volumetric_fog_density"])


static func _ensure_sun_baseline(sun: DirectionalLight3D) -> Dictionary:
	if sun.has_meta(META_BASELINE):
		return sun.get_meta(META_BASELINE) as Dictionary
	var base := {
		"light_energy": sun.light_energy,
		"light_color": sun.light_color,
		"rotation_degrees": sun.rotation_degrees,
		"shadow_enabled": sun.shadow_enabled,
		"directional_shadow_max_distance": sun.directional_shadow_max_distance,
	}
	sun.set_meta(META_BASELINE, base)
	return base


static func _apply_sun(settings: Node, sun: DirectionalLight3D, preset: Dictionary) -> void:
	var base := _ensure_sun_baseline(sun)

	var sun_scale: float = float(preset.get("sun_scale", 1.0))
	var sun_mult := float(_read_setting(settings, &"sun_energy", 1.0))
	sun.light_energy = float(base["light_energy"]) * sun_mult * sun_scale

	if preset.has("sun_color"):
		sun.light_color = preset["sun_color"] as Color
	else:
		sun.light_color = base["light_color"] as Color

	var elev := int(_read_setting(settings, &"sun_elevation_deg", -1))
	var azim := int(_read_setting(settings, &"sun_azimuth_deg", -1))
	var base_rot := base["rotation_degrees"] as Vector3
	sun.rotation_degrees = Vector3(
			base_rot.x if elev < 0 else -float(elev),
			base_rot.y if azim < 0 else float(azim),
			base_rot.z)

	sun.shadow_enabled = bool(base["shadow_enabled"]) \
			if bool(_read_setting(settings, &"shadows_enabled", true)) else false

	var max_dist := int(_read_setting(settings, &"shadow_max_distance", 0))
	sun.directional_shadow_max_distance = float(base["directional_shadow_max_distance"]) \
			if max_dist <= 0 else float(max_dist)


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
		root_vp.add_child.call_deferred(overlay)
	overlay.mode = mode


static func _find_first(root: Node, type_name: String) -> Node:
	if root.is_class(type_name) or (root.get_script() != null and String(root.get_script().get_global_name()) == type_name):
		return root
	for child in root.get_children():
		var found := _find_first(child, type_name)
		if found != null:
			return found
	return null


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
