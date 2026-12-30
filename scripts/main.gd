extends Control

@onready var speaker_label = $SpeakerLabel
@onready var text_label = $TextLabel
@onready var next_button = $NextButton

func _ready():
	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.dialogue_finished.connect(_on_finished)
	next_button.pressed.connect(DialogueManager.next_line)
	DialogueManager.load_dialogue("res://data/intro.json")
	DialogueManager.next_line()

func _on_line_shown(speaker, text):
	speaker_label.text = speaker
	text_label.text = text

func _on_finished():
	text_label.text = "(End of scene)"
	next_button.disabled = true
