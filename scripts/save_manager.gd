class_name SaveManager
extends RefCounted

# Writes and reads the 10 save slots (user://save_01.json ... save_10.json).
# Covers the intro, hallway, rooms and the trial (but not during debates).

const SLOTS := 10
const SCENES := {
	"hall": "res://scenes/hallway3d.tscn",
	"intro": "res://scenes/main.tscn",
	"trial": "res://scenes/trial.tscn",
}
const DAILY_MUSIC := "res://music/Daily Life – Ordinary Days.mp3"

# Data waiting for the hallway scene to pick it up after a load
static var pending: Dictionary = {}

static func path(slot: int) -> String:
	return "user://save_%02d.json" % slot

# Returns {} if the slot is empty or damaged
static func read(slot: int) -> Dictionary:
	if not FileAccess.file_exists(path(slot)):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
	if data is Dictionary and data.has("evidence"):
		return data
	return {}

# Which kind of screen is this?
static func _kind(host: Node) -> String:
	if host.get("player") != null:
		return "hall"
	return "trial" if host.get("in_lines") != null else "intro"

static func save(slot: int, host: Node) -> bool:
	var kind := _kind(host)
	var data: Dictionary
	match kind:
		"hall": data = _hall_data(host)
		"intro": data = _intro_data(host)
		"trial": data = _trial_data(host)
	data.merge({
		"scene": kind,
		"story": Story.state(),
		"time": Time.get_datetime_string_from_system(false, true),
		"evidence": GameState.evidence,
		"body_found": GameState.body_found,
		"mysterious_room_unlocked": GameState.mysterious_room_unlocked,
		"mysterious_room_sequence_started": GameState.mysterious_room_sequence_started,
		"pretrial_checkpoint_ready": GameState.pretrial_checkpoint_ready,
		"dead": GameState.dead,
		"seen": DialogueManager._seen,
	})
	var file := FileAccess.open(path(slot), FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + path(slot))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true

static func _intro_data(host: Node) -> Dictionary:
	return {"place": "Intro", "talk": {"lines": DialogueManager.lines,
		"index": DialogueManager.index - 1, "source": DialogueManager._current_path,
		"typing": host.is_typing}}

static func _trial_data(host: Node) -> Dictionary:
	return {
		"place": "Class Trial",
		"stage": host.stage_index,
		"statement": host.statement_index,
		"hp": host.hp,
		"time_left": host.stage_time_left,
		"bullet": host.selected_bullet,
		"progress": host.progress_peak,
		"strip": host.strip.shown,
		"vote": host.vote_panel.visible,
		"speaker": host.speaker_label.text,
		"text": host.text_label.text,
		"lines": host.lines,
		"line_index": maxi(host.line_index - 1, 0),
		"source": DialogueManager._current_path,
		"after": str(host.on_lines_done.get_method()),
		"typing": host.is_typing,
	}

static func _hall_data(host: Node) -> Dictionary:
	var rooms = host.rooms
	var pos: Vector3 = host.player.position
	var room_id: String = rooms.current if host.room else ""
	var data := {
		"place": room_id.capitalize() if room_id != "" else "Hallway",
		"player": [pos.x, pos.y, pos.z],
		"yaw": host.player.rotation.y,
		"pitch": host.pitch,
		"room": room_id,
		"room_history": rooms.history,
		"hall_pos": [rooms.hall_pos.x, rooms.hall_pos.y, rooms.hall_pos.z],
		"hall_yaw": rooms.hall_yaw,
		"fov": host.camera.fov,
		"zoomed": host.fx.zoomed,
		"popups": EvidencePopup.queue,
	}
	if host.room:
		var r = host.room
		data["view"] = {"yaw": r.yaw, "pitch": r.pitch, "fov": r.camera.fov, "focused": r.focused,
			"home": [r.home.x, r.home.y, r.home.z], "portrait": "",
			"inspected": r.inspected_names}
	if host.in_dialogue:
		data["talk"] = {"lines": DialogueManager.lines, "index": DialogueManager.index - 1,
			"source": DialogueManager._current_path, "after": host.pending_after,
			"typing": host.is_typing}
	return data

# False when there is no stable moment to save
static func can_save(host: Node) -> bool:
	match _kind(host):
		"intro": return not host.scene_finished
		"trial": return host.in_lines or host.vote_panel.visible
	if host.room:
		return not host.room.busy
	return not host.busy or host.fx.zoomed

# Adds the pause menu to the intro or the trial, then restores a loaded save
static func setup_vn(host: Node) -> void:
	host.add_child(load("res://scripts/pause_menu_vn.gd").new())
	apply(host)

