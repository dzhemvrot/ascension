extends "res://scripts/pause_menu_anim.gd"

# The normal pause menu, for screens without the 3D facility (intro and trial).

# No opening during debates or cut-ins
func _toggle() -> void:
	var host := get_parent()
	if not panel.visible and not SaveManager.can_save(host):
		return
	super()

# There is no player position here, so there is no map to draw
func _build_map() -> void:
	_text(preview, "The map is not available right now.", 28)

func _input(event: InputEvent) -> void:
	# Map keys would have no map to control
	if panel.visible and not at_top and PAGES[current][0] == "Map" \
			and event is InputEventKey and event.physical_keycode != KEY_ESCAPE:
		return
	super(event)
