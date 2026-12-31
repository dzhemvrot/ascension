extends Control

var settings_panel: PanelContainer

func _ready() -> void:
	Music.play("res://music/Daily Life – Ordinary Days.mp3")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_menu()
	_build_settings_panel()

func _build_menu() -> void:
	# Dark background
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.08, 0.12)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Keeps everything centered on screen
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)

	var title := Label.new()
	title.text = "ASCENSION"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Project Ascension: Null"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 24)
	column.add_child(subtitle)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 40)
	column.add_child(spacer)

	_add_button(column, "New Game", _on_new_game)
	_add_button(column, "Load Game", func(): SaveMenu.open_window(self))
	_add_button(column, "Settings", _open_settings)
	_add_button(column, "Quit", _on_quit)

func _add_button(parent: Node, label: String, action: Callable) -> void:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(300, 60)
	button.add_theme_font_size_override("font_size", 28)
	button.pressed.connect(action)
	parent.add_child(button)

# Same SettingsMenu block the pause menu's "System" page uses, so toggling
# text speed or master volume here carries over into a game you then start.
func _build_settings_panel() -> void:
	settings_panel = PanelContainer.new()
	settings_panel.set_anchors_preset(Control.PRESET_CENTER)
	settings_panel.offset_left = -260
	settings_panel.offset_right = 260
	settings_panel.offset_top = -220
	settings_panel.offset_bottom = 220
	settings_panel.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.1, 0.97)
	style.border_color = Color(0.15, 0.85, 0.75)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(24)
	settings_panel.add_theme_stylebox_override("panel", style)
	add_child(settings_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	settings_panel.add_child(column)

	var settings := SettingsMenu.new()
	settings.build(Color(0.15, 0.85, 0.75))
	column.add_child(settings)

	var back := Button.new()
	back.text = "Back"
	back.add_theme_font_size_override("font_size", 22)
	back.pressed.connect(func(): settings_panel.visible = false)
	column.add_child(back)

func _open_settings() -> void:
	settings_panel.visible = true

func _on_new_game() -> void:
	GameState.reset()
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_quit() -> void:
	get_tree().quit()
