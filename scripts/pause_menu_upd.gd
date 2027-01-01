extends "res://scripts/pause_menu.gd"

# Restyled pause menu. pause_menu.gd must stay in the project.

const COLORS := [Color("#35e0a1"), Color("#43cdf5"), Color("#b98cff"), Color("#f0a020"), Color("#e8eef0")]
const KINDS := ["map", "evidence", "people", "rules", "system"]
# Words shown in orange on the rule cards
const KEY_PHRASES := ["inside the facility", "Murder", "Do not damage", "Do not contact",
	"overseer's instructions", "not restricted", "three or more", "mandatory trial",
	"majority vote", "everyone else is executed", "may leave", "at most two", "add or change rules"]

var at_top := true
var top: Control
var mark: Glyph
var rule_index := 0


# Simple original icons, drawn in a -1..1 square
class Glyph extends Control:
	var kind := "map"
	var color := Color.WHITE

	static func paint(ci: CanvasItem, what: String, c: Vector2, s: float, col: Color) -> void:
		var w := maxf(2.0, s * 0.14)
		var line := func(pts: Array):
			var out := PackedVector2Array()
			for p in pts:
				out.append(c + p * s)
			ci.draw_polyline(out, col, w)
		match what:
			"map":
				line.call([Vector2(-1, -0.6), Vector2(-0.33, -0.9), Vector2(0.33, -0.6), Vector2(1, -0.9),
					Vector2(1, 0.6), Vector2(0.33, 0.9), Vector2(-0.33, 0.6), Vector2(-1, 0.9), Vector2(-1, -0.6)])
				line.call([Vector2(-0.33, -0.9), Vector2(-0.33, 0.6)])
				line.call([Vector2(0.33, -0.6), Vector2(0.33, 0.9)])
			"evidence":
				ci.draw_arc(c + Vector2(-0.2, -0.2) * s, s * 0.65, 0.0, TAU, 32, col, w)
				line.call([Vector2(0.28, 0.28), Vector2(0.95, 0.95)])
			"people":
				for x in [-0.45, 0.45]:
					ci.draw_circle(c + Vector2(x, -0.45) * s, s * 0.3, col)
					line.call([Vector2(x - 0.35, 0.85), Vector2(x - 0.25, 0.1),
						Vector2(x + 0.25, 0.1), Vector2(x + 0.35, 0.85)])
			"rules":
				line.call([Vector2(-0.75, -1), Vector2(0.75, -1), Vector2(0.75, 1), Vector2(-0.75, 1), Vector2(-0.75, -1)])
				for y in [-0.5, 0.0, 0.5]:
					line.call([Vector2(-0.4, y), Vector2(0.4, y)])
			"system":
				ci.draw_arc(c, s * 0.8, -PI / 2 + 0.6, PI * 1.5 - 0.6, 32, col, w)
				line.call([Vector2(0, -1), Vector2(0, -0.1)])

	func _draw() -> void:
		Glyph.paint(self, kind, size / 2.0, minf(size.x, size.y) * 0.42, color)


class Entry extends Button:
	var kind := ""
	var color := Color.WHITE

	func _draw() -> void:
		var big := text != ""
		Glyph.paint(self, kind, Vector2(40, size.y / 2.0), 26.0 if big else 17.0, color)


