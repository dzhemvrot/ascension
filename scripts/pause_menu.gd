extends CanvasLayer

const BG := Color(0.03, 0.06, 0.09, 0.96)
const ACCENT := Color(0.15, 0.85, 0.75)
const PAPER := Color(0.88, 0.93, 0.92)

const PAGES := [
	["Map", "Check the facility layout and where you are."],
	["Evidence", "Review the evidence you have collected."],
	["Participants", "The people trapped here with you."],
	["Rules", "The rules of the Killing Game."],
	["System", "Settings, and returning to the main menu."],
]
const PEOPLE_PATH := "res://data/participants.json"
const PROFILE_PAGES := [
	[["Name", "name"], ["Gender", "gender"], ["Height", "height"], ["Status", "status"]],
	[["Personality", "personality"], ["Social", "social"], ["Strengths", "strengths"], ["Flaws", "flaws"]],
]
const RULES := [
	"Stay inside the facility. Leaving without permission is prohibited.",
	"Murder, including a deliberately caused fatal accident, is subject to the game's rules.",
	"Do not damage or tamper with the organizers' property.",
	"Do not contact or interfere with the organizers.",
	"Follow the overseer's instructions about the game.",
	"You may explore any area that is not restricted.",
]
const LATER_RULES := [
	"A body announcement plays once three or more people find a body.",
	"Every murder is followed by an investigation and a mandatory trial.",
	"The overseer decides when the investigation ends.",
	"The participants name the blackened by majority vote.",
	"Right vote: only the blackened is executed. Wrong vote: the blackened leaves and everyone else is executed.",
	"A killer who survives the trial may leave.",
	"One person may kill at most two people.",
]

# Selectable, zoomable map built from the hallway's MAP rows
class MapView extends Control:
	signal picked(index)
	const ZOOMS := [1.0, 1.5, 2.0]
	var rows: Array = []
	var regions: Array = []   # each: {"name": String, "cells": Array, "center": Vector2}
	var people_cells: Array = []
	var marker := Vector2.ZERO
	var selected := 0
	var zoom := 0
	var cell := 1.0
	var origin := Vector2.ZERO

	# Groups touching squares of the same type into one room
	func setup(map_rows: Array, names: Dictionary) -> void:
		rows = map_rows
		clip_contents = true
		var seen := {}
		var dorm := 0
		for y in range(rows.size()):
			for x in range(rows[y].length()):
				var kind: String = rows[y][x]
				if kind == "#" or kind == "." or kind == "=" or seen.has(Vector2i(x, y)):
					continue
				var cells: Array = [Vector2i(x, y)]
				seen[cells[0]] = true
				var sum := Vector2.ZERO
				var i := 0
				while i < cells.size():
					var c: Vector2i = cells[i]
					sum += Vector2(c) + Vector2(0.5, 0.5)
					for step in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
						var n: Vector2i = c + step
						if n.y >= 0 and n.y < rows.size() and n.x >= 0 and n.x < rows[n.y].length() \
								and rows[n.y][n.x] == kind and not seen.has(n):
							seen[n] = true
							cells.append(n)
					i += 1
				var title: String = names.get(kind, "Unknown")
				if kind == "D":
					dorm += 1
					title = "Room " + str(dorm)
				regions.append({"name": title, "cells": cells, "center": sum / cells.size()})

	func region_at(c: Vector2i) -> int:
		for i in range(regions.size()):
			if regions[i]["cells"].has(c):
				return i
		return -1

	func select(index: int) -> void:
		selected = index
		picked.emit(index)
		queue_redraw()

	# Jumps to the closest room in the pressed direction
	func move(dir: Vector2) -> void:
		var best := INF
		var found := selected
		for i in range(regions.size()):
			var to: Vector2 = regions[i]["center"] - regions[selected]["center"]
			var along := to.dot(dir)
			if along <= 0.1:
				continue
			var score := along + absf(to.cross(dir)) * 2.0
			if score < best:
				best = score
				found = i
		select(found)

	func cycle_zoom() -> void:
		zoom = (zoom + 1) % ZOOMS.size()
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var index := region_at(Vector2i(((event.position - origin) / cell).floor()))
			if index != -1:
				select(index)

	func _draw() -> void:
		if regions.is_empty():
			return
		var grid := Vector2(rows[0].length(), rows.size())
		cell = minf(size.x / grid.x, size.y / grid.y) * ZOOMS[zoom]
		var focus: Vector2 = regions[selected]["center"]
		origin = (size - grid * cell) / 2.0 if zoom == 0 else size / 2.0 - focus * cell
		var square := Vector2(cell, cell)
		for y in range(rows.size()):
			for x in range(rows[y].length()):
				if rows[y][x] != "#":
					draw_rect(Rect2(origin + Vector2(x, y) * cell, square), Color(0.1, 0.25, 0.28))
		for i in range(regions.size()):
			var cells: Array = regions[i]["cells"]
			for c in cells:
				var p := origin + Vector2(c) * cell
				draw_rect(Rect2(p, square), Color(0.15, 0.85, 0.75, 0.6 if i == selected else 0.22))
				# Outline only the edges that face outside the room
				for edge in [[Vector2i.UP, Vector2(0, 0), Vector2(1, 0)], [Vector2i.DOWN, Vector2(0, 1), Vector2(1, 1)],
						[Vector2i.LEFT, Vector2(0, 0), Vector2(0, 1)], [Vector2i.RIGHT, Vector2(1, 0), Vector2(1, 1)]]:
					if not cells.has(c + edge[0]):
						draw_line(p + edge[1] * cell, p + edge[2] * cell, Color(0.15, 0.85, 0.75), 2.0)
		for at in people_cells:
			draw_circle(origin + at * cell, cell * 0.45, Color.WHITE)
		draw_circle(origin + marker * cell, cell * 0.6, Color(1.0, 0.8, 0.2))
		draw_arc(origin + focus * cell, cell * 3.0, 0.0, TAU, 40, Color.WHITE, 3.0)

