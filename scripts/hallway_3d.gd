extends Node3D

# The facility you walk around in (3D).
# Story text, clues, characters and the body are NOT in this file anymore.
# They live in the case's world file: res://data/case1_world.json
# (GameState.world holds the loaded file.)

# ---------- Settings (change these numbers to tweak the game) ----------
const CELL := FacilityMap.CELL
const WALL_H := FacilityMap.WALL_H
const MAP := FacilityMap.ROWS
const MOVE_SPEED := 5.0
const SPRINT_SPEED := 8.0
const INTERACT_DISTANCE := 3.5
const LOOK_TOLERANCE := 0.6
const MOUSE_SENSITIVITY := 0.003
const SECONDS_PER_CHARACTER := 0.03
var room: CanvasLayer

# What should happen when a dialogue box closes
const AFTER_BODY_FOUND := "body_found"
const AFTER_INVESTIGATION_COMPLETE := "investigation_complete"
const AFTER_TRIAL_GATHERING := "trial_gathering"
const AFTER_ELEVATOR_DESCENT := "elevator_descent"
const AFTER_GATHERING_INTRO := "gathering_intro"

# Floor color for each floor type
var floor_colors := {
	".": Color(0.45, 0.43, 0.38), "D": Color(0.5, 0.45, 0.35),
	"K": Color(0.9, 0.85, 0.6), "W": Color(0.4, 0.4, 0.42),
	"H": Color(0.75, 0.7, 0.3), "G": Color(0.25, 0.5, 0.25),
	"T": Color(0.45, 0.5, 0.6), "E": Color(0.6, 0.6, 0.65),
	"L": Color(0.5, 0.6, 0.65), "S": Color(0.5, 0.4, 0.3),
}

var wall_color := Color(0.75, 0.7, 0.6)
var ceiling_color := Color(0.8, 0.8, 0.82)

var player: CharacterBody3D
var camera: Camera3D
var fx
var rooms
var history_view: CanvasLayer
var pitch := 0.0
var busy := false
var prompt_label: Label
var message_label: Label
var location_label: Label

# Everything you can press E on: position, name, text
var interactables: Array = []
var near_index := -1

# Dialogue
var in_dialogue := false
var dialogue_world_view := false
var is_typing := false
var typing_tween: Tween
var body_item: Dictionary = {}
var pending_after := ""
var trial_transition_started := false
var mysterious_room_sequence_started := false
var pretrial_checkpoint: Control
var dialogue_box: TextBox
var dlg_speaker: Label
var dlg_text: RichTextLabel
var dialogue_portraits: Control
var character_nodes: Dictionary = {}
var character_unlocked: Dictionary = {}
var dialogue_last_speaker := ""
var dialogue_base_right := Vector3.RIGHT
var dialogue_last_target_yaw := 0.0
var dialogue_has_target := false
var dialogue_last_portrait_character := ""
var dialogue_last_portrait_position := Vector3.ZERO
var dialogue_last_portrait_side := 0
var auto_triggered: Dictionary = {}
var gathering_sequence_started := false
var objective_label: Label
var dialogue_camera_tween: Tween
var dialogue_base_player_yaw := 0.0
var dialogue_base_camera_yaw := 0.0
var dialogue_base_pitch := 0.0

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if GameState.world.is_empty():
		push_error("No case loaded. Check the file path in game_state.gd (FIRST_CASE).")
	_check_map()
	_build_environment()
	_build_map()
	_build_dorm_doors()
	_build_props()
	_build_clues()
	_build_body()
	_build_characters()
	_build_player()
	_build_navigation_triggers()
	_build_navigation_barriers()
	_build_ui()
	_build_dialogue_ui()
	fx = preload("res://scripts/hallway_fx.gd").new()
	add_child(fx)
	add_child(preload("res://scripts/pause_menu_anim.gd").new())
	rooms = preload("res://scripts/room_manager.gd").new()
	add_child(rooms)
	add_child(preload("res://scripts/facility_decor.gd").new())
	history_view = preload("res://scripts/dialogue_history.gd").new()
	add_child(history_view)
	var restoring_save := not SaveManager.pending.is_empty()
	SaveManager.apply(self)
	GameState.evidence_added.connect(_on_evidence_added)
	if not in_dialogue:
		call_deferred("_maybe_start_investigation_complete")
		if restoring_save or str(_world("start_room", "")).is_empty():
			call_deferred("_check_action_triggers")
	if restoring_save and not in_dialogue and Story.goal_met():
		Story.advance.call_deferred()
	var start_room := str(_world("start_room", ""))
	if not restoring_save and not start_room.is_empty():
		call_deferred("_enter_start_room", start_room)

# ---------- Helpers ----------

# Converts map squares (column, row) into a 3D position
func _cell_pos(col: float, row: float) -> Vector3:
	return Vector3(col * CELL, 0.0, row * CELL)

