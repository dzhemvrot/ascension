extends Node3D

# Adds doors, textures, trim and lights to the hallway that built it.

const DOOR_H := 2.4
const TRIM := Color(0.16, 0.2, 0.24)
const TEX := "res://textures/"

# Per-door overrides. Every generated door receives a stable coordinate ID
# (for example h_19_14); add an entry here to customise only that door.
# Supported keys: leaf_color, glass_color, handle_color, frame_texture, width_scale.
const DOOR_OVERRIDES := {
	# "h_19_14": {"leaf_color": "#6b3540", "glass_color": "#a8d8ee", "width_scale": 0.9},
}

# Floor texture for each floor type: [file name, meters covered by one tile]
# Floor types not listed here (garden, stairs, ...) keep their old color.
const FLOOR_TEXTURES := {
	".": ["hallway_floor.jpeg", 2.0],
	"D": ["laminate.jpeg", 2.0],
	"K": ["laminate.jpeg", 2.0],
	"H": ["laminate.jpeg", 2.0],
	"L": ["rubber_floor.jpeg", 2.0],
	"W": ["concrete.jpeg", 2.0],
}

var host: Node
var rows: Array = FacilityMap.ROWS
var cell := FacilityMap.CELL
var wall_h := FacilityMap.WALL_H
var only_cells: Dictionary = {}   # empty = build everything

func _wanted(x: int, y: int) -> bool:
	return only_cells.is_empty() or only_cells.has(Vector2i(x, y))

static func build_window(parent: Node, center: Vector3, width: float, see_through := true) -> void:
	var h := FacilityMap.WALL_H
	var deep := FacilityMap.CELL
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.78, 0.88, 0.28 if see_through else 1.0)
	if see_through:
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.12
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.16, 0.2, 0.24)
	var ground := StandardMaterial3D.new()
	ground.albedo_color = Color(0.35, 0.35, 0.35)
	var top := StandardMaterial3D.new()
	top.albedo_color = Color(0.8, 0.8, 0.82)

	# [position, size, material]
	var parts := [
		[Vector3(0, h / 2.0, 0), Vector3(width - 0.08, h - 0.08, 0.06), glass],
		[Vector3(-width / 2.0 + 0.05, h / 2.0, 0), Vector3(0.08, h, 0.12), frame],
		[Vector3(width / 2.0 - 0.05, h / 2.0, 0), Vector3(0.08, h, 0.12), frame],
		[Vector3(0, 0.04, 0), Vector3(width, 0.08, 0.12), frame],
		[Vector3(0, h - 0.04, 0), Vector3(width, 0.08, 0.12), frame],
		[Vector3(0, -0.1, 0), Vector3(width, 0.2, deep), ground],
		[Vector3(0, h + 0.1, 0), Vector3(width, 0.2, deep), top],
	]
	for part in parts:
		var mesh := BoxMesh.new()
		mesh.size = part[1]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = part[2]
		node.position = center + part[0]
		node.set_meta("window", true)
		node.set_meta("room_build_role", "wall")
		parent.add_child(node)

	# Stops the player walking through the glass
	var body := StaticBody3D.new()
	body.position = center + Vector3(0, h / 2.0, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, h, 0.2)
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

func _ready() -> void:
	host = get_parent()
	_restyle()
	_add_warehouse_panels()
	_find_doorways(true)
	_find_doorways(false)
	_add_lamps()

var _tile_tex: ImageTexture = null
var _tex_cache := {}