static func load_slot(slot: int, tree: SceneTree) -> void:
	var data := read(slot)
	if data.is_empty():
		return
	GameState.reset()
	Story.restore(data.get("story", {}))
	GameState.evidence = data["evidence"]
	GameState.body_found = data["body_found"]
	GameState.mysterious_room_unlocked = data.get("mysterious_room_unlocked", false)
	GameState.mysterious_room_sequence_started = data.get("mysterious_room_sequence_started", false)
	GameState.pretrial_checkpoint_ready = data.get("pretrial_checkpoint_ready", false)
	GameState.dead = data["dead"]
	DialogueManager.load_lines([])
	DialogueManager._seen = data["seen"]
	EvidencePopup.queue.clear()
	EvidencePopup.talking = false
	pending = data
	tree.paused = false
	Music.player.volume_db = -6.0
	var kind: String = data.get("scene", "hall")
	if kind != "trial":
		Music.play(DAILY_MUSIC)
	tree.change_scene_to_file.call_deferred(SCENES[kind])

# Called by a scene once it has finished building itself
static func apply(host: Node) -> void:
	if pending.is_empty():
		return
	var data := pending
	pending = {}
	match _kind(host):
		"intro":
			_apply_intro(host, data["talk"])
			return
		"trial":
			_apply_trial(host, data)
			return
	if GameState.body_found and not host.body_item.is_empty():
		host._on_body_found()
	var rooms = host.rooms
	rooms.hall_pos = _vector(data["hall_pos"])
	rooms.hall_yaw = data["hall_yaw"]
	host.player.position = _vector(data["player"])
	host.player.rotation.y = data["yaw"]
	host.pitch = data["pitch"]
	host.camera.rotation.x = data["pitch"]
	if data["room"] != "":
		rooms.history = data["room_history"]
		rooms._open(data["room"])
	host.camera.fov = data.get("fov", host.camera.fov)
	host.fx.zoomed = data.get("zoomed", false)
	host.busy = host.fx.zoomed
	if host.room and data.has("view"):
		_apply_view(host.room, data["view"])
	EvidencePopup.queue = data.get("popups", [])
	if data.has("talk"):
		_apply_talk(host, data["talk"])

static func _apply_view(room: Node, view: Dictionary) -> void:
	room.yaw = view["yaw"]
	room.pitch = view["pitch"]
	room.camera.fov = view["fov"]
	room.camera.rotation_degrees = Vector3(room.pitch, room.yaw, 0)
	room.focused = view["focused"]
	room.home = _vector(view["home"])
	room.inspected_names = view.get("inspected", []).duplicate()
	if view["portrait"] != "":
		room._on_line_shown(view["portrait"], "")

# Reopens the conversation on the line that was on screen
static func _apply_talk(host: Node, talk: Dictionary) -> void:
	var index := int(talk["index"])
	DialogueManager.load_lines(talk["lines"], talk["source"])
	DialogueManager.index = index
	# So skip mode does not jump past the line you saved on
	DialogueManager._seen.erase("%s|%d" % [talk["source"], index])
	host.pending_after = talk["after"]
	host.in_dialogue = true
	host.dialogue_box.visible = true
	host._hide_all_character_models()
	host.objective_label.visible = false
	DialogueManager.next_line()
	if not talk["typing"]:
		host._finish_typing()

static func _apply_intro(host: Node, talk: Dictionary) -> void:
	var index := int(talk["index"])
	DialogueManager.load_lines(talk["lines"], talk["source"])
	DialogueManager.index = index
	DialogueManager._seen.erase("%s|%d" % [talk["source"], index])
	DialogueManager.next_line()
	if not talk["typing"]:
		host._finish_typing()

static func _apply_trial(host: Node, data: Dictionary) -> void:
	host.stage_index = int(data["stage"])
	host.statement_index = int(data["statement"])
	host.hp = int(data["hp"])
	host._update_hp()
	host.stage_time_left = data["time_left"]
	host.progress_peak = data["progress"]
	host.strip.shown = data["strip"]
	host.bullets = GameState.evidence.duplicate()
	host.selected_bullet = int(data["bullet"])
	host.revolver.set_loaded(host.bullets.size(), host.selected_bullet, true)
	host._update_bullet_hud()
	if data["vote"]:
		host.in_lines = false
		DialogueManager.cancel_typing()
		host.is_typing = false
		host.speaker_label.text = data["speaker"]
		host.text_label.text = data["text"]
		host.text_label.visible_ratio = 1.0
		host._focus_speaker(data["speaker"], false)
		host._show_vote()
		return
	host._play(data["lines"], Callable(host, data["after"]),
		str(data.get("source", "")), int(data.get("line_index", 0)))
	if data["after"] == "_resume_debate":
		Music.set_thinking(true)
	if not data["typing"]:
		host._finish_typing()

static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
