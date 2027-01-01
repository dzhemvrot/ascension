extends "res://scripts/trial.gd"

# Restyles the Nonstop Debate. Attach this to the Trial node INSTEAD of trial.gd.
# trial.gd must stay in the project: the debate logic still lives there.

const RED := Color(0.86, 0.07, 0.2)
const ORANGE := Color("#f0a020")
const COOLDOWN := 0.9          # seconds between shots
const BULLET_SECONDS := 0.6    # how long a shot takes to reach its target
const BULLET_TILT := 0.2       # slope of the shot: 0 is flat, higher is steeper
const HEAL := 1                # gauge restored by a correct refutation
const MAX_HP := 3

# Shown if a debate has no "hint" list in the trial JSON.
const FALLBACK_HINT := ["I'm missing something. Let me think it through again."]

var deco: Control
var face_card: Panel
var face_pic: TextureRect
var ghost: Label
var last_text := ""
var capsule_flash := 0.0
var shot_pending := false     # a shot at a weak spot is still being resolved


# START at the bottom, FINISH at the top, on a slant
class SlantStrip extends ProgressStrip:
	func _draw() -> void:
		var a := Vector2(size.x * 0.25, size.y - 28.0)   # start
		var b := Vector2(size.x * 0.7, 28.0)             # finish
		var now := a.lerp(b, shown)
		var d := (b - a).normalized()
		var side := d.orthogonal() * 10.0
		draw_line(a, b, Color(1, 1, 1, 0.45), 3.0)
		draw_line(a, now, Color.WHITE, 6.0)
		draw_colored_polygon(PackedVector2Array([
			now + d * 13.0, now - d * 7.0 + side, now - d * 7.0 - side]), Color.WHITE)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(0, size.y - 2.0), "START", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)
		draw_string(font, Vector2(size.x - 55.0, 14.0), "FINISH", HORIZONTAL_ALIGNMENT_LEFT, -1, 16)


# The fired evidence: a straight, slightly turned line of text that comes in from
# the right, first letter leading, big at the back and small as it nears the target.
class BulletText extends Node2D:
	var text := ""
	var font: Font
	var tilt := 0.2
	var right_edge := 0.0
	var aim := Vector2.ZERO
	var aim_node = null          # word being followed, if any
	var aim_local := Vector2.ZERO
	var progress := 0.0:
		set(value):
			progress = value
			queue_redraw()

	# d is the distance still to go to the target
	func _scale_at(d: float, length: float) -> float:
		return lerpf(0.45, 2.8, pow(clampf(d / length, 0.0, 1.0), 0.8))

	func _draw() -> void:
		if is_instance_valid(aim_node):
			var on_screen: Vector2 = aim_node.get_global_transform() * aim_local
			aim = get_parent().get_global_transform().affine_inverse() * on_screen
		var dir := Vector2(1.0, tilt).normalized()      # from the target back to the gun
		var length := maxf(450.0, (right_edge - aim.x) / dir.x + 100.0)
		var widths: Array = []
		for ch in text:
			widths.append(font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x)
		# Extra travel needed for the last letter to reach the target
		var trail := 0.0
		for w in widths:
			trail += float(w) * _scale_at(0.0, length)
		var at := length - progress * (length + trail)   # distance of the first letter
		for i in range(text.length()):
			var k := _scale_at(at, length)
			var step: float = float(widths[i]) * k
			var mid := at + step / 2.0
			at += step
			if mid < 0.0 or mid > length:
				continue                 # already absorbed, or not on screen yet
			draw_set_transform(aim + dir * mid, dir.angle(), Vector2(k, k))
			var offset := Vector2(-float(widths[i]) / 2.0, 20.0)
			var ch: String = text[i]
			draw_string_outline(font, offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, 14, Color(0.86, 0.07, 0.2))
			draw_string(font, offset, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, Color.WHITE)
		draw_set_transform(Vector2.ZERO)


