extends Control

# Two-sided dialogue portraits. The active speaker enters from their side of
# the screen; the previous speaker exits fully in the direction of their side.

const PORTRAIT_HEIGHT := 1.02
const PORTRAIT_WIDTH := 0.49
const SLIDE_SECONDS := 0.24

var left_portrait: TextureRect
var right_portrait: TextureRect
var active_character := ""
var active_side := 0
var active_tween: Tween

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	left_portrait = _make_portrait()
	right_portrait = _make_portrait()
	add_child(left_portrait)
	add_child(right_portrait)
	resized.connect(_layout)
	_layout()

func _make_portrait() -> TextureRect:
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.visible = false
	return picture

func _layout() -> void:
	if not is_instance_valid(left_portrait) or not is_instance_valid(right_portrait):
		return
	var w := size.x
	var h := size.y * PORTRAIT_HEIGHT
	var top := size.y * 0.06
	left_portrait.size = Vector2(w * PORTRAIT_WIDTH, h)
	left_portrait.position = Vector2(0.0, top)
	right_portrait.size = Vector2(w * PORTRAIT_WIDTH, h)
	right_portrait.position = Vector2(w * (1.0 - PORTRAIT_WIDTH), top)

func _texture_for(who: String, emotion: String) -> Texture2D:
	var art: Texture2D = Assets.sprite(who, emotion)
	if art == null:
		art = Assets.sprite(who)
	if art == null:
		return null
	var img := art.get_image()
	if img == null:
		return art
	if img.is_compressed():
		img.decompress()
	var used := img.get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0:
		return art
	# Keep the full width and the upper 80% of the figure; the dialogue box masks the lower edge around the thighs.
	var crop_height := maxi(1, int(round(used.size.y * 0.8)))
	var crop := AtlasTexture.new()
	crop.atlas = art
	crop.region = Rect2(used.position, Vector2(used.size.x, crop_height))
	return crop

func _offscreen_x(side: int, picture: TextureRect) -> float:
	return -picture.size.x - 24.0 if side < 0 else size.x + 24.0

func _onscreen_x(side: int, picture: TextureRect) -> float:
	return 0.0 if side < 0 else size.x - picture.size.x

func present(who: String, emotion: String, side: int) -> void:
	_layout()
	var texture := _texture_for(who, emotion)
	if texture == null:
		return
	var normalized_side := -1 if side < 0 else 1
	var incoming: TextureRect = left_portrait if normalized_side < 0 else right_portrait
	if who == active_character:
		incoming.texture = texture
		return

	if is_instance_valid(active_tween) and active_tween.is_running():
		active_tween.kill()
	if active_character != "":
		var current_portrait: TextureRect = left_portrait if active_side < 0 else right_portrait
		var inactive_portrait: TextureRect = right_portrait if active_side < 0 else left_portrait
		current_portrait.position.x = _onscreen_x(active_side, current_portrait)
		current_portrait.visible = true
		inactive_portrait.visible = false

	var outgoing: TextureRect = null
	var outgoing_side := active_side
	if active_character != "":
		outgoing = left_portrait if outgoing_side < 0 else right_portrait

	active_character = who
	active_side = normalized_side

	if outgoing == incoming and outgoing != null:
		var exit_tween := create_tween()
		active_tween = exit_tween
		exit_tween.tween_property(outgoing, "position:x",
			_offscreen_x(normalized_side, outgoing), SLIDE_SECONDS)
		exit_tween.tween_callback(func():
			outgoing.visible = false
			incoming.texture = texture
			incoming.position.x = _offscreen_x(normalized_side, incoming)
			incoming.visible = true
			var enter_tween := create_tween()
			active_tween = enter_tween
			enter_tween.tween_property(incoming, "position:x",
				_onscreen_x(normalized_side, incoming), SLIDE_SECONDS)
		)
		return

	incoming.texture = texture
	incoming.position.x = _offscreen_x(normalized_side, incoming)
	incoming.visible = true
	var transition := create_tween()
	active_tween = transition
	if outgoing != null:
		transition.tween_property(outgoing, "position:x",
			_offscreen_x(outgoing_side, outgoing), SLIDE_SECONDS)
		transition.parallel().tween_property(incoming, "position:x",
			_onscreen_x(normalized_side, incoming), SLIDE_SECONDS)
		transition.tween_callback(func(): outgoing.visible = false)
	else:
		transition.tween_property(incoming, "position:x",
			_onscreen_x(normalized_side, incoming), SLIDE_SECONDS)

func has_active() -> bool:
	return active_character != ""

func clear() -> void:
	if is_instance_valid(active_tween) and active_tween.is_running():
		active_tween.kill()
	if is_instance_valid(left_portrait):
		left_portrait.visible = false
	if is_instance_valid(right_portrait):
		right_portrait.visible = false
	active_character = ""
	active_side = 0