var panel: Control
var heading: Label
var preview: PanelContainer
var description: Label
var buttons: Array = []
var current := 0
var people: Array = []
var selected := 0
var profile_open := false
var profile_page := 0
var map_view: MapView
var mouse_before := Input.MOUSE_MODE_CAPTURED

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	var data = JSON.parse_string(FileAccess.get_file_as_string(PEOPLE_PATH))
	if data is Array:
		people = data
	else:
		push_error("Could not read " + PEOPLE_PATH)
	_build()
	panel.visible = false
	GameState.evidence_added.connect(func(_item): _show_page(current))

func _style(color: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(12)
	return s

func _text(parent: Node, text: String, font_size: int, color := PAPER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func _build() -> void:
	panel = PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_theme_stylebox_override("panel", _style(BG, ACCENT))
	add_child(panel)

	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 30)
	panel.add_child(margin)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)

	var top := HBoxContainer.new()
	column.add_child(top)
	heading = _text(top, "", 48)
	var brand := _text(top, "PROJECT ASCENSION\nParticipant Terminal", 22, ACCENT)
	brand.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.add_theme_constant_override("separation", 20)
	column.add_child(middle)

	var menu := VBoxContainer.new()
	menu.custom_minimum_size.x = 280
	middle.add_child(menu)
	for i in range(PAGES.size()):
		var b := Button.new()
		b.text = PAGES[i][0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_stylebox_override("normal", _style(Color.TRANSPARENT))
		b.add_theme_stylebox_override("hover", _style(Color(ACCENT, 0.2)))
		b.add_theme_stylebox_override("focus", _style(Color(ACCENT, 0.3), ACCENT))
		b.focus_entered.connect(_show_page.bind(i))
		b.mouse_entered.connect(b.grab_focus)
		menu.add_child(b)
		buttons.append(b)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	menu.add_child(spacer)
	var resume := Button.new()
	resume.text = "Resume (Esc)"
	resume.add_theme_font_size_override("font_size", 22)
	resume.pressed.connect(_toggle)
	menu.add_child(resume)

	preview = PanelContainer.new()
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview.add_theme_stylebox_override("panel", _style(Color(0.06, 0.12, 0.16), ACCENT))
	middle.add_child(preview)

	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _style(PAPER))
	column.add_child(bar)
	description = _text(bar, "", 24, Color(0.05, 0.1, 0.12))

