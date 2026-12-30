extends CanvasLayer

# Investigation room: you stand on one fixed spot and can only pan/tilt the camera.
# Move the cursor (reticle) to the screen edges, or use arrow keys / WASD, to turn.
# Click or E inspects what is under the reticle, right click or Q leaves.
#
# Optional keys in data/rooms.json for each room:
#   "panorama": "res://backgrounds/beach.png"   wide image wrapped around the room
#   "accent":   "#f2d600"                        HUD color (yellow = day, green = night, ...)
# Optional keys for each hotspot:
#   "label": "???"      text shown in the bottom bar instead of "name"
#   "icon":  "talk"     force the bubble icon: "inspect", "talk" or "door"

signal inspected(spot)
signal door_used(spot)
signal exit_requested

const DATA_PATH := "res://data/rooms.json"
const ROOM_SIZE := Vector3(8.0, 3.2, 7.0)   # width, height, depth
const EYE := Vector3(0.0, 1.6, 2.0)         # the fixed spot you stand on
const YAW_LIMIT := 80.0                     # degrees left/right
const PITCH_LIMIT := 40.0                   # degrees up/down
const PAN_SPEED := 75.0                     # degrees per second with the cursor at the very edge
const EDGE_ZONE := 0.15                     # share of the screen (each side) that starts panning
const ALPHA_CUTOFF := 0.1                   # sprite pixels more see-through than this are ignored
const HOVER_BRIGHTEN := 0.3
const DEFAULT_ACCENT := "#f2d600"
const CHARACTERS := ["Asahi", "Hiyori", "Haruki", "Ren", "Shiori", "Yuto", "Nao", "Riko", "Akira",
	"Mei", "Daichi", "Yui", "Sora", "Toma", "Itsuki", "Kaito"]

var room_id := ""
var info: Dictionary = {}   # this room's entry in rooms.json
var camera: Camera3D
var world: SubViewport
var field: Control          # full-screen area the reticle moves in
var hud: Hud
var reticle: Reticle
var spots: Array = []       # each: {"node", "size", "data", "mat", "base", "image"?}
var yaw := 0.0
var pitch := 0.0
var pan_push := Vector2.ZERO
var accent := Color(DEFAULT_ACCENT)


# The cursor: a ring with a plus, and a bubble beside it showing what you can do.
class Reticle extends Control:
	var accent := Color.WHITE
	var icon := ""            # "", "inspect", "talk" or "door"
	var flip := false         # bubble goes on the left near the right edge of the screen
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
		var r := 27.0 if hot else 22.0
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, shade, 9.0)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, color, 5.0)
		var a := r * 0.6
		for pair in [[Vector2(-a, 0), Vector2(a, 0)], [Vector2(0, -a), Vector2(0, a)]]:
			draw_line(pair[0], pair[1], shade, 11.0)
			draw_line(pair[0], pair[1], color, 6.0)
		if icon != "":
			_draw_bubble()

	func _draw_bubble() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0 if flip else 1.0, 1.0))
		var dark := Color(0.1, 0.1, 0.09)
		var c := Vector2(94, 0)
		# Tail pointing at the reticle, then the round bubble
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


