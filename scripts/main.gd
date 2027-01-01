extends Control

var speaker_label: Label
var text_label: RichTextLabel

var portrait: ColorRect
var portrait_label: Label
var portrait_pic: TextureRect

var typing_tween: Tween
var is_typing := false
var scene_finished := false
var history_view: CanvasLayer

func _ready():
	_build_layout()
	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.dialogue_finished.connect(_on_finished)
	DialogueManager.load_dialogue(str(Story.phase().get("dialogue", "res://data/intro.json")))
	DialogueManager.next_line()
	SaveManager.setup_vn(self)
	history_view = preload("res://scripts/dialogue_history.gd").new()
	add_child(history_view)

func _input(event):
	if event is InputEventMouseButton \
			and event.button_index == MOUSE_BUTTON_LEFT \
			and event.pressed:
		_on_click()

func _on_click() -> void:
	if scene_finished:
		return
	if is_typing:
		_finish_typing()
	else:
		DialogueManager.next_line()

func _finish_typing() -> void:
	if typing_tween:
		typing_tween.kill()
	text_label.visible_ratio = 1.0
	is_typing = false
	DialogueManager.notify_line_finished_typing()

func _start_typing(text: String) -> void:
	text_label.visible_ratio = 0.0
	is_typing = true
	if typing_tween:
		typing_tween.kill()
	typing_tween = create_tween()
	typing_tween.tween_property(text_label, "visible_ratio", 1.0, DialogueManager.typing_duration(text))
	typing_tween.finished.connect(func():
		is_typing = false
		DialogueManager.notify_line_finished_typing())

func _build_layout() -> void:
	# The old nodes in main.tscn are no longer used
	for old in get_children():
		old.visible = false

	# Placeholder background
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.14, 0.2)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Placeholder portrait (colored rectangle with the name on it)
	portrait = ColorRect.new()
	portrait.anchor_left = 0.5
	portrait.anchor_right = 0.5
	portrait.anchor_top = 0.05
	portrait.anchor_bottom = 1.75      # close-up: the legs are below the screen
	portrait.offset_left = -400
	portrait.offset_right = 400
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portrait)

	portrait_label = Label.new()
	portrait_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait_label.add_theme_font_size_override("font_size", 32)
	portrait.add_child(portrait_label)

	portrait_pic = TextureRect.new()
	portrait_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(portrait_pic)

	var box := TextBox.new()
	add_child(box)
	speaker_label = box.name_label
	text_label = box.body

func _on_line_shown(speaker, text):
	speaker_label.text = speaker
	text_label.text = TextBox.markup(text, speaker)
	text_label.add_theme_color_override("default_color", TextBox.color_for(DialogueManager.current_line))
	_start_typing(text)
	# Asahi is the narrator, so he gets no portrait. Same when nobody is speaking.
	if speaker == "Asahi" or speaker == "":
		portrait.visible = false
		return
	var art: Texture2D = Assets.sprite(speaker, DialogueManager.current_line.get("emotion", "idle"))
	portrait_pic.texture = TextBox.trimmed(art) if art else null
	portrait.color = Color.TRANSPARENT if art else Cast.color_of(speaker)
	portrait_label.text = "" if art else speaker
	portrait.visible = true

func _on_finished():
	scene_finished = true
	Story.advance()
