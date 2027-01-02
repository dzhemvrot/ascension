extends RefCounted

# Who should be on screen for a line. Worked out from the conversation so far,
# so it survives saving, loading and switching views.
#   "sprite": false     hide (stays hidden until someone else shows)
#   "portrait": "Ren"   show Ren, whoever is speaking
#   "sprite": true      on an Asahi line: show Asahi
#   plain Asahi / system line: keep whoever was there

static func resolve(lines: Array, upto: int, starter := "") -> Dictionary:
	var partner := starter
	var who := starter
	var emotions := {}
	for i in range(mini(upto + 1, lines.size())):
		var line: Dictionary = lines[i]
		var speaker := str(line.get("speaker", ""))
		var named := str(line.get("portrait", ""))
		if not bool(line.get("sprite", true)) or (line.has("portrait") and named == ""):
			partner = ""
			who = ""
			continue
		if speaker == "Asahi" and (named == "Asahi" or (named == "" and line.has("sprite"))):
			who = "Asahi"      # only for this line, the partner is remembered
		else:
			if named != "":
				partner = named
			elif speaker != "Asahi" and speaker != "":
				partner = speaker
			who = partner
		if who != "" and (line.has("emotion") or speaker == who):
			emotions[who] = str(line.get("emotion", "idle"))
	return {"who": who, "emotion": emotions.get(who, "idle")}
