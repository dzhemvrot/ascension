extends Control

# ---------- Settings (tweak these to change how the debate feels) ----------
const SECONDS_PER_CHARACTER := 0.03

const STAGE_TIME_LIMIT := 90.0    # seconds per debate before the trial is lost
const TRAVEL_SECONDS := 5.0       # how long a statement takes to cross the arena (smaller = faster)
const WORD_SPACING := 30.0        # gap in pixels between words
const LINE_GAP := 8.0             # gap in pixels between lines of a long statement
const MAX_LINE_WIDTH := 0.75      # a statement wraps to a new line past this share of the screen width
const WORD_FONT := 42
const WEAK_FONT := 70
const STATEMENT_WOBBLE := 22.0    # how far the WHOLE statement floats up and down, in pixels
const WOBBLE_SPEED := 2.4
const HIT_PADDING := 8.0          # how forgiving the hitbox is, in pixels
const SHOT_COOLDOWN := 0.3        # seconds between shots
const MAX_STATEMENT_SECONDS := 20.0
const WEAK_COLOR := "#ffd23f"
const BLUE_WEAK_COLOR := Color(0.35, 0.65, 1.0)     # blue weak points: affirm, not contradict
const MEMORY_WEAK_COLOR := Color(0.4, 0.95, 0.85)   # scan points: pull a one-use Memory Truth Bullet
const THOUGHT_COLOR := Color(0.45, 0.7, 1.0)   # text color for Asahi's thoughts
const SUBTITLE_Y := Vector2(0.52, 0.72)  # where normal statements fly (fraction of arena height)
const RING_RADIUS := 6.5          # courtroom size, in meters

# Sometimes the camera cuts to Asahi while someone else is talking
const MC_GLANCE_CHANCE := 0.25    # 0.25 = one statement in four
const MC_GLANCE_SECONDS := 1.0

# Everyone who gets a podium. Can be overridden with "cast" in the case JSON.
const DEFAULT_CAST := Cast.PARTICIPANTS

# How each "tone" changes the floating text. A statement ending in "!" is loud,
# one containing "..." is soft. You can also set "tone" in the JSON:
# "normal", "loud", "soft" or "nervous".
const TONES := {
	"normal": {"font": 1.0, "speed": 1.0, "tilt": 3.0, "wobble": 1.0, "pulse": false},
	"loud": {"font": 1.25, "speed": 1.3, "tilt": 9.0, "wobble": 1.2, "pulse": true},
	"soft": {"font": 0.9, "speed": 0.75, "tilt": 2.0, "wobble": 0.8, "pulse": false},
	"nervous": {"font": 0.95, "speed": 1.0, "tilt": 2.0, "wobble": 2.2, "pulse": false},
}

const HOLD_SECONDS := 0.45   # how long to hold on a weak point to memorize it

# ---------- State ----------
var case_data: Dictionary = {}
var stages: Array = []
var dead_names: Array = []
var hp := 3
var stage_index := 0
var statement_index := 0
var progress_peak := 0.0          # how far the whole trial has got, 0.0 to 1.0 (never goes back)

# Debate
var debating := false
var chunks: Array = []            # every word of the current statement: node, weak, id
var flight: Dictionary = {}       # movement of the current statement as one block
var statement_time := 0.0
var stage_time_left := 0.0
var shot_cooldown := 0.0
var cursor_hidden := false
var bullets: Array = []           # evidence loaded into the cylinder
var selected_bullet := 0
var glance_serial := 0
var history_view: CanvasLayer
var charging := false
var charge_done := false
var charge_hit: Dictionary = {}
var charge_time := 0.0

# Plain dialogue lines (click to continue)
var lines: Array = []
var line_index := 0
var in_lines := false
var on_lines_done: Callable
var is_typing := false
var auto_serial := 0
var typing_tween: Tween

# 3D courtroom
var camera_rig: Node3D
var camera: Camera3D
var members: Dictionary = {}      # name -> { "angle", "sprite", "pitch", "dead" }
var cam_tween: Tween
var drift_tween: Tween

# ---------- UI nodes ----------
var topic_label: Label
var influence_bar: ProgressBar
var text_box: TextBox
var speaker_label: Label
var text_label: RichTextLabel
var arena: Control
var debate_speaker: Label
var noise: StaticOverlay
var reticle: Reticle
var flash: ColorRect
var hud: Control
var revolver: Revolver
var banner: Banner
var strip: ProgressStrip
var word_font: SystemFont
var bullet_hud: Label
var timer_label: Label
var vote_panel: Panel
var cutin: Control
var cutin_group: Control
var cutin_band: Polygon2D
var cutin_border: Polygon2D
var cutin_portrait: Sprite2D
var cutin_title: Label
var cutin_shout: Label


# ---------- Small custom-drawn UI pieces ----------

# The aiming reticle that follows the mouse
class Reticle extends Control:
	var kick_amount := 0.0
	var charge := 0.0   # 0..1 while holding on a weak point, for the memorize gesture

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 100

	func kick() -> void:
		kick_amount = 1.0
		var t := create_tween()
		t.tween_property(self, "kick_amount", 0.0, 0.2)

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		var r := 28.0 - 10.0 * kick_amount
		var c := Color(1.0, 0.78, 0.2)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 40, c, 4.0)
		draw_line(Vector2(-10, 0), Vector2(10, 0), c, 4.0)
		draw_line(Vector2(0, -10), Vector2(0, 10), c, 4.0)
		for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(d * (r + 12.0), d * (r - 8.0), c, 3.0)
		if charge > 0.0:
			draw_arc(Vector2.ZERO, r - 9.0, -PI / 2.0, -PI / 2.0 + TAU * charge,
				32, Color(0.4, 0.95, 0.85), 5.0)


# Flickering static lines over the arena
class StaticOverlay extends Control:
	var level := 0.35
	var _acc := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		z_index = 10

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_acc += delta
		if _acc > 0.045:
			_acc = 0.0
			queue_redraw()

	func _draw() -> void:
		for i in range(int(70.0 * level)):
			var x := randf() * size.x
			var y := randf() * size.y
			var length := randf_range(20.0, 180.0)
			draw_line(Vector2(x, y), Vector2(x + length, y),
				Color(1, 1, 1, randf_range(0.04, 0.22)), float(1 + randi() % 2))


