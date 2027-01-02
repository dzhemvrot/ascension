extends Node

# Clickable hallway doors and room exits use the hallway transition effect.

const Room := preload("res://scripts/room_dialogue.gd")
const ROOM_TILES := {
	"H": "dining_hall", "K": "kitchen", "W": "warehouse",
	"G": "garden", "T": "mysterious_room", "L": "laundry",
}

const LOOK_DOORS := {
	"Y": ["Library", "A library. I need to find people, not books."],
	"M": ["Men's Bathroom", "I have a bathroom in my room. No reason to go in."],
	"F": ["Women's Bathroom", "I definitely shouldn't go in there."],
	"I": ["Infirmary", "The infirmary. I hope nobody needs it."],
	"O": ["Lounge", "A lounge. Maybe later, once I know where I am."],
}
const LOCKED := {
	"dining_hall": "I should check around the dorms first.",
	"kitchen": "The kitchen can wait. I should look around out here first.",
	"warehouse": "A storage room. It won't open.",
	"laundry": "Laundry can wait. I need answers.",
	"garden": "It's shut. I should find the others first.",
	"mysterious_room": "Locked. What do they need this room for?",
}

var host            # the hallway
var current := ""
var history: Array = []   # rooms walked through, so Q goes back one
var hall_pos: Vector3
var hall_yaw := -PI / 2.0
var pending_kitchen_return := false
var pending_room_exit := ""

func _ready() -> void:
	host = get_parent()
	# Fallback for the start of the game, when you begin inside the dining hall
	hall_pos = host._cell_pos(29.5, 15.0) + Vector3(0, 0.95, 0)

func register_hall_door(at: Vector3, first_axis: Vector3, first_tile: String, second_tile: String) -> void:
	var first_room := str(ROOM_TILES.get(first_tile, ""))
	var second_room := str(ROOM_TILES.get(second_tile, ""))
	if first_room.is_empty() and second_room.is_empty():
		for tile in [first_tile, second_tile]:
			if LOOK_DOORS.has(tile):
				var look: Array = LOOK_DOORS[tile]
				host.interactables.append({"pos": at, "name": look[0], "text": look[1], "door_axis": first_axis})
				break
		return
	var room_name := second_room if first_room.is_empty() else first_room
	host.interactables.append({
		"pos": at,
		"name": room_name.replace("_", " ").capitalize() + " Door",
		"text": "",
		"door_axis": first_axis,
		"room_sides": [first_room, second_room],
	})

func is_room_allowed(id: String) -> bool:
	if Story.chapter != 0:
		return true
	if id in ["room_15", "bathroom_15"]:
		return true
	if id in ["garden", "warehouse", "laundry", "mysterious_room"]:
		return false
	if id == "dining_hall" and Story.step == 2 and not Story.chapter_done.has("Haruki"):
		return false
	if id == "dining_hall" and Story.step < 2:
		return false
	if id == "kitchen" and Story.step < 3:
		return false
	return id in ["dining_hall", "kitchen"]

func room_for_door(item: Dictionary) -> String:
	var sides: Array = item["room_sides"]
	var axis: Vector3 = item["door_axis"]
	var on_first_side: bool = (host.player.global_position - item["pos"]).dot(axis) > 0.0
	var destination := str(sides[1] if on_first_side else sides[0])
	if not is_room_allowed(destination):
		return ""
	if destination == "mysterious_room" and not GameState.mysterious_room_unlocked:
		return ""
	return destination

func open_from_hall(id: String) -> void:
	hall_pos = host.player.position
	hall_yaw = host.player.rotation.y + PI
	history.clear()
	_open(id)

func _open(id: String) -> void:
	if not is_room_allowed(id):
		return
	if id == "mysterious_room" and not GameState.mysterious_room_unlocked:
		return
	var returning_from_kitchen := current == "kitchen" and id == "dining_hall"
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
	host._on_room_entered(id)
	if returning_from_kitchen:
		host._on_returned_from_kitchen()
	# Keeps the pause menu map showing the right room
	if room.info.has("cell"):
		var at: Array = room.info["cell"]
		host.player.position = host._cell_pos(at[0], at[1]) + Vector3(0, 0.95, 0)
	if id == "mysterious_room":
		if GameState.pretrial_checkpoint_ready:
			host.call_deferred("_show_pretrial_checkpoint")
		elif not GameState.mysterious_room_sequence_started:
			host.call_deferred("begin_mysterious_room_sequence")

func _close() -> void:
	if host.room:
		host.room.queue_free()
		host.room = null

func _to_hall(pos: Vector3, yaw: float) -> void:
	if current == "dining_hall":
		pending_room_exit = current
	_close()
	history.clear()
	host.player.position = pos
	host.player.rotation.y = yaw
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_back() -> void:
	if current == "room_15":
		pending_room_exit = "room_15"
		for item in host.interactables:
			if str(item.get("name", "")) == "Hiyori":
				var to_hiyori: Vector3 = item["pos"] - hall_pos
				hall_yaw = atan2(-to_hiyori.x, -to_hiyori.z)
				break
	if current == "kitchen" and not history.is_empty() and history.back() == "dining_hall":
		pending_kitchen_return = true
	if history.is_empty():
		host.fx.travel(host.room.camera, _to_hall.bind(hall_pos, hall_yaw))
	else:
		var previous: String = history.pop_back()
		host.fx.travel(host.room.camera, _open.bind(previous))

func _on_door(spot: Dictionary) -> void:
	var to := str(spot.get("to", ""))
	if Story.chapter == 0 and current == "room_15" and to == "bathroom_15":
		for thing in ["Bed", "Clock", "Desk", "Card", "Wardrobe"]:
			if not Story.chapter_done.has("seen:room_15/" + thing):
				host._start_dialogue([{"speaker": "Asahi", "text": "I think it's best if I look around first before going anywhere.", "thought": true}])
				return
	if to != "" and not is_room_allowed(to):
		host._start_dialogue([{"speaker": "Asahi", "text": LOCKED.get(to, "It won't open."), "thought": true}])
		return
	if current == "kitchen" and str(spot.get("to", "")) == "dining_hall":
		pending_kitchen_return = true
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
			if item.has("trigger_after") and not host._trigger_requirements_met(item):
				break
			host.interact(item)
			return
	# No scene right now: say the fallback line without counting toward any goal
	if spot.has("lines"):
		var lines: Array = spot["lines"].duplicate(true)
		for line in lines:
			line["thought"] = true
		host._start_dialogue(lines)


func after_transition() -> void:
	if not pending_room_exit.is_empty():
		var exited := pending_room_exit
		pending_room_exit = ""
		host._on_room_exited(exited)
	if pending_kitchen_return:
		pending_kitchen_return = false
		host._on_returned_from_kitchen()
	if Story.chapter == 0 and Story.step == 2 and Story.goal_met():
		Story.advance()
	if host.room and host.room.info.has("enter_lines"):
		var key := "seen:" + current + "/enter"
		if not Story.chapter_done.has(key):
			Story.note(key)
			host._start_dialogue(host.room.info["enter_lines"])
