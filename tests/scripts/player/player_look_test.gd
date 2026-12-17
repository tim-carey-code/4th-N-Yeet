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


func _lean_of(body: Node) -> float:
	var mesh := body.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	return mesh.get_blend_shape_value(mesh.find_blend_shape_by_name(PlayerLook.LEAN_SHAPE))


func test_body_types_slim_the_body_from_speedster_to_big_man() -> void:
	var speedster := _body(_data(PlayerData.Archetype.SPEEDSTER, 70, 185))
	var big_man := _body(_data(PlayerData.Archetype.ANCHOR, 76, 320))
	assert_float(_lean_of(speedster)).is_equal_approx(_tuning.lean_by_body_type[PlayerLook.BodyType.SPEEDSTER], 0.0001)
	assert_float(_lean_of(big_man)).is_equal(0.0)
	var leans := _tuning.lean_by_body_type
	for i in range(1, PlayerLook.BodyType.size()):
		assert_float(leans[i]).is_less_equal(leans[i - 1])
	assert_float(leans[PlayerLook.BodyType.SPEEDSTER]).is_greater(leans[PlayerLook.BodyType.BIG_MAN])


func test_the_body_shape_survives_dressing_for_a_team() -> void:
	var body := _body(_data(PlayerData.Archetype.SPEEDSTER, 70, 185))
	Gear.dress(body, UniformColors.new(), 12)
	var mesh := body.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D
	assert_bool(mesh.mesh.has_meta("numbered")).is_true()
	assert_float(_lean_of(body)).is_equal_approx(_tuning.lean_by_body_type[PlayerLook.BodyType.SPEEDSTER], 0.0001)


func test_the_lean_shape_slims_the_body_but_keeps_hands_and_feet() -> void:
	var model: Node = auto_free(MODEL.instantiate())
	var mesh := (model.find_child(JerseyMaterial.BODY_MESH_NAME, true, false) as MeshInstance3D).mesh as ArrayMesh
	var index := -1
	for i in mesh.get_blend_shape_count():
		if mesh.get_blend_shape_name(i) == PlayerLook.LEAN_SHAPE:
			index = i
	assert_int(index).is_not_equal(-1)
	var shape: Array = mesh.surface_get_blend_shape_arrays(0)[index]
	var rest: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var lean: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
	var widest := 0.0
	var widest_lean := 0.0
	var hand_move := 0.0
	var foot_move := 0.0
	for i in rest.size():
		var p := rest[i]
		# Godot keeps blend shapes as whole positions, not offsets.
		var moved := (lean[i] - p).length()
		if p.y > 1.0 and p.y < 1.3 and absf(p.x) < 0.3:  # the torso
			widest = maxf(widest, absf(p.x))
			widest_lean = maxf(widest_lean, absf(lean[i].x))
		if absf(p.x) > 0.85:  # hands, T-pose
			hand_move = maxf(hand_move, moved)
		if p.y < 0.08:  # feet
			foot_move = maxf(foot_move, moved)
	assert_float(widest_lean).is_less(widest - 0.01)
	assert_float(hand_move).is_less(0.005)
	assert_float(foot_move).is_less(0.005)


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


func _slot_meshes(body: Node) -> Array[Node]:
	var slot := body.find_child(PlayerLook.HEAD_SLOT_NAME, true, false)
	return slot.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()) if slot != null else []


func test_every_hair_style_and_headwear_has_a_fitted_piece_on_the_head_bone() -> void:
	for style in PlayerData.HairStyle.values():
		var expect_piece: bool = style != PlayerData.HairStyle.BUZZ and style != PlayerData.HairStyle.BALD
		assert_bool(_tuning.hair_pieces[style] != null).is_equal(expect_piece)
	for wear in PlayerData.Headwear.values():
		assert_bool(_tuning.headwear_pieces[wear] != null).is_equal(wear != PlayerData.Headwear.NONE)
	var data := _data(PlayerData.Archetype.FIELD_GENERAL)
	data.headwear = PlayerData.Headwear.CAP
	var body := _body(data)
	var slot := body.find_child(PlayerLook.HEAD_SLOT_NAME, true, false) as BoneAttachment3D
	assert_object(slot).is_not_null()
	assert_str(String(slot.bone_name)).is_equal("Head")
	assert_int(_slot_meshes(body).size()).is_equal(1)


