# gdUnit4 tests for the Molten Steel project theme (issue #794).
extends GdUnitTestSuite

const THEME_PATH := "res://assets/ui/theme/molten_steel_theme.tres"
const TOKENS_PATH := "res://data/ui/molten_steel_tokens.tres"
const MENU_SCENE := preload("res://scenes/menus/main_menu.tscn")


func _theme() -> Theme:
	return load(THEME_PATH) as Theme


func _tokens() -> MoltenSteelTokens:
	return load(TOKENS_PATH) as MoltenSteelTokens


func test_theme_is_the_project_theme() -> void:
	assert_str(str(ProjectSettings.get_setting("gui/theme/custom"))).is_equal(THEME_PATH)
	assert_object(ThemeDB.get_project_theme()).is_not_null()
	assert_str(ThemeDB.get_project_theme().resource_path).is_equal(THEME_PATH)


## The saved theme must match a fresh build from the tokens, so a token or
## builder change without re-running tools/ui/build_molten_steel_theme.gd fails.
func test_saved_theme_matches_a_fresh_build() -> void:
	var saved := _theme()
	var fresh := MoltenSteelThemeBuilder.build(_tokens())
	var problems: Array[String] = []
	_compare_themes(saved, fresh, problems)
	_compare_themes(fresh, saved, problems)
	assert_array(problems).is_empty()


func test_every_focusable_control_type_has_a_loud_focus_style() -> void:
	var th := _theme()
	for type in MoltenSteelThemeBuilder.BUTTON_TYPES + MoltenSteelThemeBuilder.OUTLINE_FOCUS_TYPES:
		var sb := th.get_stylebox(&"focus", type) as SteelPlateStyle
		assert_object(sb).override_failure_message("%s has no steel focus style" % type).is_not_null()
		if sb != null:
			assert_bool(sb.glow_px > 0.0 and sb.glow_color.a > 0.0) \
					.override_failure_message("%s focus does not glow" % type).is_true()
			assert_bool(sb.edge_px > 0.0 and sb.edge_color.a > 0.5) \
					.override_failure_message("%s focus has no bright rim" % type).is_true()
	for type: StringName in [&"TabBar", &"TabContainer"]:
		assert_object(th.get_stylebox(&"tab_focus", type) as SteelPlateStyle).is_not_null()


func test_focused_button_is_molten_and_brighter_than_the_rest() -> void:
	var th := _theme()
	var t := _tokens()
	var focus := th.get_stylebox(&"focus", &"Button") as SteelPlateStyle
	var normal := th.get_stylebox(&"normal", &"Button") as SteelPlateStyle
	assert_object(focus.fill).is_not_null()
	assert_str(focus.fill.colors[0].to_html(false)).is_equal(t.molten_top.to_html(false))
	assert_float(focus.fill.sample(0.5).get_luminance()).is_greater(normal.fill.sample(0.5).get_luminance() * 2.0)
	assert_str(th.get_color(&"font_focus_color", &"Button").to_html(false)).is_equal(t.chrome_white.to_html(false))
	# A toggled-on item is chrome, never the molten focus colour.
	var pressed := th.get_stylebox(&"pressed", &"Button") as SteelPlateStyle
	assert_float(pressed.fill.colors[0].s).is_less(0.1)


func test_tokens_match_the_art_bible() -> void:
	var t := _tokens()
	var expect := {
		"soot": "0d0e10", "steel_top": "4a5057", "steel_mid": "2b2f33", "steel_bottom": "1e2124",
		"rivet_silver": "a7adb2", "molten_top": "ff9a3c", "molten_mid": "e8590c", "molten_bottom": "9c2e00",
		"molten": "ff6a13", "molten_amber": "ffb000", "teal_mid": "0fa3b1",
	}
	for key: String in expect:
		var c: Color = t.get(key)
		assert_str(c.to_html(false)).override_failure_message("%s" % key).is_equal(expect[key])
	assert_float(rad_to_deg(atan(t.slant))).is_between(7.0, 9.0)


