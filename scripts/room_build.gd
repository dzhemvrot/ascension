extends RefCounted

# The room assembles itself: floor and lamps first, then furniture drops in,
# then the walls rise, then the people appear. Input stays locked until done.
# Save as res://scripts/room_build.gd

const START := 0.25          # wait for the black screen to begin fading
const PROP_GAP := 0.12
const WALL_SECONDS := 0.45

static func play(room) -> void:
	room.busy = true
	var people: Array = []
	for s in room.spots:
		if Cast.is_character(str(s["data"].get("name", ""))):
			people.append(s["node"])

	var walls: Array = []
	var props: Array = []
	for node in room.world.find_children("*", "MeshInstance3D", true, false):
		if node.mesh is QuadMesh:
			if not node in people:
				props.append(node)
		elif node.mesh is BoxMesh:
			var y: float = node.global_position.y
			var lamp: bool = node.mesh.size.y < 0.1 and y > FacilityMap.WALL_H - 0.1
			if y >= 0.0 and not lamp:
				walls.append(node)   # floor and lamps stay visible

	var at := START
	for node in walls:
		_rise(node, at)

	at += WALL_SECONDS + 0.1
	for node in props:
		_drop(node, at)
		at += PROP_GAP

	at += 0.2
	for node in people:
		_drop(node, at)
		at += PROP_GAP

	var done: Tween = room.create_tween()
	done.tween_interval(at + 0.35)
	done.tween_callback(func(): room.busy = false)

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
	var home := node.position.y
	node.visible = false
	node.position.y = home - node.global_position.y   # start at floor level
	node.scale.y = 0.01
	var t := node.create_tween()
	t.tween_interval(delay)
	t.tween_callback(node.show)
	t.tween_property(node, "position:y", home, WALL_SECONDS).set_trans(Tween.TRANS_CUBIC)
	t.parallel().tween_property(node, "scale:y", 1.0, WALL_SECONDS).set_trans(Tween.TRANS_CUBIC)
