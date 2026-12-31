class_name SaveManager
extends RefCounted

# Writes and reads the 10 save slots (user://save_01.json ... save_10.json).
# Covers the hallway and the rooms.

const SLOTS := 10
const HALLWAY := "res://scenes/hallway3d.tscn"

# Data waiting for the hallway scene to pick it up after a load
static var pending: Dictionary = {}

static func path(slot: int) -> String:
	return "user://save_%02d.json" % slot

# Returns {} if the slot is empty or damaged
static func read(slot: int) -> Dictionary:
	if not FileAccess.file_exists(path(slot)):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path(slot)))
	if data is Dictionary and data.has("player"):
		return data
	return {}

static func save(slot: int, host: Node) -> bool:
	var rooms = host.rooms
	var pos: Vector3 = host.player.position
	var room_id: String = rooms.current if host.room else ""
	var data := {
		"time": Time.get_datetime_string_from_system(false, true),
		"place": room_id.capitalize() if room_id != "" else "Hallway",
		"evidence": GameState.evidence,
		"body_found": GameState.body_found,
		"dead": GameState.dead,
		"seen": DialogueManager._seen,
		"player": [pos.x, pos.y, pos.z],
		"yaw": host.player.rotation.y,
		"pitch": host.pitch,
		"room": room_id,
		"room_history": rooms.history,
		"hall_pos": [rooms.hall_pos.x, rooms.hall_pos.y, rooms.hall_pos.z],
		"hall_yaw": rooms.hall_yaw,
	}
	var file := FileAccess.open(path(slot), FileAccess.WRITE)
	if file == null:
		push_error("Could not write " + path(slot))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	return true

static func load_slot(slot: int, tree: SceneTree) -> void:
	var data := read(slot)
	if data.is_empty():
		return
	GameState.reset()
	GameState.evidence = data["evidence"]
	GameState.body_found = data["body_found"]
	GameState.dead = data["dead"]
	DialogueManager.load_lines([])
	DialogueManager._seen = data["seen"]
	EvidencePopup.queue.clear()
	EvidencePopup.talking = false
	pending = data
	tree.paused = false
	Music.player.volume_db = -6.0
	tree.change_scene_to_file.call_deferred(HALLWAY)

# Called by the hallway once it has finished building itself
static func apply(host: Node) -> void:
	if pending.is_empty():
		return
	var data := pending
	pending = {}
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

static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
