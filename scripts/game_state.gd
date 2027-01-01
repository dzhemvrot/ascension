extends Node

signal evidence_added(item)
signal evidence_updated(item)

# The case that is loaded when the game starts.
# To play a different case, point this at a different world file.
const FIRST_CASE := "res://data/case1_world.json"

var evidence: Array = []
var body_found := false
var mysterious_room_unlocked := false
var mysterious_room_sequence_started := false
var pretrial_checkpoint_ready := false
var dead: Array = []          # short names ("Toma") of people who are dead right now
var world: Dictionary = {}    # everything from the case's world file (clues, story text, ...)

func _ready() -> void:
	load_world()

# Reads a case's world file into `world`.
func load_world(path: String = FIRST_CASE) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		push_error("Could not read the case file (missing file, or a typo / trailing comma): " + path)
		world = {}
		return
	world = data

# Short name of the person who gets killed in this case, like "Toma"
func victim() -> String:
	return str(world.get("victim", ""))

func mark_body_found() -> void:
	body_found = true
	var who := victim()
	if who != "" and not dead.has(who):
		dead.append(who)

# Works with short names ("Toma") and full names ("Ishikawa Toma")
func is_dead(who: String) -> bool:
	for part in who.split(" "):
		if dead.has(part):
			return true
	return false

# Truth Bullets can only be collected after the body discovery starts Deadly Life.
# Keeping this rule here protects every collection route (hallway, rooms, and future ones).
func can_collect_evidence() -> bool:
	return body_found

func add_evidence(id: String, title: String, description: String) -> bool:
	if not can_collect_evidence() or has_evidence(id):
		return false
	var item := {"id": id, "title": title, "description": description}
	evidence.append(item)
	evidence_added.emit(item)
	return true

# Call this when the player learns something new about evidence they already have.
func update_evidence(id: String, description: String) -> void:
	if not can_collect_evidence():
		return
	for item in evidence:
		if item["id"] == id and item["description"] != description:
			item["description"] = description
			evidence_updated.emit(item)

func has_evidence(id: String) -> bool:
	for item in evidence:
		if item["id"] == id:
			return true
	return false

func reset() -> void:
	evidence.clear()
	body_found = false
	mysterious_room_unlocked = false
	mysterious_room_sequence_started = false
	pretrial_checkpoint_ready = false
	dead.clear()
	load_world()

# FOR TESTING ONLY. Lets you press F6 on trial.tscn without playing the whole game.
# It fills the evidence list from the world file. If a real game is already running
# (you already have evidence) it does nothing.
func prepare_for_trial_test() -> void:
	if not evidence.is_empty():
		return
	mark_body_found()
	var found: Array = []
	var body: Dictionary = world.get("body", {})
	if body.has("autopsy_evidence"):
		found.append(body["autopsy_evidence"])
	for clue in world.get("clues", []):
		found.append(clue["evidence"])
	for key in ["found_evidence", "injuries_evidence"]:
		if body.has(key):
			found.append(body[key])
	for ev in found:
		# Added quietly on purpose, so you don't get a popup for each one.
		# Preserve the autopsy as the first entry if another clue shares its ID.
		if not has_evidence(ev["id"]):
			evidence.append({"id": ev["id"], "title": ev["title"], "description": ev["description"]})
