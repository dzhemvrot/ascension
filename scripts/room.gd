extends CanvasLayer

# Investigation room: you stand on one spot and turn the camera.
# The room is built from the SAME map and textures as the 3D hallway.
# Where you stand and where things are comes from res://data/room_views.json
# (positions are map squares: [column, row], plus a facing angle for wall items).
# Click or E inspects what is under the reticle, right click or Q leaves.

signal inspected(spot)
signal door_used(spot)
signal exit_requested

const DATA_PATH := "res://data/rooms.json"
const VIEWS_PATH := "res://data/room_views.json"
const Decor := preload("res://scripts/facility_decor.gd")

const EYE_HEIGHT := 1.6
const NORMAL_FOV := 65.0
const PITCH_LIMIT := 40.0
const PAN_SPEED := 75.0
const EDGE_ZONE := 0.15
const ALPHA_CUTOFF := 0.1
const HOVER_BRIGHTEN := 0.3
const DEFAULT_ACCENT := "#f2d600"
const ZOOM_SECONDS := 0.45
const FADE_SECONDS := 0.35
const WOBBLE_DEGREES := 7.0
const WOBBLE_SWINGS := 2.0
const WOBBLE_DELAY := 0.12   # seconds until the lock-on lines reach the target

# Same base colors the hallway uses
const FLOOR_COLORS := {
	".": Color(0.45, 0.43, 0.38), "D": Color(0.5, 0.45, 0.35),
	"K": Color(0.9, 0.85, 0.6), "W": Color(0.4, 0.4, 0.42),
	"H": Color(0.75, 0.7, 0.3), "G": Color(0.25, 0.5, 0.25),
	"T": Color(0.45, 0.5, 0.6), "E": Color(0.6, 0.6, 0.65),
	"L": Color(0.5, 0.6, 0.65), "S": Color(0.5, 0.4, 0.3),
}

var room_id := ""
var info: Dictionary = {}
var view: Dictionary = {}
var eye := Vector3.ZERO
var camera: Camera3D
var world: SubViewport
var scene_pivot: Node3D
var field: Control
var hud: Hud
var reticle: Reticle
var lock_on: LockOn
var dialogue_portraits: Control
var spots: Array = []       # each: {"node", "size", "data", "mat", "base", "image"?}
var yaw := 0.0              # degrees
var pitch := 0.0
var pan_push := Vector2.ZERO
var accent := Color(DEFAULT_ACCENT)

var busy := false           # the camera is moving, ignore input
var focused := false        # zoomed in on something
var home := Vector3.ZERO    # yaw, pitch, fov before zooming in
var hidden_spot: Node3D     # cutout hidden while its big sprite is on screen
var inspected_names: Array = []
var building := false
var dialogue_hidden_states: Array = []
var reticle_suppressed := false
var dialogue_camera_tween: Tween
var dialogue_camera_active := false
var dialogue_home_yaw := 0.0
var dialogue_scene_home_yaw := 0.0
var dialogue_last_speaker := ""
var dialogue_base_right := Vector3.RIGHT
var dialogue_last_target_yaw := 0.0
var dialogue_has_target := false
var dialogue_last_portrait_character := ""
var dialogue_last_portrait_position := Vector3.ZERO
var dialogue_last_portrait_side := 0


# A bare copy of the facility for facility_decor.gd to decorate
class Shell extends Node3D:
	var interactables: Array = []
	var player: Node3D


# The cursor: a ring with a plus, and a bubble beside it showing what you can do.
class Reticle extends Control:
	var accent := Color.WHITE
	var icon := ""            # "", "inspect", "talk" or "door"
	var flip := false
	var hot := false:
		set(value):
			if value != hot:
				hot = value
				queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 100

	func _draw() -> void:
		var shade := Color(0, 0, 0, 0.8)
		var color := accent if hot else accent.lerp(Color.WHITE, 0.55)
		var r := 14.0 if hot else 11.0
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, shade, 5.0, true)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 32, color, 3.0, true)
		var a := r * 0.55
		for pair in [[Vector2(-a, 0), Vector2(a, 0)], [Vector2(0, -a), Vector2(0, a)]]:
			draw_line(pair[0], pair[1], shade, 5.0)
			draw_line(pair[0], pair[1], color, 3.0)
		if icon != "":
			_draw_bubble()

	func _draw_bubble() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-0.5 if flip else 0.5, 0.5))
		var dark := Color(0.1, 0.1, 0.09)
		var c := Vector2(94, 0)
		var tail := PackedVector2Array([Vector2(36, 0), Vector2(60, -17), Vector2(60, 17)])
		draw_colored_polygon(tail, dark)
		draw_line(tail[0], tail[1], accent, 4.0)
		draw_line(tail[0], tail[2], accent, 4.0)
		draw_circle(c, 43.0, dark)
		draw_arc(c, 43.0, 0.0, TAU, 40, accent, 4.0)
		match icon:
			"inspect":
				var col := Color(0.62, 0.58, 0.95)
				draw_arc(c + Vector2(-4, -4), 15.0, 0.0, TAU, 24, col, 5.0)
				draw_line(c + Vector2(7, 7), c + Vector2(22, 22), col, 7.0)
			"talk":
				var col := Color(0.88, 0.25, 0.82)
				draw_rect(Rect2(c + Vector2(-24, -17), Vector2(48, 30)), col)
				draw_colored_polygon(PackedVector2Array([
					c + Vector2(-14, 12), c + Vector2(-2, 12), c + Vector2(-16, 25)]), col)
				for i in range(3):
					draw_circle(c + Vector2(-12.0 + i * 12.0, -2), 3.5, dark)
			"door":
				var col := Color.WHITE
				draw_polyline(PackedVector2Array([c + Vector2(-8, -18), c + Vector2(12, 0), c + Vector2(-8, 18)]), col, 7.0)
				draw_line(c + Vector2(-22, 0), c + Vector2(10, 0), col, 7.0)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# The examine animation: two lines sweep in and frames close around the object