func _build() -> void:
	panel = Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(panel)

	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(bg)
	bg.draw.connect(func():
		for x in range(0, int(bg.size.x), 16):
			bg.draw_line(Vector2(x, 0), Vector2(x, bg.size.y), Color(1, 1, 1, 0.025))
		for y in range(0, int(bg.size.y), 16):
			bg.draw_line(Vector2(0, y), Vector2(bg.size.x, y), Color(1, 1, 1, 0.025)))

	var column := VBoxContainer.new()
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var header := HBoxContainer.new()
	column.add_child(header)
	heading = _text(header, "", 46)
	var brand := _text(header, "PROJECT ASCENSION\nParticipant Terminal", 22, ACCENT)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(HSeparator.new())

	var middle := Control.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)

	# Top screen: icon list on the left, large faint icon on the right
	top = Control.new()
	top.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.add_child(top)
	mark = Glyph.new()
	mark.anchor_left = 0.5
	mark.anchor_right = 1.0
	mark.anchor_bottom = 1.0
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(mark)
	var menu := VBoxContainer.new()
	menu.custom_minimum_size.x = 340
	top.add_child(menu)
	for i in range(PAGES.size()):
		var b := Entry.new()
		b.kind = KINDS[i]
		b.color = COLORS[i]
		b.custom_minimum_size.y = 62
		b.disabled = _page_unavailable(i)
		if b.disabled:
			b.modulate = Color(1.0, 1.0, 1.0, 0.32)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 38)
		var box := _style(Color.TRANSPARENT)
		box.content_margin_left = 90
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, box)
		b.focus_entered.connect(_select.bind(i))
		b.mouse_entered.connect(b.grab_focus)
		b.pressed.connect(_open.bind(i))
		menu.add_child(b)
		buttons.append(b)

	preview = PanelContainer.new()
	preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	middle.add_child(preview)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	column.add_child(footer)
	var bar := PanelContainer.new()
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_theme_stylebox_override("panel", _style(PAPER))
	footer.add_child(bar)
	description = _text(bar, "", 22, Color(0.05, 0.1, 0.12))
	_button(footer, "Back (Esc)", _back).focus_mode = Control.FOCUS_NONE

# ---------- Navigation ----------

func _page_unavailable(index: int) -> bool:
	return Story.chapter == 0 and index in [0, 1, 2]

func _select(i: int) -> void:
	if _page_unavailable(i):
		return
	current = i
	for j in range(buttons.size()):
		buttons[j].text = PAGES[j][0] if j == i else ""
		buttons[j].queue_redraw()
	heading.add_theme_color_override("font_color", PAPER)
	description.text = PAGES[i][1]
	mark.kind = KINDS[i]
	mark.color = Color(COLORS[i], 0.18)
	mark.queue_redraw()

func _open(i: int) -> void:
	if _page_unavailable(i):
		return
	at_top = false
	rule_index = 0
	_show_page(i)

func _show_top() -> void:
	if _page_unavailable(current):
		current = 3
	at_top = true
	profile_open = false
	_clear_preview()
	preview.visible = false
	top.visible = true
	heading.text = "Top"
	buttons[current].grab_focus()
	_select(current)

func _back() -> void:
	if profile_open:
		_show_page(current)
	elif not at_top:
		_show_top()
	else:
		_toggle()

func _toggle() -> void:
	if not panel.visible:
		at_top = true
		if _page_unavailable(current):
			current = 3
	super()

func _show_page(index: int) -> void:
	if _page_unavailable(index):
		return
	if at_top:
		_show_top()
		return
	top.visible = false
	preview.visible = true
	preview.add_theme_stylebox_override("panel", _style(Color(0.06, 0.1, 0.13), COLORS[index]))
	if PAGES[index][0] == "Rules":
		_build_rules()
	else:
		super(index)
	heading.add_theme_color_override("font_color", COLORS[index])
	# Give keyboard users something focused
	if PAGES[index][0] == "Participants" and not people.is_empty():
		preview.get_child(0).get_child(1).get_child(0).get_child(selected).grab_focus()

# ---------- Rules: one card at a time, read out by Kaito ----------

