extends CanvasLayer

# Full-screen card for any dialogue line with "title_card": true

var label: Label

func _ready() -> void:
	layer = 8
	visible = false
	var back := ColorRect.new()
	back.color = Color.BLACK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	label = Label.new()
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 72)
	back.add_child(label)
	DialogueManager.line_shown.connect(func(_speaker, text):
		visible = bool(DialogueManager.current_line.get("title_card", false))
		label.text = str(text))
	DialogueManager.dialogue_finished.connect(func(): visible = false)