# A rotating bullet cylinder showing the loaded evidence
class Revolver extends Control:
	var count := 0
	var selected := 0
	var spin := 0.0
	var _tween: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_loaded(n: int, sel: int, instant := false) -> void:
		count = n
		selected = sel
		var target := -float(sel) * TAU / maxf(1.0, float(n))
		if instant:
			spin = target
		else:
			var diff := wrapf(target - spin, -PI, PI)
			if _tween:
				_tween.kill()
			_tween = create_tween()
			_tween.tween_property(self, "spin", spin + diff, 0.2) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var c := size / 2.0
		draw_circle(c, 100.0, Color(0.1, 0.08, 0.25, 0.9))
		draw_arc(c, 100.0, 0.0, TAU, 48, Color(1.0, 0.75, 0.2), 4.0)
		draw_circle(c, 14.0, Color(0.2, 0.2, 0.25))
		if count == 0:
			return
		var step := TAU / count
		var ring := 62.0
		var cr := 24.0 if count < 3 else clampf(ring * sin(step / 2.0) * 0.9, 10.0, 24.0)
		for i in range(count):
			var a := spin + i * step - PI / 2.0
			var p := c + Vector2(cos(a), sin(a)) * ring
			var is_sel := i == selected
			draw_circle(p, cr, Color(1.0, 0.82, 0.25) if is_sel else Color(0.22, 0.2, 0.42))
			draw_arc(p, cr, 0.0, TAU, 24, Color.WHITE if is_sel else Color(0.6, 0.6, 0.7),
				3.0 if is_sel else 2.0)
			draw_string(ThemeDB.fallback_font, p + Vector2(-6, 7), str(i + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 20,
				Color.BLACK if is_sel else Color.WHITE)
		# Fixed marker at the top showing which chamber is ready to fire
		draw_colored_polygon(PackedVector2Array([
			c + Vector2(0, -96), c + Vector2(-10, -118), c + Vector2(10, -118)]),
			Color(0.3, 0.9, 1.0))


# The slanted bottom bar that holds the loaded evidence and the speaker's name
class Banner extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_colored_polygon(PackedVector2Array([
			Vector2(0, h * 0.3), Vector2(w, 0.0), Vector2(w, h), Vector2(0, h)]),
			Color(0.14, 0.1, 0.32, 0.94))
		draw_polyline(PackedVector2Array([
			Vector2(0, h * 0.3), Vector2(w, 0.0), Vector2(w, h)]),
			Color(1.0, 0.75, 0.2), 3.0)
		# Pointed capsule behind the loaded evidence name
		var cw := w * 0.6
		draw_colored_polygon(PackedVector2Array([
			Vector2(200, h * 0.32), Vector2(cw, h * 0.24), Vector2(cw + 44, h * 0.56),
			Vector2(cw, h * 0.88), Vector2(200, h * 0.88)]),
			Color(0.95, 0.92, 0.82))


# A vertical strip on the right showing how far through the WHOLE trial you are.
# The marker slides down smoothly from START to END. Each dot is the start of a debate,
# and the last stretch is the vote.
class ProgressStrip extends Control:
	var steps := 1
	var shown := 0.0
	var _tween: Tween

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func setup(step_count: int) -> void:
		steps = maxi(1, step_count)

	func move_to(value: float) -> void:
		if _tween:
			_tween.kill()
		_tween = create_tween()
		_tween.tween_property(self, "shown", value, 0.7) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		var x := size.x - 14.0
		var top := 24.0
		var bottom := size.y - 24.0
		var amber := Color(1.0, 0.75, 0.2)
		var dim := Color(1, 1, 1, 0.5)
		var y_now := lerpf(top, bottom, shown)
		draw_line(Vector2(x, top), Vector2(x, bottom), dim, 3.0)
		draw_line(Vector2(x, top), Vector2(x, y_now), amber, 5.0)
		for k in range(steps + 1):
			var f := float(k) / float(steps)
			draw_circle(Vector2(x, lerpf(top, bottom, f)), 5.0,
				amber if f <= shown + 0.001 else dim)
		draw_circle(Vector2(x, y_now), 10.0, Color(0.3, 0.9, 1.0))
		draw_arc(Vector2(x, y_now), 10.0, 0.0, TAU, 20, Color.WHITE, 2.0)
		var font := ThemeDB.fallback_font
		draw_string(font, Vector2(2, 14), "START", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
		draw_string(font, Vector2(2, size.y - 4), "END", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


# Radial speed lines for the cut-in
class SpeedLines extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		var c := size / 2.0
		var far := size.length()
		for i in range(80):
			var a := rng.randf() * TAU
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * rng.randf_range(size.y * 0.35, size.y * 0.6), c + d * far,
				Color(1, 1, 1, rng.randf_range(0.25, 0.7)), rng.randf_range(1.0, 4.0))


# ---------- Setup ----------

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	GameState.prepare_for_trial_test()   # only does something when you press F6 on this scene
	case_data = _load_case()
	if case_data.is_empty():
		_go_menu()
		return
	Music.play_pair("res://music/objection_to_silence.ogg", "res://music/wait_think.ogg")
	stages = case_data["stages"]
	dead_names = case_data.get("dead", GameState.dead).duplicate()
	_build_ui()
	_update_hp()
	_play(case_data["intro"], _start_stage)
	SaveManager.setup_vn(self)
	history_view = preload("res://scripts/dialogue_history.gd").new()
	history_view.allow_wheel = false
	history_view.can_open_check = func(): return in_lines or vote_panel.visible
	add_child(history_view)

func _load_case() -> Dictionary:
	var path := str(GameState.world.get("trial", ""))
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open trial file: " + path)
		return {}
	var data = JSON.parse_string(file.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Trial file is not valid JSON (check for trailing commas): " + path)
		return {}
	return data

func _build_ui() -> void:
	word_font = SystemFont.new()
	word_font.font_names = PackedStringArray(["Georgia", "Palatino Linotype", "Times New Roman", "serif"])
	word_font.font_weight = 700
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.05)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_build_courtroom()

	topic_label = Label.new()
	topic_label.position = Vector2(40, 24)
	topic_label.add_theme_font_size_override("font_size", 32)
	topic_label.add_theme_color_override("font_outline_color", Color.BLACK)
	topic_label.add_theme_constant_override("outline_size", 8)
	add_child(topic_label)

	# Influence gauge (top right)
	var gauge := VBoxContainer.new()
	gauge.anchor_left = 1.0
	gauge.anchor_right = 1.0
	gauge.offset_left = -340
	gauge.offset_right = -40
	gauge.offset_top = 70
	gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(gauge)
	var gauge_title := Label.new()
	gauge_title.text = "INFLUENCE"
	gauge_title.add_theme_font_size_override("font_size", 20)
	gauge_title.add_theme_color_override("font_outline_color", Color.BLACK)
	gauge_title.add_theme_constant_override("outline_size", 6)
	gauge.add_child(gauge_title)
	influence_bar = ProgressBar.new()
	influence_bar.min_value = 0
	influence_bar.max_value = 3
	influence_bar.step = 0.01
	influence_bar.value = hp
	influence_bar.show_percentage = false
	influence_bar.custom_minimum_size = Vector2(300, 26)
	gauge.add_child(influence_bar)

	_build_debate_ui()
	_build_text_box()
	_build_strip()

	# Vote picker
	vote_panel = Panel.new()
	vote_panel.anchor_left = 0.5
	vote_panel.anchor_right = 0.5
	vote_panel.anchor_top = 0.5
	vote_panel.anchor_bottom = 0.5
	vote_panel.offset_left = -350
	vote_panel.offset_right = 350
	vote_panel.offset_top = -250
	vote_panel.offset_bottom = 250
	vote_panel.visible = false
	add_child(vote_panel)
	var vcol := VBoxContainer.new()
	vcol.add_theme_constant_override("separation", 12)
	vote_panel.add_child(vcol)
	vcol.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 20)
	var heading := Label.new()
	heading.text = "Who is the culprit?"
	heading.add_theme_font_size_override("font_size", 32)
	vcol.add_child(heading)
	for suspect in case_data["suspects"]:
		_add_button(vcol, suspect, _on_vote.bind(suspect))

	_build_cutin()

# The progress strip lives on the main screen (not the debate HUD),
# so it stays visible for the whole trial, including the talking parts.
func _build_strip() -> void:
	strip = ProgressStrip.new()
	strip.anchor_left = 1.0
	strip.anchor_right = 1.0
	strip.anchor_bottom = 1.0
	strip.offset_left = -95
	strip.offset_right = -20
	strip.offset_top = 140
	strip.offset_bottom = -250
	strip.setup(stages.size() + 1)    # one step per debate, plus the vote
	add_child(strip)

# ---------- Trial progress ----------

# How far through the whole trial we are (0.0 to 1.0).
# stage_part is how far through the current debate (0.0 to 1.0).
func _stage_progress(stage_part: float) -> float:
	return (float(stage_index) + stage_part) / float(stages.size() + 1)

# The marker only ever moves forward
func _set_progress(value: float) -> void:
	var v := clampf(value, 0.0, 1.0)
	if v > progress_peak:
		progress_peak = v
		strip.move_to(progress_peak)

# ---------- The 3D courtroom ----------

func _add_mesh(parent: Node, mesh: Mesh, pos: Vector3, color: Color,
		unshaded := false, inside := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if inside:
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

# Everyone who gets a podium: Kaito on a raised seat, then every participant
# (including Asahi, so the camera can show him), then anyone else who speaks.
func _cast_names() -> Array:
	var names: Array = ["Kaito"]
	for n in case_data.get("cast", DEFAULT_CAST):
		if not names.has(n):
			names.append(n)
	for n in case_data["suspects"]:
		if not names.has(n):
			names.append(n)
	for st in stages:
		for s in st["statements"]:
			var sp: String = s["speaker"]
			if not names.has(sp):
				names.append(sp)
	return names

func _speaker_color(who: String) -> Color:
	return Cast.color_of(who)

# Flat placeholder cutout made in code (swap for real art later)
func _make_cutout(who: String) -> Texture2D:
	var art := Assets.sprite(who)
	if art:
		return art
	var col := _speaker_color(who)
	var img := Image.create(200, 400, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(35, 120, 130, 280), col)
	img.fill_rect(Rect2i(60, 20, 80, 90), col.lightened(0.4))
	return ImageTexture.create_from_image(img)

# Placeholder portrait for a dead person: a framed photo with a red X over it
func _make_portrait(who: String) -> ImageTexture:
	var col := _speaker_color(who).darkened(0.35)
	var img := Image.create(200, 260, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.9, 0.88, 0.8))                              # frame
	img.fill_rect(Rect2i(12, 12, 176, 236), Color(0.18, 0.16, 0.2))
	img.fill_rect(Rect2i(40, 150, 120, 98), col)                 # shoulders
	img.fill_rect(Rect2i(66, 60, 68, 80), col.lightened(0.3))    # head
	var red := Color(0.85, 0.1, 0.15)
	for i in range(220):
		var f := float(i) / 219.0
		var a := Vector2(24, 24).lerp(Vector2(176, 236), f)
		var b := Vector2(176, 24).lerp(Vector2(24, 236), f)
		img.fill_rect(Rect2i(int(a.x) - 3, int(a.y) - 3, 7, 7), red)
		img.fill_rect(Rect2i(int(b.x) - 3, int(b.y) - 3, 7, 7), red)
	return ImageTexture.create_from_image(img)

func _build_courtroom() -> void:
	var container := SubViewportContainer.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)

	var vp := SubViewport.new()
	vp.own_world_3d = true
	container.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.03, 0.02, 0.05)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.95, 1.0)
	env.ambient_light_energy = 0.9
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	vp.add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-60, 20, 0)
	sun.light_energy = 0.7
	vp.add_child(sun)

	# Checkered floor with a runner leading to Kaito's seat
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(24, 0.2, 24)
	var floor_mi := _add_mesh(vp, floor_box, Vector3(0, -0.1, 0), Color.WHITE)
	var check := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	check.set_pixel(0, 0, Color(0.1, 0.35, 0.4))
	check.set_pixel(1, 1, Color(0.1, 0.35, 0.4))
	check.set_pixel(1, 0, Color(0.85, 0.82, 0.7))
	check.set_pixel(0, 1, Color(0.85, 0.82, 0.7))
	var floor_mat: StandardMaterial3D = floor_mi.material_override
	floor_mat.albedo_texture = ImageTexture.create_from_image(check)
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	floor_mat.uv1_scale = Vector3(12, 12, 1)
	var runner := BoxMesh.new()
	runner.size = Vector3(2.4, 0.02, 12.0)
	_add_mesh(vp, runner, Vector3(0, 0.01, -6.5), Color(0.35, 0.12, 0.45))

	# Round wall (drawn from the inside)
	var wall_mesh := CylinderMesh.new()
	wall_mesh.top_radius = 13.0
	wall_mesh.bottom_radius = 13.0
	wall_mesh.height = 10.0
	wall_mesh.radial_segments = 48
	_add_mesh(vp, wall_mesh, Vector3(0, 4.5, 0), Color(0.16, 0.05, 0.12), true, true)

	# Stripes around the wall for a stylized look
	for i in range(24):
		var a := TAU * i / 24.0
		var box := BoxMesh.new()
		box.size = Vector3(1.6, 10.0, 0.15)
		var stripe := _add_mesh(vp, box, Vector3(sin(a) * 12.6, 4.5, -cos(a) * 12.6),
			Color(0.75, 0.12, 0.3) if i % 2 == 0 else Color(0.1, 0.06, 0.2), true)
		stripe.rotation.y = -a

	# Podiums in a circle: Kaito first, then everyone. The dead get portraits.
	var names := _cast_names()
	for i in range(names.size()):
		var who: String = names[i]
		_build_member(vp, who, TAU * i / float(names.size()), who == "Kaito", dead_names.has(who))

	# Camera sits in the middle of the ring
	camera_rig = Node3D.new()
	vp.add_child(camera_rig)
	camera = Camera3D.new()
	camera.position = Vector3(0, 1.6, 0)
	camera.fov = 72.0
	camera.current = true
	camera_rig.add_child(camera)

