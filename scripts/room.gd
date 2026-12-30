extends CanvasLayer

# 2D room mode: aim with the mouse, click or E to inspect, right click or Q to leave.

signal inspected(spot)
signal exit_requested

const DATA_PATH := "res://data/rooms.json"

var room_id := ""
var root: Control
var prompt: Label
var cursor: Label
var spots: Array = []   # each: {"node": Control, "data": Dictionary}

func _ready() -> void:
	layer = 2
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_build(_load_room())

func _load_room() -> Dictionary:
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open " + DATA_PATH)
		return {}
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY or not data.has(room_id):
		push_error("Bad JSON or missing room: " + room_id)
		return {}
	return data[room_id]

# Places a control using fractions of the screen (0 to 1)
func _place(node: Control, r: Array) -> void:
	node.anchor_left = r[0]
	node.anchor_top = r[1]
	node.anchor_right = r[0] + r[2]
	node.anchor_bottom = r[1] + r[3]
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(node)

func _rect(r: Array, color: Color) -> ColorRect:
	var node := ColorRect.new()
	node.color = color
	_place(node, r)
	return node

func _label(parent: Node, text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	parent.add_child(l)
	return l

func _build(room: Dictionary) -> void:
	var art: String = room.get("background", "")
	var has_art := art != "" and ResourceLoader.exists(art)
	if has_art:
		var picture := TextureRect.new()
		picture.texture = load(art)
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_SCALE
		_place(picture, [0, 0, 1, 1])
	else:
		_rect([0, 0, 1, 1], Color(0.55, 0.52, 0.48))       # wall
		_rect([0, 0.7, 1, 0.3], Color(0.32, 0.24, 0.18))   # floor

	for data in room.get("hotspots", []):
		# With real art the hotspots are invisible; without it they are colored blocks
		var color := Color(0, 0, 0, 0) if has_art else Color(str(data.get("color", "#777777")))
		var node := _rect(data["rect"], color)
		if not has_art:
			_label(node, data["name"], 20).position = Vector2(8, 4)
		spots.append({"node": node, "data": data})

	_label(root, room.get("name", ""), 28).position = Vector2(20, 20)
	_label(root, "Inspect: click / E    Leave: right click / Q    Pause: Esc", 18).position = Vector2(20, 60)
	prompt = _label(root, "", 24)
	prompt.position = Vector2(40, 100)
	cursor = _label(root, "+", 48)

# Later hotspots are drawn on top, so check them first
func _spot_under_mouse() -> Dictionary:
	var mouse := root.get_global_mouse_position()
	for i in range(spots.size() - 1, -1, -1):
		if spots[i]["node"].get_global_rect().has_point(mouse):
			return spots[i]["data"]
	return {}

func _process(_delta: float) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	cursor.position = root.get_local_mouse_position() - cursor.size / 2.0
	var spot := _spot_under_mouse()
	prompt.text = "" if spot.is_empty() else str(spot["name"])
	cursor.modulate = Color.WHITE if spot.is_empty() else Color(1.0, 0.8, 0.2)

func _unhandled_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if (click and event.button_index == MOUSE_BUTTON_RIGHT) or (key and event.physical_keycode == KEY_Q):
		exit_requested.emit()
	elif (click and event.button_index == MOUSE_BUTTON_LEFT) or (key and event.physical_keycode == KEY_E):
		var spot := _spot_under_mouse()
		if spot.is_empty():
			return
		if spot.get("exit", false):
			exit_requested.emit()
		else:
			inspected.emit(spot)
