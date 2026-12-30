extends Node

const FADE := 1.0
var player := AudioStreamPlayer.new()
var current := ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keeps playing while the pause menu is open
	add_child(player)

func play(path: String, volume_db := -6.0) -> void:
	if path == current and player.playing:
		return                                 # same track: let it keep going
	current = path
	var stream: AudioStream = load(path)
	if stream == null:
		return
	var t := create_tween()
	if player.playing:
		t.tween_property(player, "volume_db", -60.0, FADE)
	t.tween_callback(func():
		player.stream = stream
		player.volume_db = -60.0
		player.play())
	t.tween_property(player, "volume_db", volume_db, FADE)