func test_fonts_are_the_three_ofl_faces_and_ship_their_licences() -> void:
	var th := _theme()
	assert_str((th.get_font(&"font", &"Button") as FontFile).resource_path).is_equal(MoltenSteelThemeBuilder.RUSSO_ONE)
	assert_str((th.get_font(&"font", MoltenSteel.SCORE) as FontFile).resource_path).is_equal(MoltenSteelThemeBuilder.BLACK_OPS_ONE)
	var body := th.default_font as FontVariation
	assert_object(body).is_not_null()
	assert_str(body.base_font.resource_path).is_equal(MoltenSteelThemeBuilder.OSWALD)
	assert_int(int(body.variation_opentype.values()[0])).is_equal(500)
	for f: String in ["RussoOne-OFL.txt", "BlackOpsOne-OFL.txt", "Oswald-OFL.txt"]:
		var text := FileAccess.get_file_as_string("res://assets/ui/fonts/licenses/" + f)
		assert_str(text).contains("SIL Open Font License")


func test_type_variations_exist() -> void:
	var th := _theme()
	for v: StringName in [MoltenSteel.HEADLINE, MoltenSteel.SCORE, MoltenSteel.MOLTEN, MoltenSteel.PROMPT]:
		assert_str(String(th.get_type_variation_base(v))).is_equal("Label")
	for v: StringName in [MoltenSteel.PLAIN_PANEL, MoltenSteel.PROMPT_BAR]:
		assert_str(String(th.get_type_variation_base(v))).is_equal("PanelContainer")
	assert_str(String(th.get_type_variation_base(MoltenSteel.TEAL_BUTTON))).is_equal("Button")


func test_style_button_gives_each_button_its_own_copies() -> void:
	var a := auto_free(Button.new()) as Button
	var b := auto_free(Button.new()) as Button
	a.add_theme_color_override(&"font_color", Color.RED)
	MoltenSteel.style_button(a)
	MoltenSteel.style_button(b)
	for state in MoltenSteel.BUTTON_STATES:
		var sa := a.get_theme_stylebox(state)
		assert_object(sa).is_instanceof(SteelPlateStyle)
		assert_object(sa).is_not_same(b.get_theme_stylebox(state))
		assert_object(sa).is_not_same(_theme().get_stylebox(state, &"Button"))
	assert_bool(a.has_theme_color_override(&"font_color")).is_false()
	(a.get_theme_stylebox(&"focus") as SteelPlateStyle).set_corner_radius_all(3)
	assert_float((b.get_theme_stylebox(&"focus") as SteelPlateStyle).chamfer_px).is_not_equal(3.0)
	assert_float((_theme().get_stylebox(&"focus", &"Button") as SteelPlateStyle).chamfer_px).is_not_equal(3.0)


func test_team_plate_carries_the_team_stripe() -> void:
	var plate := MoltenSteel.team_plate_style(Color("#E8590C"))
	assert_str(plate.stripe_color.to_html(false)).is_equal("e8590c")
	assert_float(plate.stripe_px).is_equal(_tokens().team_stripe_px)
	assert_bool(plate.rivets).is_true()


func test_tint_button_changes_only_that_buttons_resting_plate() -> void:
	var btn := auto_free(Button.new()) as Button
	MoltenSteel.style_button(btn)
	MoltenSteel.tint_button(btn, Color("#0FA3B1"))
	var fill := (btn.get_theme_stylebox(&"normal") as SteelPlateStyle).fill
	assert_str(fill.colors[1].to_html(false)).is_equal("0fa3b1")
	var shared := (_theme().get_stylebox(&"normal", &"Button") as SteelPlateStyle).fill
	assert_str(shared.colors[1].to_html(false)).is_not_equal("0fa3b1")