# ---------- Moving on after a correct vote ----------

func _on_vote(suspect: String) -> void:
	if suspect != case_data["culprit"]:
		super(suspect)
		return
	vote_panel.visible = false
	_set_progress(1.0)
	_play(case_data["vote_correct"], _next_phase)

# A named method, so saving during these lines still works
func _next_phase() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Story.advance()

# ---------- Layout ----------

func _build_courtroom() -> void:
	super()
	var tint := ColorRect.new()
	tint.color = Color(0.4, 0.0, 0.0, 0.35)
	tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tint)

func _build_ui() -> void:
	super()
	topic_label.visible = false
	influence_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(InfluenceHud.new(self))

func _build_strip() -> void:
	strip = SlantStrip.new()
	strip.anchor_left = 1.0
	strip.anchor_right = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_left = -100
	strip.offset_right = -15
	strip.offset_top = 110
	strip.offset_bottom = -345
	strip.setup(stages.size() + 1)
	add_child(strip)

func _build_debate_ui() -> void:
	super()
	deco = Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(_draw_deco)
	hud.add_child(deco)
	hud.move_child(deco, 0)
	banner.self_modulate.a = 0.0      # hide the old bar, keep its labels
	arena.offset_left = 0
	arena.offset_top = 0
	arena.offset_right = 0
	arena.offset_bottom = 0
	for child in hud.get_children():
		if child is Label and child.text.begins_with("Aim:"):
			child.visible = false

	bullet_hud.offset_left = 200
	bullet_hud.offset_top = 22
	bullet_hud.offset_bottom = 66
	bullet_hud.add_theme_color_override("font_color", Color.WHITE)
	bullet_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	bullet_hud.add_theme_constant_override("outline_size", 6)
	debate_speaker.offset_top = 26
	debate_speaker.offset_bottom = 66
	debate_speaker.add_theme_font_override("font", word_font)
	timer_label.rotation = 0.05

	face_card = Panel.new()
	face_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_card.anchor_left = 1.0
	face_card.anchor_right = 1.0
	face_card.anchor_top = 1.0
	face_card.anchor_bottom = 1.0
	face_card.offset_left = -195
	face_card.offset_right = -25
	face_card.offset_top = -320
	face_card.offset_bottom = -100
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.12, 0.05, 0.1)
	frame.border_color = Color.WHITE
	frame.set_border_width_all(8)
	face_card.add_theme_stylebox_override("panel", frame)
	hud.add_child(face_card)

	face_pic = TextureRect.new()
	face_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	face_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	face_pic.clip_contents = true
	face_card.add_child(face_pic)

func _draw_deco() -> void:
	var w := deco.size.x
	var h := deco.size.y
	# Slanted red edge along the top right
	deco.draw_colored_polygon(PackedVector2Array([
		Vector2(w * 0.55, 0), Vector2(w, 0), Vector2(w, 70)]), Color(RED, 0.75))
	# Bottom ribbon
	var ribbon := PackedVector2Array([
		Vector2(150, h - 45), Vector2(w, h - 105), Vector2(w, h - 62), Vector2(150, h - 2)])
	deco.draw_colored_polygon(ribbon, RED)
	deco.draw_line(ribbon[0], ribbon[1], Color.WHITE, 3.0)
	# The loaded bullet
	var end := w * 0.56
	var col := Color(0.55, 0.04, 0.14).lerp(Color.WHITE, capsule_flash)
	deco.draw_colored_polygon(PackedVector2Array([
		Vector2(185, h - 102), Vector2(end, h - 102), Vector2(end + 30, h - 94),
		Vector2(end + 45, h - 80), Vector2(end + 30, h - 66), Vector2(end, h - 58),
		Vector2(185, h - 58)]), col)
	deco.draw_line(Vector2(end, h - 102), Vector2(end, h - 58), Color(1, 1, 1, 0.7), 3.0)

