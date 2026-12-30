extends Node

signal line_shown(speaker, text)
signal dialogue_finished

var lines: Array = []
var index := 0

func load_dialogue(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open file: " + path)
		return
	var data = JSON.parse_string(file.get_as_text())
	lines = data["lines"]
	index = 0

func next_line() -> void:
	if index >= lines.size():
		dialogue_finished.emit()
		return
	var line = lines[index]
	index += 1
	line_shown.emit(line["speaker"], line["text"])
