class_name SettingsMenu
extends VBoxContainer

# Reusable settings block. One instance of this is built wherever settings need
# to appear (pause_menu.gd's "System" page, and main_menu.gd's new "Settings"
# button) so there is exactly one implementation to keep in sync, per the
# requirement that it be reachable from both places.
#
# Usage:
#   var menu := SettingsMenu.new()
#   menu.build(accent_color)
#   parent.add_child(menu)
#
# Minimal scope for this pass: Auto Mode, Skip Mode, Text Speed, Master Volume.
# Graphics/controls/accessibility options described in the doc are intentionally
# left out until we've agreed on scope for those; this only covers what's
# already implemented and working (DialogueManager's VN toggles + audio).

const LABEL_FONT := 22
const ROW_FONT := 20

var accent := Color.WHITE

func build(accent_color: Color) -> void:
	accent = accent_color
	add_theme_constant_override("separation", 14)
	for child in get_children():
		child.queue_free()

	var heading := Label.new()
	heading.text = "Settings"
	heading.add_theme_font_size_override("font_size", 30)
	heading.add_theme_color_override("font_color", accent)
	add_child(heading)

	_add_toggle("Auto Mode", "Advance dialogue automatically once a line finishes typing.",
		DialogueManager.auto_mode, func(on: bool):
			DialogueManager.auto_mode = on
			if on:
				DialogueManager.skip_mode = false
				_refresh())

	_add_toggle("Skip Mode", "Instantly advance through dialogue you've already read.",
		DialogueManager.skip_mode, func(on: bool):
			DialogueManager.skip_mode = on
			if on:
				DialogueManager.auto_mode = false
				_refresh())

	_add_slider("Text Speed", 0.25, 2.0, DialogueManager.text_speed_mult,
		func(v: float): DialogueManager.set_text_speed(v))

	_add_slider("Master Volume", 0.0, 1.0, Settings.master_volume,
		func(v: float): Settings.master_volume = v)

# Rebuilds the toggle rows so Auto/Skip stay visually mutually exclusive
# (turning one on turns the other off, since both can't usefully run together).
func _refresh() -> void:
	build(accent)

func _row(parent_container: Node = self) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	parent_container.add_child(row)
	return row

func _add_toggle(title: String, hint: String, value: bool, on_toggle: Callable) -> void:
	var row := _row()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 220
	label.add_theme_font_size_override("font_size", LABEL_FONT)
	row.add_child(label)

	var check := CheckButton.new()
	check.button_pressed = value
	check.toggled.connect(on_toggle)
	row.add_child(check)

	var desc := Label.new()
	desc.text = hint
	desc.add_theme_font_size_override("font_size", ROW_FONT - 4)
	desc.modulate.a = 0.7
	desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(desc)

func _add_slider(title: String, min_v: float, max_v: float, value: float, on_change: Callable) -> void:
	var row := _row()
	var label := Label.new()
	label.text = title
	label.custom_minimum_size.x = 220
	label.add_theme_font_size_override("font_size", LABEL_FONT)
	row.add_child(label)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = 0.01
	slider.value = value
	slider.custom_minimum_size.x = 220
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)

	var readout := Label.new()
	readout.text = "%d%%" % int(round((value - min_v) / (max_v - min_v) * 100.0))
	readout.custom_minimum_size.x = 50
	readout.add_theme_font_size_override("font_size", ROW_FONT)
	row.add_child(readout)

	slider.value_changed.connect(func(v: float):
		readout.text = "%d%%" % int(round((v - min_v) / (max_v - min_v) * 100.0))
		on_change.call(v))