# Small face picture: the top part of the sprite, or the placeholder's head.
func _face(who: String) -> Texture2D:
	var art := Assets.sprite(who)
	if art:
		return TextBox.crop(art, 0.77, 0.24)
	var full := _make_cutout(who).get_image()
	return ImageTexture.create_from_image(full.get_region(Rect2i(30, 0, 140, 170)))
	
# ---------- Statements ----------

func _make_word(parent: Node, c: Dictionary, font_scale: float) -> Label:
	var l := super(parent, c, font_scale)
	l.add_theme_font_size_override("font_size", int(WORD_FONT * 1.15 * font_scale))
	l.size = l.get_minimum_size()
	l.pivot_offset = l.size / 2.0
	return l
	
func _weak_color(kind: String) -> Color:
	if kind == "blue" or kind == "memory":
		return super(kind)
	return ORANGE

func _spawn_statement() -> void:
	super()
	var s: Dictionary = stages[stage_index]["statements"][statement_index]
	_show_ghost(last_text)
	last_text = ""
	for c in _parse_statement(s["text"]):
		last_text += str(c["text"]) + " "

	face_pic.texture = _face(s["speaker"])

# The previous statement keeps drifting, faded, behind the new one
func _show_ghost(text: String) -> void:
	if is_instance_valid(ghost):
		ghost.queue_free()
	if text == "":
		return
	ghost = Label.new()
	ghost.text = text
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.add_theme_font_override("font", word_font)
	ghost.add_theme_font_size_override("font_size", 46)
	ghost.modulate = Color(1.0, 0.8, 0.6, 0.25)
	ghost.position = Vector2(arena.size.x * 0.15, arena.size.y * 0.14)
	arena.add_child(ghost)
	arena.move_child(ghost, 1)
	ghost.create_tween().tween_property(ghost, "position:x", -arena.size.x, 9.0)

func _set_debate_ui(on: bool) -> void:
	super(on)
	strip.visible = on
	if not on:
		_show_ghost("")
		last_text = ""

func _process(delta: float) -> void:
	if shot_pending:
		stage_time_left = maxf(stage_time_left, delta + 0.01)
	super(delta)
	timer_label.text = timer_label.text.replace(".", ":")
	# START to FINISH is one pass through the current debate, then it starts over
	if debating and not flight.is_empty():
		var count: int = stages[stage_index]["statements"].size()
		var part := clampf(float(flight["speed"]) * float(flight["t"]) / float(flight["distance"]), 0.0, 1.0)
		strip.shown = (statement_index + part) / count
	# The chamber stays empty until the next shot is ready
	bullet_hud.modulate.a = 1.0 - clampf(shot_cooldown / COOLDOWN, 0.0, 1.0)

# The marker is driven by _process above
func _set_progress(_value: float) -> void:
	pass

# ---------- Firing ----------

func _set_capsule_flash(v: float) -> void:
	capsule_flash = v
	deco.queue_redraw()

# Sends the evidence name out of the chamber. Returns once it has been absorbed.
func _shoot(p: Vector2, node: Label) -> void:
	create_tween().tween_method(_set_capsule_flash, 1.0, 0.0, 0.35)
	create_tween().tween_property(revolver, "spin", revolver.spin + TAU, 0.3) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var shot := BulletText.new()
	shot.text = str(bullets[selected_bullet]["title"])
	shot.font = word_font
	shot.z_index = 60
	shot.tilt = BULLET_TILT
	shot.right_edge = arena.size.x
	shot.aim = p
	if node:
		shot.aim_node = node
		shot.aim_local = node.get_global_transform().affine_inverse() * (arena.get_global_transform() * p)
	arena.add_child(shot)
	var t := shot.create_tween()
	t.tween_property(shot, "progress", 1.0, BULLET_SECONDS)
	await t.finished
	shot.queue_free()

