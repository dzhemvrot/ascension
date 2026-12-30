extends CanvasLayer

# 2.5D room mode: look with the mouse (limited), click or E to inspect, right click or Q to leave.

signal inspected(spot)
signal door_used(spot)
signal exit_requested

const DATA_PATH := "res://data/rooms.json"
const ROOM_SIZE := Vector3(8.0, 3.2, 7.0)   # width, height, depth
const EYE := Vector3(0.0, 1.6, 2.0)
const YAW_LIMIT := 80.0                     # degrees left/right
const PITCH_LIMIT := 28.0                   # degrees up/down
const SENSITIVITY := 0.12                   # degrees per pixel of mouse movement

var room_id := ""
var info: Dictionary = {}   # this room's entry in rooms.json
var camera: Camera3D
var world: SubViewport
var prompt: Label
var crosshair: Label
var spots: Array = []     # each: {"node": MeshInstance3D, "size": Vector2, "data": Dictionary}
var yaw := 0.0
var pitch := 0.0

func _ready() -> void:
	layer = 2
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	info = _load_room()
	_build_world()
	for data in info.get("hotspots", []):
		_add_cutout(data)
	_build_ui(str(info.get("name", "")))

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

func _build_world() -> void:
	var container := SubViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)

	world = SubViewport.new()
	world.own_world_3d = true
	container.add_child(world)

	camera = Camera3D.new()
	camera.position = EYE
	camera.fov = 65.0
	world.add_child(camera)
	camera.current = true

	var w := ROOM_SIZE.x
	var h := ROOM_SIZE.y
	var d := ROOM_SIZE.z
	var floor_color := Color(str(info.get("floor", "#523d2e")))
	var ceiling_color := Color(str(info.get("ceiling", "#b8b8bd")))
	var wall := Color(str(info.get("wall", "#999185")))
	var side := wall.darkened(0.18)
	_add_slab(Vector3(0, -0.05, 0), Vector3(w, 0.1, d), floor_color)
	_add_slab(Vector3(0, h + 0.05, 0), Vector3(w, 0.1, d), ceiling_color)
	_add_slab(Vector3(0, h / 2, -d / 2 - 0.05), Vector3(w, h, 0.1), wall)
	_add_slab(Vector3(0, h / 2, d / 2 + 0.05), Vector3(w, h, 0.1), wall)
	_add_slab(Vector3(-w / 2 - 0.05, h / 2, 0), Vector3(0.1, h, d), side)
	_add_slab(Vector3(w / 2 + 0.05, h / 2, 0), Vector3(0.1, h, d), side)

func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat

func _add_slab(pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _flat_material(color)
	node.position = pos
	world.add_child(node)

# A flat "pop-up book" piece. Uses the "art" image if it exists, a colored block if not.
func _add_cutout(data: Dictionary) -> void:
	var pos: Array = data["pos"]
	var size := Vector2(data["size"][0], data["size"][1])
	var mesh := QuadMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Vector3(pos[0], pos[1], pos[2])
	node.rotation_degrees.y = float(data.get("turn", 0.0))

	var art: String = data.get("art", "")
	if art != "" and ResourceLoader.exists(art):
		var mat := _flat_material(Color.WHITE)
		mat.albedo_texture = load(art)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.material_override = mat
	else:
		node.material_override = _flat_material(Color(str(data.get("color", "#777777"))))
		var label := Label3D.new()
		label.text = str(data.get("name", ""))
		label.font_size = 32
		label.pixel_size = 0.004
		label.position.z = 0.01
		node.add_child(label)
	world.add_child(node)
	spots.append({"node": node, "size": size, "data": data})

func _build_ui(room_name: String) -> void:
	_label(room_name, 28).position = Vector2(20, 20)
	_label("Look: mouse    Inspect: click / E    Leave: right click / Q    Pause: Esc", 18).position = Vector2(20, 60)
	prompt = _label("", 24)
	prompt.position = Vector2(40, 100)
	crosshair = _label("+", 48)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)

func _label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	add_child(l)
	return l

# Returns the nearest piece under the crosshair, or {}
func _spot_in_view() -> Dictionary:
	var from := camera.global_position
	var dir := -camera.global_transform.basis.z
	var best := INF
	var found := {}
	for s in spots:
		var node: MeshInstance3D = s["node"]
		var inv := node.global_transform.affine_inverse()
		var o: Vector3 = inv * from
		var d: Vector3 = inv.basis * dir
		if absf(d.z) < 0.0001:
			continue
		var t := -o.z / d.z
		if t <= 0.0 or t >= best:
			continue
		var p := o + d * t
		var half: Vector2 = s["size"] / 2.0
		if absf(p.x) <= half.x and absf(p.y) <= half.y:
			best = t
			found = s["data"]
	return found

func _process(_delta: float) -> void:
	var spot := _spot_in_view()
	prompt.text = "" if spot.is_empty() else str(spot["name"])
	crosshair.modulate = Color.WHITE if spot.is_empty() else Color(1.0, 0.8, 0.2)

# During dialogue the hallway script swallows input, so the view stays still
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw = clampf(yaw - event.relative.x * SENSITIVITY, -YAW_LIMIT, YAW_LIMIT)
		pitch = clampf(pitch - event.relative.y * SENSITIVITY, -PITCH_LIMIT, PITCH_LIMIT)
		camera.rotation_degrees = Vector3(pitch, yaw, 0)
		return

	var click: bool = event is InputEventMouseButton and event.pressed
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if (click and event.button_index == MOUSE_BUTTON_RIGHT) or (key and event.physical_keycode == KEY_Q):
		get_viewport().set_input_as_handled()
		exit_requested.emit()
	elif (click and event.button_index == MOUSE_BUTTON_LEFT) or (key and event.physical_keycode == KEY_E):
		var spot := _spot_in_view()
		if spot.is_empty():
			return
		get_viewport().set_input_as_handled()
		if spot.has("to") or spot.has("back"):
			door_used.emit(spot)
		elif spot.get("exit", false):
			exit_requested.emit()
		else:
			inspected.emit(spot)
