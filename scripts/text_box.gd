class_name TextBox
extends Control

# The dialogue box. Two layouts:
#   normal: chapter tag top left, BGM meter top right, white nameplate and
#           orange strip above a dark text box
#   trial:  red. Case tag, tall portrait, name bar, full-width text box
# The nameplate hides itself when there is no speaker.
#
# In story text:  **words** = orange (important)   [[words]] = green (out of character)
# In JSON:        "thought": true = blue (Asahi's thoughts)

const THOUGHT := Color(0.45, 0.7, 1.0)
const ORANGE := "#f0a020"
const GREEN := "#6dff5a"
const RED := Color(0.86, 0.12, 0.18)
const CORAL := Color(0.93, 0.3, 0.24)
const CREAM := Color(0.93, 0.9, 0.76)
const DARK := Color(0.04, 0.04, 0.05, 0.85)
const INK := Color(0.08, 0.06, 0.04)
const BOX_H := 150.0          # trial box
const FACE_W := 230.0

# ---------- Normal layout (change these to adjust it) ----------
const NORMAL_H := 190.0       # height of the dark box
const BOTTOM_GAP := 20.0
const RIGHT_GAP := 70.0
const NAME_W := 370.0
const ACCENT := Color(0.94, 0.53, 0.14)
const BOX_COLOR := Color(0.02, 0.02, 0.03, 0.78)
const METER_ON := Color(0.35, 0.85, 0.75)
const METER_OFF := Color(0.12, 0.2, 0.2)
const METER_BANDS := [40.0, 150.0, 400.0, 1200.0, 4000.0, 11000.0]   # Hz edges, 5 columns

var trial := false
var name_label: Label
var body: RichTextLabel
var face: TextureRect
var _shown_name := "-"
var _pixel: SystemFont
var _spectrum: AudioEffectSpectrumAnalyzerInstance
var _levels := [0.0, 0.0, 0.0, 0.0, 0.0]

static func markup(text: String, speaker: String, thought := false) -> String:
	var out := text
	for rule in [["\\*\\*(.+?)\\*\\*", ORANGE], ["\\[\\[(.+?)\\]\\]", GREEN]]:
		var regex := RegEx.new()
		regex.compile(rule[0])
		out = regex.sub(out, "[color=%s]$1[/color]" % rule[1], true)
	if speaker == "":          # system messages are out of character
		out = "[color=%s]%s[/color]" % [GREEN, out]
	elif thought:
		out = "[color=#73b3ff]%s[/color]" % out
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
	add_child(body)

	name_label = Label.new()
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(name_label)

	if trial:
		body.add_theme_font_size_override("normal_font_size", 26)
		_place(body, 0, 1, 1, 1, 40, -BOX_H + 22, -30, -10)
		name_label.add_theme_font_size_override("font_size", 26)
		name_label.add_theme_color_override("font_color", Color.WHITE)
		_place(name_label, 0, 1, 1, 1, 30, -BOX_H - 40, 0, -BOX_H - 6)
		face = TextureRect.new()
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(face)
		_place(face, 0, 0, 0, 1, 0, 44, FACE_W, -BOX_H - 40)
	else:
		var box_top := -NORMAL_H - BOTTOM_GAP
		body.add_theme_font_size_override("normal_font_size", 30)
		body.add_theme_constant_override("line_separation", 10)
		_place(body, 0, 1, 1, 1, 70, box_top + 34, -RIGHT_GAP - 30, -BOTTOM_GAP - 8)
		name_label.add_theme_font_size_override("font_size", 28)
		name_label.add_theme_color_override("font_color", INK)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.clip_text = true
		_place(name_label, 0, 1, 0, 1, 20, box_top - 36, NAME_W - 40, box_top + 4)
		_pixel = SystemFont.new()
		_pixel.font_names = PackedStringArray(["Fixedsys", "Consolas", "Courier New", "monospace"])
		_pixel.font_weight = 900
		_pixel.antialiasing = TextServer.FONT_ANTIALIASING_NONE

