class_name InfluenceHud
extends PanelContainer

# The Influence bar: a framed panel with a heart, docked under the timer.
# Shows during debates and the vote only.

var host: Node

# Heart icon drawn in code
class Heart extends Control:
	func _draw() -> void:
		var pink := Color(1.0, 0.25, 0.75)
		draw_circle(Vector2(7, 8), 7.0, pink)
		draw_circle(Vector2(19, 8), 7.0, pink)
		draw_colored_polygon(PackedVector2Array([Vector2(0.5, 10), Vector2(25.5, 10), Vector2(13, 24)]), pink)

func _init(trial: Node) -> void:
	host = trial
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -380
	offset_right = 0
	offset_top = 64

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.04, 0.06, 0.92)
	style.border_color = Color(0.85, 0.85, 0.88)
	style.set_border_width_all(3)
	style.set_content_margin_all(8)
	add_theme_stylebox_override("panel", style)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)

	var bar: ProgressBar = trial.influence_bar
	var old: Control = bar.get_parent()
	old.remove_child(bar)
	old.visible = false
	bar.custom_minimum_size = Vector2(300, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.15, 0.75)
	bar.add_theme_stylebox_override("fill", fill)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.2, 0.08, 0.18)
	bar.add_theme_stylebox_override("background", back)
	row.add_child(bar)

	var heart := Heart.new()
	heart.custom_minimum_size = Vector2(26, 24)
	row.add_child(heart)

	trial.timer_label.rotation = 0.0

func _process(_delta: float) -> void:
	visible = host.hud.visible or host.vote_panel.visible
