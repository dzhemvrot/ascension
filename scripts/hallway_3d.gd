extends Node3D

# ---------- Settings (change these numbers to tweak the game) ----------
const CELL := 2.0               # size of one map square, in meters
const WALL_H := 3.0             # wall height, in meters
const MOVE_SPEED := 5.0
const INTERACT_DISTANCE := 3.5
const LOOK_TOLERANCE := 0.6
const MOUSE_SENSITIVITY := 0.003
const SECONDS_PER_CHARACTER := 0.03

# ---------- THE MAP ----------
# Every row must have exactly 33 characters.
# #=wall  .=corridor/door gap  D=dorm  K=kitchen  W=warehouse
# H=dining hall  G=garden  T=trial waiting room  E=elevator
# L=laundry  S=stairs
const MAP := [
	"#################################",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#DDD#",
	"##.###.###.###.###.###.###.###.##",
	"#...............................#",
	"#...............................#",
	"##.###.###.###.###.###.###.##...#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#",
	"#DDD#DDD#DDD#DDD#DDD#DDD#DDD#...#",
	"#############################...#",
	"#WWW#KKKKKKK.HHHHHHHHHHHHHHH#...#",
	"#WWW#KKKKKKK#HHHHHHHHHHHHHHH#...#",
	"#WWW#KKKKKKK#HHHHHHHHHHHHHHH....#",
	"#WWW#########HHHHHHHHHHHHHHH....#",
	"#WWWWWWWWWWW.HHHHHHHHHHHHHHH#...#",
	"#WWWWWWWWWWW#HHHHHHHHHHHHHHH#...#",
	"#WWWWWWWWWWW#HHHHHHHHHHHHHHH#...#",
	"#.#########################.#...#",
	"#....TTTT#EE#GGGGGGGGGGGGGGG#...#",
	"#...#TTTT#EE#GGGGGGGGGGGGGGG#...#",
	"#...#########GGGGGGGGGGGGGGG....#",
	"#.........SS#GGGGGGGGGGGGGGG#...#",
	"#...........#GGGGGGGGGGGGGGG#...#",
	"#...#########GGGGGGGGGGGGGGG#...#",
	"#...#LLLLLLL#GGGGGGGGGGGGGGG#...#",
	"#...#LLLLLLL#GGGGGGGGGGGGGGG#...#",
	"#...#######.#################...#",
	"#...............................#",
	"#...............................#",
	"#################################",
]

# Name shown in the top-left corner for each floor type
var area_names := {
	".": "Corridor", "D": "Dormitory", "K": "Kitchen", "W": "Warehouse",
	"H": "Dining Hall", "G": "Garden", "T": "Class Trial Waiting Room",
	"E": "Elevator", "L": "Laundry Room", "S": "Stairs",
}

# Floor color for each floor type
var floor_colors := {
	".": Color(0.45, 0.43, 0.38), "D": Color(0.5, 0.45, 0.35),
	"K": Color(0.9, 0.85, 0.6), "W": Color(0.4, 0.4, 0.42),
	"H": Color(0.75, 0.7, 0.3), "G": Color(0.25, 0.5, 0.25),
	"T": Color(0.45, 0.5, 0.6), "E": Color(0.6, 0.6, 0.65),
	"L": Color(0.5, 0.6, 0.65), "S": Color(0.5, 0.4, 0.3),
}

# Room name signs: [text, x, z] in map squares
var room_labels := [
	["Kitchen", 8.5, 13.5], ["Dining Hall", 20.5, 15.5],
	["Warehouse", 6.5, 17.5], ["Garden", 20.5, 24.5],
	["Class Trial\nWaiting Room", 7.0, 21.0], ["Elevator", 11.0, 21.0],
	["Laundry Room", 8.5, 27.0], ["Stairs", 11.0, 23.5],
	["Dormitories", 16.5, 5.5],
]

var wall_color := Color(0.75, 0.7, 0.6)
var ceiling_color := Color(0.8, 0.8, 0.82)