# Everything drawn over the room: corner, info panel, radar, arrows, name bar, help.
class Hud extends Control:
	var accent := Color.WHITE
	var room_name := ""
	var chapter_text := ""
	var evidence_count := 0
	var hover_name := ""
	var can_left := true
	var can_right := true
	var can_up := true
	var can_down := true
	var push := Vector2.ZERO
	var yaw_radians := 0.0
	var talking := false      # dialogue is open: only the top HUD stays
	var font: Font

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Arial", "Helvetica", "sans-serif"])
		f.font_weight = 800
		font = f

	func _text(pos: Vector2, text: String, font_size: int, color: Color,
			align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
		draw_string(font, pos, text, align, width, font_size, color)

	func _arrow(center: Vector2, dir: Vector2, active: bool, pushing: bool) -> void:
		var alpha := 0.14 if not active else (0.95 if pushing else 0.6)
		var tip := center + dir * 24.0
		var base := center - dir * 14.0
		var side := Vector2(-dir.y, dir.x) * 28.0
		var pts := PackedVector2Array([tip, base + side, base - side])
		draw_colored_polygon(pts, Color(1, 1, 1, alpha))
		draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), Color(0.1, 0.1, 0.1, alpha), 2.0)

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var dark := Color(0.08, 0.08, 0.09, 0.92)
		var ink := Color(0.08, 0.08, 0.04)

		# Top-left corner with the room name running along the slant
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(340, 0), Vector2(0, 340)]), accent)
		draw_line(Vector2(340, 0), Vector2(0, 340), accent.darkened(0.35), 3.0)
		draw_set_transform(Vector2(34, 250), -PI / 4.0, Vector2.ONE)
		_text(Vector2.ZERO, room_name.to_upper(), 26, ink)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Top-right info panel: chapter / room / evidence
		var x1 := w - 140.0
		var x0 := x1 - 400.0
		var rows := [
			[28.0, 44.0, Color(0.9, 0.88, 0.75), chapter_text, ink],
			[72.0, 44.0, accent, room_name.to_upper(), ink],
			[116.0, 40.0, dark, "EVIDENCE    %d" % evidence_count, Color.WHITE],
		]
		for row in rows:
			var y: float = row[0]
			var rh: float = row[1]
			draw_colored_polygon(PackedVector2Array([
				Vector2(x0 + 24.0, y), Vector2(x1, y), Vector2(x1, y + rh), Vector2(x0, y + rh)]), row[2])
			_text(Vector2(x0, y + rh - 11.0), row[3], 26, row[4], HORIZONTAL_ALIGNMENT_RIGHT, x1 - x0 - 30.0)

		# Radar: the needle shows where you are looking
		var c := Vector2(w - 80.0, 82.0)
		draw_circle(c, 82.0, Color(0.06, 0.06, 0.07, 0.95))
		draw_arc(c, 76.0, 0.0, TAU, 48, accent, 12.0)
		draw_arc(c, 44.0, 0.0, TAU, 32, accent.darkened(0.45), 2.0)
		var look := Vector2(-sin(yaw_radians), -cos(yaw_radians))
		draw_line(c, c + look * 56.0, accent, 4.0)
		draw_circle(c, 6.0, accent)

		# The dialogue box covers the bottom of the screen, so nothing else is drawn there
		if talking:
			return

		# Arrows: bright where you can still turn, faint at the limit
		_arrow(Vector2(w / 2.0, 78.0), Vector2.UP, can_up, push.y < -0.05)
		_arrow(Vector2(w / 2.0, h - 66.0), Vector2.DOWN, can_down, push.y > 0.05)
		_arrow(Vector2(80.0, h / 2.0), Vector2.LEFT, can_left, push.x < -0.05)
		_arrow(Vector2(w - 80.0, h / 2.0), Vector2.RIGHT, can_right, push.x > 0.05)

		# Name of whatever is under the reticle
		if hover_name != "":
			var bar := Rect2(w * 0.2, h - 190.0, w * 0.6, 80.0)
			draw_rect(bar, Color(0.14, 0.14, 0.16, 0.94))
			draw_rect(bar, Color(0.55, 0.55, 0.58, 0.9), false, 3.0)
			_text(Vector2(bar.position.x, bar.position.y + 55.0), hover_name, 40, Color.WHITE,
				HORIZONTAL_ALIGNMENT_CENTER, bar.size.x)

		# Help corner (bottom-left)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, h - 82.0), Vector2(300, h - 82.0), Vector2(390, h), Vector2(0, h)]), accent)
		_text(Vector2(56, h - 26.0), "HELP", 36, ink)
		draw_rect(Rect2(214, h - 74.0, 64, 50), dark)
		_text(Vector2(214, h - 40.0), "Esc", 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 64.0)
		draw_string_outline(font, Vector2(20, h - 98.0), "Q / right click: leave", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 3, Color.BLACK)
		_text(Vector2(20, h - 98.0), "Q / right click: leave", 20, Color.WHITE)


func _ready() -> void:
	layer = 2
	# The system cursor is hidden and kept inside the window; the reticle replaces it
	Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
	info = _load_room()
	accent = Color(str(info.get("accent", DEFAULT_ACCENT)))
	_build_world()
	for data in info.get("hotspots", []):
		_add_cutout(data)
	_build_ui(str(info.get("name", "")))
	# Start with the reticle in the middle of the screen
	get_viewport().warp_mouse.call_deferred(get_viewport().get_visible_rect().size / 2.0)

