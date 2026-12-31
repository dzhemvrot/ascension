extends Node

# Core VN line dispatcher. Unchanged in its basic contract: load_dialogue(path) then
# next_line() advances through the array, emitting line_shown(speaker, text) per entry
# and dialogue_finished when exhausted. current_line still exposes the raw dict.
#
# Added in this pass (see Project Ascension_ Null.md, "VN dialogue features"):
#   - Dialogue history: every shown line is kept so a UI can let the player reread it.
#   - Auto mode: when enabled, advances itself after a line finishes typing.
#   - Skip mode: when enabled, advances instantly through lines already seen before
#     (tracked by a stable per-line id, not by index, since the same JSON file can be
#     re-entered with different starting points).
#   - Text speed: a multiplier scenes should apply to their own typing timers. This
#     manager doesn't type text itself (each scene draws its own textbox), so it only
#     holds the setting; scenes read DialogueManager.text_speed_mult.
#
# Integration note for existing scenes (main.gd, hallway_3d.gd, trial.gd, trial_upd.gd):
# each already multiplies "seconds per character" by a local constant. Replace that
# constant with SECONDS_PER_CHARACTER * DialogueManager.text_speed_mult, and call
# DialogueManager.notify_line_finished_typing() from wherever they currently set
# is_typing = false, so auto mode knows when it's safe to advance.

signal line_shown(speaker, text)
signal dialogue_finished
signal history_changed
signal modes_changed

const AUTO_ADVANCE_DELAY := 1.2   # seconds to linger on a finished line before auto-advancing
const MAX_HISTORY := 500          # cap so a very long playthrough doesn't grow unbounded

var lines: Array = []
var index := 0
var current_line: Dictionary = {}

# ---------- History ----------
# Each entry: {"speaker": String, "text": String, "thought": bool}
var history: Array = []

# ---------- Modes ----------
var auto_mode := false:
	set(value):
		auto_mode = value
		modes_changed.emit()
var skip_mode := false:
	set(value):
		skip_mode = value
		modes_changed.emit()
var text_speed_mult := 1.0   # 0.5 = half the normal delay per character = faster text

# Lines the player has already seen, keyed by "path|index" so skip mode knows what
# it's safe to blow through. Persisted only in memory for now; wire to a save file
# once the save/load system described in the doc exists.
var _seen: Dictionary = {}
var _current_path := ""
var _auto_timer: SceneTreeTimer

func load_dialogue(path: String) -> void:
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

# Lets a scene feed an already-built array directly (as main.gd / trial.gd do for
# inline story beats that don't come from a JSON file on disk).
func load_lines(new_lines: Array, source_id: String = "") -> void:
	lines = new_lines
	index = 0
	_current_path = source_id

func next_line() -> void:
	if _auto_timer:
		_auto_timer = null
	if index >= lines.size():
		dialogue_finished.emit()
		return
	var line: Dictionary = lines[index]
	var key := "%s|%d" % [_current_path, index]
	var already_seen: bool = _seen.get(key, false)
	_seen[key] = true
	current_line = line
	index += 1

	history.append({
		"speaker": str(line.get("speaker", "")),
		"text": str(line.get("text", "")),
		"thought": bool(line.get("thought", false)),
	})
	if history.size() > MAX_HISTORY:
		history.pop_front()
	history_changed.emit()

	line_shown.emit(line.get("speaker", ""), line.get("text", ""))

	# Skip mode jumps straight through lines already read, without waiting for a click
	# or for auto's delay. A scene must still call notify_line_finished_typing() (or
	# have its typing already complete) for this to fire the next line.
	if skip_mode and already_seen:
		call_deferred("next_line")

# Call this from the scene's "_finish_typing" / tween-finished path once the full
# line is visible on screen. Starts the auto-advance timer if auto mode is on.
func notify_line_finished_typing() -> void:
	if not auto_mode or skip_mode:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_auto_timer = tree.create_timer(AUTO_ADVANCE_DELAY)
	_auto_timer.timeout.connect(func():
		if auto_mode:   # mode may have been toggled off while waiting
			next_line())

func clear_history() -> void:
	history.clear()
	history_changed.emit()

func set_text_speed(mult: float) -> void:
	text_speed_mult = clampf(mult, 0.25, 3.0)