var player: CharacterBody3D
var camera: Camera3D
var pitch := 0.0
var prompt_label: Label
var message_label: Label
var location_label: Label

# Everything you can press E on: position, name, text
var interactables: Array = []
var near_index := -1

# Dialogue
var in_dialogue := false
var is_typing := false
var typing_tween: Tween
var dialogue_box: Panel
var dlg_speaker: Label
var dlg_text: Label

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_check_map()
	_build_environment()
	_build_map()
	_build_dorm_doors()
	_build_extras()
	_build_room_labels()
	_build_character("Hiyori", _cell_pos(20.5, 14.5) + Vector3(0, 1.0, 0), Color(0.85, 0.5, 0.2),
		"Hiyori: Don't just stand there. Let's look around.")
	# Attach a conversation to Hiyori (she is the last thing added, so back() is her)
	interactables.back()["dialogue"] = [
		{"speaker": "Hiyori", "text": "Oh, it's you again. Found anything?"},
		{"speaker": "Asahi", "text": "Not yet. This place is huge."},
		{"speaker": "Hiyori", "text": "Then stop standing around. Let's check the rest of this place."},
		{"speaker": "Asahi", "text": "...Right."},
	]
	_build_player()
	_build_ui()
	_build_dialogue_ui()

# ---------- Helpers ----------

# Converts map squares (column, row) into a 3D position
func _cell_pos(col: float, row: float) -> Vector3:
	return Vector3(col * CELL, 0.0, row * CELL)

func _check_map() -> void:
	var first: String = MAP[0]
	for row in range(MAP.size()):
		var line: String = MAP[row]
		if line.length() != first.length():
			push_warning("Map row " + str(row) + " has " + str(line.length()) \
				+ " characters, expected " + str(first.length()))

func _add_box(pos: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_instance.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh_instance.material_override = mat
	mesh_instance.position = pos
	add_child(mesh_instance)

	if solid:
		var body := StaticBody3D.new()
		body.position = pos
		var shape := CollisionShape3D.new()
		var box_shape := BoxShape3D.new()
		box_shape.size = size
		shape.shape = box_shape
		body.add_child(shape)
		add_child(body)

# ---------- World ----------

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.8, 0.9)
	env.ambient_light_energy = 0.7
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, 30, 0)
	sun.light_energy = 0.8
	add_child(sun)

func _build_map() -> void:
	for row in range(MAP.size()):
		var line: String = MAP[row]
		var col := 0
		while col < line.length():
			var ch: String = line[col]
			var start := col
			# Merge identical squares in a row into one long box
			while col < line.length() and line[col] == ch:
				col += 1
			var count := col - start
			var cx := (start + count / 2.0) * CELL
			var cz := (row + 0.5) * CELL
			var width := count * CELL
			if ch == "#":
				_add_box(Vector3(cx, WALL_H / 2.0, cz), Vector3(width, WALL_H, CELL), wall_color, true)
			elif ch != " ":
				var color: Color = floor_colors.get(ch, Color(0.4, 0.4, 0.4))
				_add_box(Vector3(cx, -0.1, cz), Vector3(width, 0.2, CELL), color, false)
				# The garden has no ceiling
				if ch != "G":
					_add_box(Vector3(cx, WALL_H + 0.1, cz), Vector3(width, 0.2, CELL), ceiling_color, false)

func _build_dorm_doors() -> void:
	var number := 1
	# Top row: 8 rooms, doorways face the corridor to the south
	for k in range(8):
		_add_dorm_plate(number, 4 * k + 2, 4, true)
		number += 1
	# Second row: 7 rooms, doorways face the corridor to the north
	for k in range(7):
		_add_dorm_plate(number, 4 * k + 2, 7, false)
		number += 1

