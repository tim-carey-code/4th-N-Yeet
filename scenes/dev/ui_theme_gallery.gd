# Every Molten Steel control and variation on one screen (issue #794), for
# checking the theme and as a reference for the menu rebuilds (#795-#797).
# Run it with: godot --path . res://scenes/dev/ui_theme_gallery.tscn
extends Control

const WRECKERS := Color("#E8590C")
const BANDITS := Color("#0FA3B1")


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = MoltenSteel.TOKENS.soot
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(side, 28)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override(&"separation", 14)
	margin.add_child(root)

	var title := _label("4TH N YEET", MoltenSteel.HEADLINE, 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override(&"separation", 24)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(cols)

	var menu := VBoxContainer.new()
	menu.custom_minimum_size.x = 380
	menu.add_theme_constant_override(&"separation", 10)
	cols.add_child(menu)
	var buttons: Array[Control] = []
	for text: String in ["PLAY NOW", "FRANCHISE", "PRACTICE", "SETTINGS"]:
		var b := Button.new()
		b.text = text
		b.custom_minimum_size.y = 52
		b.add_theme_font_size_override(&"font_size", 26)
		menu.add_child(b)
		buttons.append(b)
	var toggled := Button.new()
	toggled.text = "SELECTED (TOGGLED)"
	toggled.toggle_mode = true
	toggled.button_pressed = true
	toggled.custom_minimum_size.y = 44
	menu.add_child(toggled)
	buttons.append(toggled)
	var off := Button.new()
	off.text = "DISABLED"
	off.disabled = true
	off.custom_minimum_size.y = 44
	menu.add_child(off)
	var teal := Button.new()
	teal.text = "BANDITS (TEAL FOCUS)"
	teal.theme_type_variation = MoltenSteel.TEAL_BUTTON
	teal.custom_minimum_size.y = 44
	menu.add_child(teal)
	buttons.append(teal)
	FocusWrap.wrap_vertical(buttons)

	var mid := VBoxContainer.new()
	mid.add_theme_constant_override(&"separation", 10)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(mid)
	var tabs := TabBar.new()
	for t: String in ["RUN", "SHORT", "DEEP", "TRICK"]:
		tabs.add_tab(t)
	mid.add_child(tabs)
	var check := CheckBox.new()
	check.text = "Screen shake"
	check.button_pressed = true
	mid.add_child(check)
	var opt := OptionButton.new()
	for t: String in ["Rookie", "Pro", "All-Pro"]:
		opt.add_item(t)
	opt.select(1)
	mid.add_child(opt)
	var slider := HSlider.new()
	slider.value = 65
	mid.add_child(slider)
	var bar := ProgressBar.new()
	bar.value = 70
	mid.add_child(bar)
	var edit := LineEdit.new()
	edit.text = "Player name"
	mid.add_child(edit)
	var labels := HBoxContainer.new()
	labels.add_theme_constant_override(&"separation", 18)
	labels.add_child(_label("14", MoltenSteel.SCORE, 48))
	labels.add_child(_label("3RD & 7", MoltenSteel.MOLTEN, 32))
	labels.add_child(_label("Body text", &"", 18))
	mid.add_child(labels)

	var side := VBoxContainer.new()
	side.add_theme_constant_override(&"separation", 18)
	side.custom_minimum_size.x = 250
	cols.add_child(side)
	for pair: Array in [["WRECKERS", WRECKERS], ["BANDITS", BANDITS]]:
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override(&"panel", MoltenSteel.team_plate_style(pair[1]))
		var l := _label(pair[0], &"", 30)
		l.add_theme_font_override(&"font", load(MoltenSteelThemeBuilder.RUSSO_ONE) as Font)
		l.add_theme_color_override(&"font_color", pair[1])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.y = 90
		plate.add_child(l)
		side.add_child(plate)

	var prompts := PanelContainer.new()
	prompts.theme_type_variation = MoltenSteel.PROMPT_BAR
	prompts.add_child(_label("A  SELECT      B  BACK      Y  SWAP TEAMS", MoltenSteel.PROMPT, 20))
	root.add_child(prompts)
	buttons[0].grab_focus()
	UiFx.slam_in(menu)


func _label(text: String, variation: StringName, px: int) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_font_size_override(&"font_size", px)
	return l