func _build_rules() -> void:
	heading.text = "Rules"
	description.text = "A / D: previous or next rule."
	_clear_preview()
	var rules: Array = RULES.duplicate()
	if GameState.body_found or Story.chapter > 1:
		rules.append_array(LATER_RULES)
	rules.append("The organizers may add or change rules once the overseer announces them.")
	rule_index = posmod(rule_index, rules.size())

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	preview.add_child(row)
	_button(row, "<", _turn_rule.bind(-1)).size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _style(PAPER, COLORS[3]))
	row.add_child(card)
	var words: String = rules[rule_index]
	for phrase in KEY_PHRASES:
		words = words.replace(phrase, "[color=#c96f00]%s[/color]" % phrase)
	var body := RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	body.add_theme_font_size_override("normal_font_size", 30)
	body.add_theme_color_override("default_color", Color(0.05, 0.1, 0.12))
	body.text = "[center][font_size=44]Rule %d of %d[/font_size]\n\n%s[/center]" % [rule_index + 1, rules.size(), words]
	card.add_child(body)

	var art: Texture2D = Assets.sprite("Kaito")
	if art:
		var pic := TextureRect.new()
		pic.texture = art
		pic.custom_minimum_size.x = 220
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(pic)
	_button(row, ">", _turn_rule.bind(1)).size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _turn_rule(step: int) -> void:
	rule_index += step
	_build_rules()

# ---------- Map: portraits light up for whoever is in the selected room ----------

func _build_map() -> void:
	super()
	var info: Node = preview.get_child(0).get_child(0)
	var title: Label = info.get_child(0)
	# Replace the original big cards and help text with a portrait grid
	for link in map_view.picked.get_connections():
		map_view.picked.disconnect(link["callable"])
	for old in [info.get_child(1), info.get_child(2)]:
		info.remove_child(old)
		old.queue_free()

	var grid := GridContainer.new()
	grid.columns = 5
	info.add_child(grid)
	var tiles := {}   # short name (like "Hiyori") -> portrait
	for person in people + [{"name": "Kaito"}]:
		var tile := TextureRect.new()
		tile.custom_minimum_size = Vector2(42, 46)
		tile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tile.tooltip_text = person["name"]
		for part in str(person["name"]).split(" "):
			tiles[part] = tile
			var art: Texture2D = Assets.sprite(part)
			if art:
				var head := AtlasTexture.new()
				head.atlas = art
				head.region = Rect2(0, 0, art.get_width(), art.get_height() * 0.28)
				tile.texture = head
		grid.add_child(tile)

	var host := get_parent()
	var cell_size := FacilityMap.CELL
	map_view.picked.connect(func(index: int):
		title.text = map_view.regions[index]["name"]
		for tile in tiles.values():
			tile.modulate = Color(0.25, 0.3, 0.35)
		for item in host.interactables:
			var who: String = item["name"]
			var dead: bool = who == "Body" and GameState.body_found
			if dead:
				who = GameState.victim()
			# Asahi is the player, so he never lights up
			if who == "Asahi" or not tiles.has(who):
				continue
			var at := Vector2(item["pos"].x, item["pos"].z) / cell_size
			if map_view.region_at(Vector2i(at.floor())) == index:
				tiles[who].modulate = Color(0.8, 0.35, 0.35) if dead else Color.WHITE)
	map_view.select(map_view.selected)
	description.text = "WASD or click: select a room    Q / E: previous or next    X: zoom"

# ---------- Keys ----------

func _input(event: InputEvent) -> void:
	if not panel.visible:
		super(event)
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.physical_keycode
	var page: String = PAGES[current][0]
	if key == KEY_ESCAPE:
		_back()
	elif at_top and key in [KEY_W, KEY_S]:
		buttons[posmod(current + (1 if key == KEY_S else -1), buttons.size())].grab_focus()
	elif at_top and key == KEY_E:
		_open.call_deferred(current)
	elif at_top:
		return
	elif page == "Rules" and key in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]:
		_turn_rule.call_deferred(1 if key in [KEY_D, KEY_RIGHT] else -1)
	elif page == "Map" and key in [KEY_Q, KEY_E]:
		map_view.select(posmod(map_view.selected + (1 if key == KEY_E else -1), map_view.regions.size()))
	else:
		super(event)
		return
	get_viewport().set_input_as_handled()