func _ready() -> void:
	if trial:
		return
	# Listens to the Master bus so the BGM meter moves with the sound
	var bus := AudioServer.get_bus_index("Master")
	var slot := -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectSpectrumAnalyzer:
			slot = i
	if slot == -1:
		AudioServer.add_bus_effect(bus, AudioEffectSpectrumAnalyzer.new())
		slot = AudioServer.get_bus_effect_count(bus) - 1
	_spectrum = AudioServer.get_bus_effect_instance(bus, slot) as AudioEffectSpectrumAnalyzerInstance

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

func _process(delta: float) -> void:
	var who := name_label.text
	var changed := who != _shown_name
	_shown_name = who
	if not trial:
		if is_visible_in_tree():
			_update_meter(delta)
			queue_redraw()
		return
	if not changed:
		return
	queue_redraw()
	face.visible = who != ""
	var art: Texture2D = Assets.sprite(who) if who != "" else null
	face.texture = crop(art, 0.56, 0.25) if art else null

func _update_meter(delta: float) -> void:
	if _spectrum == null:
		return
	for i in range(_levels.size()):
		var mag := _spectrum.get_magnitude_for_frequency_range(METER_BANDS[i], METER_BANDS[i + 1]).length()
		var level := clampf((linear_to_db(mag) + 60.0) / 50.0, 0.0, 1.0)
		_levels[i] = maxf(level, _levels[i] - delta * 2.0)   # rises fast, falls slowly

# ---------- Drawing ----------

func _string(pos: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

func _pixel_string(pos: Vector2, text: String, font_size: int) -> void:
	draw_string_outline(_pixel, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, INK)
	draw_string(_pixel, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)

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
	var right := size.x - RIGHT_GAP
	var top := size.y - BOTTOM_GAP - NORMAL_H
	draw_rect(Rect2(0, top, right, NORMAL_H), BOX_COLOR)
	var talking := name_label.text != ""
	# Orange strip along the top edge
	var from := NAME_W - 30.0 if talking else 0.0
	draw_rect(Rect2(from, top - 4, right - from, 14), ACCENT)
	# White nameplate with a pointed end
	if talking:
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, top - 34), Vector2(NAME_W - 30, top - 34),
			Vector2(NAME_W, top + 4), Vector2(0, top + 4)]), Color.WHITE)
	_draw_chapter()
	_draw_bgm(size.x)

# Chapter and phase, top left
func _draw_chapter() -> void:
	var chapter := Story.chapter_label()
	if Story.chapter > 0:
		chapter = "CHAPTER %02d" % Story.chapter
	var part := "INVESTIGATION" if GameState.body_found else Story.phase_label()
	_pixel_string(Vector2(24, 54), chapter, 48)
	_pixel_string(Vector2(26, 92), part, 30)
	if GameState.body_found:
		return
	# Little sun after the phase name
	var sun := Vector2(48.0 + _pixel.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x, 82)
	draw_circle(sun, 9.0, ACCENT)
	for i in range(8):
		var d := Vector2.from_angle(TAU * i / 8.0)
		draw_line(sun + d * 13.0, sun + d * 19.0, ACCENT, 4.0)

# BGM meter, top right
func _draw_bgm(w: float) -> void:
	var panel := Rect2(w - 160, 44, 136, 84)
	_pixel_string(Vector2(panel.position.x + 40, 38), "BGM", 32)
	draw_rect(panel, ACCENT)
	draw_rect(panel, INK, false, 4.0)
	for x in range(_levels.size()):
		var lit := int(round(float(_levels[x]) * 8.0))
		for y in range(8):
			var cell := Rect2(panel.position.x + 14 + x * 23, panel.end.y - 15 - y * 9, 18, 7)
			draw_rect(cell, METER_ON if y < lit else METER_OFF)
