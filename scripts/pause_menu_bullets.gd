extends "res://scripts/pause_menu_upd.gd"

# Truth Bullets screen: a list with a preview, plus a details view.
# pause_menu.gd and pause_menu_upd.gd must stay in the project.
# Optional picture per bullet: res://evidence/<id>.png (same files as the popup)

const PAGE := 1    # position of "Evidence" in PAGES
const YELLOW := Color(1.0, 0.86, 0.15)
const INK := Color(0.12, 0.09, 0.02)
const ROW := Color(0.45, 0.47, 0.5, 0.55)
const BOX := Color(0.3, 0.32, 0.36, 0.85)

var bullet_index := 0
var detail_open := false
var bullet_rows: Array = []
var bullet_picture: TextureRect
var bullet_missing: Label
var bullet_text: Label
var bullet_scroll: ScrollContainer


# Diagonal yellow stripes behind the picture
class Stripes extends Control:
	func _draw() -> void:
		var o := -size.y
		while o < size.x:
			var from := maxf(0.0, -o)
			var to := minf(size.y, size.x - o)
			if to > from:
				draw_line(Vector2(o + from, size.y - from), Vector2(o + to, size.y - to),
					Color(1.0, 0.86, 0.15, 0.3), 3.0)
			o += 11.0
		draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(44, 0), Vector2(0, 44)]),
			Color(1.0, 0.86, 0.15))


# ---------- Top menu ----------

func _build() -> void:
	super()
	buttons[PAGE].color = YELLOW

func _select(i: int) -> void:
	super(i)
	if i == PAGE:
		buttons[i].text = "Truth Bullets"
		mark.color = Color(YELLOW, 0.18)

func _open(i: int) -> void:
	detail_open = false
	super(i)

func _show_top() -> void:
	detail_open = false
	super()

func _back() -> void:
	if detail_open and not at_top and current == PAGE:
		detail_open = false
		_show_page(PAGE)
	else:
		super()

# ---------- Page ----------

func _show_page(index: int) -> void:
	if at_top or index != PAGE:
		super(index)
		return
	current = index
	profile_open = false
	top.visible = false
	preview.visible = true
	preview.add_theme_stylebox_override("panel", _style(Color(0.03, 0.04, 0.06), YELLOW))
	heading.text = "Truth Bullets"
	heading.add_theme_color_override("font_color", YELLOW)
	_clear_preview()
	bullet_rows.clear()

	if GameState.evidence.is_empty():
		detail_open = false
		description.text = "Review evidence and witness accounts you've recorded."
		_text(preview, "No Truth Bullets yet.", 28)
		return

	bullet_index = clampi(bullet_index, 0, GameState.evidence.size() - 1)
	if detail_open:
		_build_detail()
	else:
		_build_list()

func _flat(color: Color, margin := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_content_margin_all(margin)
	return s

func _scroller(parent: Node) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var bar := scroll.get_v_scroll_bar()
	bar.custom_minimum_size.x = 18
	bar.add_theme_stylebox_override("scroll", _flat(ROW, 0))
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		bar.add_theme_stylebox_override(state, _flat(YELLOW, 0))
	parent.add_child(scroll)
	return scroll

func _description_box(parent: Node, font_size: int) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _flat(BOX, 16))
	parent.add_child(box)
	bullet_scroll = _scroller(box)
	bullet_text = _text(bullet_scroll, "", font_size, Color.WHITE)
	return box

func _picture_box(parent: Node) -> Control:
	var frame := Stripes.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(frame)

	var back := PanelContainer.new()
	var style := _flat(Color(0.1, 0.11, 0.14), 6)
	style.border_color = YELLOW
	style.set_border_width_all(4)
	back.add_theme_stylebox_override("panel", style)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 28)
	frame.add_child(back)

	bullet_picture = TextureRect.new()
	bullet_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bullet_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	back.add_child(bullet_picture)

	bullet_missing = _text(back, "NO IMAGE", 24, Color(1, 1, 1, 0.4))
	bullet_missing.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bullet_missing.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return frame