# Miss: nothing. White word: it swallows the shot. Wrong weak spot: it glows red,
# then the fail lines. Right weak spot: the break sequence.
func _fire(p: Vector2) -> void:
	if not debating or shot_pending or shot_cooldown > 0.0:
		return
	if not Rect2(Vector2.ZERO, arena.size).has_point(p):
		return
	shot_cooldown = COOLDOWN
	reticle.kick()

	var hit := _chunk_at(p)
	if hit.is_empty():
		_shoot(p, null)
		return
	var node: Label = hit["node"]
	if not hit["weak"]:
		await _shoot(p, node)
		if is_instance_valid(node):
			_puff(node)
		return
	if hit.get("kind", "orange") == "memory":
		_scan_memory(hit)
		return
	if bullets.is_empty():
		return

	var s: Dictionary = stages[stage_index]["statements"][statement_index]
	var bullet: Dictionary = bullets[selected_bullet]
	var correct: bool = _bullet_matches(hit, bullet)
	shot_pending = true          # the text keeps moving, but stays on this statement
	await _shoot(p, node)
	var center: Vector2 = arena.get_global_transform().affine_inverse() \
		* (node.get_global_transform() * (node.size / 2.0))
	if correct:
		shot_pending = false
		_consume_if_memory(bullet)
		debating = false         # the break takes over
		_orb(center)
		_flash(Color.WHITE)
		_shake_camera()
		_break_statement()
		await get_tree().create_timer(0.45).timeout
		await _play_cutin()
		hp = mini(hp + HEAL, MAX_HP)
		_update_hp()
		_play(s.get("reply", []), _on_stage_cleared)
	else:
		_consume_if_memory(bullet)
		_glow_red(node)
		await get_tree().create_timer(0.9).timeout
		shot_pending = false
		_wrong_shot()

# After the last statement Asahi stops to think. The clock only runs while
# debating, so the debate restarts with the time that was left.
func _next_statement() -> void:
	if shot_pending:
		return
	var stage: Dictionary = stages[stage_index]
	if statement_index + 1 < stage["statements"].size():
		super()
		return
	statement_index = 0
	var thoughts: Array = stage.get("hint", FALLBACK_HINT)
	var new_lines: Array = []
	for thought in thoughts:
		new_lines.append({"speaker": "Asahi", "text": thought, "thought": true})
	Music.set_thinking(true)
	_play(new_lines, _resume_debate)

# The click that closes a text box must not also fire a shot
func _input(event: InputEvent) -> void:
	var was_talking := in_lines
	super(event)
	if was_talking and not in_lines:
		get_viewport().set_input_as_handled()

func _glow_red(node: Label) -> void:
	node.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2))
	node.add_theme_color_override("font_outline_color", Color(1.0, 0.0, 0.0, 0.55))
	var t := node.create_tween()
	for i in range(3):
		t.tween_method(func(v: int): node.add_theme_constant_override("outline_size", v), 10, 34, 0.14)
		t.tween_method(func(v: int): node.add_theme_constant_override("outline_size", v), 34, 14, 0.14)

# Blue-white burst at the point of impact
func _orb(at: Vector2) -> void:
	var orb := Node2D.new()
	orb.position = at
	orb.z_index = 55
	orb.draw.connect(func():
		for i in range(10):
			orb.draw_circle(Vector2.ZERO, 110.0 - i * 9.0, Color(0.3, 0.8, 1.0, 0.12))
		orb.draw_circle(Vector2.ZERO, 34.0, Color.WHITE))
	arena.add_child(orb)
	orb.scale = Vector2(0.2, 0.2)
	var t := orb.create_tween()
	t.tween_property(orb, "scale", Vector2(1.4, 1.4), 0.15)
	t.tween_property(orb, "scale", Vector2.ZERO, 0.25)
	t.tween_callback(orb.queue_free)