class LockOn extends Control:
	var target := Rect2()
	var progress := 0.0:
		set(value):
			progress = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _glow_line(a: Vector2, b: Vector2) -> void:
		draw_line(a, b, Color(1, 1, 1, 0.25), 11.0)
		draw_line(a, b, Color.WHITE, 3.0)

	func _draw() -> void:
		var p := 1.0 - pow(1.0 - progress, 3.0)
		var c := target.get_center()
		var x := lerpf(size.x, c.x, p)
		var y := lerpf(0.0, c.y, p)
		_glow_line(Vector2(x, 0), Vector2(x, size.y))
		_glow_line(Vector2(0, y), Vector2(size.x, y))
		for i in range(3):
			var grow := (1.0 - p) * (260.0 + i * 140.0) + i * 16.0 + 6.0
			var r := target.grow(grow)
			draw_rect(r, Color(1, 1, 1, 0.9 - i * 0.25), false, 3.0)


# Corner tag, arrows and the name bar
class Hud extends Control:
	var accent := Color.WHITE
	var room_name := ""
	var chapter_text := ""
	var evidence_count := 0
	var hover_name := ""
	var can_up := true
	var can_down := true
	var push := Vector2.ZERO
	var talking := false
	var font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Arial", "Helvetica", "sans-serif"])
		f.font_weight = 700
		font = f

	func _text(pos: Vector2, text: String, font_size: int, color := Color.WHITE) -> void:
		draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color(0, 0, 0, 0.7))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func _arrow(center: Vector2, dir: Vector2, active: bool, pushing: bool) -> void:
		if not active:
			return
		var side := dir.orthogonal() * 10.0
		var back := center - dir * 7.0
		draw_polyline(PackedVector2Array([back + side, center, back - side]),
			Color(1, 1, 1, 0.9 if pushing else 0.35), 3.0, true)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		if talking:
			return
		var dark := Color(0.08, 0.08, 0.09, 0.8)
		_arrow(Vector2(w / 2.0, 16.0), Vector2.UP, can_up, push.y < -0.05)
		_arrow(Vector2(w / 2.0, h - 16.0), Vector2.DOWN, can_down, push.y > 0.05)
		_arrow(Vector2(16.0, h / 2.0), Vector2.LEFT, true, push.x < -0.05)
		_arrow(Vector2(w - 16.0, h / 2.0), Vector2.RIGHT, true, push.x > 0.05)
		if hover_name != "":
			var name_w := font.get_string_size(hover_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			var bar := Rect2((w - name_w) / 2.0 - 18.0, h - 76.0, name_w + 36.0, 36.0)
			draw_rect(bar, dark)
			draw_rect(Rect2(bar.position.x, bar.end.y - 3.0, bar.size.x, 3.0), accent)
			_text(bar.position + Vector2(18, 25), hover_name, 22)


# ---------- Setup ----------

func _ready() -> void:
	layer = 2
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
	info = _load_entry(DATA_PATH)
	view = _load_entry(VIEWS_PATH)
	accent = Color(str(info.get("accent", DEFAULT_ACCENT)))
	var at: Array = view.get("view", info.get("cell", [20.5, 16.0]))
	eye = _map_pos(at[0], at[1], EYE_HEIGHT)
	yaw = float(view.get("face", 0.0))
	_build_world()
	for data in info.get("hotspots", []):
		_add_cutout(data)
	_validate_required_inspections()
	_build_ui(str(info.get("name", "")))
	DialogueManager.line_shown.connect(_on_line_shown)
	get_viewport().warp_mouse.call_deferred(get_viewport().get_visible_rect().size / 2.0)
	_build_decor()

func _load_entry(path: String) -> Dictionary:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY or not data.has(room_id):
		push_error("Bad JSON or missing room " + room_id + " in " + path)
		return {}
	return data[room_id]

func _map_pos(col: float, row: float, height: float) -> Vector3:
	return Vector3(col * FacilityMap.CELL, height, row * FacilityMap.CELL)

func _build_world() -> void:
	var container := SubViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)

	world = SubViewport.new()
	world.own_world_3d = true
	container.add_child(world)

	_build_facility()

	camera = Camera3D.new()
	camera.position = eye
	camera.fov = NORMAL_FOV
	camera.rotation_degrees = Vector3(pitch, yaw, 0)
	world.add_child(camera)
	camera.current = true