func _material(color: Color, tile := 0.0, glow := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.8
	if glow:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if tile > 0.0:
		mat.albedo_texture = _tile_texture()
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE / tile
	return mat

# Material from a picture in res://textures/. "tile" = meters covered by one copy of the picture.
func _textured(file: String, tile: float) -> StandardMaterial3D:
	var key := file + "|" + str(tile)
	if _tex_cache.has(key):
		return _tex_cache[key]
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.8
	var path := TEX + file
	if ResourceLoader.exists(path):
		mat.albedo_texture = load(path)
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE / tile
	else:
		push_warning("Missing texture: " + path)
		mat.albedo_color = Color(0.6, 0.6, 0.6)
	_tex_cache[key] = mat
	return mat

# Builds the tile picture once, then reuses it everywhere
func _tile_texture() -> ImageTexture:
	if _tile_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		for y in range(64):
			for x in range(64):
				var v := 0.7 if x < 2 or y < 2 else rng.randf_range(0.93, 1.0)
				img.set_pixel(x, y, Color(v, v, v))
		img.generate_mipmaps()
		_tile_tex = ImageTexture.create_from_image(img)
	return _tile_tex

func _box(parent: Node, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	parent.add_child(node)
	return node

func _restyle() -> void:
	var wall := _textured("neutral_wall.jpeg", 2.0)
	var ceiling := _textured("ceiling_panel.jpeg", 8.0)
	var trim := _material(TRIM)
	var accent := _material(Color(0.15, 0.6, 0.55))
	for child in host.get_children():
		if child is WorldEnvironment:
			child.environment.ambient_light_energy = 0.55
			child.environment.ambient_light_color = Color(0.85, 0.88, 0.95)
			child.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		elif child is DirectionalLight3D:
			child.light_energy = 0.6
		elif child is MeshInstance3D and child.mesh is BoxMesh and not child.has_meta("window"):
			var size: Vector3 = child.mesh.size
			var pos: Vector3 = child.position
			if is_equal_approx(size.y, wall_h):
				child.material_override = wall
				var wide := size.x + 0.06
				var deep := size.z + 0.06
				_box(self, Vector3(pos.x, 0.12, pos.z), Vector3(wide, 0.24, deep), trim)
				_box(self, Vector3(pos.x, 1.0, pos.z), Vector3(wide, 0.08, deep), accent)
				_box(self, Vector3(pos.x, wall_h - 0.08, pos.z), Vector3(wide, 0.16, deep), trim)
			elif pos.y < 0.0:
				child.material_override = _floor_material(pos, child.material_override.albedo_color)
			elif pos.y > wall_h:
				child.material_override = ceiling

# Picks the floor texture by looking at which map square the floor piece sits on
func _floor_material(pos: Vector3, old_color: Color) -> Material:
	var kind := _kind(int(floor(pos.x / cell)), int(floor(pos.z / cell)))
	if FLOOR_TEXTURES.has(kind):
		var info: Array = FLOOR_TEXTURES[kind]
		return _textured(info[0], info[1])
	return _material(old_color.darkened(0.15), 1.0)

# Covers the warehouse's inner walls with metal panels
# (thin sheets placed just in front of the normal walls)
func _add_warehouse_panels() -> void:
	var metal := _textured("Industrial metal panels.jpeg", 2.0)
	var dirs := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			if rows[y][x] != "W" or not _wanted(x, y):
				continue
			for d in dirs:
				if _kind(x + d.x, y + d.y) != "#":
					continue
				var step := Vector3(d.x, 0, d.y)
				var face := Vector3((x + 0.5 + d.x * 0.5) * cell, wall_h / 2.0, (y + 0.5 + d.y * 0.5) * cell)
				face -= step * 0.04   # move into the room
				var size := Vector3(0.02, wall_h, cell) if d.x != 0 else Vector3(cell, wall_h, 0.02)
				_box(self, face, size, metal)

func _kind(x: int, y: int) -> String:
	if y < 0 or y >= rows.size() or x < 0 or x >= rows[y].length():
		return "#"
	return rows[y][x]

# A doorway is a short (1-2 squares) border between two different areas
func _find_doorways(horizontal: bool) -> void:
	var outer: int = rows.size() if horizontal else rows[0].length()
	var inner: int = rows[0].length() if horizontal else rows.size()
	for a in range(outer - 1):
		var run := 0
		var pair := ""
		for b in range(inner + 1):
			var first := _kind(b, a) if horizontal else _kind(a, b)
			var second := _kind(b, a + 1) if horizontal else _kind(a + 1, b)
			var now := ""
			if b < inner and first != second and first != "#" and second != "#" and first != "=" and second != "=":
				now = first + second
			if now != pair:
				if pair != "" and run <= 2:
					_add_door(horizontal, a + 1, b - run, run, pair)
				pair = now
				run = 0
			run += 1

func _add_door(horizontal: bool, line: int, start: int, length: int, pair: String) -> void:
	var wanted := false
	for b in range(start, start + length):
		for a in [line - 1, line]:
			var at := Vector2i(b, a) if horizontal else Vector2i(a, b)
			if _wanted(at.x, at.y):
				wanted = true
	if not wanted:
		return
	var door_id := ("h_" if horizontal else "v_") + str(line) + "_" + str(start)
	var config: Dictionary = DOOR_OVERRIDES.get(door_id, {})
	var door := Node3D.new()
	door.name = "Door_" + door_id
	door.set_meta("door_id", door_id)
	door.set_meta("door_config", config.duplicate(true))
	var width := length * cell * float(config.get("width_scale", 1.0))
	var middle := (start + length / 2.0) * cell
	door.position = Vector3(middle, 0, line * cell) if horizontal else Vector3(line * cell, 0, middle)
	if not horizontal:
		door.rotation_degrees.y = 90
	add_child(door)

	# Frame (brushed metal)
	var frame := _textured(str(config.get("frame_texture", "brushed_metal.jpeg")), 1.0)
	for side in [-1.0, 1.0]:
		_box(door, Vector3(side * (width / 2.0 - 0.08), DOOR_H / 2.0, 0), Vector3(0.16, DOOR_H, 0.3), frame)
	_box(door, Vector3(0, (DOOR_H + wall_h) / 2.0, 0), Vector3(width, wall_h - DOOR_H, 0.3), frame)

	var dorm := pair.contains("D")
	var first_kind := pair.substr(0, 1)
	var second_kind := pair.substr(1, 1)
	var leaf := Node3D.new()
	door.add_child(leaf)
	var default_color := Color(0.45, 0.27, 0.17) if dorm else Color(0.25, 0.42, 0.46)
	var color: Color = Color.from_string(str(config.get("leaf_color", default_color.to_html())), default_color)
	_box(leaf, Vector3(0, DOOR_H / 2.0, 0), Vector3(width - 0.32, DOOR_H, 0.12), _material(color))
	# Window strip and handle on both faces
	for face in [-0.07, 0.07]:
		var glass_color := Color.from_string(str(config.get("glass_color", "#99d9e8")), Color(0.6, 0.85, 0.9))
		var handle_color := Color.from_string(str(config.get("handle_color", "#d9bf66")), Color(0.85, 0.75, 0.4))
		_box(leaf, Vector3(0, 1.75, face), Vector3(0.5, 0.35, 0.02), _material(glass_color, 0.0, true))
		_box(leaf, Vector3(width / 2.0 - 0.4, 1.1, face), Vector3(0.08, 0.25, 0.06), _material(handle_color))

	# Every door is solid. Rooms are entered with E.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, DOOR_H, 0.2)
	shape.shape = box
	body.position.y = DOOR_H / 2.0
	body.add_child(shape)
	door.add_child(body)

	if dorm:
		# Move the "Press E" point in front of the door so it can still be seen
		for item in host.interactables:
			if str(item["name"]).begins_with("Room ") and Vector2(item["pos"].x - door.position.x,
					item["pos"].z - door.position.z).length() < cell:
				var facing := signf(door.position.z - item["pos"].z)
				item["pos"] = door.position + Vector3(0, 0, facing * 0.2)
				item["door_axis"] = Vector3(0, 0, -1) if horizontal else Vector3(-1, 0, 0)
	elif host.get("rooms"):
		var first_axis := Vector3(0, 0, -1) if horizontal else Vector3(-1, 0, 0)
		host.rooms.register_hall_door(door.position, first_axis, first_kind, second_kind)

func _add_lamps() -> void:
	var glow := _material(Color(1.0, 0.95, 0.82), 0.0, true)
	for y in range(rows.size()):
		for x in range(rows[y].length()):
			if x % 3 == 2 and y % 3 == 0 and _wanted(x, y) and not _kind(x, y) in ["#", "G"]:
				_box(self, Vector3((x + 0.5) * cell, wall_h - 0.02, (y + 0.5) * cell), Vector3(1.2, 0.05, 0.5), glow)
