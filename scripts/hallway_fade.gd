extends "res://scripts/hallway_3d.gd"

# Character cutouts in the 3D hallway fade instead of popping.

const FADE_SECONDS := 0.35

var fades := {}    # cutout -> its running animation

func _fade(node: Sprite3D, show_it: bool) -> void:
	if fades.has(node) and fades[node].is_valid():
		fades[node].kill()
	if show_it and not node.visible:
		_set_alpha(0.0, node)
		node.visible = true
	var from := node.modulate.a
	var to := 1.0 if show_it else 0.0
	if not node.visible or is_equal_approx(from, to):
		node.visible = show_it
		_set_alpha(1.0, node)
		return
	var t := node.create_tween()
	fades[node] = t
	t.tween_method(_set_alpha.bind(node), from, to, FADE_SECONDS)
	if not show_it:
		t.tween_callback(node.hide)

# Fades the picture and its name tag together
func _set_alpha(value: float, node: Sprite3D) -> void:
	node.modulate.a = value
	for child in node.get_children():
		if child is Label3D:
			child.modulate.a = value
			child.outline_modulate.a = value

func _hide_all_character_models() -> void:
	for node in character_nodes.values():
		if is_instance_valid(node):
			_fade(node, false)

func _restore_all_character_models() -> void:
	for who in character_nodes:
		var node: Sprite3D = character_nodes[who]
		if is_instance_valid(node):
			if bool(character_unlocked.get(who, true)):
				_fade(node, true)
			else:
				node.visible = false

# The original hides the speaker instantly, so undo that and let the fade finish
func _on_line_shown(speaker, text) -> void:
	var node: Sprite3D = character_nodes.get(str(speaker))
	var was_visible := node != null and node.visible
	super(speaker, text)
	# "name" changes only what the nameplate says, e.g. "???"
	dlg_speaker.text = str(DialogueManager.current_line.get("name", speaker))
	if was_visible:
		node.visible = true
		_fade(node, false)
