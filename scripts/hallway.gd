extends Node2D

const SPEED := 220.0

var player: CharacterBody2D
var prompt_label: Label
var message_label: Label

# Each door: its position, its name, and what happens when you interact
var doors: Array = []
var near_door := -1

func _ready():
	_build_hallway()
	_build_player()
	_build_ui()

func _add_rect(rect: Rect2, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = rect.position
	r.size = rect.size
	add_child(r)
	return r

func _add_wall(rect: Rect2) -> void:
	_add_rect(rect, Color(0.45, 0.45, 0.5))
	var body := StaticBody2D.new()
	body.position = rect.position + rect.size / 2.0
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	body.add_child(shape)
	add_child(body)

func _build_hallway() -> void:
	# Background and floor
	_add_rect(Rect2(0, 0, 1152, 648), Color(0.1, 0.1, 0.15))
	_add_rect(Rect2(100, 250, 952, 150), Color(0.25, 0.27, 0.33))

	# Walls: top, bottom, left, right
	_add_wall(Rect2(80, 230, 992, 20))
	_add_wall(Rect2(80, 400, 992, 20))
	_add_wall(Rect2(80, 230, 20, 190))
	_add_wall(Rect2(1052, 230, 20, 190))

	# Five doors on the top wall
	var numbers := [15, 14, 13, 12, 11]
	for i in range(5):
		var x := 160 + i * 180
		_add_rect(Rect2(x, 205, 60, 45), Color(0.55, 0.35, 0.2))
		var label := Label.new()
		label.text = str(numbers[i])
		label.position = Vector2(x + 18, 170)
		label.add_theme_font_size_override("font_size", 28)
		add_child(label)

		var text := "I knock. Nobody answers."
		if numbers[i] == 15:
			text = "This is my room. I have no reason to go back in."
		doors.append({
			"center": Vector2(x + 30, 250),
			"name": "Door " + str(numbers[i]),
			"text": text,
		})

func _build_player() -> void:
	player = CharacterBody2D.new()
	player.position = Vector2(200, 330)

	var visual := ColorRect.new()
	visual.color = Color(0.9, 0.9, 0.3)
	visual.position = Vector2(-14, -14)
	visual.size = Vector2(28, 28)
	player.add_child(visual)

	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(28, 28)
	shape.shape = box
	player.add_child(shape)

	add_child(player)

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	var hint := Label.new()
	hint.text = "Move: WASD or arrow keys    Interact: E"
	hint.position = Vector2(20, 20)
	layer.add_child(hint)

	prompt_label = Label.new()
	prompt_label.position = Vector2(100, 460)
	prompt_label.add_theme_font_size_override("font_size", 24)
	layer.add_child(prompt_label)

	message_label = Label.new()
	message_label.position = Vector2(100, 520)
	message_label.add_theme_font_size_override("font_size", 28)
	layer.add_child(message_label)

func _physics_process(_delta):
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.y += 1
	player.velocity = dir.normalized() * SPEED
	player.move_and_slide()
	_check_doors()

func _check_doors() -> void:
	var found := -1
	for i in range(doors.size()):
		if player.position.distance_to(doors[i]["center"]) < 70.0:
			found = i
			break
	if found != near_door:
		near_door = found
		message_label.text = ""
	if near_door == -1:
		prompt_label.text = ""
	else:
		prompt_label.text = "Press E: " + doors[near_door]["name"]

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_E and near_door != -1:
		message_label.text = doors[near_door]["text"]