func _build_member(parent: Node, who: String, a: float, elevated: bool, dead: bool) -> void:
	var r := RING_RADIUS + (1.0 if elevated else 0.0)
	var lift := 1.4 if elevated else 0.0
	var dir := Vector3(sin(a), 0.0, -cos(a))
	var base := dir * r

	var pod_size := Vector3(2.0, 1.4, 2.0) if elevated else Vector3(1.3, 1.0, 0.8)
	var pod_center := (base if elevated else dir * (r - 1.0)) + Vector3(0, pod_size.y / 2.0, 0)
	var box := BoxMesh.new()
	box.size = pod_size
	var pod := _add_mesh(parent, box, pod_center, Color(0.35, 0.3, 0.4))
	pod.rotation.y = -a      # front of the podium faces the middle of the room

	var name_plate := Label3D.new()
	name_plate.text = who
	name_plate.font_size = 64
	name_plate.pixel_size = 0.006
	name_plate.position = Vector3(0, 0.1, pod_size.z / 2.0 + 0.01)
	pod.add_child(name_plate)

	var sprite := Sprite3D.new()
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS # avoids see-through sorting glitches
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	if dead:
		# A framed portrait standing on top of the podium
		sprite.texture = _make_portrait(who)
		sprite.position = dir * (r - 1.0) + Vector3(0, 1.0 + 0.85, 0)
	else:
		sprite.texture = _make_cutout(who)
		if Assets.sprite(who):
			sprite.pixel_size = 2.4 / sprite.texture.get_height()
			sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
		sprite.position = base + Vector3(0, lift + 1.2, 0)
	parent.add_child(sprite)

	members[who] = {"angle": a, "sprite": sprite, "pitch": 0.12 if elevated else -0.02, "dead": dead}

