class_name TextBox
extends Control

# The dialogue box. Two layouts:
#   normal: yellow bar up the whole left side, text box, chapter tag top right
#   trial:  red. Case tag, tall portrait, name bar, full-width text box
# The name parts hide themselves when there is no speaker.
#
# In story text:  **words** = orange (important)   [[words]] = green (out of character)
# In JSON:        "thought": true = blue (Asahi's thoughts)

const THOUGHT := Color(0.45, 0.7, 1.0)
const ORANGE := "#f0a020"
const GREEN := "#6dff5a"
const YELLOW := Color(1.0, 0.84, 0.04)
const AMBER := Color(0.96, 0.55, 0.05)
const RED := Color(0.86, 0.12, 0.18)
const CORAL := Color(0.93, 0.3, 0.24)
const CREAM := Color(0.93, 0.9, 0.76)
const DARK := Color(0.04, 0.04, 0.05, 0.85)
const INK := Color(0.08, 0.06, 0.04)
const BOX_H := 150.0
const SIDE_W := 56.0
const FACE_W := 230.0

var trial := false
var name_label: Label
var body: RichTextLabel
var face: TextureRect
var _shown_name := "-"

static func markup(text: String, speaker: String) -> String:
	var out := text
	for rule in [["\\*\\*(.+?)\\*\\*", ORANGE], ["\\[\\[(.+?)\\]\\]", GREEN]]:
		var regex := RegEx.new()
		regex.compile(rule[0])
		out = regex.sub(out, "[color=%s]$1[/color]" % rule[1], true)
	if speaker == "":          # system messages are out of character
		out = "[color=%s]%s[/color]" % [GREEN, out]
	return out

static func color_for(line: Dictionary) -> Color:
	return THOUGHT if line.get("thought", false) else Color.WHITE

# The part of a picture that is not empty
static func used_rect(art: Texture2D) -> Rect2i:
	var img := art.get_image()
	if img.is_compressed():
		img.decompress()
	return img.get_used_rect()

# The whole character without the empty space around them
static func trimmed(art: Texture2D) -> Texture2D:
	var cut := AtlasTexture.new()
	cut.atlas = art
	cut.region = used_rect(art)
	return cut

# Close-up of the face. aspect = width / height, part = how much of the body's height
static func crop(art: Texture2D, aspect: float, part: float) -> Texture2D:
	var img := art.get_image()
	if img.is_compressed():
		img.decompress()
	var used := img.get_used_rect()
	# Centre on the head, not on the arms
	var top := img.get_region(Rect2i(used.position, Vector2i(used.size.x, maxi(1, int(used.size.y * 0.12))))).get_used_rect()
	var middle := used.position.x + top.position.x + top.size.x / 2.0
	var tall := used.size.y * part
	var cut := AtlasTexture.new()
	cut.atlas = art
	cut.region = Rect2(middle - tall * aspect / 2.0, used.position.y - tall * 0.03, tall * aspect, tall)
	return cut

func _init(is_trial := false) -> void:
	trial = is_trial
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.scroll_active = false
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_font_size_override("normal_font_size", 26)
	add_child(body)
	_place(body, 0, 1, 1, 1, 40, -BOX_H + 22, -30, -10)

	name_label = Label.new()
	name_label.add_theme_font_size_override("font_size", 26)
	name_label.add_theme_color_override("font_color", Color.WHITE if trial else INK)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(name_label)

	if trial:
		_place(name_label, 0, 1, 1, 1, 30, -BOX_H - 40, 0, -BOX_H - 6)
		face = TextureRect.new()
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(face)
		_place(face, 0, 0, 0, 1, 0, 44, FACE_W, -BOX_H - 40)
	else:
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.rotation = -PI / 2.0

func _place(node: Control, al: float, at: float, ar: float, ab: float,
		left: float, top: float, right: float, bottom: float) -> void:
	node.anchor_left = al
	node.anchor_top = at
	node.anchor_right = ar
	node.anchor_bottom = ab
	node.offset_left = left
	node.offset_top = top
	node.offset_right = right
	node.offset_bottom = bottom

func _process(_delta: float) -> void:
	if not trial:    # keep the sideways name fitted to the bar
		name_label.size = Vector2(maxf(0.0, size.y - 260.0), SIDE_W)
		name_label.position = Vector2(0, size.y - 110.0)
	var who := name_label.text
	if who == _shown_name:
		return
	_shown_name = who
	queue_redraw()
	if trial:
		face.visible = who != ""
		var art: Texture2D = Assets.sprite(who) if who != "" else null
		face.texture = crop(art, 0.56, 0.25) if art else null
	else:
		body.offset_left = 100.0 if who != "" else 40.0