# Same, but for a [col, row] list read from the world file
func _cell_pos_from(at: Array) -> Vector3:
	return _cell_pos(float(at[0]), float(at[1]))

# Reads one entry of the case's world file
func _world(key: String, fallback = null):
	return GameState.world.get(key, fallback)

# Some Prologue phases begin inside an already-authored room view (Room 15).
# A loaded save takes precedence, so resuming never forces the player back inside.
func _enter_start_room(id: String) -> void:
	if not is_instance_valid(rooms) or room != null:
		return
	# Story already covers the scene swap. Open the authored 2.5D room directly
	# underneath that cover so the player never sees an intermediate hallway spawn.
	rooms.open_from_hall(id)
	if is_instance_valid(room):
		room.call("build_in")
		_play_start_lines()
		call_deferred("_check_action_triggers")
		if str(Story.phase().get("world", "")) == "res://data/prologue_gathering_world.json":
			call_deferred("begin_gathering_sequence")

func _play_start_lines() -> void:
	var lines: Array = _world("start_lines", [])
	if lines.is_empty() or Story.chapter_done.has("seen:start_lines"):
		return
	while is_instance_valid(room) and room.get("building") == true:
		await get_tree().process_frame
	Story.note("seen:start_lines")
	_start_dialogue(lines)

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
			elif ch == "=":
				_add_window_segment(Vector3(cx, 0.0, cz), width)
			elif ch != " ":
				var color: Color = floor_colors.get(ch, Color(0.4, 0.4, 0.4))
				_add_box(Vector3(cx, -0.1, cz), Vector3(width, 0.2, CELL), color, false)
				# The garden has no ceiling
				if ch != "G":
					_add_box(Vector3(cx, WALL_H + 0.1, cz), Vector3(width, 0.2, CELL), ceiling_color, false)

func _add_window_segment(center: Vector3, width: float) -> void:
	preload("res://scripts/facility_decor.gd").build_window(self, center, width)

func _build_dorm_doors() -> void:
	var number := 1
	# Top row: 8 rooms, doorways face the corridor to the south
	for k in range(8):
		_add_dorm_plate(number, 4 * k + 1, 4, true)
		number += 1
	# Second row: 7 rooms, doorways face the corridor to the north
	for k in range(7):
		_add_dorm_plate(number, 4 * k + 1, 7, false)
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

	# Text comes from the world file: "dorm_texts" for special rooms, "dorm_default_text" for the rest
	var special: Dictionary = _world("dorm_texts", {})
	var fallback := str(_world("dorm_default_text", "Room {n}.")).replace("{n}", str(number))
	var item := {
		"pos": _cell_pos(door_col + 0.5, door_row + 0.5),
		"name": "Room " + str(number),
		"text": str(special.get(str(number), fallback)),
	}
	if number == int(_world("player_room", -1)):
		item["room"] = "room_" + str(number)
	var scenes: Dictionary = _world("dorm_scenes", {})
	if scenes.has(str(number)):
		item["dialogue"] = scenes[str(number)]
		item["repeat_dialogue"] = [{"speaker": "Asahi", "text": item["text"], "thought": true}]
	interactables.append(item)

# Things you can look at that are not clues (stairs, elevator, ...)
func _build_props() -> void:
	for prop in _world("props", []):
		var at := _cell_pos_from(prop["pos"])
		var height := float(prop.get("height", 1.1))
		if prop.has("art") and ResourceLoader.exists(prop["art"]):
			var sprite := Sprite3D.new()
			sprite.texture = load(prop["art"])
			sprite.pixel_size = 0.5 / sprite.texture.get_height()
			sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			sprite.position = at + Vector3(0, height, 0)
			add_child(sprite)
		if prop.has("sign"):
			var label := Label3D.new()
			label.text = prop["sign"]
			label.font_size = 64
			label.pixel_size = 0.004
			label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
			label.position = at + Vector3(0, height, 0)
			add_child(label)
		interactables.append({
			"pos": at + Vector3(0, height - 1.1, 0),
			"name": prop["name"],
			"text": prop["text"],
		})

# Clues: a glowing yellow cube you press E on to collect evidence
func _build_clues() -> void:
	for clue in _world("clues", []):
		var ev: Dictionary = clue["evidence"]
		_add_clue(_cell_pos_from(clue["pos"]), clue["name"], clue["text"],
			ev["id"], ev["title"], ev["description"])

func _add_clue(pos: Vector3, clue_name: String, text: String, id: String, title: String, description: String) -> void:
	_add_box(pos + Vector3(0, 1.1, 0), Vector3(0.25, 0.25, 0.25), Color(1.0, 0.9, 0.2), false)
	interactables.append({
		"pos": pos,
		"name": clue_name,
		"text": text,
		"evidence": {"id": id, "title": title, "description": description},
	})