# Same boxes as hallway_3d.gd, then facility_decor.gd adds textures, doors and lamps
func _build_facility() -> void:
	var shell := Shell.new()
	shell.player = Node3D.new()
	shell.player.position = Vector3(-1000, 0, -1000)   # far away, so doors stay shut
	shell.add_child(shell.player)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.9)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 0.8
	world.add_child(sun)

	var cell := FacilityMap.CELL
	var wall_h := FacilityMap.WALL_H
	var inside := _room_cells()
	for row in range(FacilityMap.ROWS.size()):
		var line: String = FacilityMap.ROWS[row]
		for col in range(line.length()):
			var ch: String = line[col]
			var at := Vector2i(col, row)
			var center := Vector3((col + 0.5) * cell, 0, (row + 0.5) * cell)
			if inside.has(at):
				_add_box(shell, center + Vector3(0, -0.1, 0), Vector3(cell, 0.2, cell), FLOOR_COLORS.get(ch, Color(0.4, 0.4, 0.4)), "floor")
				if ch != "G":
					_add_box(shell, center + Vector3(0, wall_h + 0.1, 0), Vector3(cell, 0.2, cell), Color(0.8, 0.8, 0.82), "ceiling")
			elif ch == "#" and _touches(at, inside):
				_add_box(shell, center + Vector3(0, wall_h / 2.0, 0), Vector3(cell, wall_h, cell), Color(0.75, 0.7, 0.6), "wall")
			elif ch == "=" and _touches(at, inside):
				Decor.build_window(shell, center, cell, false)
	var decor := Decor.new()
	decor.only_cells = inside
	shell.add_child(decor)
	scene_pivot = Node3D.new()
	scene_pivot.position = eye
	world.add_child(scene_pivot)
	shell.position = -eye
	scene_pivot.add_child(shell)

func _add_box(parent: Node, pos: Vector3, size: Vector3, color: Color, build_role: String) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = pos
	node.set_meta("room_build_role", build_role)
	parent.add_child(node)

func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat

func _is_door(data: Dictionary) -> bool:
	return data.has("to") or data.has("back") or data.get("exit", false)

# True if the current world file put this thing in the facility
func _in_world(item_name: String) -> bool:
	for item in get_parent().interactables:
		if item["name"] == item_name:
			return true
	return false

func _add_cutout(data: Dictionary) -> void:
	var spot_name := str(data.get("name", ""))
	if GameState.is_dead(spot_name):
		return
	var gathering_world := str(data.get("phase_world", ""))
	var is_gathering_cutout := not gathering_world.is_empty() and str(Story.phase().get("world", "")) == gathering_world
	if data.has("use") and not data.get("always", false) and not _in_world(str(data["use"])) and not is_gathering_cutout:
		return
	var placed: Dictionary = view.get("spots", {})
	if not placed.has(spot_name):
		push_warning("No position in room_views.json for " + room_id + " / " + spot_name)
		return
	var at: Array = placed[spot_name]
	var size := Vector2(data["size"][0], data["size"][1])
	var height: float = data["pos"][1]
	var door := _is_door(data)

	var tex: Texture2D = null
	var art := str(data.get("art", ""))
	if art != "" and ResourceLoader.exists(art):
		tex = load(art)
	elif Cast.is_character(spot_name):
		tex = Assets.sprite(spot_name)
	if tex != null:
		size.x = size.y * tex.get_width() / tex.get_height()   # never stretch a sprite
	if door:
		# Sit on the real doorway: the dining hall's corridor door is two squares wide
		var squares := 2 if room_id == "dining_hall" and spot_name == "Corridor" else 1
		size = Vector2(squares * FacilityMap.CELL - 0.32, 2.4)
		height = 1.2

	var mesh := QuadMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = _map_pos(at[0], at[1], height)
	var toward := eye - node.position
	node.rotation.y = atan2(toward.x, toward.z)            # face the player
	if at.size() > 2:
		node.rotation_degrees.y = at[2]                    # doors and wall items
	if spot_name == "Body":
		node.position.y = 0.05                             # lies on the floor
		node.rotation = Vector3(-PI / 2.0, 0, 0)

	var entry := {"node": node, "size": size, "data": data}
	var mat: StandardMaterial3D
	var base := Color.WHITE
	if door:
		# Invisible until hovered, so you see the textured door itself
		base = Color(accent, 0.0)
		mat = _flat_material(base)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif tex != null:
		mat = _flat_material(base)
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			entry["image"] = img
	else:
		base = Color(str(data.get("color", "#777777")))
		mat = _flat_material(base)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = mat
	entry["mat"] = mat
	entry["base"] = base

	if data.has("use"):
		for item in get_parent().interactables:
			if str(item.get("name", "")) == str(data["use"]) and item.has("trigger_after") \
					and not get_parent()._trigger_requirements_met(item):
				node.visible = false
	world.add_child(node)
	spots.append(entry)

