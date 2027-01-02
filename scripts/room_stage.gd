extends "res://scripts/room.gd"

# 2.5D rooms as a "stage set": no front wall (the camera is there),
# side walls angled outward, and only a little camera movement.

# ---------- Numbers you can change ----------
const YAW_LIMIT := 18.0      # left / right, in degrees
const UP_LIMIT := 6.0        # up / down, in degrees
const SPLAY := 15.0          # how far the side walls open outward, in degrees
const CAM_HEIGHT := 1.7
# Which way a room is viewed (0, 90, 180, -90). Others use "face" from room_views.json.
const STAGE_FACE := {"dining_hall": 0.0, "garden": 0.0, "warehouse": 0.0}

const STAGE_FLOORS := {"room_15": "laminate.jpeg", "dining_hall": "laminate.jpeg",
	"kitchen": "laminate.jpeg", "laundry": "rubber_floor.jpeg",
	"warehouse": "concrete.jpeg", "mysterious_room": "concrete.jpeg"}

var stage_ready := false
var stage_right := Vector2.RIGHT
var stage_fwd := Vector2.UP
var stage_min := Vector2.ZERO    # smallest (sideways, depth) of the map room
var stage_size := Vector2.ONE    # size of the map room
var stage_half := 5.0            # half width of the back wall
var stage_depth := 7.0
var stage_doors := {-1: [], 1: []}   # depths already used on each side wall

# ---------- Building ----------

func _build_facility() -> void:
	var cells := _room_cells()       # must run while "eye" is still a map position
	var face: float = STAGE_FACE.get(room_id, snappedf(float(view.get("face", 0.0)), 90.0))
	var a := deg_to_rad(face)
	stage_right = Vector2(cos(a), -sin(a)).round()
	stage_fwd = Vector2(-sin(a), -cos(a)).round()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for c in cells:
		for corner in [Vector2.ZERO, Vector2.ONE]:
			var p: Vector2 = Vector2(c) + corner
			var q := Vector2(p.dot(stage_right), p.dot(stage_fwd))
			low = low.min(q)
			high = high.max(q)
	stage_min = low
	stage_size = high - low
	stage_half = clampf(stage_size.x * FacilityMap.CELL, 9.0, 13.0) / 2.0
	stage_depth = clampf(stage_size.y * FacilityMap.CELL, 6.0, 8.0)

	var cam_z := maxf(2.0, stage_half * 1.15 / 1.13 - stage_depth)
	eye = Vector3(0, CAM_HEIGHT, cam_z)
	yaw = 0.0
	stage_ready = true

	scene_pivot = Node3D.new()       # kept empty: the parent script rotates it
	world.add_child(scene_pivot)
	_build_light()
	_build_shell(cam_z)

func _build_light() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.75, 0.9) if room_id == "garden" else Color(0.05, 0.05, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.88, 0.95)
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 20, 0)
	sun.light_energy = 0.6
	world.add_child(sun)

func _build_shell(cam_z: float) -> void:
	var h := FacilityMap.WALL_H
	var t := tan(deg_to_rad(SPLAY))
	var reach := stage_depth + cam_z + 1.0     # side walls go past the camera
	var wide := (stage_half + reach * t) * 2.0 + 1.0
	var mid_z := -stage_depth + reach / 2.0

	var wall := _stage_material("neutral_wall.jpeg", Color(str(info.get("wall", "#bfb8a8"))).lightened(0.35))
	var floor_color := Color(str(info.get("floor", "#8a826a")))
	var floor_mat := _stage_material(str(STAGE_FLOORS.get(room_id, "")), floor_color.lightened(0.3))

	_stage_box(Vector3(0, -0.1, mid_z), Vector3(wide, 0.2, reach), floor_mat, "floor")
	if room_id != "garden":
		var top := _stage_material("ceiling_panel.jpeg", Color.WHITE, 8.0)
		_stage_box(Vector3(0, h + 0.1, mid_z), Vector3(wide, 0.2, reach), top, "ceiling")
	_stage_box(Vector3(0, h / 2.0, -stage_depth - 0.1), Vector3(stage_half * 2.0 + 0.2, h, 0.2), wall, "wall")

	var length := reach / cos(deg_to_rad(SPLAY))
	for s in [-1.0, 1.0]:
		var pos := Vector3(s * (stage_half + reach * t / 2.0 + 0.1), h / 2.0, mid_z)
		var side := _stage_box(pos, Vector3(0.2, h, length), wall, "wall")
		side.rotation_degrees.y = s * SPLAY

