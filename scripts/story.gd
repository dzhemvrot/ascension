extends Node

# Autoload as "Story". Knows which chapter and phase the game is in.
# The order of the game lives in res://data/chapters.json.
# Phase types: "vn" (needs "dialogue"), "explore" (needs "world"), "trial" (needs "world").
# An explore phase can have "goal": names of things to interact with before moving on.

const PATH := "res://data/chapters.json"
const SCENES := {
	"vn": "res://scenes/main.tscn",
	"explore": "res://scenes/hallway3d.tscn",
	"trial": "res://scenes/trial.tscn",
}
const MENU := "res://scenes/main_menu.tscn"

var chapters: Array = []
var chapter := 0
var step := 0
var done: Array = []     # things interacted with during this phase
var chapter_done: Array = [] # actions completed anywhere in the current chapter

func _ready() -> void:
	add_child(load("res://scripts/game_hud.gd").new())
	add_child(load("res://scripts/title_card.gd").new())
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary and data.has("chapters"):
		chapters = data["chapters"]
	else:
		push_error("Could not read " + PATH)

func phase() -> Dictionary:
	if chapter >= chapters.size():
		return {}
	return chapters[chapter]["phases"][step]

func chapter_label() -> String:
	return str(chapters[chapter]["title"]).to_upper() if chapter < chapters.size() else ""

func phase_label() -> String:
	return str(phase().get("title", "")).to_upper()

func new_game() -> void:
	GameState.reset()
	chapter = 0
	step = 0
	done.clear()
	chapter_done.clear()
	_enter()

func advance() -> void:
	if chapter >= chapters.size():
		return
	step += 1
	if step >= chapters[chapter]["phases"].size():
		chapter += 1
		step = 0
		chapter_done.clear()
	_enter()

func note(thing: String) -> void:
	if not done.has(thing):
		done.append(thing)
	if not chapter_done.has(thing):
		chapter_done.append(thing)

func goal_met() -> bool:
	var goal: Array = phase().get("goal", [])
	if goal.is_empty():
		return false
	for thing in goal:
		if not done.has(thing):
			return false
	return true

func _enter() -> void:
	done.clear()
	var now := phase()
	if now.is_empty():        # nothing written past this point
		Music.stop()
		_change_scene_smooth(MENU)
		return
	if now.get("new_case", false):
		GameState.body_found = false
		GameState.evidence.clear()
		EvidencePopup.queue.clear()
	if now.has("world"):
		GameState.load_world(now["world"])
	if now.has("music"):
		Music.play(now["music"])
	else:
		# In particular, stop the title-screen track when starting a new game.
		Music.stop()
	_change_scene_smooth(SCENES[now["type"]])

func _change_scene_smooth(path: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	var cover := ColorRect.new()
	cover.color = Color(0.02, 0.02, 0.03, 0.86)
	cover.modulate.a = 0.0
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(cover)
	get_tree().root.add_child(layer)
	var tween := layer.create_tween()
	tween.tween_property(cover, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func(): get_tree().change_scene_to_file(path))
	tween.tween_interval(0.06)
	tween.tween_property(cover, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_SINE)
	tween.tween_callback(func(): layer.queue_free())

func state() -> Dictionary:
	return {"chapter": chapter, "step": step, "done": done, "chapter_done": chapter_done}

func restore(data: Dictionary) -> void:
	chapter = int(data.get("chapter", 0))
	step = int(data.get("step", 0))
	done = data.get("done", []).duplicate()
	chapter_done = data.get("chapter_done", done).duplicate()
	if phase().has("world"):
		GameState.load_world(phase()["world"])