# The statement bursts into single letters
func _break_statement() -> void:
	var to_arena := arena.get_global_transform().affine_inverse()
	for c in chunks:
		var node: Label = c["node"]
		var font_size := node.get_theme_font_size("font_size")
		var x := 0.0
		for ch in node.text:
			var letter := Label.new()
			letter.text = ch
			letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
			letter.add_theme_font_override("font", word_font)
			letter.add_theme_font_size_override("font_size", font_size)
			letter.add_theme_color_override("font_color", _weak_color(c.get("kind", "orange")) if c["weak"] else Color.WHITE)
			arena.add_child(letter)
			letter.position = to_arena * (node.get_global_transform() * Vector2(x, 0))
			x += word_font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			var t := letter.create_tween().set_parallel(true)
			t.tween_property(letter, "position", letter.position
				+ Vector2(randf_range(-220, 220), randf_range(-160, 200)), 0.6)
			t.tween_property(letter, "rotation", randf_range(-3.0, 3.0), 0.6)
			t.tween_property(letter, "modulate:a", 0.0, 0.6)
			t.chain().tween_callback(letter.queue_free)
		node.visible = false
	# Snap in on the speaker
	create_tween().tween_property(camera, "fov", 30.0, 0.25)

# ---------- COUNTER, glass break, BREAK!!! ----------

func _build_cutin() -> void:
	cutin = Control.new()
	cutin.set_anchors_preset(Control.PRESET_FULL_RECT)
	cutin.mouse_filter = Control.MOUSE_FILTER_STOP
	cutin.z_index = 200
	cutin.visible = false
	add_child(cutin)

func _poly(parent: Node, points: Array, color: Color) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = PackedVector2Array(points)
	p.color = color
	parent.add_child(p)
	return p

