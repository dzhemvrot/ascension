extends AudioStreamPlayer

# Autoload as "Voice". Plays the "voice" file of the line on screen:
#   {"speaker": "Ren", "text": "Hey.", "voice": "res://voice/ren_001.ogg"}

var scene: Node

func _ready() -> void:
	DialogueManager.line_shown.connect(_on_line)
	DialogueManager.dialogue_finished.connect(stop)

func _on_line(_speaker, _text) -> void:
	stop()
	var path := str(DialogueManager.current_line.get("voice", ""))
	if path == "" or (DialogueManager.skip_mode and DialogueManager.current_line_seen):
		return
	if not ResourceLoader.exists(path):
		push_warning("Missing voice file: " + path)
		return
	scene = get_tree().current_scene
	stream = load(path)
	play()

# Don't keep talking after leaving the scene
func _process(_delta: float) -> void:
	if playing and get_tree().current_scene != scene:
		stop()