func _load_room() -> Dictionary:
	var file := FileAccess.open(DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open " + DATA_PATH)
		return {}
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY or not data.has(room_id):
		push_error("Bad JSON or missing room: " + room_id)
		return {}
	return data[room_id]

func _build_world() -> void:
	var container := SubViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)

	world = SubViewport.new()
	world.own_world_3d = true
	container.add_child(world)

	camera = Camera3D.new()
	camera.position = EYE
	camera.fov = 65.0
	world.add_child(camera)
	camera.current = true

	var pano: String = info.get("panorama", "")
	if pano != "" and ResourceLoader.exists(pano):
		_add_panorama(pano)
		return

	# No panorama: a plain box room painted with flat colors
	var w := ROOM_SIZE.x
	var h := ROOM_SIZE.y
	var d := ROOM_SIZE.z
	var floor_color := Color(str(info.get("floor", "#523d2e")))
	var ceiling_color := Color(str(info.get("ceiling", "#b8b8bd")))
	var wall := Color(str(info.get("wall", "#999185")))
	var side := wall.darkened(0.18)
	_add_slab(Vector3(0, -0.05, 0), Vector3(w, 0.1, d), floor_color)
	_add_slab(Vector3(0, h + 0.05, 0), Vector3(w, 0.1, d), ceiling_color)
	_add_slab(Vector3(0, h / 2, -d / 2 - 0.05), Vector3(w, h, 0.1), wall)
	_add_slab(Vector3(0, h / 2, d / 2 + 0.05), Vector3(w, h, 0.1), wall)
	_add_slab(Vector3(-w / 2 - 0.05, h / 2, 0), Vector3(0.1, h, d), side)
	_add_slab(Vector3(w / 2 + 0.05, h / 2, 0), Vector3(0.1, h, d), side)

# A wide image wrapped around the camera, like the beach in the reference
func _add_panorama(path: String) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 30.0
	mesh.height = 60.0
	mesh.radial_segments = 64
	mesh.rings = 32
	var mat := _flat_material(Color.WHITE)
	mat.albedo_texture = load(path)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.uv1_scale = Vector3(-1, 1, 1)     # seen from the inside, so flip it back
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = EYE
	world.add_child(node)

func _flat_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	return mat