func test_headwear_hides_the_hair_style_except_a_headband() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	data.hair_style = PlayerData.HairStyle.AFRO
	var body := _body(data)
	assert_int(_slot_meshes(body).size()).is_equal(1)
	data.headwear = PlayerData.Headwear.BEANIE
	body.set_player_data(data)
	assert_int(_slot_meshes(body).size()).is_equal(1)
	data.headwear = PlayerData.Headwear.HEADBAND
	body.set_player_data(data)
	assert_int(_slot_meshes(body).size()).is_equal(2)
	data.hair_style = PlayerData.HairStyle.BUZZ
	data.headwear = PlayerData.Headwear.NONE
	body.set_player_data(data)
	assert_int(_slot_meshes(body).size()).is_equal(0)
	# The short base hair always stays as the scalp.
	assert_bool((body.find_child(PlayerLook.HAIR_MESH_NAME, true, false) as MeshInstance3D).visible).is_true()


func test_a_backwards_cap_has_its_brim_at_the_back() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	data.headwear = PlayerData.Headwear.CAP
	var forward := _brim_side(_slot_meshes(_body(data))[0] as MeshInstance3D)
	data.headwear = PlayerData.Headwear.CAP_BACKWARDS
	var back := _brim_side(_slot_meshes(_body(data))[0] as MeshInstance3D)
	# The face looks down +Z in the model's rest space.
	assert_float(forward).is_greater(0.03)
	assert_float(back).is_less(-0.03)


## The Z offset of the vertex farthest from the cap's mean along Z: the brim tip, since
## the crown is round and the brim sticks out on one side.
func _brim_side(mesh: MeshInstance3D) -> float:
	var verts: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var mean := 0.0
	for v in verts:
		mean += v.z
	mean /= verts.size()
	var far := 0.0
	for v in verts:
		if absf(v.z - mean) > absf(far):
			far = v.z - mean
	return far


func test_headwear_wears_team_colours_and_hair_the_hair_colour() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	data.headwear = PlayerData.Headwear.CAP
	data.hair_style = PlayerData.HairStyle.DREADS
	data.hair_color = 4
	var body := _body(data)
	var kit := UniformColors.new()
	kit.primary = Color.RED
	kit.secondary = Color.YELLOW
	kit.trim = Color.WHITE
	Gear.dress(body, kit, 3)
	var cap := _slot_meshes(body)[0] as MeshInstance3D
	var cap_tint := _tuning.headwear_pieces[PlayerData.Headwear.CAP].tint
	var expected: Color = {HeadPiece.Tint.TEAM_PRIMARY: kit.primary, HeadPiece.Tint.TEAM_SECONDARY: kit.secondary,
			HeadPiece.Tint.TEAM_TRIM: kit.trim}[cap_tint]
	assert_object((cap.material_override as ShaderMaterial).get_shader_parameter("primary_color")).is_equal(expected)
	# A piece put on after the dress still gets the team's colours.
	data.headwear = PlayerData.Headwear.HEADBAND
	body.set_player_data(data)
	var meshes := _slot_meshes(body)
	assert_int(meshes.size()).is_equal(2)
	var dreads := meshes[0] as MeshInstance3D
	assert_object((dreads.material_override as ShaderMaterial).get_shader_parameter("primary_color")) \
			.is_equal(PlayerData.HAIR_COLORS[4])
	var band := meshes[1] as MeshInstance3D
	assert_object((band.material_override as ShaderMaterial).get_shader_parameter("primary_color")).is_not_equal(Color(0.8, 0.8, 0.8))


func test_a_bald_player_has_skin_where_the_short_hair_was() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	data.hair_style = PlayerData.HairStyle.BALD
	data.skin_tone = 5
	var body := _body(data)
	var hair := body.find_child(PlayerLook.HAIR_MESH_NAME, true, false) as MeshInstance3D
	assert_object((hair.material_override as ShaderMaterial).get_shader_parameter("primary_color")) \
			.is_equal(PlayerLook.shown_skin(data))