func _stage_material(file: String, tint: Color, tile := 2.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	var path := "res://textures/" + file
	if file != "" and ResourceLoader.exists(path):
		mat.albedo_texture = load(path)
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE / tile
	return mat

func _stage_box(pos: Vector3, size: Vector3, mat: Material, role: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = pos
	node.set_meta("room_build_role", role)
	world.add_child(node)
	return node

# ---------- Placing things ----------

# Map square -> x: -1 (left) to 1 (right), y: 0 (front) to 1 (back)
func _stage_uv(col: float, row: float) -> Vector2:
	var p := Vector2(col, row)
	var q := Vector2(p.dot(stage_right), p.dot(stage_fwd)) - stage_min
	return Vector2(clampf(q.x / stage_size.x * 2.0 - 1.0, -1.0, 1.0),
		clampf(q.y / stage_size.y, 0.0, 1.0))

func _half_at(v: float) -> float:
	return stage_half + (1.0 - v) * stage_depth * tan(deg_to_rad(SPLAY))

func _map_pos(col: float, row: float, height: float) -> Vector3:
	if not stage_ready:
		return super(col, row, height)
	var uv := _stage_uv(col, row)
	var v := clampf(uv.y, 0.2, 0.9)
	return Vector3(uv.x * _half_at(v) * 0.85, height, -v * stage_depth)

func _add_cutout(data: Dictionary) -> void:
	var before := spots.size()
	super(data)
	if spots.size() == before:
		return
	var node: MeshInstance3D = spots.back()["node"]
	if data.has("stage"):    # [x: -1..1, height, depth: 0 front .. 1 back]
		var p: Array = data["stage"]
		node.position = Vector3(p[0] * _half_at(p[2]) * 0.9, p[1], -p[2] * stage_depth + 0.05)
		node.rotation = Vector3.ZERO
		return
	var at: Array = view["spots"][str(data["name"])]
	var door := _is_door(data)
	if not door and at.size() < 3:
		return                       # free-standing thing, already placed

	# Doors and wall items go flat against a wall
	if door:
		var size := Vector2(1.5, 2.4)
		(node.mesh as QuadMesh).size = size
		spots.back()["size"] = size
	var uv := _stage_uv(at[0], at[1])
	var on_back := (1.0 - uv.y) * stage_depth < (1.0 - absf(uv.x)) * stage_half
	var out := 0.19 if door else 0.04
	var normal := Vector3(0, 0, 1)
	if on_back:
		node.position = Vector3(uv.x * (stage_half - 1.0), node.position.y, -stage_depth + out)
		node.rotation = Vector3.ZERO
	else:
		var s := 1 if uv.x >= 0.0 else -1
		var v := _free_depth(s, clampf(uv.y, 0.3, 0.85))
		var a := deg_to_rad(SPLAY)
		normal = Vector3(-s * cos(a), 0, sin(a))
		node.position = Vector3(s * _half_at(v), node.position.y, -v * stage_depth) + normal * out
		node.rotation = Vector3(0, atan2(normal.x, normal.z), 0)

	if door:     # a visible door behind the clickable area
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(str(data.get("color", "#41707a")))
		var panel := _stage_box(node.position - normal * 0.05, Vector3(1.5, 2.4, 0.06), mat, "door")
		panel.rotation = node.rotation

# Stops two side-wall doors from sitting on top of each other
func _free_depth(side: int, wanted: float) -> float:
	var pick := wanted
	for v in [wanted, 0.3, 0.55, 0.8]:
		var free := true
		for used in stage_doors[side]:
			if absf(float(used) - v) * stage_depth < 1.7:
				free = false
		if free:
			pick = v
			break
	stage_doors[side].append(pick)
	return pick

# ---------- Camera ----------

func _pan(mouse: Vector2, delta: float) -> void:
	var push := Vector2(_edge_push(mouse.x, field.size.x), _edge_push(mouse.y, field.size.y))
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		push.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		push.x += 1.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		push.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		push.y += 1.0
	push = push.clamp(-Vector2.ONE, Vector2.ONE)
	pan_push = push
	yaw = clampf(yaw - push.x * PAN_SPEED * 0.6 * delta, -YAW_LIMIT, YAW_LIMIT)
	pitch = clampf(pitch - push.y * PAN_SPEED * 0.3 * delta, -UP_LIMIT, UP_LIMIT)
	camera.rotation_degrees = Vector3(pitch, yaw, 0)

func _set_dialogue_yaw(value: float) -> void:
	super(clampf(value, -YAW_LIMIT, YAW_LIMIT))
	
func _person_yaw(wanted: float) -> float:
	return clampf(wanted, -YAW_LIMIT, YAW_LIMIT)

# There are no map walls between the camera and the stage
func _behind_wall(_point: Vector3) -> bool:
	return false
