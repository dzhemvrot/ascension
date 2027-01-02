extends CanvasLayer

# Reticle, lock-on and room transition for the 3D hallway.
# Save as res://scripts/hallway_fx.gd. hallway_3d.gd adds it.

const Room := preload("res://scripts/room.gd")
const NORMAL_FOV := 75.0
const FOCUS_FOV := 55.0
const WOBBLE_DELAY := 0.12
const WOBBLE_SECONDS := 0.45
const WOBBLE_DEGREES := 7.0
const WOBBLE_SWINGS := 2.0

var host: Node
var reticle: Control
var lock_on: Control
var black: ColorRect
var name_label: Label
var zoomed := false

func _ready() -> void:
	layer = 6
	host = get_parent()
	lock_on = Room.LockOn.new()
	lock_on.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(lock_on)

	reticle = Room.Reticle.new()
	reticle.accent = Color(Room.DEFAULT_ACCENT)
	add_child(reticle)

	name_label = Label.new()
	name_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	name_label.offset_top = -80
	name_label.offset_bottom = -44
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 24)
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override("outline_size", 8)
	add_child(name_label)

	black = ColorRect.new()
	black.color = Color.BLACK
	black.modulate.a = 0.0
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)

func _process(_delta: float) -> void:
	# Zoom back out once the text box from an examine has closed
	if zoomed and not host.in_dialogue:
		zoomed = false
		var t := create_tween()
		t.tween_property(host.camera, "fov", NORMAL_FOV, 0.3)
		t.tween_callback(func(): host.busy = false)

	var free: bool = not (host.room or host.in_dialogue or host.busy)
	host.prompt_label.visible = false
	reticle.visible = free
	name_label.visible = free and host.near_index != -1
	if not free:
		return
	reticle.position = get_viewport().get_visible_rect().size / 2.0
	var icon := ""
	var title := ""
	if host.near_index != -1:
		var item: Dictionary = host.interactables[host.near_index]
		var item_name := str(item["name"])
		title = Cast.shown_name(item_name) if Cast.is_character(item_name) else item_name
		if item.has("room"):
			icon = "door"
		elif Cast.is_character(item_name):
			icon = "talk"
		else:
			icon = "inspect"
	reticle.hot = icon != ""
	name_label.text = title
	if reticle.icon != icon:
		reticle.icon = icon
		reticle.queue_redraw()

# Called when you press E or click on something
func press(item: Dictionary) -> void:
	host.busy = true
	var room_id := str(item.get("room", ""))
	if item.has("room_sides"):
		room_id = host.rooms.room_for_door(item)
	var enters_room := not room_id.is_empty()
	# A door with an unread comment says it first; press again to go in
	if enters_room and item.has("dialogue") and not Story.chapter_done.has(host._talk_key(str(item["name"]))):
		enters_room = false
	if item.has("room_sides") and not enters_room:
		var sides: Array = item["room_sides"]
		var first: bool = (host.player.global_position - item["pos"]).dot(item["door_axis"]) > 0.0
		var to := str(sides[1] if first else sides[0])
		if to == "":
			to = str(sides[0] if first else sides[1])
		item = item.duplicate()
		item["name"] = str(item["name"]) + " (locked)"
		item["text"] = host.rooms.LOCKED.get(to, "It won't open.")
	var cam: Camera3D = host.camera
	var target: Vector3 = item["pos"] + Vector3(0, 1.1, 0)
	var to := target - cam.global_position
	var yaw: float = host.player.rotation.y \
		+ wrapf(atan2(-to.x, -to.z) - host.player.rotation.y, -PI, PI)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length())
	var height := get_viewport().get_visible_rect().size.y
	var box := height / (2.0 * to.length() * tan(deg_to_rad(cam.fov) / 2.0)) * 0.8
	var person := Cast.is_character(str(item["name"]))
	if person:
		_wobble(host.character_nodes.get(str(item["name"])))
	if person:
		yaw = host.player.rotation.y
		pitch = cam.rotation.x
	lock_on.visible = true
	lock_on.modulate.a = 1.0
	var t := create_tween()
	t.tween_method(func(v: float):
		lock_on.target = Rect2(cam.unproject_position(target) - Vector2(box, box) / 2.0, Vector2(box, box))
		lock_on.progress = v, 0.0, 1.0, 0.3)
	t.tween_interval(0.08)
	t.tween_property(host.player, "rotation:y", yaw, 0.35).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(cam, "rotation:x", pitch, 0.35).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(lock_on, "modulate:a", 0.0, 0.25)
	if not enters_room and not person:
		t.parallel().tween_property(cam, "fov", FOCUS_FOV, 0.35)
	t.tween_callback(func():
		lock_on.visible = false
		host.pitch = pitch
		if enters_room:
			if room_id == "dining_hall" and Story.chapter == 0 and Story.step == 2:
				Story.note("Dining Hall Door")
			travel(cam, host.rooms.open_from_hall.bind(room_id))
		else:
			host.interact(item)
			zoomed = true)

# A short, soft transition conceals room swaps without a hard cut or full blackout.
func travel(cam: Camera3D, open: Callable) -> void:
	host.busy = true
	if host.room:
		host.room.busy = true
	var normal := cam.fov
	var t := create_tween()
	t.tween_property(cam, "fov", normal + 3.0, 0.14).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(black, "modulate:a", 0.72, 0.16).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func():
		cam.fov = normal
		open.call()
		if host.room:
			host.room.build_in())
	t.tween_interval(0.08)
	t.tween_property(black, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func():
		host.busy = false
		if is_instance_valid(host.rooms):
			host.rooms.after_transition()
		host.call_deferred("_check_action_triggers"))
		
# Rocks a hallway cutout left and right, pivoting at its feet
func _wobble(node: Sprite3D) -> void:
	if node == null or not node.visible:
		return
	var old_billboard := node.billboard
	var old_transform := node.transform
	var t := node.create_tween()
	t.tween_interval(WOBBLE_DELAY)
	t.tween_callback(func():
		node.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		node.rotation = Vector3(0, host.camera.global_rotation.y, 0))
	t.tween_method(func(v: float):
		var facing := Basis(Vector3.UP, host.camera.global_rotation.y)
		var half := node.texture.get_height() * node.pixel_size / 2.0
		var feet := old_transform.origin - Vector3(0, half, 0)
		var angle := sin(v * TAU * WOBBLE_SWINGS) * (1.0 - v) * deg_to_rad(WOBBLE_DEGREES)
		var roll := Basis(facing.z, angle)
		node.transform = Transform3D(roll * facing, feet + roll * Vector3(0, half, 0)),
		0.0, 1.0, WOBBLE_SECONDS)
	t.tween_callback(func():
		node.transform = old_transform
		node.billboard = old_billboard)
