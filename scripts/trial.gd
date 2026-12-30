extends Control

const DEBATE_SECONDS := 5.0
const SECONDS_PER_CHARACTER := 0.03
const SUSPECTS := ["Hiyori", "Ren", "Sora", "Daichi", "Mei", "Yui"]
const CULPRIT := "Yui"

var hp := 3
var stage_index := 0
var statement_index := 0

var lines: Array = []
var line_index := 0
var in_lines := false
var on_lines_done: Callable
var is_typing := false
var typing_tween: Tween

var topic_label: Label
var hp_label: Label
var speaker_label: Label
var text_label: Label
var present_button: Button
var debate_timer: Timer
var evidence_panel: Panel
var evidence_list: ItemList
var vote_panel: Panel

# Each stage is one debate. Exactly one statement per stage is wrong ("weak").
var stages: Array = [
	{
		"topic": "How was Toma attacked?",
		"statements": [
			{"speaker": "Hiyori", "text": "It happened in the laundry room, late at night.", "weak": ""},
			{"speaker": "Ren", "text": "Obviously a fight. Someone strong overpowered him.", "weak": "toma_injuries",
				"reply": [
					{"speaker": "Asahi", "text": "Wait. Toma's injuries don't match that."},
					{"speaker": "Asahi", "text": "One blow to the head. No bruises on his hands, no defensive wounds. He never fought back."},
					{"speaker": "Ren", "text": "...Tch. Fine. So it wasn't a brawl."},
				]},
			{"speaker": "Yuto", "text": "Sounds like a wrestling match to me!", "weak": ""},
		],
	},
	{
		"topic": "What was the weapon?",
		"statements": [
			{"speaker": "Shiori", "text": "A single blow to the head. We need to find what was used.", "weak": ""},
			{"speaker": "Yuto", "text": "Something heavy from the kitchen, surely. Like a big pan!", "weak": "iron",
				"reply": [
					{"speaker": "Asahi", "text": "No. The weapon was in the laundry room. A heavy iron, rinsed and hidden in a basket."},
					{"speaker": "Asahi", "text": "It still has a dent in the base. The killer grabbed it without planning anything."},
					{"speaker": "Daichi", "text": "So it wasn't planned? Huh."},
				]},
			{"speaker": "Daichi", "text": "Fine, a pan. Case closed. Now who has the biggest arms?", "weak": ""},
		],
	},
	{
		"topic": "Who could have done it?",
		"statements": [
			{"speaker": "Mei", "text": "Toma never fought back. He must have trusted the killer.", "weak": ""},
			{"speaker": "Sora", "text": "So it's someone strong. A guy. Nobody else could pull that off.", "weak": "washing_machine",
				"reply": [
					{"speaker": "Asahi", "text": "Sora, you're wrong. A wash cycle was started at 11:40 PM, and a pink cardigan was inside."},
					{"speaker": "Asahi", "text": "Small size. It wouldn't fit most of us. The killer was probably small, and washed the blood out."},
					{"speaker": "Sora", "text": "...Okay, okay. I stand corrected."},
				]},
			{"speaker": "Hiyori", "text": "That narrows it down to nobody useful.", "weak": ""},
		],
	},
	{
		"topic": "Who did Toma worry about?",
		"statements": [
			{"speaker": "Mei", "text": "Toma was kind to everyone. I can't think of who he'd single out.", "weak": ""},
			{"speaker": "Ren", "text": "His notebook is just rambling. There's no name in it.", "weak": "toma_notebook",
				"reply": [
					{"speaker": "Asahi", "text": "There is. 'Y. hasn't eaten in two days and jumps at every noise.' He was going to check on her that night."},
					{"speaker": "Mei", "text": "...Y. Someone he was worried about."},
					{"speaker": "Hiyori", "text": "Who's been jumpy since this game started? Who hasn't been eating?"},
				]},
			{"speaker": "Hiyori", "text": "Then we have nothing. Great.", "weak": ""},
		],
	},
]

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	_update_hp()
	_play([
		{"speaker": "Kaito", "text": "Welcome to the class trial. Please sit. Or stand. I don't care."},
		{"speaker": "Kaito", "text": "Find out who killed Toma. Vote right and only the culprit pays. Vote wrong and everyone else pays."},
		{"speaker": "Hiyori", "text": "Then let's make sure we get it right."},
		{"speaker": "Asahi", "text": "When someone says something wrong, I can present evidence to contradict them."},
	], _start_stage)

