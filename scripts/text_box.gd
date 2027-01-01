class_name TextBox
extends Control

# The dialogue box. Two layouts:
#   normal: name written up a bar on the left, text along the bottom
#   trial:  face picture and name bar above a full-width text box
# The name parts hide themselves when there is no speaker.
#
# In story text:  **words** = orange (important)   [[words]] = green (out of character)
# In JSON:        "thought": true = blue (Asahi's thoughts)

const THOUGHT := Color(0.45, 0.7, 1.0)
const ORANGE := "#f0a020"
const GREEN := "#6dff5a"
const ACCENT := Color(0.15, 0.85, 0.75)
const DARK := Color(0.04, 0.05, 0.07, 0.86)
const INK := Color(0.03, 0.08, 0.1)
const BOX_H := 150.0
const SIDE_W := 56.0

var trial := false
var name_label: Label
var body: RichTextLabel
var plate: ColorRect       # the bar behind the name
var face: TextureRect
var face_frame: ColorRect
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

func _init(is_trial := false) -> void:
	trial = is_trial
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var back := _rect(self, DARK)
	_place(back, 0, 1, 1, 1, 0.0 if trial else SIDE_W, -BOX_H, 0, 0)
	var edge := _rect(back, ACCENT)
	_place(edge, 0, 0, 1, 0, 0, 0, 0, 3)

	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.scroll_active = false
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_theme_font_size_override("normal_font_size", 26)
	back.add_child(body)
	_place(body, 0, 0, 1, 1, 30, 20, -30, -12)

	plate = _rect(self, ACCENT)
	name_label = Label.new()
	name_label.add_theme_font_size_override("font_size", 26)
	name_label.add_theme_color_override("font_color", INK)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	plate.add_child(name_label)

	if trial:
		_place(plate, 0, 1, 1, 1, 0, -BOX_H - 40, 0, -BOX_H)
		_place(name_label, 0, 0, 1, 1, 30, 0, 0, 0)
		face_frame = _rect(self, Color.WHITE)
		_place(face_frame, 0, 1, 0, 1, 0, -BOX_H - 250, 210, -BOX_H - 40)
		var inner := _rect(face_frame, Color(0.12, 0.2, 0.24))
		_place(inner, 0, 0, 1, 1, 4, 4, -4, -4)
		face = TextureRect.new()
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(face)
		_place(face, 0, 0, 1, 1, 0, 0, 0, 0)
	else:
		_place(plate, 0, 0, 0, 1, 0, 90, SIDE_W, 0)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_label.rotation = -PI / 2.0

func _rect(parent: Node, color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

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
		name_label.size = Vector2(plate.size.y, SIDE_W)
		name_label.position = Vector2(0, plate.size.y)
	var who := name_label.text
	if who == _shown_name:
		return
	_shown_name = who
	plate.visible = who != ""
	if trial:
		face_frame.visible = who != ""
		face.texture = null
		var art: Texture2D = Assets.sprite(who) if who != "" else null
		if art:
			var head := AtlasTexture.new()
			head.atlas = art
			head.region = Rect2(0, 0, art.get_width(), art.get_height() * 0.28)
			face.texture = head