func _show_page(index: int) -> void:
	current = index
	profile_open = false
	var title: String = PAGES[index][0]
	heading.text = title
	description.text = PAGES[index][1]
	_clear_preview()

	if title == "Participants":
		_build_roster()
		return
	if title == "Map":
		_build_map()
		return

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preview.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 10)
	scroll.add_child(list)

	match title:
		"Evidence":
			if GameState.evidence.is_empty():
				_text(list, "No evidence collected yet.", 24)
			for item in GameState.evidence:
				_text(list, item["title"], 26, ACCENT)
				_text(list, item["description"], 20)
		"Rules":
			var rules: Array = RULES.duplicate()
			if GameState.body_found:
				rules.append_array(LATER_RULES)
			rules.append("The organizers may add or change rules once the overseer announces them.")
			for i in range(rules.size()):
				_text(list, str(i + 1) + ". " + rules[i], 22)
		"System":
			# Settings block is shared with the main menu's "Settings" button
			# (scripts/settings_menu.gd), so there is one implementation to keep
			# in sync rather than two copies drifting apart.
			var settings := SettingsMenu.new()
			settings.build(ACCENT)
			list.add_child(settings)
			var saves := SaveMenu.new()
			saves.build(get_parent())
			list.add_child(saves)

			var sep := HSeparator.new()
			list.add_child(sep)

			var b := Button.new()
			b.text = "Return to Main Menu (progress is lost)"
			b.add_theme_font_size_override("font_size", 24)
			b.pressed.connect(_on_main_menu)
			list.add_child(b)

func _clear_preview() -> void:
	for child in preview.get_children():
		preview.remove_child(child)
		child.queue_free()

func _status(person: Dictionary) -> String:
	return "Deceased" if GameState.is_dead(str(person["name"])) else "Alive"

# Portrait art if set in the JSON, otherwise a placeholder with initials
func _portrait(person: Dictionary, frame_size := Vector2(220, 300)) -> Control:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = frame_size
	frame.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	frame.add_theme_stylebox_override("panel", _style(Color(0.1, 0.25, 0.28), PAPER))
	var art: Texture2D = null
	var portrait_path := str(person.get("portrait", ""))
	if portrait_path != "" and ResourceLoader.exists(portrait_path):
		art = load(portrait_path)
	else:
		var parts := str(person["name"]).split(" ")
		for part in parts:
			if Cast.PARTICIPANTS.has(str(part)):
				art = Assets.sprite(str(part))
				break
	if art != null:
		var picture := TextureRect.new()
		picture.texture = art
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.add_child(picture)
	else:
		var initials := ""
		for part in str(person["name"]).split(" "):
			initials += part.left(1)
		_text(frame, initials, int(frame_size.x / 3), ACCENT).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _status(person) == "Deceased":
		frame.modulate = Color(0.55, 0.35, 0.35)
	return frame