# ---------- Building the screen ----------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.06, 0.1)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	topic_label = Label.new()
	topic_label.position = Vector2(40, 30)
	topic_label.add_theme_font_size_override("font_size", 36)
	add_child(topic_label)

	hp_label = Label.new()
	hp_label.anchor_left = 1.0
	hp_label.anchor_right = 1.0
	hp_label.offset_left = -300
	hp_label.offset_right = -40
	hp_label.offset_top = 30
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_label.add_theme_font_size_override("font_size", 30)
	add_child(hp_label)

	# Text box at the bottom
	var box := Panel.new()
	box.anchor_left = 0.0
	box.anchor_right = 1.0
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = 40
	box.offset_right = -40
	box.offset_top = -240
	box.offset_bottom = -20
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	speaker_label = Label.new()
	speaker_label.position = Vector2(30, 15)
	speaker_label.add_theme_font_size_override("font_size", 30)
	box.add_child(speaker_label)

	text_label = Label.new()
	text_label.anchor_right = 1.0
	text_label.anchor_bottom = 1.0
	text_label.offset_left = 30
	text_label.offset_right = -30
	text_label.offset_top = 65
	text_label.offset_bottom = -15
	text_label.add_theme_font_size_override("font_size", 26)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(text_label)

	present_button = Button.new()
	present_button.text = "Present Evidence"
	present_button.anchor_left = 1.0
	present_button.anchor_right = 1.0
	present_button.anchor_top = 1.0
	present_button.anchor_bottom = 1.0
	present_button.offset_left = -320
	present_button.offset_right = -40
	present_button.offset_top = -320
	present_button.offset_bottom = -250
	present_button.add_theme_font_size_override("font_size", 24)
	present_button.visible = false
	present_button.pressed.connect(_on_present_pressed)
	add_child(present_button)

	debate_timer = Timer.new()
	debate_timer.one_shot = true
	debate_timer.timeout.connect(_on_debate_tick)
	add_child(debate_timer)

	# Evidence picker
	evidence_panel = _make_center_panel()
	var col := _make_column(evidence_panel)
	_add_heading(col, "Choose evidence")
	evidence_list = ItemList.new()
	evidence_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	evidence_list.add_theme_font_size_override("font_size", 24)
	col.add_child(evidence_list)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	col.add_child(row)
	_add_button(row, "Present", _on_evidence_confirmed)
	_add_button(row, "Cancel", _on_evidence_cancelled)

	# Vote picker
	vote_panel = _make_center_panel()
	var vcol := _make_column(vote_panel)
	_add_heading(vcol, "Who is the culprit?")
	for suspect in SUSPECTS:
		_add_button(vcol, suspect, _on_vote.bind(suspect))

func _make_center_panel() -> Panel:
	var p := Panel.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -350
	p.offset_right = 350
	p.offset_top = -250
	p.offset_bottom = 250
	p.visible = false
	add_child(p)
	return p

func _make_column(parent: Panel) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	parent.add_child(col)
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 20)
	return col

func _add_heading(parent: Node, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 32)
	parent.add_child(label)