func _build_body() -> void:
	var data: Dictionary = _world("body", {})
	if data.is_empty():
		return
	var pos := _cell_pos_from(data["pos"])
	# A flat dark red box on the floor (placeholder for the body)
	_add_box(pos + Vector3(0, 0.15, 0), Vector3(1.7, 0.3, 0.6), Color(0.6, 0.08, 0.08), false)
	body_item = {
		"pos": pos + Vector3(0, -0.5, 0),
		"name": "Body",
		"text": "",
		"after": AFTER_BODY_FOUND,
		"dialogue": data["first_dialogue"],
	}
	interactables.append(body_item)

# Runs when the "body found" dialogue closes
func _on_body_found() -> void:
	var data: Dictionary = _world("body", {})
	GameState.mark_body_found()
	# The autopsy is always the first Truth Bullet when Deadly Life begins.
	if data.has("autopsy_evidence"):
		var autopsy: Dictionary = data["autopsy_evidence"]
		GameState.add_evidence(autopsy["id"], autopsy["title"], autopsy["description"])
	elif data.has("found_evidence"):
		var found: Dictionary = data["found_evidence"]
		GameState.add_evidence(found["id"], found["title"], found["description"])
	body_item.erase("dialogue")
	body_item.erase("after")
	# Pressing E on the body again now gives a second clue
	body_item["text"] = data["inspect_text"]
	body_item["evidence"] = data["injuries_evidence"]

# People standing in the facility. Optional keys in the world file:
#   "dialogue": lines they say when you talk to them
#   "role": "overseer" (uses "talk": before_body / missing_evidence / ready)
func _build_characters() -> void:
	for c in _world("characters", []):
		var pos := _cell_pos_from(c["pos"]) + Vector3(0, 0.85, 0)
		var can_interact := bool(c.get("interactable", true))
		var room_only := bool(c.get("room_only", false))
		if room_only:
			if not can_interact:
				continue
			var item := {
				"pos": Vector3(pos.x, 0, pos.z),
				"name": str(c["name"]),
				"text": str(c.get("text", "")),
				"room_only": true,
			}
			for key in ["dialogue", "role", "talk", "story_note", "trigger_after", "repeat_dialogue"]:
				if c.has(key):
					item[key] = c[key]
			interactables.append(item)
			continue
		_build_character(c["name"], pos, Color(str(c["color"])), str(c.get("text", "")), can_interact)
		var char_name := str(c["name"])
		var unlocked: bool = not c.has("trigger_after") or _trigger_requirements_met(c)
		character_unlocked[char_name] = unlocked
		if character_nodes.has(char_name):
			character_nodes[char_name].visible = unlocked
		if not can_interact:
			continue
		var item: Dictionary = interactables.back()
		for key in ["dialogue", "role", "talk", "story_note", "trigger_after", "repeat_dialogue"]:
			if c.has(key):
				item[key] = c[key]

func _build_character(char_name: String, pos: Vector3, color: Color, line: String, can_interact: bool = true) -> void:
	# Placeholder picture made in code (no files needed)
	var img := Image.create(200, 400, false, Image.FORMAT_RGBA8)
	img.fill(color)
	img.fill_rect(Rect2i(60, 20, 80, 80), color.lightened(0.4))  # "head"

	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.pixel_size = 0.006
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sprite.position = pos
	add_child(sprite)

	var art := Assets.sprite(char_name)
	if art:
		sprite.texture = art
		sprite.pixel_size = 2.4 / art.get_height()
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS

	character_nodes[char_name] = sprite


	if can_interact:
		interactables.append({
			"pos": Vector3(pos.x, 0, pos.z),
			"name": char_name,
			"text": line,
		})

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.position = _cell_pos_from(_world("player_start", [20.5, 17.5])) + Vector3(0, 0.95, 0)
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

func _build_navigation_triggers() -> void:
	for trigger_data in _world("navigation_triggers", []):
		var area := Area3D.new()
		area.name = "NavigationTrigger"
		area.position = _cell_pos_from(trigger_data.get("pos", [0, 0])) + Vector3(0, 1.0, 0)
		area.collision_layer = 0
		area.collision_mask = 1
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = float(trigger_data.get("radius", 2.5))
		shape.shape = sphere
		area.add_child(shape)
		add_child(area)
		area.body_entered.connect(_on_navigation_trigger_entered.bind(
			str(trigger_data.get("message", "")), area))

func _on_navigation_trigger_entered(body: Node3D, message: String, area: Area3D) -> void:
	if body != player:
		return
	if not message.is_empty() and is_instance_valid(objective_label):
		objective_label.text = message
	area.set_deferred("monitoring", false)

