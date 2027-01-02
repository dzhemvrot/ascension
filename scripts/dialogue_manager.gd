extends Node

# Core VN line dispatcher. Contract unchanged: load_dialogue(path) or load_lines(array),
# then next_line() advances, emitting line_shown(speaker, text) per entry and
# dialogue_finished when exhausted. current_line exposes the raw dict.
#
# Modes (see Project Ascension_ Null.md, "VN dialogue features"):
#   - History: every shown line is kept so a UI can let the player reread it.
#   - Auto mode: advances itself a moment after a line finishes typing.
#   - Skip mode: instantly advances through lines already seen.
#   - Text speed: text_speed_mult is a SPEED multiplier (2.0 = twice as fast).
#     Scenes ask typing_duration(text) / scaled_duration(text) for how long to type.
#
# Scenes must call notify_line_finished_typing() when a line is fully visible,
# whether the typing finished by itself or the player clicked to finish it.

signal line_shown(speaker, text)
signal dialogue_finished
signal history_changed
signal modes_changed
signal typing_finished

const BASE_SECONDS_PER_CHARACTER := 0.03
const AUTO_ADVANCE_DELAY := 1.2   # seconds to linger on a finished line before auto-advancing
const MAX_HISTORY := 500          # cap so a long playthrough doesn't grow unbounded

var lines: Array = []
var index := 0
var current_line: Dictionary = {}
var current_line_seen := false    # true if the line now on screen was read before

# Each entry: {"speaker": String, "text": String, "thought": bool}
var history: Array = []

var auto_mode := false:
	set(value):
		auto_mode = value
		modes_changed.emit()
var skip_mode := false:
	set(value):
		skip_mode = value
		modes_changed.emit()
var text_speed_mult := 1.0   # speed: 0.5 = half speed, 2.0 = double speed

# Lines already seen, keyed by "source|index". In memory only until save/load exists.
var _seen: Dictionary = {}
var _current_path := ""
var _auto_serial := 0   # bumped on every line, so an old auto-advance timer can't fire late
var typing_tween: Tween
var typing_active := false
var _typing_serial := 0

func load_dialogue(path: String) -> void:
	cancel_typing()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open file: " + path)
		return
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY or not data.has("lines"):
		push_error("Dialogue file has no \"lines\" array: " + path)
		return
	lines = data["lines"]
	index = 0
	_current_path = path

# Feed an already-built array of lines (inline story beats, hotspot text, ...).
# Without a source_id, one is made from the content, so the same lines count as
# "seen" wherever they appear, and different lines never share seen-status.
func load_lines(new_lines: Array, source_id: String = "") -> void:
	cancel_typing()
	lines = new_lines
	index = 0
	if source_id == "":
		source_id = "inline:%d" % JSON.stringify(new_lines).hash()
	_current_path = source_id

func next_line() -> void:
	_auto_serial += 1
	if index >= lines.size():
		dialogue_finished.emit()
		return
	var line: Dictionary = lines[index]
	var key := "%s|%d" % [_current_path, index]
	current_line_seen = _seen.get(key, false)
	_seen[key] = true
	current_line = line
	index += 1

	# A character becomes known when their dialogue actually introduces them.
	Cast.meet(line)
	record(str(line.get("name", line.get("speaker", ""))), str(line.get("text", "")), bool(line.get("thought", false)))

	line_shown.emit(line.get("speaker", ""), line.get("text", ""))

	# Skip mode blows through lines already read
	if skip_mode and current_line_seen:
		call_deferred("next_line")

# Adds a line to the history log without touching index/seen tracking.
# Used directly by scenes (like the trial) whose own lines don't go
# through next_line().
func record(speaker: String, text: String, thought: bool = false) -> void:
	history.append({"speaker": speaker, "text": text, "thought": thought})
	if history.size() > MAX_HISTORY:
		history.pop_front()
	history_changed.emit()

# How long a scene should spend typing this line. Zero while skipping a seen line.
func typing_duration(text: String, base_per_char := BASE_SECONDS_PER_CHARACTER) -> float:
	if skip_mode and current_line_seen:
		return 0.0
	return scaled_duration(text, base_per_char)

# Stop a typewriter without scheduling auto-advance (used when changing scenes
# or restoring a save at a non-dialogue screen).
func cancel_typing() -> void:
	_typing_serial += 1
	_auto_serial += 1
	if typing_tween and typing_tween.is_running():
		typing_tween.kill()
	typing_tween = null
	typing_active = false

# Shared typewriter used by the VN, hallway and trial presenters.
# The scene supplies its own RichTextLabel; timing and completion stay here.
func start_typing(target: RichTextLabel, text: String,
		base_per_char := BASE_SECONDS_PER_CHARACTER) -> void:
	if not is_instance_valid(target):
		return
	if typing_tween and typing_tween.is_running():
		typing_tween.kill()
	_typing_serial += 1
	var serial := _typing_serial
	typing_active = true
	target.visible_ratio = 0.0
	typing_tween = target.create_tween()
	typing_tween.tween_property(target, "visible_ratio", 1.0,
		typing_duration(text, base_per_char))
	typing_tween.finished.connect(func():
		_complete_typing(serial))

func finish_typing(target: RichTextLabel) -> void:
	if not is_instance_valid(target):
		return
	if not typing_active:
		target.visible_ratio = 1.0
		return
	_typing_serial += 1
	if typing_tween and typing_tween.is_running():
		typing_tween.kill()
	target.visible_ratio = 1.0
	typing_active = false
	typing_tween = null
	typing_finished.emit()
	notify_line_finished_typing()

func _complete_typing(serial: int) -> void:
	if serial != _typing_serial:
		return
	typing_active = false
	typing_tween = null
	typing_finished.emit()
	notify_line_finished_typing()

# Same, but ignores skip mode. For dialogue that doesn't go through this manager.
func scaled_duration(text: String, base_per_char := BASE_SECONDS_PER_CHARACTER) -> float:
	return text.length() * base_per_char / maxf(text_speed_mult, 0.01)

# Call when the full line is visible. Starts the auto-advance timer if auto mode is on.
func notify_line_finished_typing() -> void:
	if not auto_mode or skip_mode:
		return
	var serial := _auto_serial
	var voice = get_node_or_null("/root/Voice")
	if voice and voice.playing:
		await voice.finished
	await get_tree().create_timer(AUTO_ADVANCE_DELAY, false).timeout
	if serial == _auto_serial and auto_mode:
		next_line()

func clear_history() -> void:
	history.clear()
	history_changed.emit()

func set_text_speed(mult: float) -> void:
	text_speed_mult = clampf(mult, 0.25, 3.0)
