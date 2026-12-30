extends Node3D

const MOVE_SPEED := 3.5
const TURN_SPEED := 2.0
const INTERACT_DISTANCE := 2.5
const LOOK_TOLERANCE := 0.6
const MOUSE_SENSITIVITY := 0.003

var camera: Camera3D
var pitch := 0.0
const SECONDS_PER_CHARACTER := 0.03

var in_dialogue := false
var is_typing := false
var typing_tween: Tween
var dialogue_box: Panel
var dlg_speaker: Label
var dlg_text: Label

var player: CharacterBody3D
var prompt_label: Label
var message_label: Label

# Everything you can press E on: position, name, text
var interactables: Array = []
var near_index := -1

func _ready():
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_build_environment()
	_build_hallway()
	_build_doors()
	_build_character("Hiyori", Vector3(0.5, 1.0, -11.0), Color(0.85, 0.5, 0.2),
		"Hiyori: Don't just stand there. Let's look around.")
	# Attach a conversation to Hiyori (she is the last thing added, so back() is her)
	interactables.back()["dialogue"] = [
		{"speaker": "Hiyori", "text": "Oh, it's you again. Found anything?"},
		{"speaker": "Asahi", "text": "Not yet. Every door I tried was locked or empty."},
		{"speaker": "Hiyori", "text": "Then stop standing around. Let's check the rest of this place."},
		{"speaker": "Asahi", "text": "...Right."},
	]
	_build_player()
	_build_ui()
	_build_dialogue_ui()

# ---------- Helpers ----------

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
	env.ambient_light_color = Color(0.7, 0.7, 0.8)
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	# Ceiling lights along the hallway
	for z in [-3.0, -9.0, -15.0, -21.0]:
		var light := OmniLight3D.new()
		light.position = Vector3(0, 2.7, z)
		light.omni_range = 9.0
		light.light_energy = 1.2
		add_child(light)

func _build_hallway() -> void:
	# Hallway: 4 wide (x -2 to 2), 26 long (z +2 to -24), 3 tall
	_add_box(Vector3(0, -0.1, -11), Vector3(4, 0.2, 26), Color(0.3, 0.3, 0.35), true)   # floor
	_add_box(Vector3(0, 3.1, -11), Vector3(4, 0.2, 26), Color(0.8, 0.8, 0.82), true)    # ceiling
	_add_box(Vector3(-2.1, 1.5, -11), Vector3(0.2, 3, 26), Color(0.75, 0.7, 0.6), true) # left wall
	_add_box(Vector3(2.1, 1.5, -11), Vector3(0.2, 3, 26), Color(0.75, 0.7, 0.6), true)  # right wall
	_add_box(Vector3(0, 1.5, 2.1), Vector3(4, 3, 0.2), Color(0.75, 0.7, 0.6), true)     # back end
	_add_box(Vector3(0, 1.5, -24.1), Vector3(4, 3, 0.2), Color(0.75, 0.7, 0.6), true)   # far end

func _build_doors() -> void:
	var numbers := [15, 14, 13, 12, 11]
	for i in range(numbers.size()):
		var z := -4.0 - i * 4.0
		# Door sits on the left wall's inner surface
		_add_box(Vector3(-1.95, 1.1, z), Vector3(0.1, 2.2, 1.2), Color(0.55, 0.35, 0.2), false)

		var label := Label3D.new()
		label.text = str(numbers[i])
		label.font_size = 96
		label.pixel_size = 0.005
		label.position = Vector3(-1.88, 2.6, z)
		label.rotation_degrees = Vector3(0, 90, 0)  # face into the hallway
		add_child(label)

		var text := "I knock. Nobody answers."
		if numbers[i] == 15:
			text = "This is my room. I have no reason to go back in."
		interactables.append({
			"pos": Vector3(-1.9, 0, z),
			"name": "Door " + str(numbers[i]),
			"text": text,
		})

func _build_character(char_name: String, pos: Vector3, color: Color, line: String) -> void:
	# Placeholder picture made in code (no files needed)
	var img := Image.create(200, 400, false, Image.FORMAT_RGBA8)
	img.fill(color)
	img.fill_rect(Rect2i(60, 20, 80, 80), color.lightened(0.4))  # "head"

	var sprite := Sprite3D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.pixel_size = 0.005                      # 200x400 pixels = 1m x 2m
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y  # always faces the camera
	sprite.shaded = false                          # not darkened by lights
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
	player.position = Vector3(0, 0.95, -1)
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

	_check_interactables()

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
		if off_center < LOOK_TOLERANCE:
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