func _set_emotion(who: String, emotion: String) -> void:
	if not members.has(who) or members[who]["dead"]:
		return
	var art := Assets.sprite(who, emotion)
	if art:
		members[who]["sprite"].texture = art

# Swings the camera toward whoever is speaking (Asahi included)
func _focus_speaker(who: String, close: bool) -> void:
	if cam_tween:
		cam_tween.kill()
	if drift_tween:
		drift_tween.kill()
	var known := members.has(who)
	for n in members:
		var spr: Sprite3D = members[n]["sprite"]
		if n == who:
			spr.modulate = Color.WHITE
		elif members[n]["dead"]:
			spr.modulate = Color(0.5, 0.45, 0.5)
		else:
			spr.modulate = Color(0.5, 0.5, 0.58) if known else Color(0.85, 0.85, 0.9)

	var dur := 0.4
	cam_tween = create_tween().set_parallel(true)
	if known:
		var m: Dictionary = members[who]
		var from_yaw := camera_rig.rotation.y
		var to_yaw := -float(m["angle"])
		cam_tween.tween_method(func(w: float): camera_rig.rotation.y = lerp_angle(from_yaw, to_yaw, w),
			0.0, 1.0, dur).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		cam_tween.tween_property(camera, "fov", 38.0 if close else 55.0, dur) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		cam_tween.tween_property(camera, "rotation:x", float(m["pitch"]) + randf_range(-0.03, 0.04), dur) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		cam_tween.tween_property(camera, "rotation:z", randf_range(-0.07, 0.07) if close else 0.0, dur) \
			.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		# A little pop on the speaker
		var spr: Sprite3D = m["sprite"]
		var b := create_tween()
		b.tween_property(spr, "scale", Vector3(1.06, 1.06, 1.06), 0.08)
		b.tween_property(spr, "scale", Vector3.ONE, 0.12)
	else:
		# Not on a podium (like narration): wide shot
		cam_tween.tween_property(camera, "fov", 72.0, dur)
		cam_tween.tween_property(camera, "rotation:x", 0.0, dur)
		cam_tween.tween_property(camera, "rotation:z", 0.0, dur)

	# Slow drift so the shot is never perfectly still
	camera.rotation.y = -0.03
	drift_tween = create_tween()
	drift_tween.tween_property(camera, "rotation:y", 0.03, TRAVEL_SECONDS + 1.0) \
		.set_trans(Tween.TRANS_SINE)

# Sometimes cut to Asahi for a moment while someone else is talking
func _maybe_glance(speaker: String) -> void:
	if speaker == "Asahi" or randf() > MC_GLANCE_CHANCE:
		return
	var serial := glance_serial
	await get_tree().create_timer(randf_range(1.5, 3.0)).timeout
	if serial != glance_serial or not debating:
		return
	_focus_speaker("Asahi", true)
	await get_tree().create_timer(MC_GLANCE_SECONDS).timeout
	if serial != glance_serial or not debating:
		return
	_focus_speaker(speaker, true)

func _shake_camera() -> void:
	var t := create_tween()
	for i in range(6):
		t.tween_property(camera, "h_offset", randf_range(-0.15, 0.15), 0.03)
		t.tween_property(camera, "v_offset", randf_range(-0.15, 0.15), 0.03)
	t.tween_property(camera, "h_offset", 0.0, 0.05)
	t.tween_property(camera, "v_offset", 0.0, 0.05)

# ---------- 2D overlay: arena, HUD, text box ----------

