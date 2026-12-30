extends Control

@onready var speaker_label = $SpeakerLabel
@onready var text_label = $TextLabel
@onready var next_button = $NextButton

var portrait: ColorRect
var portrait_label: Label
var portrait_pic: TextureRect

# Typing speed: seconds per letter. Smaller = faster.
const SECONDS_PER_CHARACTER := 0.03

var typing_tween: Tween
var is_typing := false
var scene_finished := false

# Placeholder colors for each speaker. Add more here later.
var speaker_colors := {
	"Hiyori": Color(0.85, 0.5, 0.2),
	"???": Color(0.4, 0.4, 0.4),
	"Kaito": Color(0.2, 0.45, 0.75),
	"Akira": Color(0.75, 0.2, 0.25),
}

func _ready():
	_build_layout()
	next_button.visible = false  # Not needed anymore, we click instead
	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.dialogue_finished.connect(_on_finished)
	DialogueManager.load_dialogue("res://data/intro.json")
	DialogueManager.next_line()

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

func _start_typing(text: String) -> void:
	text_label.text = text
	text_label.visible_ratio = 0.0
	is_typing = true
	if typing_tween:
		typing_tween.kill()
	typing_tween = create_tween()
	typing_tween.tween_property(text_label, "visible_ratio", 1.0, text.length() * SECONDS_PER_CHARACTER)
	typing_tween.finished.connect(func(): is_typing = false)

func _place(node: Control, left: float, top: float, right: float, bottom: float) -> void:
	node.anchor_left = 0.0
	node.anchor_right = 1.0
	node.anchor_top = 1.0
	node.anchor_bottom = 1.0
	node.offset_left = left
	node.offset_top = top
	node.offset_right = right
	node.offset_bottom = bottom

func _build_layout() -> void:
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
	portrait.anchor_top = 0.0
	portrait.anchor_bottom = 1.0
	portrait.offset_left = -120
	portrait.offset_right = 120
	portrait.offset_top = 60
	portrait.offset_bottom = -260
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(portrait)

	portrait_label = Label.new()
	portrait_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	portrait_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	portrait_label.add_theme_font_size_override("font_size", 32)
	portrait.add_child(portrait_label)
	
	# in _build_layout(), after creating portrait_label:
	portrait_pic = TextureRect.new()
	portrait_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	portrait_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.add_child(portrait_pic)

	# Dark box behind the text
	var box := Panel.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_place(box, 40, -240, -40, -20)

	# Put background, portrait and box behind the text
	move_child(bg, 0)
	move_child(portrait, 1)
	move_child(box, 2)

	# Speaker name
	_place(speaker_label, 70, -225, -70, -190)
	speaker_label.add_theme_font_size_override("font_size", 30)

	# Main text
	_place(text_label, 70, -180, -70, -30)
	text_label.add_theme_font_size_override("font_size", 26)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

func _on_line_shown(speaker, text):
	speaker_label.text = speaker
	_start_typing(text)
	# Asahi is the narrator, so he gets no portrait. Everyone else does.
	if speaker == "Asahi":
		portrait.visible = false
	else:
		var art := Assets.sprite(speaker, DialogueManager.current_line.get("emotion", "idle"))
		portrait_pic.texture = art
		portrait.color = Color.TRANSPARENT if art else speaker_colors.get(speaker, Color(0.3, 0.5, 0.6))
		portrait_label.text = "" if art else speaker
		portrait.visible = true
		portrait.color = speaker_colors.get(speaker, Color(0.3, 0.5, 0.6))
		portrait_label.text = speaker

func _on_finished():
	scene_finished = true
	get_tree().change_scene_to_file.call_deferred("res://scenes/hallway3d.tscn")