# Invisible physical barriers keep the Prologue inside its currently authored area.
func _build_navigation_barriers() -> void:
	for barrier_data in _world("navigation_barriers", []):
		var at := _cell_pos_from(barrier_data.get("pos", [0, 0]))
		var dimensions: Array = barrier_data.get("size", [2.0, 0.35])
		var height := float(barrier_data.get("height", WALL_H))
		var body := StaticBody3D.new()
		body.name = "InvisibleNavigationBarrier"
		body.position = at + Vector3(0, height / 2.0, 0)
		body.collision_layer = 1
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(float(dimensions[0]), height, float(dimensions[1]))
		shape.shape = box
		body.add_child(shape)
		add_child(body)
		_add_barrier_voice(body.position, box.size, str(barrier_data.get("text",
			"I should check around here before going any further.")))

# A slightly larger area around a barrier, so Asahi says why he turns back
func _add_barrier_voice(at: Vector3, size: Vector3, text: String) -> void:
	var area := Area3D.new()
	area.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size + Vector3(0.9, 0, 0.9)
	shape.shape = box
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(func(who):
		if who == player and not in_dialogue and not busy and not room:
			_start_dialogue.call_deferred([{"speaker": "Asahi", "text": text, "thought": true}]))

func _trigger_requirements_met(item: Dictionary) -> bool:
	var required: Array = item.get("trigger_after", [])
	for action in required:
		if not Story.chapter_done.has(str(action)):
			return false
	return not required.is_empty()

func _check_action_triggers() -> void:
	if in_dialogue or busy:
		return
	if room and is_instance_valid(room) and room.get("building") == true:
		return
	for item in interactables:
		if not item.has("trigger_after"):
			continue
		var name := str(item.get("name", ""))
		var completion_key := str(item.get("story_note", name))
		if auto_triggered.get(name, false) or Story.chapter_done.has(completion_key):
			auto_triggered[name] = true
			character_unlocked[name] = true
			if character_nodes.has(name) and is_instance_valid(character_nodes[name]):
				character_nodes[name].visible = true
			if room and is_instance_valid(room):
				room.set_spot_visible(name, true)
			continue
		if not _trigger_requirements_met(item):
			continue
		auto_triggered[name] = true
		character_unlocked[name] = true
		if character_nodes.has(name) and is_instance_valid(character_nodes[name]):
			character_nodes[name].visible = true
		if room and is_instance_valid(room):
			room.set_spot_visible(name, true)
		interact(item)
		return

func _on_room_entered(id: String) -> void:
	if id == "dining_hall":
		Story.note("Entered Dining Hall")
		call_deferred("_check_action_triggers")

func _on_room_exited(id: String) -> void:
	if id == "dining_hall" and Story.chapter_done.has("Kitchen Talk"):
		Story.note("Left Dining Hall")
	if id == "room_15":
		Story.note("Left Room 15")
		var lines: Array = _world("room_exit_lines", [])
		if not lines.is_empty() and not Story.chapter_done.has("seen:stepped_out"):
			Story.note("seen:stepped_out")
			_start_dialogue(lines)

func _on_returned_from_kitchen() -> void:
	if Story.chapter == 0 and Story.step == 3 and not Story.chapter_done.has("Fridge"):
		return
	Story.note("Returned from Kitchen")
	call_deferred("_check_action_triggers")

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	location_label = Label.new()
	location_label.position = Vector2(20, 120)
	location_label.add_theme_font_size_override("font_size", 24)
	layer.add_child(location_label)

	objective_label = Label.new()
	objective_label.position = Vector2(20, 154)
	objective_label.size = Vector2(760, 56)
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.add_theme_font_size_override("font_size", 20)
	objective_label.text = str(Story.phase().get("objective", ""))
	layer.add_child(objective_label)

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
	if (in_dialogue and not dialogue_world_view) or room or busy:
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
	var speed := SPRINT_SPEED if Input.is_physical_key_pressed(KEY_SHIFT) else MOVE_SPEED
	player.velocity = direction * speed
	player.move_and_slide()

	_update_location()
	_check_walk_triggers()
	_check_interactables()
	_check_action_triggers()

# Story notes earned by walking somewhere ("walk_triggers" in the world file)
func _check_walk_triggers() -> void:
	for trigger in _world("walk_triggers", []):
		var note := str(trigger["note"])
		if Story.chapter_done.has(note) or player.position.x >= float(trigger["west_of"]) * CELL:
			continue
		var met := true
		for action in trigger.get("after", []):
			if not Story.chapter_done.has(str(action)):
				met = false
		if met:
			Story.note(note)