func _add_button(parent: Node, label: String, action: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(200, 50)
	b.add_theme_font_size_override("font_size", 24)
	b.pressed.connect(action)
	parent.add_child(b)

func _update_hp() -> void:
	hp_label.text = "Trust: " + str(hp) + " / 3"

# ---------- Plain text boxes (click to continue) ----------

func _input(event: InputEvent) -> void:
	if in_lines and event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		if is_typing:
			_finish_typing()
		else:
			_next_line()

func _play(new_lines: Array, done: Callable) -> void:
	lines = new_lines
	line_index = 0
	on_lines_done = done
	in_lines = true
	present_button.visible = false
	debate_timer.stop()
	_next_line()

func _next_line() -> void:
	if line_index >= lines.size():
		in_lines = false
		on_lines_done.call()
		return
	var line: Dictionary = lines[line_index]
	line_index += 1
	speaker_label.text = line["speaker"]
	_start_typing(line["text"])

func _start_typing(text: String) -> void:
	text_label.text = text
	text_label.visible_ratio = 0.0
	is_typing = true
	if typing_tween:
		typing_tween.kill()
	typing_tween = create_tween()
	typing_tween.tween_property(text_label, "visible_ratio", 1.0, text.length() * SECONDS_PER_CHARACTER)
	typing_tween.finished.connect(func(): is_typing = false)

func _finish_typing() -> void:
	if typing_tween:
		typing_tween.kill()
	text_label.visible_ratio = 1.0
	is_typing = false

# ---------- The debate ----------

func _start_stage() -> void:
	topic_label.text = "DEBATE: " + stages[stage_index]["topic"]
	statement_index = 0
	_resume_debate()

func _resume_debate() -> void:
	present_button.visible = true
	_show_statement()

func _show_statement() -> void:
	var s: Dictionary = stages[stage_index]["statements"][statement_index]
	if typing_tween:
		typing_tween.kill()
	is_typing = false
	speaker_label.text = s["speaker"]
	text_label.text = s["text"]
	text_label.visible_ratio = 1.0
	debate_timer.start(DEBATE_SECONDS)

func _on_debate_tick() -> void:
	var count: int = stages[stage_index]["statements"].size()
	statement_index = (statement_index + 1) % count
	_show_statement()

func _on_present_pressed() -> void:
	debate_timer.stop()
	present_button.visible = false
	evidence_list.clear()
	for item in GameState.evidence:
		evidence_list.add_item(item["title"])
	evidence_panel.visible = true

func _on_evidence_cancelled() -> void:
	evidence_panel.visible = false
	_resume_debate()

func _on_evidence_confirmed() -> void:
	var picked := evidence_list.get_selected_items()
	if picked.is_empty():
		return
	var ev: Dictionary = GameState.evidence[picked[0]]
	evidence_panel.visible = false
	var s: Dictionary = stages[stage_index]["statements"][statement_index]
	if s["weak"] != "" and s["weak"] == ev["id"]:
		_play(s["reply"], _on_stage_cleared)
		return
	hp -= 1
	_update_hp()
	if hp <= 0:
		_play([
			{"speaker": "Kaito", "text": "You've run out of trust. Nobody believes you anymore."},
			{"speaker": "Kaito", "text": "GAME OVER. Returning to the main menu."},
		], _go_menu)
	else:
		_play([{"speaker": "Hiyori", "text": "That doesn't prove anything, Asahi. Think!"}], _resume_debate)

func _on_stage_cleared() -> void:
	stage_index += 1
	if stage_index >= stages.size():
		topic_label.text = "VOTE"
		_play([{"speaker": "Kaito", "text": "Time to cast your votes."}], _show_vote)
	else:
		_start_stage()

# ---------- The vote ----------

func _show_vote() -> void:
	vote_panel.visible = true

func _on_vote(suspect: String) -> void:
	vote_panel.visible = false
	if suspect == CULPRIT:
		_play([
			{"speaker": "Asahi", "text": "...Yui."},
			{"speaker": "Yui", "text": "..."},
			{"speaker": "Yui", "text": "He came to my room at night. He kept saying it was okay. I thought he was going to hurt me."},
			{"speaker": "Yui", "text": "I'm sorry. He didn't deserve it. I just wanted to live."},
			{"speaker": "Kaito", "text": "Correct. Case closed. Yui Minase has been found guilty."},
			{"speaker": "Kaito", "text": "Normally an execution would follow. That part isn't built yet, so let's call it a day."},
			{"speaker": "Asahi", "text": "End of the Case 1 demo. Returning to the main menu."},
		], _go_menu)
	else:
		_play([
			{"speaker": "Kaito", "text": "Wrong. The real culprit walks free. Everyone else... well. You can imagine."},
			{"speaker": "Kaito", "text": "GAME OVER. Returning to the main menu."},
		], _go_menu)

func _go_menu() -> void:
	get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")
