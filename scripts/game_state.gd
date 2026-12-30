extends Node

signal evidence_added(item)
signal evidence_updated(item)

var evidence: Array = []
var body_found := false

func add_evidence(id: String, title: String, description: String) -> void:
	if has_evidence(id):
		return
	var item := {"id": id, "title": title, "description": description}
	evidence.append(item)
	evidence_added.emit(item)

# Call this when the player learns something new about evidence they already have
func update_evidence(id: String, description: String) -> void:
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