func _build_debate_ui() -> void:
	arena = Control.new()
	arena.anchor_right = 1.0
	arena.anchor_bottom = 1.0
	arena.offset_left = 20
	arena.offset_right = -20
	arena.offset_top = 80
	arena.offset_bottom = -20
	arena.clip_contents = true
	arena.visible = false
	arena.gui_input.connect(_on_arena_input)
	add_child(arena)

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.2)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(shade)

	noise = StaticOverlay.new()
	noise.set_anchors_preset(Control.PRESET_FULL_RECT)
	arena.add_child(noise)

	flash = ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.modulate.a = 0.0
	flash.z_index = 50
	arena.add_child(flash)

	reticle = Reticle.new()
	reticle.visible = false
	arena.add_child(reticle)

	# HUD: loaded-evidence banner, revolver, timer
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.visible = false
	add_child(hud)

	banner = Banner.new()
	banner.anchor_top = 1.0
	banner.anchor_bottom = 1.0
	banner.anchor_right = 1.0
	banner.offset_left = 20
	banner.offset_right = -20
	banner.offset_top = -120
	banner.offset_bottom = -20
	hud.add_child(banner)

	bullet_hud = Label.new()
	bullet_hud.anchor_right = 0.6
	bullet_hud.offset_left = 235
	bullet_hud.offset_right = -6
	bullet_hud.offset_top = 36
	bullet_hud.offset_bottom = 90
	bullet_hud.clip_text = true
	bullet_hud.add_theme_font_override("font", word_font)
	bullet_hud.add_theme_font_size_override("font_size", 34)
	bullet_hud.add_theme_color_override("font_color", Color(0.12, 0.08, 0.28))
	banner.add_child(bullet_hud)

	debate_speaker = Label.new()
	debate_speaker.anchor_left = 0.66
	debate_speaker.anchor_right = 1.0
	debate_speaker.offset_right = -36
	debate_speaker.offset_top = 38
	debate_speaker.offset_bottom = 90
	debate_speaker.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	debate_speaker.add_theme_font_size_override("font_size", 30)
	debate_speaker.add_theme_color_override("font_color", Color.WHITE)
	banner.add_child(debate_speaker)

	# Big cylinder cropped by the bottom-left corner of the screen
	revolver = Revolver.new()
	revolver.anchor_top = 1.0
	revolver.anchor_bottom = 1.0
	revolver.offset_left = -50
	revolver.offset_right = 190
	revolver.offset_top = -230
	revolver.offset_bottom = 10
	revolver.pivot_offset = Vector2(120, 120)
	revolver.scale = Vector2(1.45, 1.45)
	hud.add_child(revolver)

	var hint := Label.new()
	hint.text = "Aim: mouse    Fire: tap    Hold on a weak point: memorize it (not blue)    Switch evidence: Q E, wheel, 1-9"
	hint.position = Vector2(40, 66)
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_outline_color", Color.BLACK)
	hint.add_theme_constant_override("outline_size", 6)
	hud.add_child(hint)

	timer_label = Label.new()
	timer_label.anchor_left = 1.0
	timer_label.anchor_right = 1.0
	timer_label.offset_left = -360
	timer_label.offset_right = -40
	timer_label.offset_top = 8
	timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	timer_label.add_theme_font_size_override("font_size", 44)
	timer_label.add_theme_color_override("font_outline_color", Color.BLACK)
	timer_label.add_theme_constant_override("outline_size", 10)
	hud.add_child(timer_label)

# The bottom text box used for plain dialogue
func _build_text_box() -> void:
	text_box = TextBox.new(true)
	add_child(text_box)
	speaker_label = text_box.name_label
	text_label = text_box.body

