extends CanvasLayer

# Scrollable log of every line DialogueManager has shown, plus anything a
# scene logs directly with DialogueManager.record() — used by the trial,
# whose plain dialogue lines don't go through DialogueManager.next_line().
#
# Each hosting scene (main.gd, hallway_3d.gd, trial.gd) adds one of these
# as a child and can set:
#   allow_wheel    - whether mouse wheel up also opens it (off in the
#                    trial, since the wheel already switches evidence)
#   can_open_check - a Callable returning false to block opening right
#                    now (the trial blocks this during an active debate,
#                    the same way its pause menu already does)

const BG := Color(0.03, 0.03, 0.05, 0.95)
const ACCENT := Color(0.15, 0.85, 0.75)

var allow_wheel := true
var can_open_check: Callable = func() -> bool: return true

var panel: Panel
var scroll: ScrollContainer
var list: VBoxContainer
var was_paused := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 15
	_build()
	panel.visible = false
	DialogueManager.history_changed.connect(func():
		if panel.visible:
			_refresh())

func _build() -> void:
	panel = Panel.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_right = -60
	panel.offset_top = 40
	panel.offset_bottom = -40
	var style := StyleBoxFlat.new()
	style.bg_color = BG
	style.border_color = ACCENT
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var heading := Label.new()
	heading.text = "Dialogue History"
	heading.add_theme_font_size_override("font_size", 32)
	heading.add_theme_color_override("font_color", ACCENT)
	column.add_child(heading)
	column.add_child(HSeparator.new())

	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)

	var footer := Label.new()
	footer.text = "H: close     Mouse wheel / arrows: scroll"
	footer.add_theme_font_size_override("font_size", 16)
	footer.modulate.a = 0.6
	column.add_child(footer)

func _refresh() -> void:
	for child in list.get_children():
		list.remove_child(child)
		child.queue_free()
	for entry in DialogueManager.history:
		var row := RichTextLabel.new()
		row.bbcode_enabled = true
		row.fit_content = true
		row.scroll_active = false
		row.add_theme_font_size_override("normal_font_size", 22)
		var speaker: String = entry["speaker"]
		var prefix := ("[b]%s:[/b]  " % speaker) if speaker != "" else ""
		row.text = prefix + TextBox.markup(str(entry["text"]), speaker)
		row.add_theme_color_override("default_color", TextBox.color_for(entry))
		list.add_child(row)

func toggle() -> void:
	if panel.visible:
		close()
	else:
		open()

func open() -> void:
	if not can_open_check.call():
		return
	_refresh()
	panel.visible = true
	was_paused = get_tree().paused
	get_tree().paused = true
	await get_tree().process_frame
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)

func close() -> void:
	panel.visible = false
	get_tree().paused = was_paused

func _input(event: InputEvent) -> void:
	var blocked_elsewhere := get_tree().paused and not panel.visible
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_H:
		if panel.visible:
			close()
			get_viewport().set_input_as_handled()
		elif not blocked_elsewhere:
			open()
			get_viewport().set_input_as_handled()
		return
	if panel.visible or blocked_elsewhere or not allow_wheel:
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		open()
		get_viewport().set_input_as_handled()