func _build_ui(room_name: String) -> void:
	dialogue_portraits = preload("res://scripts/dialogue_portraits.gd").new()
	dialogue_portraits.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dialogue_portraits)

	hud = Hud.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.accent = accent
	hud.room_name = room_name
	add_child(hud)

	field = Control.new()
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(field)
	lock_on = LockOn.new()
	lock_on.set_anchors_preset(Control.PRESET_FULL_RECT)
	field.add_child(lock_on)
	reticle = Reticle.new()
	reticle.accent = accent
	field.add_child(reticle)

# Reveal the investigation view after the hallway transition has faded out.
func build_in() -> void:
	preload("res://scripts/room_build.gd").play(self)
	camera.fov = NORMAL_FOV + 14.0
	create_tween().tween_property(camera, "fov", NORMAL_FOV, 0.45) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# ---------- Looking around ----------

func _edge_push(value: float, total: float) -> float:
	var margin := total * EDGE_ZONE
	if margin <= 0.0:
		return 0.0
	if value < margin:
		return -pow(clampf(1.0 - value / margin, 0.0, 1.0), 1.5)
	if value > total - margin:
		return pow(clampf(1.0 - (total - value) / margin, 0.0, 1.0), 1.5)
	return 0.0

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
	yaw = wrapf(yaw - push.x * PAN_SPEED * delta, -180.0, 180.0)
	pitch = clampf(pitch - push.y * PAN_SPEED * 0.7 * delta, -PITCH_LIMIT, PITCH_LIMIT)
	camera.rotation_degrees = Vector3(pitch, yaw, 0)

# ---------- Zooming ----------

# Where a piece is on screen right now
func _screen_rect(entry: Dictionary) -> Rect2:
	var node: MeshInstance3D = entry["node"]
	var half: Vector2 = entry["size"] / 2.0
	var rect := Rect2(camera.unproject_position(node.global_position), Vector2.ZERO)
	for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p: Vector3 = node.global_transform * Vector3(corner.x * half.x, corner.y * half.y, 0)
		if not camera.is_position_behind(p):
			rect = rect.expand(camera.unproject_position(p))
	return rect

# t goes 0..1 and moves the camera from "from" to "to" (yaw, pitch, fov)
func _move_camera(t: float, from: Vector3, to: Vector3) -> void:
	yaw = rad_to_deg(lerp_angle(deg_to_rad(from.x), deg_to_rad(to.x), t))
	pitch = lerpf(from.y, to.y, t)
	camera.fov = lerpf(from.z, to.z, t)
	camera.rotation_degrees = Vector3(pitch, yaw, 0)

func _camera_tween(to: Vector3) -> Tween:
	var from := Vector3(yaw, pitch, camera.fov)
	var t := create_tween()
	t.tween_method(_move_camera.bind(from, to), 0.0, 1.0, ZOOM_SECONDS) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	return t

func _examine(entry: Dictionary) -> void:
	busy = true
	home = Vector3(yaw, pitch, camera.fov)
	var node: MeshInstance3D = entry["node"]
	var size: Vector2 = entry["size"]
	var to := node.position - eye
	var fov := clampf(rad_to_deg(2.0 * atan(maxf(size.x, size.y) * 1.2 / to.length())), 22.0, 55.0)
	var target_yaw := rad_to_deg(atan2(-to.x, -to.z))
	# Aim a little low so the object stays above the text box
	var target_pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length())) - fov * 0.12

	lock_on.visible = true
	lock_on.modulate.a = 1.0
	if Cast.is_character(str(entry["data"].get("name", ""))):
		_wobble(entry)
	var lines := create_tween()
	lines.tween_method(func(v: float):
		lock_on.target = _screen_rect(entry)
		lock_on.progress = v, 0.0, 1.0, 0.3)
	lines.tween_interval(0.08)
	lines.tween_callback(func():
		var person := Cast.is_character(str(entry["data"].get("name", "")))
		var goal := Vector3(target_yaw, target_pitch, fov)
		if person:
			goal = Vector3(_person_yaw(target_yaw), home.y, home.z)   # turn, don't zoom
		var move := _camera_tween(goal)
		move.parallel().tween_property(lock_on, "modulate:a", 0.0, ZOOM_SECONDS * 0.6)
		move.finished.connect(func():
			lock_on.visible = false
			busy = false
			focused = true
			var inspected_name := str(entry["data"].get("name", ""))
			if not inspected_names.has(inspected_name):
				inspected_names.append(inspected_name)
			Story.note("seen:%s/%s" % [room_id, inspected_name])
			inspected.emit(entry["data"])
			if person:
				_show_talk_partner(inspected_name)))
				