func _update_location() -> void:
	var col := int(floor(player.global_position.x / CELL))
	var row := int(floor(player.global_position.z / CELL))
	if row < 0 or row >= MAP.size():
		return
	var line: String = MAP[row]
	if col < 0 or col >= line.length():
		return
	var area: String = FacilityMap.AREA_NAMES.get(line[col], "")
	location_label.text = "Location: " + area
	if GameState.body_found:
		location_label.text += "     [INVESTIGATION]"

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
		var item: Dictionary = interactables[i]
		if item.get("room_only", false):
			continue
		if item.has("trigger_after") and not _trigger_requirements_met(item):
			continue
		var target_pos: Vector3 = item["pos"]
		if item.has("door_axis"):
			var axis: Vector3 = item["door_axis"]
			var side := signf((player.global_position - target_pos).dot(axis))
			target_pos += axis * side * 0.25
		var target: Vector3 = target_pos + Vector3(0, 1.1, 0)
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
	# "view": "world" lines: look around freely, click / Space / Enter continues
	if in_dialogue and dialogue_world_view:
		var click: bool = event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT
		var key: bool = event is InputEventKey and event.pressed and not event.echo
		if click or (key and event.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]):
			if is_typing:
				_finish_typing()
			else:
				DialogueManager.next_line()
			get_viewport().set_input_as_handled()
			return
		if key and event.physical_keycode in [KEY_E, KEY_Q]:
			get_viewport().set_input_as_handled()    # no interacting or leaving mid-talk
			return

	# Dialogue presentation consumes input
	if in_dialogue and not dialogue_world_view:
		if event is InputEventMouseButton and event.pressed \
				and event.button_index == MOUSE_BUTTON_LEFT:
			if is_typing:
				_finish_typing()
			else:
				DialogueManager.next_line()
		get_viewport().set_input_as_handled()
		return

	if room or busy:
		return

	# Mouse looking
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		player.rotate_y(-event.relative.x * MOUSE_SENSITIVITY)
		pitch = clampf(pitch - event.relative.y * MOUSE_SENSITIVITY, -1.4, 1.4)
		camera.rotation.x = pitch

	# Clicking the reticle target uses the same examine animation as E.
	if event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		if event.button_index == MOUSE_BUTTON_LEFT and near_index != -1:
			get_viewport().set_input_as_handled()
			fx.press(interactables[near_index])

	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_E and near_index != -1:
			get_viewport().set_input_as_handled()
			fx.press(interactables[near_index])

# ---------- Interacting ----------

# Does whatever pressing E on this thing should do.
# Used by the hallway AND by the room hotspots (room_manager.gd).
func interact(item: Dictionary) -> void:
	var completion_key := str(item.get("story_note", item["name"]))
	var talk_key := _talk_key(completion_key)
	var already_talked := Story.chapter_done.has(talk_key)
	Story.note(talk_key)
	Story.note(item["name"])
	if item.has("story_note"):
		Story.note(str(item["story_note"]))
	if item.get("role", "") == "overseer":
		_talk_to_overseer(item)
	elif item.has("dialogue"):
		var lines: Array = item["dialogue"]
		if already_talked:
			lines = item.get("repeat_dialogue", _last_character_dialogue(lines, str(item["name"])))
		_start_dialogue(lines, item.get("after", ""))
	else:
		var lines: Array = [{"speaker": "Asahi", "text": item["text"], "thought": true}]
		if item.has("evidence"):
			var ev: Dictionary = item["evidence"]
			if GameState.add_evidence(ev["id"], ev["title"], ev["description"]):
				lines.append({"speaker": "", "text": "Evidence added: " + ev["title"]})
		_start_dialogue(lines)

func _last_character_dialogue(lines: Array, character_name: String) -> Array:
	for i in range(lines.size() - 1, -1, -1):
		var line: Dictionary = lines[i]
		if str(line.get("speaker", "")) == character_name:
			return [line]
	return [lines.back()] if not lines.is_empty() else []

# The overseer says different things depending on how far along you are
func _talk_to_overseer(item: Dictionary) -> void:
	var talk: Dictionary = item.get("talk", {})
	if not GameState.body_found:
		_start_dialogue(talk.get("before_body", []))
	elif not _evidence_ready():
		_start_dialogue(talk.get("missing_evidence", []))
	else:
		_start_dialogue(talk.get("ready", []))

# True when you have every piece of evidence the world file lists as "required_evidence"
func _evidence_ready() -> bool:
	for id in _world("required_evidence", []):
		if not GameState.has_evidence(id):
			return false
	return true

# ---------- Dialogue ----------

func _build_dialogue_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.layer = 3
	dialogue_portraits = preload("res://scripts/dialogue_portraits.gd").new()
	dialogue_portraits.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dialogue_portraits)

	dialogue_box = TextBox.new()
	dialogue_box.visible = false
	layer.add_child(dialogue_box)
	dlg_speaker = dialogue_box.name_label
	dlg_text = dialogue_box.body
	DialogueManager.line_shown.connect(_on_line_shown)
	DialogueManager.dialogue_finished.connect(_on_dialogue_finished)
	DialogueManager.typing_finished.connect(_on_typing_finished)

