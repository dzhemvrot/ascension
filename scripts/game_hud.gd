extends CanvasLayer

# Chapter tag (top left) and BGM meter (top right), on screen in the VN,
# 3D hallway and 2.5D rooms. Story.gd adds it once.
# Time of day comes from "time" on a phase in chapters.json:
#   "day", "night" or "unknown" (the default).

const DAY := Color(0.94, 0.53, 0.14)
const NIGHT := Color(0.3, 0.52, 1.0)
const UNKNOWN := Color(0.22, 1.0, 0.08)
const INK := Color(0.08, 0.06, 0.04)
const METER_ON := Color(0.35, 0.85, 0.75)
const METER_OFF := Color(0.12, 0.2, 0.2)
const BANDS := [40.0, 150.0, 400.0, 1200.0, 4000.0, 11000.0]
const HIDDEN_ON := ["main_menu.tscn", "trial.tscn"]   # the trial has its own HUD

var canvas: Control
var pixel: SystemFont
var spectrum: AudioEffectSpectrumAnalyzerInstance
var levels := [0.0, 0.0, 0.0, 0.0, 0.0]

static func time_of_day() -> String:
	return str(Story.phase().get("time", "unknown"))

static func time_color() -> Color:
	match time_of_day():
		"day": return DAY
		"night": return NIGHT
	return UNKNOWN

func _ready() -> void:
	layer = 7    # above rooms and dialogue, below the pause menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	pixel = SystemFont.new()
	pixel.font_names = PackedStringArray(["Fixedsys", "Consolas", "Courier New", "monospace"])
	pixel.font_weight = 900
	pixel.antialiasing = TextServer.FONT_ANTIALIASING_NONE

	canvas = Control.new()
	canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.draw.connect(_draw_hud)
	add_child(canvas)

	var bus := AudioServer.get_bus_index("Master")
	AudioServer.add_bus_effect(bus, AudioEffectSpectrumAnalyzer.new())
	spectrum = AudioServer.get_bus_effect_instance(bus,
		AudioServer.get_bus_effect_count(bus) - 1) as AudioEffectSpectrumAnalyzerInstance

func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	visible = scene != null and not scene.scene_file_path.get_file() in HIDDEN_ON
	if not visible:
		return
	if spectrum:
		for i in range(levels.size()):
			var mag := spectrum.get_magnitude_for_frequency_range(BANDS[i], BANDS[i + 1]).length()
			var level := clampf((linear_to_db(mag) + 60.0) / 50.0, 0.0, 1.0)
			levels[i] = maxf(level, levels[i] - delta * 2.0)
	canvas.queue_redraw()

func _text(pos: Vector2, text: String, size: int) -> void:
	canvas.draw_string_outline(pixel, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 10, INK)
	canvas.draw_string(pixel, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)

func _draw_hud() -> void:
	var chapter := Story.chapter_label()
	if Story.chapter > 0:
		chapter = "CHAPTER %02d" % Story.chapter
	_text(Vector2(24, 54), chapter, 48)

	var now := time_of_day()
	var label: String = {"day": "DAYTIME", "night": "NIGHTTIME"}.get(now, "TIME UNKNOWN")
	_text(Vector2(26, 92), label, 30)
	var x := 50.0 + pixel.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
	var at := Vector2(x, 82)
	match now:
		"day": _sun(at)
		"night": _moon(at)
		_:
			canvas.draw_string_outline(pixel, at + Vector2(-9, 13), "?",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, INK)
			canvas.draw_string(pixel, at + Vector2(-9, 13), "?",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 40, UNKNOWN)
	_bgm()

func _sun(at: Vector2) -> void:
	canvas.draw_circle(at, 9.0, DAY)
	for i in range(8):
		var d := Vector2.from_angle(TAU * i / 8.0)
		canvas.draw_line(at + d * 13.0, at + d * 19.0, DAY, 4.0)

func _moon(at: Vector2) -> void:
	# Outer arc down the left side, then an inner arc back up
	var points := PackedVector2Array()
	for i in range(21):
		var a := lerpf(-PI / 2.0, -PI * 1.5, i / 20.0)
		points.append(at + Vector2(cos(a), sin(a)) * 15.0 + Vector2(4, 0))
	for i in range(19, 0, -1):
		var a := lerpf(-PI / 2.0, -PI * 1.5, i / 20.0)
		points.append(at + Vector2(cos(a) * 7.0, sin(a) * 15.0) + Vector2(4, 0))
	canvas.draw_colored_polygon(points, NIGHT)

func _bgm() -> void:
	var panel := Rect2(canvas.size.x - 160, 44, 136, 84)
	_text(Vector2(panel.position.x + 40, 38), "BGM", 32)
	canvas.draw_rect(panel, DAY)
	canvas.draw_rect(panel, INK, false, 4.0)
	_text(panel.position + Vector2(3, 24), "+", 16)
	_text(panel.position + Vector2(3, 74), "-", 16)
	for i in range(levels.size()):
		var lit := int(round(float(levels[i]) * 8.0))
		for y in range(8):
			var cell := Rect2(panel.position.x + 16 + i * 23, panel.end.y - 15 - y * 9, 18, 7)
			canvas.draw_rect(cell, METER_ON if y < lit else METER_OFF)
