class_name SaveMenu
extends VBoxContainer

# The list of 10 slots.
# In the pause menu it has Save and Load. On the main menu it only has Load.

var host: Node                  # the hallway, or null on the main menu
var confirm_slot := 0           # slot waiting for a second click before overwriting

func build(hallway: Node = null) -> void:
	host = hallway
	add_theme_constant_override("separation", 8)
	_refresh()

func _refresh() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	var heading := Label.new()
	heading.text = "Save / Load" if host else "Load Game"
	heading.add_theme_font_size_override("font_size", 30)
	add_child(heading)

	if host and not SaveManager.can_save(host):
		var note := Label.new()
		note.text = "Can't save at this exact moment. Close the menu, wait a second, then try again."
		add_child(note)

	for slot in range(1, SaveManager.SLOTS + 1):
		var data := SaveManager.read(slot)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		add_child(row)

		var label := Label.new()
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 20)
		if data.is_empty():
			label.text = "Slot %d:  empty" % slot
		else:
			label.text = "Slot %d:  %s, %d evidence, %s" % [slot, data["place"], data["evidence"].size(), data["time"]]
		row.add_child(label)

		if host:
			var title := "Overwrite?" if confirm_slot == slot else "Save"
			var save_button := _button(row, title, _save.bind(slot, not data.is_empty()))
			save_button.disabled = not SaveManager.can_save(host)
		_button(row, "Load", _load.bind(slot)).disabled = data.is_empty()

func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.x = 130
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _save(slot: int, used: bool) -> void:
	if used and confirm_slot != slot:
		confirm_slot = slot
	else:
		confirm_slot = 0
		SaveManager.save(slot, host)
	_refresh.call_deferred()

func _load(slot: int) -> void:
	SaveManager.load_slot(slot, get_tree())

# Pop-up window used by the main menu
static func open_window(parent: Control) -> void:
	var window := PanelContainer.new()
	window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 60)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.1)
	style.set_content_margin_all(24)
	window.add_theme_stylebox_override("panel", style)
	parent.add_child(window)

	var column := VBoxContainer.new()
	window.add_child(column)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var menu := SaveMenu.new()
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.build()
	scroll.add_child(menu)
	var back := Button.new()
	back.text = "Back"
	back.pressed.connect(window.queue_free)
	column.add_child(back)
