extends CanvasLayer

# Autoload this as "EvidencePopup" (below GameState and DialogueManager).
# It shows every new piece of evidence once any open dialogue has closed.
# Optional picture per item: res://evidence/<id>.png  (e.g. res://evidence/iron.png)

const YELLOW := Color(1.0, 0.86, 0.15)
const INK := Color(0.12, 0.09, 0.02)
const HOLD_SECONDS := 0.5     # how long the banner stays locked in the middle
const NAME_COLOR := "#f0a020" # orange: important information
const INFO_COLOR := "#6dff5a" # green: out-of-character information

var queue: Array = []
var talking := false
var showing := false
var ready_to_close := false
var was_paused := false

var root: Control
var group: Control      # card + bullet, centred on screen
var picture: TextureRect
var name_label: Label
var bullet: Control
var banner_label: Label
var box: Panel
var message: RichTextLabel
var tween: Tween

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	_build()
	root.visible = false
	GameState.evidence_added.connect(func(item): queue.append({"item": item, "updated": false}))
	GameState.evidence_updated.connect(func(item): queue.append({"item": item, "updated": true}))
	DialogueManager.line_shown.connect(func(_speaker, _text): talking = true)
	DialogueManager.dialogue_finished.connect(func(): talking = false)

func _label(parent: Node, rect: Rect2, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.position = rect.position
	l.size = rect.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l

func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	group = Control.new()
	root.add_child(group)

	# Picture card (positions are relative to the screen centre)
	var card := Panel.new()
	card.position = Vector2(-230, -170)
	card.size = Vector2(460, 340)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.11, 0.14)
	style.border_color = Color.WHITE
	style.set_border_width_all(8)
	style.set_corner_radius_all(16)
	card.add_theme_stylebox_override("panel", style)
	group.add_child(card)

	picture = TextureRect.new()
	picture.position = Vector2(16, 16)
	picture.size = Vector2(428, 260)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.add_child(picture)

	name_label = _label(card, Rect2(16, 280, 428, 46), 30, Color.WHITE)
	name_label.clip_text = true

	# Bullet-shaped banner across the card
	bullet = Control.new()
	bullet.draw.connect(_draw_bullet)
	group.add_child(bullet)
	banner_label = _label(bullet, Rect2(-240, -50, 440, 100), 34, INK)
	var pixel := SystemFont.new()
	pixel.font_names = PackedStringArray(["Fixedsys", "Consolas", "Courier New", "monospace"])
	pixel.font_weight = 900
	pixel.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	banner_label.add_theme_font_override("font", pixel)

	# Message box, same place as the dialogue box
	box = Panel.new()
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = -240
	box.offset_bottom = -20
	root.add_child(box)

	message = RichTextLabel.new()
	message.bbcode_enabled = true
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 30)
	message.add_theme_font_size_override("normal_font_size", 28)
	box.add_child(message)

func _draw_bullet() -> void:
	var shape := PackedVector2Array([
		Vector2(-300, -54), Vector2(190, -54), Vector2(245, -46), Vector2(285, -28),
		Vector2(310, 0), Vector2(285, 28), Vector2(245, 46), Vector2(190, 54), Vector2(-300, 54)])
	var glow := Transform2D(0.0, Vector2(1.04, 1.18), 0.0, Vector2.ZERO) * shape
	bullet.draw_colored_polygon(glow, Color(YELLOW, 0.35))
	bullet.draw_colored_polygon(shape, YELLOW)
	shape.append(shape[0])
	bullet.draw_polyline(shape, INK, 6.0)
	for x in [-270.0, -252.0]:      # grooves on the casing
		bullet.draw_line(Vector2(x, -54), Vector2(x, 54), INK, 5.0)

func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene and scene.scene_file_path.ends_with("main_menu.tscn"):
		queue.clear()
		talking = false
		return
	if not showing and not talking and not queue.is_empty():
		_show(queue.pop_front())

func _show(entry: Dictionary) -> void:
	var item: Dictionary = entry["item"]
	var updated: bool = entry["updated"]
	showing = true
	ready_to_close = false
	was_paused = get_tree().paused
	get_tree().paused = true
	# Last in the tree means first to receive input
	get_parent().move_child(self, -1)

	var path := "res://evidence/%s.png" % item["id"]
	picture.texture = load(path) if ResourceLoader.exists(path) else null
	name_label.text = item["title"]
	banner_label.text = ("UPDATED" if updated else "OBTAINED") + "\nTRUTH BULLET!"
	message.text = "[color=%s]\"[color=%s]%s[/color]\" has been %s your terminal. Check the Evidence menu to review it.[/color]" \
		% [INFO_COLOR, NAME_COLOR, item["title"], "updated in" if updated else "added to"]

	var screen := root.get_viewport_rect().size
	group.position = Vector2(screen.x / 2.0, (screen.y - 240.0) / 2.0)
	var off_screen := screen.x / 2.0 + 360.0

	root.visible = true
	box.visible = false
	group.scale = Vector2(0.8, 0.8)
	bullet.position = Vector2(-off_screen, 0)

	tween = create_tween()
	tween.tween_property(group, "scale", Vector2.ONE, 0.2) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Fly in, lock on, fly out
	tween.tween_property(bullet, "position:x", 0.0, 0.25) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_property(bullet, "position:x", off_screen, 0.25) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	# Then the message types out
	tween.tween_callback(func():
		message.visible_ratio = 0.0
		box.visible = true)
	tween.tween_property(message, "visible_ratio", 1.0, 1.2)
	tween.tween_callback(func(): ready_to_close = true)

func _input(event: InputEvent) -> void:
	if not showing:
		return
	get_viewport().set_input_as_handled()
	var click: bool = event is InputEventMouseButton and event.pressed \
		and event.button_index == MOUSE_BUTTON_LEFT
	var key: bool = event is InputEventKey and event.pressed and not event.echo \
		and event.physical_keycode in [KEY_E, KEY_SPACE, KEY_ENTER]
	if not (click or key):
		return
	if ready_to_close:
		showing = false
		root.visible = false
		get_tree().paused = was_paused
	elif box.visible:
		# A click while the message is typing shows all of it
		tween.kill()
		message.visible_ratio = 1.0
		ready_to_close = true