func _add_button(parent: Node, label: String, action: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(200, 50)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(action)
	parent.add_child(b)

func _update_hp() -> void:
	var t := create_tween()
	t.tween_property(influence_bar, "value", float(hp), 0.3)

# Debate overlay on, plain dialogue box off (or the other way round)
func _set_debate_ui(on: bool) -> void:
	arena.visible = on
	hud.visible = on
	text_box.visible = not on

# ---------- Plain text boxes (click to continue) ----------

func _input(event: InputEvent) -> void:
	if in_lines and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if is_typing:
			_finish_typing()
		else:
			_next_line()
		return
	if not debating or not (event is InputEventKey):
		return
	var key: int = event.physical_keycode
	if key == KEY_SPACE:
		if event.pressed and not event.echo:
			_start_charge(arena.get_local_mouse_position())
		elif not event.pressed:
			_release_charge(arena.get_local_mouse_position())
	elif event.pressed and not event.echo:
		if key == KEY_E:
			_cycle_bullet(1)
		elif key == KEY_Q:
			_cycle_bullet(-1)
		elif key >= KEY_1 and key <= KEY_9:
			_select_bullet(key - KEY_1)

func _play(new_lines: Array, done: Callable) -> void:
	lines = new_lines
	line_index = 0
	on_lines_done = done
	in_lines = true
	debating = false
	glance_serial += 1
	_clear_chunks()
	_set_debate_ui(false)
	_next_line()

func _next_line() -> void:
	auto_serial += 1
	if line_index >= lines.size():
		in_lines = false
		on_lines_done.call()
		return
	var line: Dictionary = lines[line_index]
	line_index += 1
	speaker_label.text = line["speaker"]
	DialogueManager.record(str(line.get("speaker", "")), str(line.get("text", "")), bool(line.get("thought", false)))
	# A line with "thought": true is Asahi thinking: blue text and a close-up on him
	var is_thought: bool = line.get("thought", false)
	text_label.add_theme_color_override("default_color", TextBox.color_for(line))
	if is_thought:
		_focus_speaker("Asahi", true)
		_set_emotion("Asahi", line.get("emotion", "idle"))
	else:
		_focus_speaker(line["speaker"], false)
	_start_typing(line["text"])

func _start_typing(text: String) -> void:
	text_label.text = TextBox.markup(text, speaker_label.text)
	text_label.visible_ratio = 0.0
	is_typing = true
	if typing_tween:
		typing_tween.kill()
	typing_tween = create_tween()
	typing_tween.tween_property(text_label, "visible_ratio", 1.0,
		DialogueManager.scaled_duration(text, SECONDS_PER_CHARACTER))
	typing_tween.finished.connect(func():
		is_typing = false
		_auto_advance())

func _finish_typing() -> void:
	if typing_tween:
		typing_tween.kill()
	text_label.visible_ratio = 1.0
	is_typing = false
	_auto_advance()

func _auto_advance() -> void:
	if not DialogueManager.auto_mode or not in_lines:
		return
	var serial := auto_serial
	await get_tree().create_timer(DialogueManager.AUTO_ADVANCE_DELAY, false).timeout
	if serial == auto_serial and in_lines and not is_typing and DialogueManager.auto_mode:
		_next_line()

# ---------- Statement markup ----------
# In the JSON, weak points are written {word|evidence_id}.
# {word} with no id is a decoy: it looks weak, but no bullet works on it.
# Returns a list of chunks: { "text": String, "weak": bool, "id": String }

func _parse_statement(text: String) -> Array:
	var regex := RegEx.new()
	regex.compile("\\{([^}|]+)(?:\\|([^}]*))?\\}")
	var result: Array = []
	var last := 0
	for m in regex.search_all(text):
		_add_plain_words(result, text.substr(last, m.get_start() - last))
		var raw_id := m.get_string(2)
		var kind := "orange"
		var id := raw_id
		var split := raw_id.find(":")
		if split != -1:
			id = raw_id.substr(0, split)
			kind = raw_id.substr(split + 1)
		result.append({"text": m.get_string(1), "weak": true, "id": id, "kind": kind})
		last = m.get_end()
	_add_plain_words(result, text.substr(last))
	return result

func _add_plain_words(result: Array, segment: String) -> void:
	for word in segment.split(" ", false):
		result.append({"text": word, "weak": false, "id": ""})

func _auto_tone(text: String) -> String:
	if text.strip_edges().ends_with("!"):
		return "loud"
	if text.contains("..."):
		return "soft"
	return "normal"

# ---------- The debate ----------

func _start_stage() -> void:
	topic_label.text = "DEBATE: " + stages[stage_index]["topic"]
	statement_index = 0
	stage_time_left = STAGE_TIME_LIMIT
	noise.level = float(stages[stage_index].get("noise", 0.35))
	_set_progress(_stage_progress(0.0))
	# Load the cylinder once per stage so your selection survives a missed shot
	bullets = GameState.evidence.duplicate()
	selected_bullet = 0
	revolver.set_loaded(bullets.size(), 0, true)
	_update_bullet_hud()
	_resume_debate()

func _resume_debate() -> void:
	Music.set_thinking(false)
	debating = true
	_set_debate_ui(true)
	_spawn_statement()

func _make_word(parent: Node, c: Dictionary, font_scale: float) -> Label:
	var weak: bool = c["weak"]
	var l := Label.new()
	l.text = c["text"]
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font_size := int((WEAK_FONT if weak else WORD_FONT) * font_scale)
	l.add_theme_font_override("font", word_font)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", _weak_color(c.get("kind", "orange")) if weak else Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 10)
	parent.add_child(l)
	l.size = l.get_minimum_size()
	l.pivot_offset = l.size / 2.0
	return l

# Sends one statement across the arena. The words are laid out once and stay
# fixed next to each other; the WHOLE statement floats, tilts and wriggles as one block.
func _spawn_statement() -> void:
	_clear_chunks()
	statement_time = 0.0
	glance_serial += 1
	var s: Dictionary = stages[stage_index]["statements"][statement_index]
	var speaker: String = s["speaker"]
	debate_speaker.text = speaker
	var count: int = stages[stage_index]["statements"].size()
	_set_progress(_stage_progress(0.9 * float(statement_index) / float(count)))
	_focus_speaker(speaker, true)
	_set_emotion(speaker, s.get("emotion", "idle"))
	_maybe_glance(speaker)

	var tone_name: String = s.get("tone", _auto_tone(s["text"]))
	var tone: Dictionary = TONES.get(tone_name, TONES["normal"])
	var area := arena.size

	# The block that holds every word
	var block := Control.new()
	block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(block)

	# 1. Create the words and split them into rows
	var rows: Array = []
	var row_nodes: Array = []
	var row_w := 0.0
	var row_h := 0.0
	var max_w := area.x * MAX_LINE_WIDTH
	for c in _parse_statement(s["text"]):
		var node := _make_word(block, c, float(tone["font"]))
		if not row_nodes.is_empty() and row_w + WORD_SPACING + node.size.x > max_w:
			rows.append({"nodes": row_nodes, "w": row_w, "h": row_h})
			row_nodes = []
			row_w = 0.0
			row_h = 0.0
		if not row_nodes.is_empty():
			row_w += WORD_SPACING
		row_nodes.append(node)
		row_w += node.size.x
		row_h = maxf(row_h, node.size.y)
		chunks.append({"node": node, "weak": c["weak"], "id": c["id"], "kind": c.get("kind", "orange")})
	rows.append({"nodes": row_nodes, "w": row_w, "h": row_h})

	# 2. Place the words inside the block (this never changes afterwards)
	var block_w := 0.0
	var y := 0.0
	for r in rows:
		var x := 0.0
		var rh: float = r["h"]
		for n in r["nodes"]:
			var word: Label = n
			word.position = Vector2(x, y + (rh - word.size.y) / 2.0)
			x += word.size.x + WORD_SPACING
		block_w = maxf(block_w, float(r["w"]))
		y += rh + LINE_GAP
	var block_h := y - LINE_GAP
	block.size = Vector2(block_w, block_h)
	block.pivot_offset = block.size / 2.0

	# 3. Plan the flight of the whole block, right to left
	var loud := tone_name == "loud"
	var y_range := Vector2(0.2, 0.7) if loud else SUBTITLE_Y
	var low := block_h / 2.0 + 10.0
	var high := maxf(low, area.y - 130.0 - block_h / 2.0)
	var y0 := clampf(randf_range(y_range.x, y_range.y) * area.y, low, high)
	var y1 := clampf(y0 + randf_range(-0.08, 0.08) * area.y, low, high)
	var start := Vector2(area.x + block_w / 2.0, y0)
	var finish := Vector2(-block_w / 2.0, y1)
	var speed := area.x / TRAVEL_SECONDS * float(tone["speed"])
	flight = {
		"root": block,
		"t": 0.0,
		"start": start,
		"dir": (finish - start).normalized(),
		"speed": speed,
		"distance": (finish - start).length(),
		"amp": STATEMENT_WOBBLE * float(tone["wobble"]),
		"wob": float(tone["wobble"]),
		"phase": randf() * TAU,
		"tilt": deg_to_rad(randf_range(-1.0, 1.0) * float(tone["tilt"])),
		"pulse": bool(tone["pulse"]),
	}
	block.position = start - block.size / 2.0

func _clear_chunks() -> void:
	if flight.has("root") and is_instance_valid(flight["root"]):
		var block: Control = flight["root"]
		block.queue_free()
	flight.clear()
	chunks.clear()

func _next_statement() -> void:
	var count: int = stages[stage_index]["statements"].size()
	statement_index = (statement_index + 1) % count
	_spawn_statement()

func _process(delta: float) -> void:
	shot_cooldown = maxf(0.0, shot_cooldown - delta)
	if charging and not charge_done:
		if not debating or charge_hit.is_empty() or not is_instance_valid(charge_hit.get("node")):
			charging = false
			charge_time = 0.0
		else:
			var current := _chunk_at(arena.get_local_mouse_position())
			var on_target: bool = not current.is_empty() and current.get("node") == charge_hit.get("node")
			var chargeable: bool = charge_hit["weak"] and charge_hit.get("kind", "orange") != "blue"
			if on_target and chargeable:
				charge_time += delta
				if charge_time >= HOLD_SECONDS:
					charge_done = true
					_scan_memory(charge_hit)
			else:
				charge_time = 0.0   # drifted off the word; pauses, doesn't cancel the hold
	reticle.charge = (charge_time / HOLD_SECONDS) if (charging and not charge_done) else 0.0
	_update_cursor()
	if not debating:
		return

	# Countdown
	stage_time_left -= delta
	var left := maxf(0.0, stage_time_left)
	timer_label.text = "%02d:%02d.%02d" % [int(left) / 60, int(left) % 60, int((left - floor(left)) * 100.0)]
	timer_label.modulate = Color(1, 0.4, 0.4) if left <= 10.0 else Color.WHITE
	if stage_time_left <= 0.0:
		debating = false
		_play(case_data.get("time_up", case_data["game_over"]), _game_over)
		return

	if flight.is_empty():
		return
	statement_time += delta

	# Move the whole statement as one block
	var block: Control = flight["root"]
	var t: float = float(flight["t"]) + delta
	flight["t"] = t
	var start: Vector2 = flight["start"]
	var dir: Vector2 = flight["dir"]
	var perp := Vector2(-dir.y, dir.x)
	var amp: float = flight["amp"]
	var wob: float = flight["wob"]
	var phase: float = flight["phase"]
	var travelled: float = float(flight["speed"]) * t
	var center := start + dir * travelled
	center += perp * sin(t * WOBBLE_SPEED + phase) * amp
	center.x += cos(t * WOBBLE_SPEED * 0.7 + phase) * amp * 0.35
	block.position = center - block.size / 2.0
	block.rotation = float(flight["tilt"]) + sin(t * WOBBLE_SPEED * 1.3 + phase) * 0.04 * wob
	if flight["pulse"]:
		block.scale = Vector2.ONE * (1.0 + 0.04 * sin(t * 12.0))

	if travelled >= float(flight["distance"]) or statement_time > MAX_STATEMENT_SECONDS:
		_next_statement()

# Shows the reticle (and hides the normal cursor) while the mouse is over the arena
func _update_cursor() -> void:
	var inside := false
	if debating:
		inside = Rect2(Vector2.ZERO, arena.size).has_point(arena.get_local_mouse_position())
	reticle.visible = inside
	if inside:
		reticle.position = arena.get_local_mouse_position()
	if inside and not cursor_hidden:
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
		cursor_hidden = true
	elif not inside and cursor_hidden:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		cursor_hidden = false

# ---------- Aiming and shooting ----------

func _on_arena_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_start_charge(event.position)
			else:
				_release_charge(event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_cycle_bullet(-1)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_cycle_bullet(1)

func _cycle_bullet(step: int) -> void:
	if bullets.is_empty():
		return
	_select_bullet(posmod(selected_bullet + step, bullets.size()))

func _select_bullet(idx: int) -> void:
	if idx < 0 or idx >= bullets.size():
		return
	if idx != selected_bullet:
		idx = _forget_memory_if_switching(idx)
	selected_bullet = clampi(idx, 0, maxi(bullets.size() - 1, 0))
	revolver.set_loaded(bullets.size(), selected_bullet)
	_update_bullet_hud()

# A Memory Truth Bullet only survives while it stays loaded and selected;
# moving away from it in the cylinder forgets it.
func _forget_memory_if_switching(target_idx: int) -> int:
	if selected_bullet >= bullets.size():
		return target_idx
	var current: Dictionary = bullets[selected_bullet]
	if not current.get("memory", false):
		return target_idx
	bullets.remove_at(selected_bullet)
	if target_idx > selected_bullet:
		target_idx -= 1
	return target_idx

func _update_bullet_hud() -> void:
	if bullets.is_empty():
		bullet_hud.text = "No evidence collected"
	else:
		var b: Dictionary = bullets[selected_bullet]
		var tag := "[Memory] " if b.get("memory", false) else ""
		bullet_hud.text = "Loaded: " + tag + str(b["title"])

func _weak_color(kind: String) -> Color:
	if kind == "blue":
		return BLUE_WEAK_COLOR
	return Color(WEAK_COLOR)

# Whether the loaded bullet actually answers this weak point. Memory Truth
# Bullets (scanned from another student's testimony) can only refute a
# standard (orange) point; they're never valid on a blue "affirm" point.
func _bullet_matches(hit: Dictionary, bullet: Dictionary) -> bool:
	if hit["id"] == "" or hit["id"] != bullet["id"]:
		return false
	if hit.get("kind", "orange") == "blue" and bullet.get("memory", false):
		return false
	return true

# Scanning a memory point never costs Influence and never ends the debate:
# it just slots a new (or refreshed) Memory Truth Bullet into the cylinder.
func _scan_memory(hit: Dictionary) -> void:
	var id: String = hit["id"]
	if id == "":
		return
	for b in bullets:
		if b.get("memory", false) and b["id"] == id:
			return   # already holding this one
	bullets.append({"id": id, "title": hit["node"].text, "memory": true})
	selected_bullet = bullets.size() - 1
	revolver.set_loaded(bullets.size(), selected_bullet)
	_update_bullet_hud()
	_scan_flash(hit["node"])

func _scan_flash(node: Label) -> void:
	_flash(MEMORY_WEAK_COLOR)
	var t := create_tween()
	t.tween_property(node, "scale", Vector2(1.3, 1.3), 0.1)
	t.tween_property(node, "scale", Vector2.ONE, 0.15)

# A Memory Truth Bullet is one-use: gone whether the shot landed or missed.
# A miss means re-scanning the weak point to get it back.
func _consume_if_memory(bullet: Dictionary) -> void:
	if not bullet.get("memory", false):
		return
	var idx := bullets.find(bullet)
	if idx == -1:
		return
	bullets.remove_at(idx)
	selected_bullet = clampi(selected_bullet, 0, maxi(bullets.size() - 1, 0))
	revolver.set_loaded(bullets.size(), selected_bullet, true)
	_update_bullet_hud()

# Returns the word under point p (arena coordinates), or {} if none.
# The words ride on a tilted, moving block, so the point is converted into each word's own space.
func _chunk_at(p: Vector2) -> Dictionary:
	var global_p := arena.get_global_transform() * p
	for i in range(chunks.size() - 1, -1, -1):
		var node: Label = chunks[i]["node"]
		if not node.visible:
			continue
		var local_p := node.get_global_transform().affine_inverse() * global_p
		if Rect2(Vector2.ZERO, node.size).grow(HIT_PADDING).has_point(local_p):
			return chunks[i]
	return {}

func _fire(p: Vector2) -> void:
	if not debating or shot_cooldown > 0.0:
		return
	if not Rect2(Vector2.ZERO, arena.size).has_point(p):
		return
	shot_cooldown = SHOT_COOLDOWN
	reticle.kick()

	var hit := _chunk_at(p)
	if hit.is_empty():
		return
	if not hit["weak"]:
		_puff(hit["node"])
		return
	if bullets.is_empty():
		return

	var ev: Dictionary = bullets[selected_bullet]
	var s: Dictionary = stages[stage_index]["statements"][statement_index]
	var node: Label = hit["node"]

	debating = false
	if _bullet_matches(hit, ev):
		_consume_if_memory(ev)
		_flash(Color.WHITE)
		_shake_camera()
		_shatter_all()
		await get_tree().create_timer(0.45).timeout
		await _play_cutin()
		_play(s.get("reply", []), _on_stage_cleared)
	else:
		_consume_if_memory(ev)
		_flash(Color(0.9, 0.1, 0.1))
		_shake_camera()
		_shake(node)
		await get_tree().create_timer(0.6).timeout
		_wrong_shot()
		
func _start_charge(pos: Vector2) -> void:
	if not debating or shot_cooldown > 0.0 or charging:
		return
	if not Rect2(Vector2.ZERO, arena.size).has_point(pos):
		return
	charging = true
	charge_done = false
	charge_time = 0.0
	charge_hit = _chunk_at(pos)

# Release either completes a tap-fire (if the hold never finished) or does
# nothing (if it already turned into a memorized bullet).
func _release_charge(pos: Vector2) -> void:
	if not charging:
		return
	charging = false
	var already_scanned := charge_done
	charge_done = false
	charge_hit = {}
	if not already_scanned:
		_fire(pos)

func _wrong_shot() -> void:
	hp -= 1
	_update_hp()
	if hp <= 0:
		_play(case_data["game_over"], _game_over)
	else:
		_play(case_data.get("wrong_shot", []), _resume_debate)

func _on_stage_cleared() -> void:
	stage_index += 1
	if stage_index >= stages.size():
		topic_label.text = "VOTE"
		_set_progress(_stage_progress(0.0))   # the last stretch of the strip is the vote
		_play(case_data["vote_prompt"], _show_vote)
	else:
		_start_stage()

# ---------- Effects ----------

func _flash(color: Color) -> void:
	flash.color = color
	flash.modulate.a = 0.55
	var t := create_tween()
	t.tween_property(flash, "modulate:a", 0.0, 0.5)

func _puff(node: Label) -> void:
	var t := create_tween()
	t.tween_property(node, "modulate", Color(1, 1, 1, 0.3), 0.08)
	t.tween_property(node, "modulate", Color.WHITE, 0.15)

func _shake(node: Label) -> void:
	node.add_theme_color_override("font_color", Color(1.0, 0.25, 0.25))
	var t := create_tween()
	for i in range(6):
		t.tween_property(node, "rotation", deg_to_rad(8.0 if i % 2 == 0 else -8.0), 0.05)
	t.tween_property(node, "rotation", 0.0, 0.05)

func _shatter(node: Label, color: Color, amount: int) -> void:
	var p := CPUParticles2D.new()
	# The word sits on a moving block, so convert its center into arena coordinates
	var center_global := node.get_global_transform() * (node.size / 2.0)
	p.position = arena.get_global_transform().affine_inverse() * center_global
	p.one_shot = true
	p.amount = amount
	p.lifetime = 0.7
	p.explosiveness = 1.0
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = 180.0
	p.initial_velocity_max = 440.0
	p.gravity = Vector2(0, 600)
	p.scale_amount_min = 4.0
	p.scale_amount_max = 9.0
	p.color = color
	arena.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)
	node.visible = false

# Every word on screen breaks apart
func _shatter_all() -> void:
	for c in chunks:
		var node: Label = c["node"]
		var weak: bool = c["weak"]
		var color: Color = _weak_color(c.get("kind", "orange")) if weak else Color.WHITE
		_shatter(node, color, 30 if weak else 10)

# ---------- The cut-in ----------

func _build_cutin() -> void:
	cutin = Control.new()
	cutin.set_anchors_preset(Control.PRESET_FULL_RECT)
	cutin.mouse_filter = Control.MOUSE_FILTER_STOP   # blocks clicks while it plays
	cutin.z_index = 200
	cutin.visible = false
	add_child(cutin)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cutin.add_child(dim)

	var speed_lines := SpeedLines.new()
	speed_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	cutin.add_child(speed_lines)

	cutin_group = Control.new()
	cutin_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cutin.add_child(cutin_group)

	cutin_border = Polygon2D.new()
	cutin_border.color = Color.WHITE
	cutin_group.add_child(cutin_border)

	cutin_band = Polygon2D.new()
	cutin_band.color = Color(0.9, 0.12, 0.3)
	cutin_group.add_child(cutin_band)

	cutin_portrait = Sprite2D.new()
	cutin_portrait.texture = _make_cutout("Asahi")
	cutin_group.add_child(cutin_portrait)

	cutin_title = Label.new()
	cutin_title.add_theme_font_override("font", word_font)
	cutin_title.add_theme_font_size_override("font_size", 120)
	cutin_title.add_theme_color_override("font_color", Color.WHITE)
	cutin_title.add_theme_color_override("font_outline_color", Color(0.1, 0.0, 0.1))
	cutin_title.add_theme_constant_override("outline_size", 18)
	cutin_group.add_child(cutin_title)

	cutin_shout = Label.new()
	cutin_shout.add_theme_font_size_override("font_size", 44)
	cutin_shout.add_theme_color_override("font_outline_color", Color.BLACK)
	cutin_shout.add_theme_constant_override("outline_size", 12)
	cutin_group.add_child(cutin_shout)

# A slanted band slides in with the hero and a big title, then slams out
func _play_cutin() -> void:
	var w := size.x
	var h := size.y
	cutin.modulate.a = 1.0
	cutin.visible = true

	cutin_border.polygon = PackedVector2Array([
		Vector2(0, h * 0.15), Vector2(w, h * 0.05), Vector2(w, h * 0.85), Vector2(0, h * 0.95)])
	cutin_band.polygon = PackedVector2Array([
		Vector2(0, h * 0.18), Vector2(w, h * 0.08), Vector2(w, h * 0.82), Vector2(0, h * 0.92)])

	cutin_portrait.position = Vector2(w * 0.2, h * 0.55)
	cutin_portrait.scale = Vector2(1.3, 1.3)
	cutin_portrait.rotation = -0.1

	cutin_title.text = str(case_data.get("break_text", "REFUTED!"))
	cutin_title.size = cutin_title.get_minimum_size()
	cutin_title.pivot_offset = cutin_title.size / 2.0
	cutin_title.position = Vector2(w * 0.38, h * 0.2)
	cutin_title.rotation = -0.1

	cutin_shout.text = str(case_data.get("break_shout", "That doesn't add up!"))
	cutin_shout.size = cutin_shout.get_minimum_size()
	cutin_shout.position = Vector2(w * 0.4, h * 0.58)

	cutin_group.position.x = -w
	cutin_title.scale = Vector2(2.4, 2.4)
	var t := create_tween().set_parallel(true)
	t.tween_property(cutin_group, "position:x", 0.0, 0.2) \
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(cutin_title, "scale", Vector2.ONE, 0.25) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.12)
	await t.finished
	await get_tree().create_timer(0.9).timeout

	var out := create_tween()
	out.tween_property(cutin, "modulate:a", 0.0, 0.2)
	await out.finished
	cutin.visible = false

# ---------- The vote ----------

func _show_vote() -> void:
	vote_panel.visible = true

func _on_vote(suspect: String) -> void:
	vote_panel.visible = false
	if suspect == case_data["culprit"]:
		_set_progress(1.0)
		_play(case_data["vote_correct"], _go_menu)
	else:
		_play(case_data["vote_wrong"], _game_over)

func _go_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")

# ---------- Game Over ----------

func _game_over() -> void:
	var screen := ColorRect.new()
	screen.color = Color(0, 0, 0, 0.9)
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(screen)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.add_child(center)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)

	var title := Label.new()
	title.text = "GAME OVER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 72)
	column.add_child(title)

	_add_button(column, "Retry", func():
		screen.queue_free()
		_retry())
	_add_button(column, "Load Game", func(): SaveMenu.open_window(self))
	_add_button(column, "Title Screen", _go_menu)

# Restarts the part you failed, with full Influence
func _retry() -> void:
	hp = 3
	_update_hp()
	if stage_index >= stages.size():
		_play(case_data["vote_prompt"], _show_vote)
	else:
		_start_stage()
