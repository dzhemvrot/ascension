extends "res://scripts/room_stage.gd"

# Cutouts stay visible unless the conversation uses big sprites.

func _sprite_talk() -> bool:
	for line in DialogueManager.lines:
		var speaker := str(line.get("speaker", ""))
		var who := str(line.get("portrait", speaker))
		var enabled := bool(line.get("sprite", speaker != "Asahi" or line.has("portrait")))
		if enabled and Cast.is_character(who) and Assets.sprite(who) != null:
			return true
	return false

func _hide_all_character_spots() -> void:
	if _sprite_talk():
		super()
		return
	if is_instance_valid(dialogue_portraits):
		dialogue_portraits.clear()
	if not dialogue_hidden_states.is_empty():
		_show_hidden_spot()

# The hallway calls this before the new lines are loaded, so only hide the cursor.
# Cutouts are handled once the first line shows.
func hide_all_character_spots() -> void:
	set_reticle_suppressed(true)

func _present_dialogue_portrait(speaker: String, emotion: String, side: int) -> void:
	if DialogueManager.current_line.get("sprite", true):
		super(speaker, emotion, side)

func _show_talk_partner(who: String) -> void:
	if _sprite_talk():
		super(who)