## The menus that were moved onto the theme keep their wrap-around focus and
## show the molten focus bar on whatever has focus.
func test_main_menu_buttons_use_the_theme_and_still_wrap() -> void:
	var menu := auto_free(MENU_SCENE.instantiate()) as Control
	add_child(menu)
	await await_idle_frame()
	var first: Button = menu.call(&"get_exhibition_button")
	assert_bool(first.has_focus()).is_true()
	var focus := first.get_theme_stylebox(&"focus") as SteelPlateStyle
	assert_object(focus).is_not_null()
	assert_float(focus.glow_px).is_greater(0.0)
	var top := first.get_node(first.get_focus_neighbor(SIDE_TOP)) as Button
	assert_bool(top.visible).is_true()
	assert_object(top).is_not_same(first)


# --- Theme comparison ---

func _compare_themes(a: Theme, b: Theme, problems: Array[String]) -> void:
	if a.default_font_size != b.default_font_size:
		problems.append("default_font_size")
	_compare_values(a.default_font, b.default_font, "default_font", problems)
	for type in a.get_type_list():
		if a.get_type_variation_base(type) != b.get_type_variation_base(type):
			problems.append("%s variation base" % type)
		for name in a.get_color_list(type):
			if not b.has_color(name, type) or not a.get_color(name, type).is_equal_approx(b.get_color(name, type)):
				problems.append("color %s/%s" % [type, name])
		for name in a.get_constant_list(type):
			if not b.has_constant(name, type) or a.get_constant(name, type) != b.get_constant(name, type):
				problems.append("constant %s/%s" % [type, name])
		for name in a.get_font_list(type):
			if not b.has_font(name, type):
				problems.append("font %s/%s" % [type, name])
			else:
				_compare_values(a.get_font(name, type), b.get_font(name, type), "font %s/%s" % [type, name], problems)
		for name in a.get_font_size_list(type):
			if not b.has_font_size(name, type) or a.get_font_size(name, type) != b.get_font_size(name, type):
				problems.append("font size %s/%s" % [type, name])
		for name in a.get_stylebox_list(type):
			if not b.has_stylebox(name, type):
				problems.append("stylebox %s/%s missing" % [type, name])
			else:
				_compare_values(a.get_stylebox(name, type), b.get_stylebox(name, type), "stylebox %s/%s" % [type, name], problems)


func _compare_values(a: Variant, b: Variant, where: String, problems: Array[String]) -> void:
	if a is Resource and b is Resource:
		var ra := a as Resource
		var rb := b as Resource
		if ra.get_class() != rb.get_class() or ra.get_script() != rb.get_script():
			problems.append("%s: class differs" % where)
			return
		if not ra.resource_path.is_empty() and not ra.resource_path.contains("::") \
				and not rb.resource_path.is_empty() and not rb.resource_path.contains("::"):
			if ra.resource_path != rb.resource_path:
				problems.append("%s: %s != %s" % [where, ra.resource_path, rb.resource_path])
			return
		for prop: Dictionary in ra.get_property_list():
			var pname: String = prop["name"]
			if not (int(prop["usage"]) & PROPERTY_USAGE_STORAGE) or pname.begins_with("resource_") or pname == "script":
				continue
			_compare_values(ra.get(pname), rb.get(pname), "%s.%s" % [where, pname], problems)
		return
	if a is float and b is float:
		if not is_equal_approx(a, b):
			problems.append("%s: %s != %s" % [where, a, b])
		return
	if a is Color and b is Color:
		if not (a as Color).is_equal_approx(b):
			problems.append("%s: %s != %s" % [where, a, b])
		return
	if typeof(a) != typeof(b) or a != b:
		if a is PackedColorArray and b is PackedColorArray and (a as PackedColorArray).size() == (b as PackedColorArray).size():
			for i in (a as PackedColorArray).size():
				if not (a[i] as Color).is_equal_approx(b[i]):
					problems.append("%s[%d]" % [where, i])
			return
		problems.append("%s: %s != %s" % [where, a, b])