func _person_yaw(wanted: float) -> float:
	return wanted

# Rocks the cutout left and right, pivoting at its feet
func _wobble(entry: Dictionary) -> void:
	var node: MeshInstance3D = entry["node"]
	var rest := node.transform
	var feet: Vector3 = rest.origin - rest.basis.y.normalized() * (entry["size"].y / 2.0)
	var t := node.create_tween()
	t.tween_interval(WOBBLE_DELAY)
	t.tween_method(func(v: float):
		var angle := sin(v * TAU * WOBBLE_SWINGS) * (1.0 - v) * deg_to_rad(WOBBLE_DEGREES)
		var rot := Basis(rest.basis.z.normalized(), angle)
		node.transform = Transform3D(rot * rest.basis, feet + rot * (rest.origin - feet)),
		0.0, 1.0, ZOOM_SECONDS)

# Shows the chosen character at once, even if Asahi speaks first
func _show_talk_partner(who: String) -> void:
	if not _talking():
		return
	var first := str(DialogueManager.current_line.get("speaker", ""))
	if first == "Asahi" or first == who:
		dialogue_portraits.present(who, "idle", 1)

func _unfocus() -> void:
	focused = false
	busy = true
	_hide_portrait()
	_camera_tween(home).finished.connect(func(): busy = false)

# ---------- Talking sprites ----------

func _on_line_shown(speaker: String, _text: String) -> void:
	if get_parent().get("dialogue_world_view") == true:
		return
	_hide_all_character_spots()
	var line: Dictionary = DialogueManager.current_line
	var who := str(line.get("portrait", speaker))
	var show_sprite := bool(line.get("sprite", speaker != "Asahi" or line.has("portrait"))) and who != ""
	if speaker == "Asahi" and not line.has("portrait") and not bool(line.get("sprite", false)):
		dialogue_portraits.show_asahi(str(line.get("emotion", "idle")))
		return
	if not show_sprite or not Cast.is_character(who):
		dialogue_portraits.clear()
		return
	dialogue_portraits.hide_asahi()
	var side := _dialogue_side_for(who)
	if Cast.several_speakers(DialogueManager.lines) and who == speaker:
		_pan_dialogue_to_speaker(speaker)
	var emotion := str(line.get("emotion", "idle"))
	call_deferred("_present_dialogue_portrait", who, emotion, side)

func _present_dialogue_portrait(speaker: String, emotion: String, side: int) -> void:
	if _talking() and is_instance_valid(dialogue_portraits):
		dialogue_portraits.present(speaker, emotion, side)

func _dialogue_group_center() -> Vector3:
	var positions := {}
	for line in DialogueManager.lines:
		var speaker := str(line.get("speaker", ""))
		for entry in spots:
			if str(entry["data"].get("name", "")) == speaker and not positions.has(speaker):
				positions[speaker] = entry["node"].global_position
				break
	if positions.is_empty():
		return eye
	var total := Vector3.ZERO
	for at in positions.values():
		total += at
	return total / float(positions.size())

func _dialogue_side_for(speaker: String) -> int:
	if not dialogue_camera_active:
		dialogue_base_right = camera.global_transform.basis.x
	for entry in spots:
		if str(entry["data"].get("name", "")) != speaker:
			continue
		var node: Node3D = entry["node"]
		var side := dialogue_last_portrait_side
		if dialogue_last_portrait_character != speaker:
			var reference := _dialogue_group_center() if dialogue_last_portrait_character == "" else dialogue_last_portrait_position
			var horizontal := dialogue_base_right.dot(node.global_position - reference)
			if absf(horizontal) < 0.05:
				side = -dialogue_last_portrait_side if dialogue_last_portrait_side != 0 else 1
			else:
				side = -1 if horizontal < 0.0 else 1
			dialogue_last_portrait_character = speaker
			dialogue_last_portrait_position = node.global_position
			dialogue_last_portrait_side = side
		return side
	return 1