func _start_dialogue(lines: Array, after: String = "") -> void:
	pending_after = after
	var was_world_view := dialogue_world_view
	if was_world_view:
		_set_dialogue_world_view(false)
	if not in_dialogue or was_world_view:
		dialogue_base_player_yaw = player.rotation.y
		dialogue_base_camera_yaw = camera.rotation.y
		dialogue_base_pitch = camera.rotation.x
		dialogue_base_right = player.global_transform.basis.x
		dialogue_last_target_yaw = 0.0
		dialogue_has_target = false
		dialogue_last_speaker = ""
		dialogue_last_portrait_character = ""
		dialogue_last_portrait_position = Vector3.ZERO
		dialogue_last_portrait_side = 0
		dialogue_portraits.clear()
		_hide_all_character_models()
		if room and is_instance_valid(room):
			room.hide_all_character_spots()
	in_dialogue = true
	prompt_label.text = ""
	message_label.text = ""
	objective_label.visible = false
	dialogue_box.slide_in()
	DialogueManager.load_lines(lines)
	DialogueManager.next_line()

func _on_line_shown(speaker, text) -> void:
	var line: Dictionary = DialogueManager.current_line
	var requested_view := str(line.get("view", line.get("mode", "dialogue"))).to_lower()
	_set_dialogue_world_view(requested_view in ["world", "2.5d", "3d"])
	# In world view the box only shows if there is something to read
	dialogue_box.visible = not dialogue_world_view or str(text) != ""
	var speaker_name := str(speaker)
	if not dialogue_world_view and character_nodes.has(speaker_name):
		character_nodes[speaker_name].visible = false
	if not dialogue_world_view and not room and character_nodes.has(speaker_name) and Cast.several_speakers(DialogueManager.lines):
		_pan_dialogue_to_speaker(speaker_name)
	dlg_speaker.text = speaker
	dlg_text.text = TextBox.markup(text, speaker, bool(line.get("thought", false)))
	dlg_text.add_theme_color_override("default_color", TextBox.color_for(line))
	if not room and not dialogue_world_view:
		var cue: Dictionary = dialogue_portraits.cue()
		var who: String = cue["who"]
		if who == "":
			dialogue_portraits.clear()
		else:
			dialogue_portraits.present(who, cue["emotion"], _portrait_side(who))
	is_typing = true
	DialogueManager.start_typing(dlg_text, text)

func _set_dialogue_world_view(show_world: bool) -> void:
	if dialogue_world_view == show_world:
		return
	dialogue_world_view = show_world
	if show_world:
		dialogue_box.visible = false
		dialogue_portraits.clear()
		_restore_all_character_models()
		if room and is_instance_valid(room):
			room.restore_character_spots()
			room.set_reticle_suppressed(true)
		location_label.visible = not room
	else:
		if not room and is_instance_valid(player) and is_instance_valid(camera):
			dialogue_base_player_yaw = player.rotation.y
			dialogue_base_camera_yaw = camera.rotation.y
			dialogue_base_pitch = camera.rotation.x
			dialogue_base_right = player.global_transform.basis.x
		dialogue_box.visible = true
		dialogue_box.slide_in()
		dialogue_portraits.visible = true
		location_label.visible = false
		if room and is_instance_valid(room):
			room.hide_all_character_spots()
		else:
			_hide_all_character_models()

func _dialogue_group_center() -> Vector3:
	var positions := {}
	for line in DialogueManager.lines:
		var speaker := str(line.get("speaker", ""))
		if character_nodes.has(speaker) and not positions.has(speaker):
			positions[speaker] = character_nodes[speaker].global_position
	if positions.is_empty():
		return player.global_position
	var total := Vector3.ZERO
	for at in positions.values():
		total += at
	return total / float(positions.size())

# Which side a sprite slides in from, based on where that person stands
func _portrait_side(who: String) -> int:
	var fallback := dialogue_last_portrait_side if dialogue_last_portrait_side != 0 else 1
	if not character_nodes.has(who) or dialogue_last_portrait_character == who:
		return fallback
	var node: Node3D = character_nodes[who]
	var reference := _dialogue_group_center() if dialogue_last_portrait_character == "" else dialogue_last_portrait_position
	var horizontal := dialogue_base_right.dot(node.global_position - reference)
	var side := -fallback
	if absf(horizontal) >= 0.05:
		side = -1 if horizontal < 0.0 else 1
	dialogue_last_portrait_character = who
	dialogue_last_portrait_position = node.global_position
	dialogue_last_portrait_side = side
	return side

func _hide_all_character_models() -> void:
	for node in character_nodes.values():
		if is_instance_valid(node):
			node.visible = false

func _restore_all_character_models() -> void:
	for who in character_nodes:
		var node: Node3D = character_nodes[who]
		if is_instance_valid(node):
			node.visible = bool(character_unlocked.get(who, true))

