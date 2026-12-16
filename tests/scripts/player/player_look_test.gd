# Player looks (#888): body type and size from the player's data, hair colour,
# and a bigger body's run clip slowed so its planted feet don't skate.
class_name PlayerLookTest
extends GdUnitTestSuite

const PLAYER_SCENE := preload("res://scenes/match/player_capsule.tscn")
const MODEL := preload("res://assets/characters/base_player.glb")
const FRAME := 1.0 / 60.0

var _tuning: PlayerLookTuning = preload("res://data/players/player_look_tuning.tres")


func _data(archetype: PlayerData.Archetype, height_in := 73, weight_lb := 210) -> PlayerData:
	var p := PlayerData.new()
	p.archetype = archetype
	p.height_in = height_in
	p.weight_lb = weight_lb
	return p


func _body(data: PlayerData) -> PlayerController:
	var body := auto_free(PLAYER_SCENE.instantiate()) as PlayerController
	body.human_controlled = false
	body.set_physics_process(false)
	add_child(body)
	body.set_player_data(data)
	return body


func test_tuning_is_valid() -> void:
	assert_array(_tuning.validate()).is_empty()


func test_body_type_follows_the_archetype_and_heavy_players_are_big_men() -> void:
	assert_int(PlayerLook.body_type_for(_data(PlayerData.Archetype.SPEEDSTER))).is_equal(PlayerLook.BodyType.SPEEDSTER)
	assert_int(PlayerLook.body_type_for(_data(PlayerData.Archetype.FIELD_GENERAL))).is_equal(PlayerLook.BodyType.FIELD_GENERAL)
	assert_int(PlayerLook.body_type_for(_data(PlayerData.Archetype.ENFORCER))).is_equal(PlayerLook.BodyType.BRUISER)
	assert_int(PlayerLook.body_type_for(_data(PlayerData.Archetype.ANCHOR))).is_equal(PlayerLook.BodyType.BIG_MAN)
	assert_int(PlayerLook.body_type_for(_data(PlayerData.Archetype.SPEEDSTER, 73, 300))).is_equal(PlayerLook.BodyType.BIG_MAN)
	assert_int(PlayerLook.body_type_for(null)).is_equal(PlayerLook.BodyType.ATHLETE)


func test_scale_follows_height_inside_the_safe_range() -> void:
	assert_float(PlayerLook.scale_for(_data(PlayerData.Archetype.HYBRID, 73))).is_equal_approx(1.0, 0.0001)
	assert_float(PlayerLook.scale_for(_data(PlayerData.Archetype.HYBRID, 76))).is_equal_approx(76.0 / 73.0, 0.0001)
	assert_float(PlayerLook.scale_for(_data(PlayerData.Archetype.HYBRID, 66))).is_equal(_tuning.scale_min)
	assert_float(PlayerLook.scale_for(_data(PlayerData.Archetype.HYBRID, 82))).is_equal(_tuning.scale_max)
	assert_float(PlayerLook.scale_for(null)).is_equal(1.0)


func test_hair_takes_the_player_hair_colour_and_reuses_its_material() -> void:
	var model := auto_free(MODEL.instantiate()) as Node3D
	var data := _data(PlayerData.Archetype.HYBRID)
	data.hair_color = 3
	var material := PlayerLook.apply_hair(model, data)
	assert_object(material).is_not_null()
	var hair := model.find_child(PlayerLook.HAIR_MESH_NAME, true, false) as MeshInstance3D
	assert_object(hair.material_override).is_same(material)
	assert_object(material.get_shader_parameter("primary_color")).is_equal(PlayerData.HAIR_COLORS[3])
	data.hair_color = 5
	assert_object(PlayerLook.apply_hair(model, data)).is_same(material)
	assert_object(material.get_shader_parameter("primary_color")).is_equal(PlayerData.HAIR_COLORS[5])
	# The body keeps its own (team) material.
	assert_object((model.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D).material_override).is_null()


func test_a_tall_player_is_drawn_bigger_and_his_legs_cycle_slower() -> void:
	var tall := _body(_data(PlayerData.Archetype.HYBRID, 77))
	var plain := _body(_data(PlayerData.Archetype.HYBRID, 73))
	var tall_visual := tall.get_node("Visual") as PlayerVisual
	var plain_visual := plain.get_node("Visual") as PlayerVisual
	assert_float(tall_visual.body_scale).is_equal_approx(77.0 / 73.0, 0.0001)
	assert_float(plain_visual.body_scale).is_equal_approx(1.0, 0.0001)
	assert_float(tall_visual._rest.basis.get_scale().y).is_equal_approx(77.0 / 73.0, 0.0001)
	for v: PlayerVisual in [tall_visual, plain_visual]:
		v.apply(5.0, false, false)
	# He plays the gait of a slower run at the model's own size: a shorter-looking stride.
	assert_float(tall_visual.blend_position).is_equal_approx(5.0 * 73.0 / 77.0, 0.0001)
	assert_float(plain_visual.blend_position).is_equal_approx(5.0, 0.0001)
	# The heavier width from #793 still applies on top.
	var heavy := _body(_data(PlayerData.Archetype.ANCHOR, 77, 320))
	var heavy_visual := heavy.get_node("Visual") as PlayerVisual
	assert_float(heavy_visual._rest.basis.get_scale().x).is_greater(heavy_visual._rest.basis.get_scale().y)