func _add_dorm_plate(number: int, door_col: int, door_row: int, faces_south: bool) -> void:
	var label := Label3D.new()
	label.text = str(number)
	label.font_size = 96
	label.pixel_size = 0.005
	var x := (door_col + 1.5) * CELL  # on the wall square next to the doorway
	if faces_south:
		label.position = Vector3(x, 1.6, (door_row + 1) * CELL + 0.02)
	else:
		label.position = Vector3(x, 1.6, door_row * CELL - 0.02)
		label.rotation_degrees = Vector3(0, 180, 0)
	add_child(label)

	var text := "Room " + str(number) + ". Nobody's inside."
	if number == 15:
		text = "This is my room."
	interactables.append({
		"pos": _cell_pos(door_col + 0.5, door_row + 0.5),
		"name": "Room " + str(number),
		"text": text,
	})

func _build_extras() -> void:
	interactables.append({
		"pos": _cell_pos(11.0, 23.5),
		"name": "Stairs",
		"text": "Stairs to the upper floors. A metal shutter blocks the way.",
	})
	interactables.append({
		"pos": _cell_pos(11.5, 22.5),
		"name": "Elevator",
		"text": "The elevator doesn't respond to the button.",
	})

func _build_room_labels() -> void:
	for entry in room_labels:
		var label := Label3D.new()
		label.text = entry[0]
		label.font_size = 64
		label.pixel_size = 0.006
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = _cell_pos(entry[1], entry[2]) + Vector3(0, 2.4, 0)
		add_child(label)

func _build_character(char_name: String, pos: Vector3, color: Color, line: String) -> void:
	# Placeholder picture made in code (no files needed)
	var img := Image.create(200, 400, false, Image.FORMAT_RGBA8)
	img.fill(color)
	img.fill_rect(Rect2i(60, 20, 80, 80), color.lightened(0.4))  # "head"

	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.pixel_size = 0.005
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.position = pos
	add_child(sprite)

	var name_label := Label3D.new()
	name_label.text = char_name
	name_label.font_size = 64
	name_label.pixel_size = 0.005
	name_label.position = Vector3(0, 0.3, 0.05)
	name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.add_child(name_label)

	interactables.append({
		"pos": Vector3(pos.x, 0, pos.z),
		"name": char_name,
		"text": line,
	})

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = _cell_pos(20.5, 17.5) + Vector3(0, 0.95, 0)
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	shape.shape = capsule
	player.add_child(shape)

	var cam := Camera3D.new()
	cam.position = Vector3(0, 0.7, 0)
	cam.current = true
	player.add_child(cam)
	camera = cam

	add_child(player)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var crosshair := ColorRect.new()
	crosshair.color = Color(1, 1, 1, 0.8)
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.offset_left = -3
	crosshair.offset_right = 3
	crosshair.offset_top = -3
	crosshair.offset_bottom = 3
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(crosshair)

	var hint := Label.new()
	hint.text = "Look: mouse    Walk: WASD    Interact: E    Free mouse: Esc"
	hint.position = Vector2(20, 20)
	layer.add_child(hint)

	location_label = Label.new()
	location_label.position = Vector2(20, 50)
	location_label.add_theme_font_size_override("font_size", 24)
	layer.add_child(location_label)

	prompt_label = Label.new()
	prompt_label.position = Vector2(40, 520)
	prompt_label.add_theme_font_size_override("font_size", 24)
	layer.add_child(prompt_label)

	message_label = Label.new()
	message_label.position = Vector2(40, 565)
	message_label.add_theme_font_size_override("font_size", 28)
	layer.add_child(message_label)

# ---------- Every frame ----------

func _physics_process(_delta):
	if in_dialogue:
		player.velocity = Vector3.ZERO
		return

	var walk := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		walk += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		walk -= 1.0

	var strafe := 0.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		strafe += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		strafe -= 1.0

	var b := player.global_transform.basis
	var direction := (-b.z * walk + b.x * strafe).normalized()
	player.velocity = direction * MOVE_SPEED
	player.move_and_slide()

	_update_location()
	_check_interactables()

func _update_location() -> void:
	var col := int(floor(player.global_position.x / CELL))
	var row := int(floor(player.global_position.z / CELL))
	if row < 0 or row >= MAP.size():
		return
	var line: String = MAP[row]
	if col < 0 or col >= line.length():
		return
	var area: String = area_names.get(line[col], "")
	location_label.text = "Location: " + area