func _pan_dialogue_to_speaker(who: String) -> void:
	if who == dialogue_last_speaker or not character_nodes.has(who) or not is_instance_valid(camera):
		return
	dialogue_last_speaker = who
	var speaker_node: Node3D = character_nodes[who]
	var to_speaker := speaker_node.global_position - camera.global_position
	var target_yaw := atan2(-to_speaker.x, -to_speaker.z)
	var current_yaw := player.rotation.y + camera.rotation.y
	var reference_yaw := dialogue_last_target_yaw if dialogue_has_target else current_yaw
	var delta_yaw := wrapf(target_yaw - reference_yaw, -PI, PI)
	var limited_yaw := clampf(delta_yaw, -deg_to_rad(22.0), deg_to_rad(22.0))
	dialogue_last_target_yaw = target_yaw
	dialogue_has_target = true
	if absf(limited_yaw) < deg_to_rad(0.5):
		return
	# Move toward the speaker's area once per speaker change, not on every line.
	var scene_pan := limited_yaw * 0.25
	var camera_pan := limited_yaw - scene_pan
	if is_instance_valid(dialogue_camera_tween) and dialogue_camera_tween.is_running():
		dialogue_camera_tween.kill()
	dialogue_camera_tween = create_tween()
	dialogue_camera_tween.set_parallel(true)
	dialogue_camera_tween.tween_property(player, "rotation:y", player.rotation.y + scene_pan, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	dialogue_camera_tween.tween_property(camera, "rotation:y", camera.rotation.y + camera_pan, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _restore_dialogue_camera() -> void:
	if room:
		busy = false
		call_deferred("_check_action_triggers")
		return
	busy = true
	if is_instance_valid(dialogue_camera_tween) and dialogue_camera_tween.is_running():
		dialogue_camera_tween.kill()
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(player, "rotation:y", dialogue_base_player_yaw, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "rotation:y", dialogue_base_camera_yaw, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(camera, "rotation:x", dialogue_base_pitch, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(func():
		busy = false
		_check_action_triggers())

func _hide_character_portrait() -> void:
	dialogue_portraits.clear()
	dialogue_last_speaker = ""
	dialogue_last_portrait_character = ""
	dialogue_last_portrait_position = Vector3.ZERO
	dialogue_last_portrait_side = 0

func _finish_typing() -> void:
	DialogueManager.finish_typing(dlg_text)

func _on_typing_finished() -> void:
	is_typing = false

func begin_gathering_sequence() -> void:
	if gathering_sequence_started or not is_instance_valid(room):
		return
	gathering_sequence_started = true
	room.set_reticle_suppressed(true)
	while is_instance_valid(room) and room.get("building") == true:
		await get_tree().process_frame
	if is_instance_valid(room):
		room.set("busy", true)
	await get_tree().create_timer(1.0).timeout
	if not is_instance_valid(room) or str(Story.phase().get("world", "")) != "res://data/prologue_gathering_world.json":
		return
	room.set("busy", false)
	room.hide_all_character_spots()
	pending_after = AFTER_GATHERING_INTRO
	_on_dialogue_finished()

func _gathering_kaito_dialogue() -> Array:
	for character in _world("characters", []):
		if str(character.get("name", "")) == "Kaito":
			return character.get("dialogue", [])
	return []

func _on_dialogue_finished() -> void:
	if pending_after == AFTER_GATHERING_INTRO:
		if dialogue_world_view:
			_set_dialogue_world_view(false)
		pending_after = ""
		in_dialogue = false
		dialogue_world_view = false
		Story.note("Kaito")
		Story.note(_talk_key("Kaito"))
		var kaito_lines := _gathering_kaito_dialogue()
		if kaito_lines.is_empty():
			push_warning("The Prologue gathering has no Kaito dialogue.")
			if room and is_instance_valid(room):
				room.restore_character_spots()
			return
		_start_dialogue(kaito_lines)
		return
	var investigation_complete := pending_after == AFTER_INVESTIGATION_COMPLETE
	var gathering_finished := pending_after == AFTER_TRIAL_GATHERING
	var elevator_finished := pending_after == AFTER_ELEVATOR_DESCENT
	var leaving_room := pending_after == "exit_room"
	if pending_after == AFTER_BODY_FOUND:
		_on_body_found()
	if investigation_complete:
		GameState.mysterious_room_unlocked = true
	pending_after = ""
	in_dialogue = false
	dialogue_world_view = false
	dialogue_box.visible = true
	dialogue_portraits.visible = true
	_hide_character_portrait()
	if room and is_instance_valid(room):
		room.restore_character_spots()
	_restore_all_character_models()
	objective_label.visible = true
	dialogue_box.slide_out()
	near_index = -1
	location_label.visible = true

	if leaving_room and room:
		room.emit_signal("exit_requested")
		return

	# Investigation completion only unlocks the Mysterious Room. The player must
	# physically travel there; it must never advance directly into the trial.
	if investigation_complete:
		return
	if gathering_finished:
		var elevator_lines: Array = _world("elevator_descent_dialogue", [])
		if elevator_lines.is_empty():
			_show_pretrial_checkpoint()
		else:
			_start_dialogue(elevator_lines, AFTER_ELEVATOR_DESCENT)
		return
	if elevator_finished:
		_show_pretrial_checkpoint()
		return

	# The final required Truth Bullet triggers Kaito's existing ready scene.
	if _maybe_start_investigation_complete():
		return

	if Story.goal_met():
		busy = true
		await dialogue_box.slide.finished
		Story.advance()
		return
	_restore_dialogue_camera()

func _on_evidence_added(_item: Dictionary) -> void:
	call_deferred("_maybe_start_investigation_complete")

func _maybe_start_investigation_complete() -> bool:
	if trial_transition_started or GameState.mysterious_room_unlocked or in_dialogue or not GameState.body_found:
		return false
	if not GameState.world.has("required_evidence") or not _evidence_ready():
		return false

	var lines: Array = GameState.world.get("investigation_complete_dialogue", [])
	if lines.is_empty():
		for character in _world("characters", []):
			if character.get("role", "") == "overseer":
				lines = character.get("talk", {}).get("ready", [])
				break
	if lines.is_empty():
		push_warning("All required evidence found, but the case has no investigation-complete dialogue.")
		return false

	trial_transition_started = true
	_start_dialogue(lines, AFTER_INVESTIGATION_COMPLETE)
	return true

func _on_room_inspected(spot: Dictionary) -> void:
	Story.note(str(spot.get("name", "")))
	var lines: Array = spot.get("lines", []).duplicate()
	var key := "scene:" + str(spot.get("name", ""))
	if spot.has("prologue_lines") and Story.chapter == 0 and not Story.chapter_done.has(key):
		Story.note(key)
		lines = spot["prologue_lines"].duplicate(true)
	for line in lines:
		if line.get("speaker") == "Asahi" and not line.has("thought"):
			line["thought"] = true
	if spot.has("evidence"):
		var ev: Dictionary = spot["evidence"]
		if GameState.add_evidence(ev["id"], ev["title"], ev["description"]):
			lines.append({"speaker": "", "text": "Evidence added: " + ev["title"]})
	if not lines.is_empty():
		_start_dialogue(lines)
	else:
		call_deferred("_check_action_triggers")

# Called only after the player physically enters the unlocked Mysterious Room.
# All canon dialogue stays in the case data; this script only sequences it.
func begin_mysterious_room_sequence() -> void:
	if mysterious_room_sequence_started or trial_transition_started:
		return
	if not GameState.mysterious_room_unlocked:
		return
	mysterious_room_sequence_started = true
	GameState.mysterious_room_sequence_started = true
	var gathering_lines: Array = _world("trial_gathering_dialogue", [])
	if gathering_lines.is_empty():
		push_warning("Mysterious Room has no trial_gathering_dialogue in the case data.")
		_show_pretrial_checkpoint()
	else:
		_start_dialogue(gathering_lines, AFTER_TRIAL_GATHERING)

# The checkpoint deliberately does not start the trial automatically.
# The player must confirm after saving/preparing. Skill loadouts are a later system.
func _show_pretrial_checkpoint() -> void:
	GameState.pretrial_checkpoint_ready = true
	if is_instance_valid(pretrial_checkpoint):
		return
	var overlay := ColorRect.new()
	overlay.color = Color(0.02, 0.02, 0.04, 0.88)
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 280)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	panel.add_child(column)
	var heading := Label.new()
	heading.text = "BEFORE THE CLASS TRIAL"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 30)
	column.add_child(heading)
	var note := Label.new()
	note.text = "Save your progress from the pause menu before proceeding. Skill loadout preparation will be available when the Skills system is implemented."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(note)
	var proceed := Button.new()
	proceed.text = "Begin Class Trial"
	proceed.custom_minimum_size = Vector2(0, 54)
	proceed.pressed.connect(_confirm_pretrial_checkpoint)
	column.add_child(proceed)
	pretrial_checkpoint = overlay
	add_child(overlay)

func _confirm_pretrial_checkpoint() -> void:
	if trial_transition_started:
		return
	trial_transition_started = true
	GameState.pretrial_checkpoint_ready = false
	if is_instance_valid(pretrial_checkpoint):
		pretrial_checkpoint.queue_free()
	pretrial_checkpoint = null
	Story.advance()

# A name for "this conversation, in this part of the story"
func _talk_key(who: String) -> String:
	return "talked:" + str(Story.phase().get("world", "")) + "|" + who
