extends "res://scripts/pause_menu_bullets.gd"

# Pause menu with animations. It sits on top of pause_menu_bullets.gd,
# which sits on top of pause_menu_upd.gd, which sits on top of pause_menu.gd.
# ALL FOUR files must stay in the project.
#
# Animations:
#   - a slanted teal wipe sweeps across the screen when the menu opens
#   - the menu fades and zooms in
#   - menu entries pop in one after another
#   - the big faint icon pops and slowly sways
#   - the selected entry pops when you move over it
#   - each page slides in from the right, and its title types itself out
#   - Truth Bullets: rows fade in, the picture flashes in, the text types itself out

var _tweens := {}
var sweep_layer: Node2D


func _build() -> void:
	super()
	sweep_layer = Node2D.new()
	sweep_layer.visible = false
	add_child(sweep_layer)


# Gives a node a fresh tween and stops the old one, so animations never fight each other.
func _fresh(node: Node) -> Tween:
	var id := node.get_instance_id()
	var old = _tweens.get(id)
	if old is Tween and old.is_valid():
		old.kill()
	var t := node.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tweens[id] = t
	return t


# ---------- Opening ----------

func _toggle() -> void:
	var opening := not panel.visible
	super()
	if opening:
		_play_open()
	else:
		sweep_layer.visible = false


func _band(color: Color, from_x: float, width: float, height: float, slant: float) -> void:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array([
		Vector2(from_x + slant, 0.0), Vector2(from_x + slant + width, 0.0),
		Vector2(from_x + width, height), Vector2(from_x, height)])
	p.color = color
	sweep_layer.add_child(p)


func _play_open() -> void:
	var s := get_viewport().get_visible_rect().size

	# The wipe
	for c in sweep_layer.get_children():
		c.queue_free()
	var slant := s.y * 0.3
	var wide := s.x * 0.4
	_band(ACCENT, 0.0, wide, s.y, slant)
	_band(Color.WHITE, wide, 36.0, s.y, slant)
	sweep_layer.visible = true
	sweep_layer.position = Vector2(-(wide + 36.0 + slant), 0.0)
	var sweep := _fresh(sweep_layer)
	sweep.tween_property(sweep_layer, "position:x", s.x + 40.0, 0.55) \
		.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)
	sweep.tween_callback(func(): sweep_layer.visible = false)

	# The whole menu fades and zooms in
	panel.modulate.a = 0.0
	panel.pivot_offset = s / 2.0
	panel.scale = Vector2(1.05, 1.05)
	var t := _fresh(panel)
	t.set_parallel(true)
	t.tween_property(panel, "modulate:a", 1.0, 0.3).set_delay(0.1)
	t.tween_property(panel, "scale", Vector2.ONE, 0.45) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.1)


# ---------- Top screen ----------

func _show_top() -> void:
	super()
	if not panel.visible:
		return
	_type_heading()
	# Entries pop in one after another
	for i in range(buttons.size()):
		var b: Button = buttons[i]
		b.modulate.a = 0.0
		b.pivot_offset = Vector2(0.0, 31.0)
		b.scale = Vector2(0.3, 1.0)
		var t := _fresh(b)
		t.set_parallel(true)
		t.tween_property(b, "modulate:a", 1.0, 0.25).set_delay(0.05 * i)
		t.tween_property(b, "scale", Vector2.ONE, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.05 * i)


func _select(i: int) -> void:
	super(i)
	if not panel.visible:
		return
	# The chosen entry pops
	var b: Button = buttons[i]
	b.pivot_offset = Vector2(0.0, 31.0)
	b.scale = Vector2(1.15, 1.15)
	_fresh(b).tween_property(b, "scale", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# The big faint icon pops too
	mark.scale = Vector2(0.8, 0.8)
	mark.modulate.a = 0.4
	var m := _fresh(mark)
	m.set_parallel(true)
	m.tween_property(mark, "scale", Vector2.ONE, 0.35) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	m.tween_property(mark, "modulate:a", 1.0, 0.3)


# The big icon slowly sways while you are on the top screen
func _process(_delta: float) -> void:
	if panel == null or not panel.visible or not at_top:
		return
	mark.pivot_offset = mark.size / 2.0
	mark.rotation = sin(Time.get_ticks_msec() / 1000.0 * 0.9) * 0.05


# ---------- Pages ----------

func _show_page(index: int) -> void:
	super(index)
	if panel.visible and not at_top:
		_slide_in(preview)
		_type_heading()


func _slide_in(node: Control) -> void:
	node.modulate.a = 0.0
	node.position.x = 80.0
	var t := _fresh(node)
	t.set_parallel(true)
	t.tween_property(node, "modulate:a", 1.0, 0.22)
	t.tween_property(node, "position:x", 0.0, 0.3) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# The page title types itself out
func _type_heading() -> void:
	heading.visible_ratio = 0.0
	_fresh(heading).tween_property(heading, "visible_ratio", 1.0, 0.3)


# ---------- Truth Bullets page ----------

# Rows fade in one after another
func _build_list() -> void:
	super()
	for i in range(bullet_rows.size()):
		var b: Button = bullet_rows[i]
		b.modulate.a = 0.0
		_fresh(b).tween_property(b, "modulate:a", 1.0, 0.2).set_delay(0.04 * mini(i, 10))


# The picture flashes in and the description types itself out
func _fill_preview() -> void:
	super()
	bullet_picture.modulate = Color(3.0, 3.0, 3.0, 0.0)
	_fresh(bullet_picture).tween_property(bullet_picture, "modulate", Color.WHITE, 0.3)
	bullet_text.visible_ratio = 0.0
	_fresh(bullet_text).tween_property(bullet_text, "visible_ratio", 1.0, 0.35)
