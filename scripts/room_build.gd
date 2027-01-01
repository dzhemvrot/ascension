extends RefCounted

# Room geometry is tagged when created; never infer structural roles from world-space
# height or mesh dimensions. Global-position animation remains correct under transforms.

const START := 0.25
const PROP_GAP := 0.12
const WALL_SECONDS := 0.45

static func play(room) -> void:
	room.busy = true
	room.building = true
	var people: Array = []
	for s in room.spots:
		if Cast.is_character(str(s["data"].get("name", ""))):
			people.append(s["node"])

	var walls: Array = []
	var props: Array = []
	for node in room.world.find_children("*", "MeshInstance3D", true, false):
		if node.mesh is QuadMesh:
			if node.visible and not node in people:
				props.append(node)
		elif node.mesh is BoxMesh:
			var role := str(node.get_meta("room_build_role", ""))
			if role == "wall" or role == "ceiling":
				walls.append(node)

	var at := START
	for node in walls:
		_rise(node, at)

	at += WALL_SECONDS + 0.1
	for node in props:
		_drop(node, at)
		at += PROP_GAP

	at += 0.2
	for node in people:
		if not node.visible:
			continue
		_drop(node, at)
		at += PROP_GAP

	var done: Tween = room.create_tween()
	done.tween_interval(at + 0.35)
	done.tween_callback(func():
		room.building = false
		room.busy = false
		room.get_parent().call_deferred("_check_action_triggers"))

static func _drop(node: Node3D, delay: float) -> void:
	var home := node.position.y
	node.visible = false
	node.position.y = home + 3.0
	var t := node.create_tween()
	t.tween_interval(delay)
	t.tween_callback(node.show)
	t.tween_property(node, "position:y", home, 0.3) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func _rise(node: Node3D, delay: float) -> void:
	var home := node.position
	var start := home
	start.y = 0.0
	node.visible = false
	node.position = start
	node.scale.y = 0.01
	var t := node.create_tween()
	t.tween_interval(delay)
	t.tween_callback(node.show)
	t.tween_property(node, "position", home, WALL_SECONDS).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(node, "scale:y", 1.0, WALL_SECONDS).set_trans(Tween.TRANS_CUBIC)