func _add_slab(pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _flat_material(color)
	node.position = pos
	world.add_child(node)

# A flat "pop-up book" piece. Uses the "art" image if it exists, a colored block if not.
# With art, only the visible (non-transparent) pixels can be hovered or clicked.
func _add_cutout(data: Dictionary) -> void:
	var pos: Array = data["pos"]
	var size := Vector2(data["size"][0], data["size"][1])
	var mesh := QuadMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = Vector3(pos[0], pos[1], pos[2])
	node.rotation_degrees.y = float(data.get("turn", 0.0))

	var entry := {"node": node, "size": size, "data": data}
	var art: String = data.get("art", "")
	if art != "" and ResourceLoader.exists(art):
		var tex: Texture2D = load(art)
		var mat := _flat_material(Color.WHITE)
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.material_override = mat
		entry["mat"] = mat
		entry["base"] = Color.WHITE
		# Keep the pixels so clicks can skip the see-through parts
		var img := tex.get_image()
		if img != null:
			if img.is_compressed():
				img.decompress()
			entry["image"] = img
	else:
		var color := Color(str(data.get("color", "#777777")))
		var mat := _flat_material(color)
		node.material_override = mat
		entry["mat"] = mat
		entry["base"] = color
		var label := Label3D.new()
		label.text = str(data.get("name", ""))
		label.font_size = 32
		label.pixel_size = 0.004
		label.position.z = 0.01
		node.add_child(label)
	world.add_child(node)
	spots.append(entry)

func _build_ui(room_name: String) -> void:
	hud = Hud.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.accent = accent
	hud.room_name = room_name
	add_child(hud)

	field = Control.new()
	field.set_anchors_preset(Control.PRESET_FULL_RECT)
	field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(field)
	reticle = Reticle.new()
	reticle.accent = accent
	field.add_child(reticle)

# ---------- Looking around ----------

# -1 to 1: how hard the cursor is pushing against one edge of the screen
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
	push = Vector2(clampf(push.x, -1.0, 1.0), clampf(push.y, -1.0, 1.0))
	pan_push = push
	# Cursor on the right turns right (negative yaw); cursor at the bottom looks down
	yaw = clampf(yaw - push.x * PAN_SPEED * delta, -YAW_LIMIT, YAW_LIMIT)
	pitch = clampf(pitch - push.y * PAN_SPEED * 0.7 * delta, -PITCH_LIMIT, PITCH_LIMIT)
	camera.rotation_degrees = Vector3(pitch, yaw, 0)

# ---------- Picking ----------

func _talking() -> bool:
	return get_parent().get("in_dialogue") == true

# Is the sprite visible at point p (in the piece's own space)?
func _opaque_at(entry: Dictionary, p: Vector3) -> bool:
	var img: Image = entry.get("image")
	if img == null:
		return true
	var size: Vector2 = entry["size"]
	var u := p.x / size.x + 0.5
	var v := 0.5 - p.y / size.y
	var px := clampi(int(u * img.get_width()), 0, img.get_width() - 1)
	var py := clampi(int(v * img.get_height()), 0, img.get_height() - 1)
	return img.get_pixel(px, py).a >= ALPHA_CUTOFF

# Returns the nearest piece under the reticle (its entry in spots), or {}
func _spot_at(screen_pos: Vector2) -> Dictionary:
	var from := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	var best := INF
	var found := {}
	for s in spots:
		var node: MeshInstance3D = s["node"]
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
		if not _opaque_at(s, p):
			continue      # transparent pixel: whatever is behind it can still be picked
		best = t
		found = s
	return found

# Which bubble icon goes with this hotspot
func _icon_for(data: Dictionary) -> String:
	if data.has("icon"):
		return str(data["icon"])
	if data.has("to") or data.has("back") or data.get("exit", false):
		return "door"
	if CHARACTERS.has(str(data.get("name", ""))):
		return "talk"
	return "inspect"

func _process(delta: float) -> void:
	var talking := _talking()
	var mouse := field.get_local_mouse_position()
	mouse = Vector2(clampf(mouse.x, 0.0, field.size.x), clampf(mouse.y, 0.0, field.size.y))
	if not talking:
		_pan(mouse, delta)
	else:
		pan_push = Vector2.ZERO

	var hit := {} if talking else _spot_at(mouse)
	var has_hit := not hit.is_empty()

	reticle.position = mouse
	reticle.visible = not talking
	reticle.hot = has_hit
	reticle.flip = mouse.x > field.size.x - 190.0
	var icon := _icon_for(hit["data"]) if has_hit else ""
	if icon != reticle.icon:
		reticle.icon = icon
		reticle.queue_redraw()

	hud.hover_name = str(hit["data"].get("label", hit["data"]["name"])) if has_hit else ""
	hud.chapter_text = "INVESTIGATION" if GameState.body_found else "DAILY LIFE"
	hud.evidence_count = GameState.evidence.size()
	hud.talking = talking
	hud.push = pan_push
	hud.yaw_radians = deg_to_rad(yaw)
	hud.can_left = yaw < YAW_LIMIT - 0.5
	hud.can_right = yaw > -YAW_LIMIT + 0.5
	hud.can_up = pitch < PITCH_LIMIT - 0.5
	hud.can_down = pitch > -PITCH_LIMIT + 0.5
	hud.queue_redraw()

	for s in spots:
		var mat: StandardMaterial3D = s["mat"]
		var base: Color = s["base"]
		if s == hit:
			mat.albedo_color = base.lightened(HOVER_BRIGHTEN) if base != Color.WHITE else Color(1.35, 1.35, 1.35)
		else:
			mat.albedo_color = base

# During dialogue the hallway script swallows input, so nothing here fires
func _unhandled_input(event: InputEvent) -> void:
	var click: bool = event is InputEventMouseButton and event.pressed
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if (click and event.button_index == MOUSE_BUTTON_RIGHT) or (key and event.physical_keycode == KEY_Q):
		get_viewport().set_input_as_handled()
		exit_requested.emit()
	elif (click and event.button_index == MOUSE_BUTTON_LEFT) or (key and event.physical_keycode == KEY_E):
		var mouse := field.get_local_mouse_position()
		var hit := _spot_at(mouse)
		if hit.is_empty():
			return
		var spot: Dictionary = hit["data"]
		get_viewport().set_input_as_handled()
		if spot.has("to") or spot.has("back"):
			door_used.emit(spot)
		elif spot.get("exit", false):
			exit_requested.emit()
		else:
			inspected.emit(spot)