func _set_dialogue_yaw(value: float) -> void:
	yaw = value
	camera.rotation_degrees = Vector3(pitch, yaw, 0)

func _pan_dialogue_to_speaker(speaker: String) -> void:
	if speaker == dialogue_last_speaker:
		return
	for entry in spots:
		if str(entry["data"].get("name", "")) != speaker:
			continue
		dialogue_last_speaker = speaker
		if not dialogue_camera_active:
			dialogue_camera_active = true
			dialogue_home_yaw = yaw
			dialogue_scene_home_yaw = scene_pivot.rotation.y
		var to_speaker: Vector3 = entry["node"].position - eye
		var target_yaw := rad_to_deg(atan2(-to_speaker.x, -to_speaker.z))
		var reference_yaw := dialogue_last_target_yaw if dialogue_has_target else yaw
		var delta_yaw := wrapf(target_yaw - reference_yaw, -180.0, 180.0)
		var pan := clampf(delta_yaw, -22.0, 22.0)
		dialogue_last_target_yaw = target_yaw
		dialogue_has_target = true
		if absf(pan) < 0.5:
			return
		if is_instance_valid(dialogue_camera_tween) and dialogue_camera_tween.is_running():
			dialogue_camera_tween.kill()
		dialogue_camera_tween = create_tween()
		dialogue_camera_tween.set_parallel(true)
		dialogue_camera_tween.tween_method(_set_dialogue_yaw, yaw, yaw + pan, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		# The environment follows most of the camera movement, leaving a subtle parallax shift.
		dialogue_camera_tween.tween_property(scene_pivot, "rotation:y", scene_pivot.rotation.y + deg_to_rad(pan * 0.25), 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		return

func _restore_dialogue_view() -> void:
	if not dialogue_camera_active:
		return
	dialogue_camera_active = false
	busy = true
	if is_instance_valid(dialogue_camera_tween) and dialogue_camera_tween.is_running():
		dialogue_camera_tween.kill()
	dialogue_camera_tween = create_tween()
	dialogue_camera_tween.set_parallel(true)
	dialogue_camera_tween.tween_method(_set_dialogue_yaw, yaw, dialogue_home_yaw, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	dialogue_camera_tween.tween_property(scene_pivot, "rotation:y", dialogue_scene_home_yaw, 0.26).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	dialogue_camera_tween.chain().tween_callback(func():
		busy = false
		dialogue_last_speaker = ""
		dialogue_has_target = false)

func _placeholder(who: String) -> Texture2D:
	var col := Cast.color_of(who)
	var img := Image.create(200, 400, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(35, 120, 130, 280), col)
	img.fill_rect(Rect2i(60, 20, 80, 90), col.lightened(0.4))
	return ImageTexture.create_from_image(img)

func set_reticle_suppressed(suppressed: bool) -> void:
	reticle_suppressed = suppressed
	if is_instance_valid(reticle):
		reticle.visible = not suppressed

func hide_all_character_spots() -> void:
	_hide_all_character_spots()
	set_reticle_suppressed(true)

func restore_character_spots() -> void:
	_show_hidden_spot()
	set_reticle_suppressed(false)

func _hide_all_character_spots() -> void:
	if not dialogue_hidden_states.is_empty():
		return
	for s in spots:
		if Cast.is_character(str(s["data"].get("name", ""))):
			dialogue_hidden_states.append({"entry": s, "visible": s["node"].visible})
			_fade_spot(s, false)

func _show_hidden_spot() -> void:
	for state in dialogue_hidden_states:
		if state["visible"]:
			_fade_spot(state["entry"], true)
		else:
			state["entry"]["node"].visible = false
	dialogue_hidden_states.clear()
	hidden_spot = null

func _fade_spot(entry: Dictionary, show_it: bool) -> void:
	var node: MeshInstance3D = entry["node"]
	var old: Tween = entry.get("fade_tween")
	if old and old.is_valid():
		old.kill()
	if show_it and not node.visible:
		_set_fade(0.0, entry)
		node.visible = true
	if not node.visible:
		return
	var t := node.create_tween()
	entry["fade_tween"] = t
	t.tween_method(_set_fade.bind(entry), float(entry.get("alpha", 1.0)),
		1.0 if show_it else 0.0, FADE_SECONDS)
	if not show_it:
		t.tween_callback(node.hide)

func _set_fade(value: float, entry: Dictionary) -> void:
	entry["alpha"] = value
	var mat: StandardMaterial3D = entry["mat"]
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	mat.albedo_color.a = entry["base"].a * value
	for child in entry["node"].get_children():
		if child is Label3D:
			child.modulate.a = value
			child.outline_modulate.a = value

func _hide_portrait() -> void:
	dialogue_portraits.clear()
	dialogue_last_speaker = ""
	dialogue_has_target = false
	dialogue_last_portrait_character = ""
	dialogue_last_portrait_position = Vector3.ZERO
	dialogue_last_portrait_side = 0
	_show_hidden_spot()
	_restore_dialogue_view()

# ---------- Picking ----------

func _talking() -> bool:
	var host = get_parent()
	return host.get("in_dialogue") == true and host.get("dialogue_world_view") != true

func _opaque_at(entry: Dictionary, p: Vector3) -> bool:
	var img: Image = entry.get("image")
	if img == null:
		return true
	var size: Vector2 = entry["size"]
	var px := clampi(int((p.x / size.x + 0.5) * img.get_width()), 0, img.get_width() - 1)
	var py := clampi(int((0.5 - p.y / size.y) * img.get_height()), 0, img.get_height() - 1)
	return img.get_pixel(px, py).a >= ALPHA_CUTOFF

# True if a wall is between the player and this point
func _behind_wall(point: Vector3) -> bool:
	var steps := int(eye.distance_to(point) / 0.1) + 1
	for i in range(steps):
		var p := eye.lerp(point, float(i) / steps)
		var col := int(floor(p.x / FacilityMap.CELL))
		var row := int(floor(p.z / FacilityMap.CELL))
		if p.y < FacilityMap.WALL_H and FacilityMap.ROWS[row][col] == "#":
			return true
	return false

func _spot_at(screen_pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var best := INF
	var found := {}
	for s in spots:
		var node: MeshInstance3D = s["node"]
		if not node.visible:
			continue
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
		if absf(p.x) > half.x or absf(p.y) > half.y:
			continue
		if not _opaque_at(s, p) or _behind_wall(from + dir * t):
			continue
		best = t
		found = s
	return found

func _icon_for(data: Dictionary) -> String:
	if data.has("icon"):
		return str(data["icon"])
	if _is_door(data):
		return "door"
	if Cast.is_character(str(data.get("name", ""))):
		return "talk"
	return "inspect"

func _process(delta: float) -> void:
	var talking := _talking()
	if talking:
		_hide_all_character_spots()
	if focused and not busy and not talking:
		_unfocus()
	elif not talking and not busy:
		if dialogue_portraits.has_active():
			_hide_portrait()
		else:
			_show_hidden_spot()
			_restore_dialogue_view()

	var locked := talking or busy or focused
	var mouse := field.get_local_mouse_position()
	mouse = mouse.clamp(Vector2.ZERO, field.size)
	if not locked:
		_pan(mouse, delta)
	else:
		pan_push = Vector2.ZERO

	var hit := {} if locked else _spot_at(mouse)
	var has_hit := not hit.is_empty()

	reticle.position = mouse
	reticle.visible = not locked and not reticle_suppressed
	reticle.hot = has_hit
	reticle.flip = mouse.x > field.size.x - 190.0
	var icon := _icon_for(hit["data"]) if has_hit else ""
	if icon != reticle.icon:
		reticle.icon = icon
		reticle.queue_redraw()

	if has_hit:
		var hovered: Dictionary = hit["data"]
		var hovered_name := str(hovered.get("name", ""))
		hud.hover_name = Cast.shown_name(hovered_name) if Cast.is_character(hovered_name) else str(hovered.get("label", hovered_name))
	else:
		hud.hover_name = ""
	hud.chapter_text = "INVESTIGATION" if GameState.body_found else "DAILY LIFE"
	hud.evidence_count = GameState.evidence.size()
	hud.talking = locked
	hud.push = pan_push
	hud.can_up = pitch < PITCH_LIMIT - 0.5
	hud.can_down = pitch > -PITCH_LIMIT + 0.5
	hud.queue_redraw()

	for s in spots:
		var mat: StandardMaterial3D = s["mat"]
		var base: Color = s["base"]
		var on: bool = has_hit and s["node"] == hit["node"]
		var color: Color = base
		if _is_door(s["data"]):
			color = Color(base, 0.25 if on else 0.0)
		elif on:
			color = base.lightened(HOVER_BRIGHTEN) if base != Color.WHITE else Color(1.35, 1.35, 1.35)
		color.a *= float(s.get("alpha", 1.0))
		mat.albedo_color = color

func _validate_required_inspections() -> void:
	var hotspot_names: Array = []
	for data in info.get("hotspots", []):
		hotspot_names.append(str(data.get("name", "")))
	for required_name in info.get("required_inspections", []):
		var name := str(required_name)
		if "/" in name:
			continue    # lives in another room
		if not hotspot_names.has(name):
			push_error("Required inspection '%s' has no hotspot in room '%s'." % [name, room_id])
			continue
		if not view.get("spots", {}).has(name):
			push_error("Required inspection '%s' has no room-view position in room '%s'." % [name, room_id])
			continue
		var instantiated := false
		for entry in spots:
			if str(entry["data"].get("name", "")) == name and is_instance_valid(entry["node"]):
				instantiated = true
				break
		if not instantiated:
			push_error("Required inspection '%s' did not create an interactable hotspot in room '%s'." % [name, room_id])

func _missing_required_inspections() -> Array:
	var missing: Array = []
	for required_name in info.get("required_inspections", []):
		var entry := str(required_name)
		var key := "seen:" + (entry if "/" in entry else room_id + "/" + entry)
		if not inspected_names.has(entry) and not Story.chapter_done.has(key):
			missing.append(entry.get_file())
	return missing

func _format_missing_inspections(missing: Array) -> String:
	var names: Array[String] = []
	for item in missing:
		names.append("the " + str(item))
	if names.size() == 1:
		return names[0]
	if names.size() == 2:
		return names[0] + " and " + names[1]
	var joined := ""
	for i in range(names.size() - 1):
		if i > 0:
			joined += ", "
		joined += names[i]
	return joined + ", and " + names.back()

func _exit_is_blocked() -> bool:
	return not _missing_required_inspections().is_empty()

func _request_exit() -> void:
	var missing := _missing_required_inspections()
	if not missing.is_empty():
		var locked_text := "I still need to inspect %s." % _format_missing_inspections(missing)
		get_parent()._start_dialogue([{"speaker": "Asahi", "text": locked_text, "thought": true}])
		return
	var key := "seen:" + room_id + "/exit"
	if Story.chapter == 0 and info.has("exit_lines") and not Story.chapter_done.has(key):
		Story.note(key)
		get_parent()._start_dialogue(info["exit_lines"].duplicate(true), "exit_room")
		return
	exit_requested.emit()

func set_spot_visible(spot_name: String, is_visible: bool) -> void:
	for entry in spots:
		if str(entry["data"].get("name", "")) == spot_name:
			entry["node"].visible = is_visible

func _unhandled_input(event: InputEvent) -> void:
	if busy or focused:
		return
	var click: bool = event is InputEventMouseButton and event.pressed
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if (click and event.button_index == MOUSE_BUTTON_RIGHT) or (key and event.physical_keycode == KEY_Q):
		get_viewport().set_input_as_handled()
		_request_exit()
	elif (click and event.button_index == MOUSE_BUTTON_LEFT) or (key and event.physical_keycode == KEY_E):
		var hit := _spot_at(field.get_local_mouse_position())
		if hit.is_empty():
			return
		var spot: Dictionary = hit["data"]
		get_viewport().set_input_as_handled()
		if spot.has("to") or spot.has("back"):
			door_used.emit(spot)
		elif spot.get("exit", false):
			_request_exit()
		else:
			_examine(hit)

func _build_decor() -> void:
	for d in info.get("decor", []):
		var positions: Array = [d["pos"]]
		if d.has("repeat"):
			var rep: Dictionary = d["repeat"]
			var off: Array = rep.get("offset", [0, 0, 0])
			positions.clear()
			for i in range(int(rep.get("count", 1))):
				positions.append([d["pos"][0] + off[0] * i,
					d["pos"][1] + off[1] * i, d["pos"][2] + off[2] * i])

		var tex: Texture2D = load(d["art"]) if ResourceLoader.exists(d["art"]) else null
		if tex == null:
			push_warning("Missing decor art: " + str(d["art"]))
			continue
		var size := Vector2(d["size"][0], d["size"][1])
		if size.x == 0.0:    # 0 width = keep the picture's own proportions
			size.x = size.y * tex.get_width() / tex.get_height()

		for p in positions:
			var mesh := QuadMesh.new()
			mesh.size = size
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.position = _map_pos(p[0], p[2], p[1])
			if d.has("rot"):
				node.rotation_degrees.y = d["rot"]
			else:
				var toward := eye - node.position
				node.rotation.y = atan2(toward.x, toward.z)
			var mat := _flat_material(Color.WHITE)
			mat.albedo_texture = tex
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			node.material_override = mat
			world.add_child(node)

# All the map squares that belong to the room you're standing in
func _room_cells() -> Dictionary:
	var start := Vector2i(int(eye.x / FacilityMap.CELL), int(eye.z / FacilityMap.CELL))
	var kind: String = FacilityMap.ROWS[start.y][start.x]
	var found := {start: true}
	var todo: Array = [start]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + step
			if not found.has(n) and FacilityMap.ROWS[n.y][n.x] == kind:
				found[n] = true
				todo.append(n)
	return found

# True if this square is next to the room (corners count)
func _touches(at: Vector2i, cells: Dictionary) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if cells.has(at + Vector2i(dx, dy)):
				return true
	return false
