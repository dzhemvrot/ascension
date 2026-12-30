extends Node

signal evidence_added(item)

var evidence: Array = []
var body_found := false

func add_evidence(id: String, title: String, description: String) -> void:
	if has_evidence(id):
		return
	var item := {"id": id, "title": title, "description": description}
	evidence.append(item)
	evidence_added.emit(item)

func has_evidence(id: String) -> bool:
	for item in evidence:
		if item["id"] == id:
			return true
	return false

func reset() -> void:
	evidence.clear()
	body_found = false
