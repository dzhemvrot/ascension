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
	fade_tween = t
	if player.playing:
		t.tween_property(player, "volume_db", -60.0, FADE)
	t.tween_callback(func():
		player.stream = stream
		player.volume_db = -60.0
		player.play())
	t.tween_property(player, "volume_db", volume_db, FADE)

var fade_tween: Tween

func stop(fade := FADE) -> void:
	if fade_tween:
		fade_tween.kill()
	current = ""
	if not player.playing:
		return
	fade_tween = create_tween()
	fade_tween.tween_property(player, "volume_db", -60.0, fade)
	fade_tween.tween_callback(func():
		player.stop()
		player.stream = null)

func play_now(path: String, volume_db := -6.0) -> void:
	if fade_tween:
		fade_tween.kill()
	current = path
	player.stream = load(path)
	player.volume_db = volume_db
	player.play()

var think_tween: Tween

func play_pair(a: String, b: String, volume_db := -6.0) -> void:
	if fade_tween:
		fade_tween.kill()
	var sync := AudioStreamSynchronized.new()
	sync.stream_count = 2
	sync.set_sync_stream(0, load(a))
	sync.set_sync_stream(1, load(b))
	sync.set_sync_stream_volume(1, -60.0)
	current = a
	player.stream = sync
	player.volume_db = volume_db
	player.play()

func set_thinking(on: bool, fade := 0.4) -> void:
	var sync := player.stream as AudioStreamSynchronized
	if sync == null:
		return
	if think_tween:
		think_tween.kill()
	think_tween = create_tween().set_parallel(true)
	for i in 2:
		var target := 0.0 if (i == 1) == on else -60.0
		think_tween.tween_method(func(db): sync.set_sync_stream_volume(i, db),
			sync.get_sync_stream_volume(i), target, fade)
