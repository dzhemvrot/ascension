extends CanvasLayer

var panel: Control
var list: ItemList
var title_label: Label
var desc_label: Label

func _ready() -> void:
	# ALWAYS = this menu keeps working while the game is paused
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build()
	panel.visible = false
	GameState.evidence_added.connect(func(_item): _refresh())

func _build() -> void:
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)

	# Dark see-through background
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.85)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(dim)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 80)
	margin.add_theme_constant_override("margin_right", 80)
	margin.add_theme_constant_override("margin_top", 50)
	margin.add_theme_constant_override("margin_bottom", 50)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)

	var heading := Label.new()
	heading.text = "PAUSED"
	heading.add_theme_font_size_override("font_size", 48)
	column.add_child(heading)

	# Tabs (only Evidence for now, more can be added later)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(tabs)

	var evidence_tab := HBoxContainer.new()
	evidence_tab.name = "Evidence"
	evidence_tab.add_theme_constant_override("separation", 20)
	tabs.add_child(evidence_tab)

	list = ItemList.new()
	list.custom_minimum_size = Vector2(350, 0)
	list.add_theme_font_size_override("font_size", 24)
	list.item_selected.connect(_on_item_selected)
	evidence_tab.add_child(list)

	var details := VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	evidence_tab.add_child(details)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 32)
	details.add_child(title_label)

	desc_label = Label.new()
	desc_label.add_theme_font_size_override("font_size", 24)
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.add_child(desc_label)

	# Buttons
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	column.add_child(buttons)

	_add_button(buttons, "Resume", _toggle)
	_add_button(buttons, "Main Menu", _on_main_menu)

func _add_button(parent: Node, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(220, 55)
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(action)
	parent.add_child(button)

func _refresh() -> void:
	list.clear()
	title_label.text = ""
	desc_label.text = ""
	if GameState.evidence.is_empty():
		desc_label.text = "No evidence collected yet."
		return
	for item in GameState.evidence:
		list.add_item(item["title"])

func _on_item_selected(index: int) -> void:
	var item = GameState.evidence[index]
	title_label.text = item["title"]
	desc_label.text = item["description"]

func _toggle() -> void:
	var opening := not panel.visible
	panel.visible = opening
	get_tree().paused = opening
	if opening:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_refresh()
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_ESCAPE:
		_toggle()
		get_viewport().set_input_as_handled()