# True if nothing (like a wall) is between the camera and the target
func _can_see(target: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, target)
	query.exclude = [player.get_rid()]
	return space.intersect_ray(query).is_empty()

func _check_interactables() -> void:
	var origin := camera.global_position
	var forward := -camera.global_transform.basis.z
	var found := -1
	var best_dist := INTERACT_DISTANCE
	for i in range(interactables.size()):
		var target: Vector3 = interactables[i]["pos"] + Vector3(0, 1.1, 0)
		var to_target := target - origin
		var along := to_target.dot(forward)
		# Skip things behind you or too far away
		if along <= 0.0 or along > best_dist:
			continue
		# How far off the center of your view is it?
		var off_center := (to_target - forward * along).length()
		if off_center < LOOK_TOLERANCE and _can_see(target):
			best_dist = along
			found = i
	if found != near_index:
		near_index = found
		message_label.text = ""
	if near_index == -1:
		prompt_label.text = ""
	else:
		prompt_label.text = "Press E: " + interactables[near_index]["name"]

func _input(event):
	# While talking: left click advances the text, nothing else works
	if in_dialogue:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			if is_typing:
				_finish_typing()
			else:
				DialogueManager.next_line()
		return

	# Mouse looking
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		pitch = clampf(pitch - event.relative.y * MOUSE_SENSITIVITY, -1.4, 1.4)
		camera.rotation.x = pitch

	# Click to grab the mouse again
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventKey and event.pressed and not event.echo:
		# Esc frees the mouse
		if event.physical_keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		# E interacts
		elif event.physical_keycode == KEY_E and near_index != -1:
			var item = interactables[near_index]
			if item.has("dialogue"):
				_start_dialogue(item["dialogue"])
			else:
				message_label.text = item["text"]

# ---------- Dialogue ----------

func _build_dialogue_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	dialogue_box = Panel.new()
	dialogue_box.anchor_left = 0.0
	dialogue_box.anchor_right = 1.0
	dialogue_box.anchor_top = 1.0
	dialogue_box.anchor_bottom = 1.0
	dialogue_box.offset_left = 40
	dialogue_box.offset_right = -40
	dialogue_box.offset_top = -240
	dialogue_box.offset_bottom = -20
	dialogue_box.visible = false
	layer.add_child(dialogue_box)

	dlg_speaker = Label.new()
	dlg_speaker.position = Vector2(30, 15)
	dlg_speaker.add_theme_font_size_override("font_size", 30)
	dialogue_box.add_child(dlg_speaker)

	dlg_text = Label.new()
	dlg_text.anchor_right = 1.0
	dlg_text.anchor_bottom = 1.0
	dlg_text.offset_left = 30
	dlg_text.offset_right = -30
	dlg_text.offset_top = 65
	dlg_text.offset_bottom = -15
	dlg_text.add_theme_font_size_override("font_size", 26)
	dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_box.add_child(dlg_text)

	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

func _start_dialogue(lines: Array) -> void:
	in_dialogue = true
	prompt_label.text = ""
	message_label.text = ""
	dialogue_box.visible = true
	DialogueManager.lines = lines
	DialogueManager.index = 0
	DialogueManager.next_line()

func _on_line_shown(speaker, text) -> void:
	dlg_speaker.text = speaker
	dlg_text.text = text
	dlg_text.visible_ratio = 0.0
	is_typing = true
	if typing_tween:
		typing_tween.kill()
	typing_tween = create_tween()
	typing_tween.tween_property(dlg_text, "visible_ratio", 1.0, text.length() * SECONDS_PER_CHARACTER)
	typing_tween.finished.connect(func(): is_typing = false)

func _finish_typing() -> void:
	if typing_tween:
		typing_tween.kill()
	dlg_text.visible_ratio = 1.0
	is_typing = false

func _on_dialogue_finished() -> void:
	in_dialogue = false
	dialogue_box.visible = false
	near_index = -1