# ---------- Drawing ----------

func _string(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _checker(from: Vector2) -> void:
	for x in range(8):
		for y in range(3):
			if (x + y) % 2 == 0:
				draw_rect(Rect2(from + Vector2(x, y) * 46.0, Vector2(46, 46)), Color(1, 1, 1, 0.07 * (1.0 - x / 8.0)))

func _draw() -> void:
	if trial:
		_draw_trial()
	else:
		_draw_normal()

func _draw_trial() -> void:
	var w := size.x
	var top := size.y - BOX_H
	draw_rect(Rect2(0, top, w, BOX_H), DARK)
	_checker(Vector2(0, top + 10))
	# Name bar, fading out to the right, then a cream strip and a red line
	draw_polygon(PackedVector2Array([Vector2(0, top - 40), Vector2(w, top - 40), Vector2(w, top - 6), Vector2(0, top - 6)]),
		PackedColorArray([CORAL, Color(RED, 0.15), Color(RED, 0.15), CORAL]))
	draw_rect(Rect2(0, top - 6, w, 6), CREAM)
	draw_rect(Rect2(0, top, w, 5), RED)
	# Case tag
	draw_rect(Rect2(0, 0, FACE_W, 44), Color(0.22, 0.22, 0.23))
	draw_colored_polygon(PackedVector2Array([Vector2(122, 0), Vector2(FACE_W, 0), Vector2(FACE_W, 44), Vector2(166, 44)]), Color(0.08, 0.08, 0.09))
	_string(Vector2(16, 32), "CASE", 30, Color.WHITE)
	_string(Vector2(174, 32), "%02d" % int(GameState.world.get("case_number", 1)), 30, CORAL)
	# Striped red background behind the portrait
	if name_label.text == "":
		return
	var frame := Rect2(0, 44, FACE_W, top - 84)
	draw_rect(frame, RED)
	var o := 0.0
	while o < frame.size.x + frame.size.y:
		var a := Vector2(minf(o, frame.size.x), frame.position.y + maxf(0.0, o - frame.size.x))
		var b := Vector2(maxf(0.0, o - frame.size.y), frame.position.y + minf(o, frame.size.y))
		draw_line(a, b, Color(0.55, 0.03, 0.08), 6.0)
		o += 20.0
	draw_rect(frame, CREAM, false, 4.0)

func _draw_normal() -> void:
	var w := size.x
	var h := size.y
	var talking := name_label.text != ""
	var left := 70.0 if talking else 0.0
	draw_rect(Rect2(left, h - BOX_H, w - left, BOX_H), DARK)
	_checker(Vector2(left, h - BOX_H + 6))
	draw_rect(Rect2(left, h - BOX_H, w - left, 3), CREAM)
	_draw_chapter(w)
	if not talking:
		return
	# Bar from the very top to the very bottom
	draw_rect(Rect2(0, 0, SIDE_W, h), YELLOW)
	draw_rect(Rect2(SIDE_W, 0, 9, h), CREAM)
	draw_rect(Rect2(SIDE_W + 9, 0, 5, h), AMBER)
	# Corner with a little terminal icon
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(150, 0), Vector2(0, 150)]), YELLOW)
	draw_line(Vector2(150, 0), Vector2(0, 150), CREAM, 6.0)
	draw_rect(Rect2(16, 18, 52, 36), INK, false, 5.0)
	draw_line(Vector2(28, 66), Vector2(56, 66), INK, 5.0)
	# Speech badge
	var c := Vector2(36, h - 60)
	draw_circle(c, 32.0, INK)
	draw_arc(c, 32.0, 0.0, TAU, 32, YELLOW, 4.0)
	for i in range(3):
		draw_circle(c + Vector2((i - 1) * 13.0, 0), 4.5, Color.WHITE)

# Chapter and time of day, top right
func _draw_chapter(w: float) -> void:
	var scene := get_tree().current_scene
	var intro := scene != null and scene.scene_file_path.ends_with("main.tscn")
	var chapter := "PROLOGUE" if intro else "CASE %02d" % int(GameState.world.get("case_number", 1))
	var part := "INVESTIGATION" if GameState.body_found else "DAILY LIFE"
	draw_colored_polygon(PackedVector2Array([Vector2(w - 290, 14), Vector2(w, 14), Vector2(w, 44), Vector2(w - 270, 44)]), CREAM)
	draw_colored_polygon(PackedVector2Array([Vector2(w - 260, 44), Vector2(w, 44), Vector2(w, 74), Vector2(w - 240, 74)]), YELLOW)
	_string(Vector2(w - 210, 37), chapter, 22, INK)
	_string(Vector2(w - 210, 67), part, 22, INK)