func _cut_label(parent: Node, text: String, font: Font, font_size: int,
		color: Color, outline: Color, outline_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", outline)
	l.add_theme_constant_override("outline_size", outline_size)
	parent.add_child(l)
	l.size = l.get_minimum_size()
	return l

func _play_cutin() -> void:
	var w := size.x
	var h := size.y
	cutin.modulate.a = 1.0
	cutin.visible = true

	# 1. Orange slash with a close-up and COUNTER
	var band := Node2D.new()
	cutin.add_child(band)
	_poly(band, [Vector2(0, -h * 0.02), Vector2(w, h * 0.2), Vector2(w, h * 0.98), Vector2(0, h * 0.72)], Color.WHITE)
	_poly(band, [Vector2(0, 0), Vector2(w, h * 0.22), Vector2(w, h * 0.95), Vector2(0, h * 0.7)], Color(0.93, 0.33, 0.02))
	for i in range(45):
		var f := randf()
		var x := randf_range(0.0, w * 0.8)
		var y := lerpf(0.02, 0.66, f) * h + x / w * h * 0.22
		var length := randf_range(w * 0.1, w * 0.4)
		var streak := Line2D.new()
		streak.points = PackedVector2Array([Vector2(x, y), Vector2(x + length, y + length / w * h * 0.23)])
		streak.width = randf_range(2.0, 9.0)
		streak.default_color = Color(0.65, 0.05, 0.0) if i % 3 else Color(1.0, 0.75, 0.1)
		band.add_child(streak)
	var face := Sprite2D.new()
	face.texture = _face("Asahi")
	face.scale = Vector2.ONE * (h * 0.7 / face.texture.get_height())
	face.position = Vector2(w * 0.7, h * 0.6)
	face.rotation = 0.1
	band.add_child(face)
	var word := str(case_data.get("counter_text", "COUNTER"))
	var black := Color(0.07, 0.0, 0.0)
	var big := _cut_label(band, word.left(1), word_font, int(h * 0.48), black, black, 6)
	big.position = Vector2(w * 0.01, h * 0.02)
	big.rotation = 0.2
	var rest := _cut_label(band, word.substr(1), word_font, int(h * 0.23), black, black, 4)
	rest.position = Vector2(w * 0.01 + big.size.x * 0.8, h * 0.26)
	rest.rotation = 0.2

	band.position = Vector2(w, h * 0.2)
	var slide := create_tween()
	slide.tween_property(band, "position", Vector2.ZERO, 0.16) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	slide.tween_property(band, "position", Vector2(-25, -6), 0.55)
	slide.tween_property(band, "position", Vector2(-w * 1.3, -h * 0.3), 0.12)
	await slide.finished
	band.queue_free()
	await get_tree().create_timer(0.1).timeout

	# 2. The screen breaks into white shards, sweeping from the right
	var shards := Node2D.new()
	cutin.add_child(shards)
	for i in range(240):
		var fx := sqrt(randf())                  # more shards on the right
		var r := lerpf(15.0, 130.0, fx * fx)
		var pts: Array = []
		for k in range(3):
			pts.append(Vector2.from_angle(TAU * k / 3.0 + randf_range(-0.8, 0.8)) * r * randf_range(0.5, 1.5))
		var shard := _poly(shards, pts, Color.WHITE)
		shard.position = Vector2(fx * w, randf() * h)
		shard.scale = Vector2.ZERO
		var t := shard.create_tween()
		t.tween_interval((1.0 - fx) * 0.25)
		t.tween_property(shard, "scale", Vector2.ONE * 1.3, 0.12)
		t.tween_property(shard, "position", shard.position + Vector2(-randf_range(100, 400), randf_range(-80, 80)), 0.3)
		t.parallel().tween_property(shard, "rotation", randf_range(-2.0, 2.0), 0.3)
	await get_tree().create_timer(0.4).timeout

	# 3. Black screen, glowing BREAK!!!
	var black_bg := ColorRect.new()
	black_bg.color = Color.BLACK
	black_bg.size = size
	black_bg.modulate.a = 0.0
	cutin.add_child(black_bg)
	var fade_in := create_tween()
	fade_in.tween_property(black_bg, "modulate:a", 1.0, 0.12)
	await fade_in.finished
	shards.queue_free()

	var pixel := SystemFont.new()
	pixel.font_names = PackedStringArray(["Fixedsys", "Consolas", "Courier New", "monospace"])
	pixel.font_weight = 900
	pixel.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	var title := str(case_data.get("break_screen", "BREAK!!!"))
	var cyan := Color(0.45, 0.95, 1.0)
	var copies: Array = []
	for offset in [-24.0, 24.0, 0.0]:            # two ghost copies, then the solid one
		var l := _cut_label(black_bg, title, pixel, int(h * 0.19), cyan, Color(0.0, 0.45, 1.0, 0.5), 24)
		var home := (size - l.size) / 2.0
		l.position = home + Vector2(offset, 0)
		if offset != 0.0:
			l.modulate.a = 0.4
			l.create_tween().tween_property(l, "position", home, 0.25)
		copies.append(l)
	await get_tree().create_timer(0.55).timeout

	var out := create_tween()
	out.tween_property(cutin, "modulate:a", 0.0, 0.15)
	await out.finished
	black_bg.queue_free()
	cutin.visible = false


func _focus_speaker(who: String, close: bool) -> void:
	super(who, close)
	if not members.has(who) or members[who]["dead"]:
		return
	var spr: Sprite3D = members[who]["sprite"]
	var used := TextBox.used_rect(spr.texture)
	var tall := used.size.y * spr.pixel_size
	var top := spr.position.y + (spr.texture.get_height() / 2.0 - used.position.y) * spr.pixel_size
	var seen := tall * (1.0 if debating else 0.85)   # smaller number = closer
	var away := Vector2(spr.position.x, spr.position.z).length()
	var middle := top + tall * 0.06 - seen / 2.0
	cam_tween.tween_property(camera, "fov", rad_to_deg(2.0 * atan(seen / 2.0 / away)), 0.4) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	cam_tween.tween_property(camera, "rotation:x", atan2(middle - 1.6, away), 0.4) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
