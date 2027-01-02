extends Control

# Big dialogue sprites. A new speaker enters from one side,
# and the old one always leaves through the OTHER side.

const PORTRAIT_WIDTH := 1.5
const SLIDE_SECONDS := 0.24
const FADE_SECONDS := 0.3

var current: TextureRect
var spare: TextureRect
var active_character := ""
var tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	current = _make_portrait()
	spare = _make_portrait()
	resized.connect(_layout)
	_layout()

func _make_portrait() -> TextureRect:
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.visible = false
	add_child(picture)
	return picture

func _layout() -> void:
	for picture in [current, spare]:
		picture.size = Vector2(size.x * PORTRAIT_WIDTH, size.y * 1.8)
		picture.position = Vector2((size.x - picture.size.x) * 0.5, size.y * 0.1)

func _offscreen_x(side: int) -> float:
	return -current.size.x - 24.0 if side < 0 else size.x + 24.0

func present(who: String, emotion: String, side: int) -> void:
	var art: Texture2D = Assets.sprite(who, emotion)
	if art == null:
		return
	if who == active_character:
		current.texture = art      # same person, new expression
		return
	if tween and tween.is_valid():
		tween.kill()
	_layout()
	spare.visible = false
	var first := active_character == ""
	active_character = who
	if first:
		current.texture = art
		current.visible = true
		current.modulate.a = 0.0
		tween = create_tween()
		tween.tween_property(current, "modulate:a", 1.0, FADE_SECONDS)
		return

	var old := current
	current = spare
	spare = old
	old.modulate.a = 1.0
	var from := -1 if side < 0 else 1
	var center := current.position.x
	current.texture = art
	current.modulate.a = 1.0
	current.position.x = _offscreen_x(from)
	current.visible = true
	tween = create_tween().set_parallel(true)
	tween.tween_property(current, "position:x", center, SLIDE_SECONDS)
	tween.tween_property(old, "position:x", _offscreen_x(-from), SLIDE_SECONDS)
	tween.chain().tween_callback(old.hide)

func has_active() -> bool:
	return active_character != ""

func clear() -> void:
	if tween and tween.is_valid():
		tween.kill()
	if current:
		current.visible = false
		spare.visible = false
	active_character = ""