## Plays the run clips at `speed` on a body of `height_in` and returns how fast the planted
## foot slides along the ground, as a share of the speed (0 = no skate).
func _planted_slide_share(height_in: int, speed: float) -> float:
	var body := _body(_data(PlayerData.Archetype.HYBRID, height_in))
	var visual := body.get_node("Visual") as PlayerVisual
	visual.set_process(false)
	visual.set_physics_process(false)
	visual.transform = visual._rest
	var skeleton := visual.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var toe := skeleton.find_bone("LeftToes")
	var samples: Array[Vector3] = []
	for i in 180:
		visual.apply(speed, false, false)
		visual.animation_tree.advance(FRAME)
		var local := body.global_transform.affine_inverse() * skeleton.global_transform * skeleton.get_bone_global_pose(toe).origin
		# The body moves forward (+Z) at `speed`: the foot's ground position.
		samples.append(local + Vector3(0.0, 0.0, speed * FRAME * i))
	var lowest := INF
	for p in samples:
		lowest = minf(lowest, p.y)
	var slide := 0.0
	var planted := 0
	for i in range(1, samples.size()):
		if samples[i].y < lowest + 0.03 and samples[i - 1].y < lowest + 0.03:
			slide += Vector2(samples[i].x - samples[i - 1].x, samples[i].z - samples[i - 1].z).length() / FRAME
			planted += 1
	return slide / maxf(planted, 1) / speed


func test_a_bigger_or_smaller_body_skates_like_the_base_body_at_its_own_scale() -> void:
	# Drawn at scale s and run at speed v, the body plays the base gait of v / s, and its
	# feet cover s times the ground: the same share of slide as the base body at v / s.
	for height_in in [66, 77]:
		var s := PlayerLook.scale_for(_data(PlayerData.Archetype.HYBRID, height_in))
		for speed in [3.0, 5.0, 7.0]:
			assert_float(_planted_slide_share(height_in, speed)) \
					.is_equal_approx(_planted_slide_share(73, speed / s), 0.01)


func test_skin_tone_goes_on_the_head_and_the_dressed_body() -> void:
	var body := _body(_data(PlayerData.Archetype.HYBRID))
	var data := body.player_data
	data.skin_tone = 6
	Gear.dress(body, UniformColors.new(), 7)
	var head := body.find_child(PlayerLook.HEAD_MESH_NAME, true, false) as MeshInstance3D
	var body_mesh := body.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	for mesh: MeshInstance3D in [head, body_mesh]:
		var material := mesh.material_override as ShaderMaterial
		assert_object(material.get_shader_parameter("skin_color")).is_equal(_shown(6))
		assert_float(material.get_shader_parameter("skin_amount")).is_equal(1.0)
		assert_object(material.get_shader_parameter("skin_mask_texture")).is_same(PlayerLook.SKIN_MASK)
	# A new tone later reaches both without a re-dress, and reuses the head material.
	var head_material := head.material_override
	data.skin_tone = 1
	body.set_player_data(data)
	assert_object(head.material_override).is_same(head_material)
	assert_object((body_mesh.material_override as ShaderMaterial).get_shader_parameter("skin_color")) \
			.is_equal(_shown(1))


func test_an_undressed_body_keeps_its_painted_skin() -> void:
	var model := auto_free(MODEL.instantiate()) as Node3D
	PlayerLook.apply_skin(model, _data(PlayerData.Archetype.HYBRID))
	assert_object((model.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D).material_override).is_null()
	assert_object((model.find_child(PlayerLook.HEAD_MESH_NAME, true, false) as MeshInstance3D).material_override).is_not_null()


## The tone the shader gets: light tones dimmed toward light_skin_exposure.
func _shown(tone: int) -> Color:
	var c := PlayerData.SKIN_TONES[tone]
	var dim := lerpf(1.0, _tuning.light_skin_exposure, c.get_luminance())
	return Color(c.r * dim, c.g * dim, c.b * dim)


func test_lighter_tones_are_dimmed_more_and_keep_their_order() -> void:
	var last := INF
	for i in PlayerData.SKIN_TONES.size():
		var shown := _shown(i).get_luminance()
		assert_float(shown).is_less(last)
		assert_float(shown).is_less_equal(PlayerData.SKIN_TONES[i].get_luminance())
		last = shown
