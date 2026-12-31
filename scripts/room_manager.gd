extends Node

# Walking into any non-hallway area opens its 2.5D room.
# Room-to-room doors and exits use the hallway transition effect.

const Room := preload("res://scripts/room.gd")
const ROOM_TILES := {
	"H": "dining_hall", "K": "kitchen", "W": "warehouse",
	"G": "garden", "T": "mysterious_room", "L": "laundry",
}

var host            # the hallway
var map: Array = FacilityMap.ROWS
var cell := FacilityMap.CELL
var current := ""
var history: Array = []   # rooms walked through, so Q goes back one
var hall_pos: Vector3
var hall_yaw := -PI / 2.0

func _ready() -> void:
	host = get_parent()
	var constants: Dictionary = host.get_script().get_script_constant_map()
	map = constants["MAP"]
	cell = constants["CELL"]
	# Fallback for the start of the game, when you begin inside the dining hall
	hall_pos = host._cell_pos(29.5, 15.0) + Vector3(0, 0.95, 0)

func _physics_process(_delta: float) -> void:
	if host.room or host.in_dialogue or host.busy:
		return
	var col := int(floor(host.player.position.x / cell))
	var row := int(floor(host.player.position.z / cell))
	if row < 0 or row >= map.size() or col < 0 or col >= map[row].length():
		return
	var tile: String = map[row][col]
	if ROOM_TILES.has(tile):
		history.clear()
		host.fx.travel(host.camera, _open.bind(ROOM_TILES[tile]))
	else:
		hall_pos = host.player.position
		hall_yaw = host.player.rotation.y + PI   # face away from the door on return

func _open(id: String) -> void:
	_close()
	current = id
	var room = Room.new()
	room.room_id = id
	room.inspected.connect(_on_inspected)
	room.door_used.connect(_on_door)
	room.exit_requested.connect(_on_back)
	host.room = room
	host.add_child(room)
	host.prompt_label.text = ""
	# Keeps the pause menu map showing the right room
	if room.info.has("cell"):
		var at: Array = room.info["cell"]
		host.player.position = host._cell_pos(at[0], at[1]) + Vector3(0, 0.95, 0)

func _close() -> void:
	if host.room:
		host.room.queue_free()
		host.room = null

func _to_hall(pos: Vector3, yaw: float) -> void:
	_close()
	history.clear()
	host.player.position = pos
	host.player.rotation.y = yaw
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_back() -> void:
	if history.is_empty():
		host.fx.travel(host.room.camera, _to_hall.bind(hall_pos, hall_yaw))
	else:
		var previous: String = history.pop_back()
		host.fx.travel(host.room.camera, _open.bind(previous))

func _on_door(spot: Dictionary) -> void:
	if spot.has("to"):
		if not history.is_empty() and history.back() == spot["to"]:
			history.pop_back()
		else:
			history.append(current)
		host.fx.travel(host.room.camera, _open.bind(spot["to"]))
	else:
		var back: Array = spot["back"]
		var pos: Vector3 = host._cell_pos(back[0], back[1]) + Vector3(0, 0.95, 0)
		var yaw: float = deg_to_rad(back[2])
		host.fx.travel(host.room.camera, _to_hall.bind(pos, yaw))

# A hotspot with "use" does the same thing as pressing E on the matching
# clue or character in the hallway (the hallway's interact() handles it).
func _on_inspected(spot: Dictionary) -> void:
	if not spot.has("use"):
		host._on_room_inspected(spot)
		return
	for item in host.interactables:
		if item["name"] == spot["use"]:
			host.interact(item)
			return
	push_warning("No interactable named " + str(spot["use"]))
