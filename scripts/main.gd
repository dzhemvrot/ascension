extends Control

var speaker_label: Label
var text_label: RichTextLabel
var box: TextBox

var portrait: ColorRect
var background: ColorRect
var background_tween: Tween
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
	DialogueManager.typing_finished.connect(_on_typing_finished)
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
	DialogueManager.finish_typing(text_label)

func _start_typing(text: String) -> void:
	is_typing = true
	DialogueManager.start_typing(text_label, text)

func _on_typing_finished() -> void:
	is_typing = false

func _build_layout() -> void:
	# The old nodes in main.tscn are no longer used
	for old in get_children():
		old.visible = false

	# The canonical opening begins on a white ceiling. A dedicated ceiling CG
	# can replace this plain-color fallback when the artwork is added.
	background = ColorRect.new()
	var is_prologue_opening := Story.chapter == 0 and Story.step == 0
	background.color = Color.WHITE if is_prologue_opening else Color(0.12, 0.14, 0.2)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	# Eye-opening reveal: begin in darkness and gradually reveal the ceiling.
	if is_prologue_opening:
		var opening_overlay := ColorRect.new()
		opening_overlay.color = Color.BLACK
		opening_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		opening_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(opening_overlay)
		var opening_tween := create_tween()
		opening_tween.tween_property(opening_overlay, "modulate:a", 0.0, 1.1)
		opening_tween.tween_callback(opening_overlay.queue_free)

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
	portrait.visible = false
	portrait.color = Color.TRANSPARENT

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

	box = TextBox.new()
	box.visible = false
	add_child(box)
	box.slide_in(0.35)   # waits for the scene fade to clear
	speaker_label = box.name_label
	text_label = box.body

func _on_line_shown(speaker, text):
	var line: Dictionary = DialogueManager.current_line
	if line.has("background_color"):
		_transition_background(Color.from_string(str(line["background_color"]), Color.BLACK),
			float(line.get("background_fade", 0.0)))
	speaker_label.text = line.get("name", speaker)
	text_label.text = TextBox.markup(text, speaker, bool(line.get("thought", false)))
	text_label.add_theme_color_override("default_color", TextBox.color_for(line))
	_start_typing(text)
	var cue := SpriteCue.resolve(DialogueManager.lines, DialogueManager.index - 1)
	_show_portrait(cue["who"], cue["emotion"])

func _transition_background(target: Color, duration: float) -> void:
	if not is_instance_valid(background):
		return
	if background_tween and background_tween.is_valid():
		background_tween.kill()
	background_tween = create_tween()
	if duration <= 0.0:
		background.color = target
	else:
		background_tween.tween_property(background, "color", target, duration)

func _show_portrait(who: String, emotion: String) -> void:
	var art: Texture2D = Assets.sprite(who, emotion) if who != "" else null
	if art == null:
		who = ""
	if who == shown_who:
		if art:
			portrait_pic.texture = TextBox.trimmed(art)
		return
	shown_who = who
	if portrait_tween and portrait_tween.is_valid():
		portrait_tween.kill()
	portrait_tween = create_tween()
	if portrait.visible:
		portrait_tween.tween_property(portrait, "modulate:a", 0.0, PORTRAIT_FADE)
	if art:
		portrait_tween.tween_callback(func():
			portrait_pic.texture = TextBox.trimmed(art)
			portrait_label.text = ""
			portrait.modulate.a = 0.0
			portrait.visible = true)
		portrait_tween.tween_property(portrait, "modulate:a", 1.0, PORTRAIT_FADE)
	else:
		portrait_tween.tween_callback(portrait.hide)

func _on_finished():
	scene_finished = true
	_show_portrait("", "idle")
	box.slide_out()
	await box.slide.finished
	Story.advance()

const SpriteCue := preload("res://scripts/sprite_cue.gd")
const PORTRAIT_FADE := 0.25
var shown_who := ""
var portrait_tween: Tween