func _button(parent: Node, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _build_roster() -> void:
	if people.is_empty():
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	preview.add_child(row)
	var holder := VBoxContainer.new()
	row.add_child(holder)
	holder.add_child(_portrait(people[selected]))

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	row.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	for i in range(people.size()):
		var person: Dictionary = people[i]
		var known := _person_is_known(person)
		var shown := str(person["name"]) if known else "???"
		var b := _button(list, "%03d    %s" % [i + 1, shown], _open_profile.bind(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = not known
		b.add_theme_stylebox_override("focus", _style(Color(ACCENT, 0.35), ACCENT))
		b.focus_entered.connect(func():
			selected = i
			holder.get_child(0).queue_free()
			holder.remove_child(holder.get_child(0))
			holder.add_child(_portrait(people[i])))
		b.mouse_entered.connect(b.grab_focus)

func _person_is_known(person: Dictionary) -> bool:
	var parts := str(person.get("name", "")).split(" ")
	return not parts.is_empty() and Cast.knows(str(parts[parts.size() - 1]))

func _open_profile(index: int) -> void:
	selected = posmod(index, people.size())
	if not _person_is_known(people[selected]):
		return
	profile_open = true
	_clear_preview()
	var person: Dictionary = people[selected].duplicate()
	person["status"] = _status(person)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	preview.add_child(column)
	_text(column, "%03d    %s" % [selected + 1, person["name"]], 30, ACCENT)

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 20)
	column.add_child(row)
	row.add_child(_portrait(person))

	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fields.add_theme_constant_override("separation", 8)
	row.add_child(fields)
	for field in PROFILE_PAGES[profile_page]:
		var tag := PanelContainer.new()
		tag.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		tag.custom_minimum_size.x = 180
		var box := _style(ACCENT)
		box.set_content_margin_all(4)
		tag.add_theme_stylebox_override("panel", box)
		fields.add_child(tag)
		_text(tag, field[0], 18, Color(0.03, 0.08, 0.1))
		var value: String = person.get(field[1], "")
		_text(fields, value if value != "" else "???", 20)

	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	column.add_child(nav)
	var back := _button(nav, "Back", _show_page.bind(current))
	_button(nav, "Prev person (Q)", func(): _open_profile(selected - 1))
	_button(nav, "Next person (E)", func(): _open_profile(selected + 1))
	_button(nav, "< Page %d/%d >" % [profile_page + 1, PROFILE_PAGES.size()], _turn_page.bind(1))
	back.grab_focus()

func _turn_page(step: int) -> void:
	profile_page = posmod(profile_page + step, PROFILE_PAGES.size())
	_open_profile(selected)

func _build_map() -> void:
	var host := get_parent()
	var cell_size := FacilityMap.CELL

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	preview.add_child(row)
	var info := VBoxContainer.new()
	info.custom_minimum_size.x = 230
	info.add_theme_constant_override("separation", 10)
	row.add_child(info)
	var title := _text(info, "", 28, ACCENT)
	var faces := HFlowContainer.new()
	info.add_child(faces)
	var help := _text(info, "", 16)
	help.size_flags_vertical = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END

	map_view = MapView.new()
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.setup(FacilityMap.ROWS, FacilityMap.AREA_NAMES)
	row.add_child(map_view)
	map_view.marker = Vector2(host.player.position.x, host.player.position.z) / cell_size

	# Who is where: the player, anyone standing in the facility, and a discovered body
	var present: Array = [{"name": "Asahi", "at": map_view.marker}]
	for item in host.interactables:
		var who: String = item["name"]
		if who == "Body" and GameState.body_found:
			who = GameState.victim()
		var known := who == "Kaito" or not _find_person(who).is_empty()
		if known:
			var at := Vector2(item["pos"].x, item["pos"].z) / cell_size
			present.append({"name": who, "at": at})
			map_view.people_cells.append(at)

	map_view.picked.connect(func(index: int):
		title.text = map_view.regions[index]["name"]
		help.text = "WASD / click: select\nX: zoom (%d%%)" % int(map_view.ZOOMS[map_view.zoom] * 100)
		for child in faces.get_children():
			child.queue_free()
		for p in present:
			if map_view.region_at(Vector2i(p["at"].floor())) == index:
				var person := _find_person(p["name"])
				if person.is_empty():
					person = {"name": p["name"], "portrait": ""}
				var face := _portrait(person, Vector2(90, 110))
				face.tooltip_text = person["name"]
				faces.add_child(face))

	# Start on the room the player is in, or the closest one
	var start := 0
	for i in range(map_view.regions.size()):
		if map_view.regions[i]["center"].distance_to(map_view.marker) \
				< map_view.regions[start]["center"].distance_to(map_view.marker):
			start = i
	var inside := map_view.region_at(Vector2i(map_view.marker.floor()))
	map_view.select(inside if inside != -1 else start)

func _find_person(given_name: String) -> Dictionary:
	for person in people:
		if given_name in str(person["name"]).split(" "):
			return person
	return {}

func _toggle() -> void:
	var opening := not panel.visible
	panel.visible = opening
	get_tree().paused = opening
	Music.player.volume_db = -14.0 if opening else -6.0
	if opening:
		mouse_before = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		buttons[current].grab_focus()
		_show_page(current)
	else:
		Input.mouse_mode = mouse_before

func _on_main_menu() -> void:
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var key: int = event.physical_keycode
	if key == KEY_ESCAPE:
		if panel.visible and profile_open:
			_show_page(current)
			buttons[current].grab_focus()
		else:
			_toggle()
	elif panel.visible and profile_open and key in [KEY_LEFT, KEY_RIGHT]:
		_turn_page.call_deferred(1 if key == KEY_RIGHT else -1)
	elif panel.visible and profile_open and key in [KEY_Q, KEY_E]:
		_open_profile.call_deferred(selected + (1 if key == KEY_E else -1))
	elif panel.visible and PAGES[current][0] == "Map" and key in [KEY_W, KEY_A, KEY_S, KEY_D]:
		var dirs := {KEY_W: Vector2.UP, KEY_A: Vector2.LEFT, KEY_S: Vector2.DOWN, KEY_D: Vector2.RIGHT}
		map_view.move(dirs[key])
	elif panel.visible and PAGES[current][0] == "Map" and key == KEY_X:
		map_view.cycle_zoom()
		map_view.select(map_view.selected)
	else:
		return
	get_viewport().set_input_as_handled()