func test_a_mohawk_has_shaved_sides_unless_covered() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	data.hair_style = PlayerData.HairStyle.MOHAWK
	data.skin_tone = 2
	data.hair_color = 3
	var body := _body(data)
	var hair := body.find_child(PlayerLook.HAIR_MESH_NAME, true, false) as MeshInstance3D
	var buzz: Color = (hair.material_override as ShaderMaterial).get_shader_parameter("primary_color")
	assert_object(buzz).is_equal(PlayerLook.shown_skin(data).lerp(PlayerData.HAIR_COLORS[3], _tuning.shaved_hair_mix))
	# A buzz between skin and hair, not bare skin.
	assert_object(buzz).is_not_equal(PlayerLook.shown_skin(data))
	data.headwear = PlayerData.Headwear.BEANIE
	body.set_player_data(data)
	assert_object((hair.material_override as ShaderMaterial).get_shader_parameter("primary_color")) \
			.is_equal(PlayerData.HAIR_COLORS[3])


func _head(body: Node) -> MeshInstance3D:
	return body.find_child(PlayerLook.HEAD_MESH_NAME, true, false) as MeshInstance3D


func test_every_face_is_a_skinned_head_on_the_base_skeleton() -> void:
	var model := auto_free(MODEL.instantiate()) as Node3D
	var skeleton := model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	for id in range(1, PlayerData.Face.size()):
		var face := _tuning.faces[id]
		var parts := PlayerLook._face_parts(face)
		assert_int(parts.size()).is_equal(2)
		var mesh := parts[0] as Mesh
		var skin := parts[1] as Skin
		assert_object(skin).is_not_null()
		# Every bind is a real bone (a "neutral_bone" means unweighted vertices).
		for i in skin.get_bind_count():
			assert_int(skeleton.find_bone(skin.get_bind_name(i))).is_greater_equal(0)
		var names: Array[String] = []
		for i in mesh.get_surface_count():
			names.append(mesh.surface_get_material(i).resource_name)
		assert_array(names).contains([HeadFace.ATLAS_SURFACE])
		assert_int(mesh.get_surface_count()).is_equal(2)


func test_a_face_swaps_the_head_and_its_skin_tone_follows() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	data.face = PlayerData.Face.BEARD
	data.skin_tone = 6
	var body := _body(data)
	Gear.dress(body, UniformColors.new(), 7)
	var head := _head(body)
	var face := _tuning.faces[PlayerData.Face.BEARD]
	assert_object(head.mesh).is_same(PlayerLook._face_parts(face)[0])
	assert_object(head.material_override).is_null()
	assert_bool((body.find_child(PlayerLook.HAIR_MESH_NAME, true, false) as Node3D).visible).is_false()
	for i in head.mesh.get_surface_count():
		var material := head.get_surface_override_material(i) as ShaderMaterial
		assert_object(material.get_shader_parameter("skin_color")).is_equal(_shown(6))
		var atlas := head.mesh.surface_get_material(i).resource_name == HeadFace.ATLAS_SURFACE
		assert_object(material.get_shader_parameter("skin_mask_texture")) \
				.is_same(PlayerLook.SKIN_MASK if atlas else face.skin_mask)
		assert_float(material.get_shader_parameter("skin_reference")) \
				.is_equal(_tuning.skin_reference if atlas else face.skin_reference)


func test_back_to_the_base_face_restores_the_base_head() -> void:
	var data := _data(PlayerData.Archetype.HYBRID)
	var body := _body(data)
	var head := _head(body)
	var base_mesh := head.mesh
	var base_skin := head.skin
	data.face = PlayerData.Face.CLEAN
	body.set_player_data(data)
	assert_object(head.mesh).is_not_same(base_mesh)
	data.face = PlayerData.Face.BASE
	body.set_player_data(data)
	assert_object(head.mesh).is_same(base_mesh)
	assert_object(head.skin).is_same(base_skin)
	assert_object(head.material_override).is_not_null()
	assert_object(head.get_surface_override_material(0)).is_null()
	assert_bool((body.find_child(PlayerLook.HAIR_MESH_NAME, true, false) as Node3D).visible).is_true()