func _fill_preview() -> void:
	var item: Dictionary = GameState.evidence[bullet_index]
	var path := "res://evidence/%s.png" % item["id"]
	bullet_picture.texture = load(path) if ResourceLoader.exists(path) else null
	bullet_missing.visible = bullet_picture.texture == null
	bullet_text.text = item["description"]
	bullet_scroll.scroll_vertical = 0

# ---------- List view ----------

func _build_list() -> void:
	description.text = "W / S: choose    E or click: details"
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 12)
	preview.add_child(split)

	var scroll := _scroller(split)
	scroll.follow_focus = true
	scroll.layout_direction = Control.LAYOUT_DIRECTION_RTL    # scrollbar on the left
	var list := VBoxContainer.new()
	list.layout_direction = Control.LAYOUT_DIRECTION_LTR
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	for i in range(GameState.evidence.size()):
		var b := _button(list, GameState.evidence[i]["title"], _show_details.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.custom_minimum_size.y = 58
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.focus_entered.connect(_pick.bind(i))
		b.mouse_entered.connect(b.grab_focus)
		bullet_rows.append(b)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 8)
	split.add_child(right)
	_text(right, "IMAGE", 16, YELLOW)
	_picture_box(right)
	_button(right, "Details (E)", func(): _show_details(bullet_index)).focus_mode = Control.FOCUS_NONE
	_text(right, "DESCRIPTION", 16, YELLOW)
	_description_box(right, 22).custom_minimum_size.y = 140

	_pick(bullet_index)
	bullet_rows[bullet_index].grab_focus.call_deferred()

func _pick(i: int) -> void:
	bullet_index = i
	for j in range(bullet_rows.size()):
		var b: Button = bullet_rows[j]
		var chosen := j == i
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, _flat(YELLOW if chosen else ROW))
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(key, INK if chosen else Color.WHITE)
	_fill_preview()

# ---------- Details view ----------

func _show_details(i: int) -> void:
	bullet_index = posmod(i, GameState.evidence.size())
	detail_open = true
	_show_page(PAGE)

func _build_detail() -> void:
	description.text = "Q / E: previous or next    W / S: scroll    Esc: go back"
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	preview.add_child(column)

	var bar := HBoxContainer.new()
	column.add_child(bar)
	_button(bar, "Q", func(): _show_details(bullet_index - 1)).focus_mode = Control.FOCUS_NONE
	var plate := PanelContainer.new()
	plate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	plate.add_theme_stylebox_override("panel", _flat(YELLOW))
	bar.add_child(plate)
	_text(plate, GameState.evidence[bullet_index]["title"], 30, INK)
	_button(bar, "E", func(): _show_details(bullet_index + 1)).focus_mode = Control.FOCUS_NONE

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	column.add_child(split)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(left)
	_text(left, "DESCRIPTION", 16, YELLOW)
	_description_box(left, 28).size_flags_vertical = Control.SIZE_EXPAND_FILL

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	_text(right, "IMAGE", 16, YELLOW)
	_picture_box(right)
	_fill_preview()

# ---------- Keys ----------

func _input(event: InputEvent) -> void:
	var on_page: bool = panel.visible and not at_top and current == PAGE \
		and not GameState.evidence.is_empty()
	if not on_page or not (event is InputEventKey and event.pressed):
		super(event)
		return

	var key: int = event.physical_keycode
	var up := key in [KEY_W, KEY_UP]
	var down := key in [KEY_S, KEY_DOWN]
	if detail_open and (up or down):
		bullet_scroll.scroll_vertical += 40 if down else -40
	elif up or down:
		var next := posmod(bullet_index + (1 if down else -1), bullet_rows.size())
		bullet_rows[next].grab_focus()
	elif detail_open and key in [KEY_Q, KEY_E] and not event.echo:
		_show_details.call_deferred(bullet_index + (1 if key == KEY_E else -1))
	elif not detail_open and key in [KEY_E, KEY_ENTER] and not event.echo:
		_show_details.call_deferred(bullet_index)
	else:
		super(event)
		return
	get_viewport().set_input_as_handled()
