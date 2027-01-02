class_name Cast
extends RefCounted

# ONE place that says who is in the game.
# Use SHORT names, the same as the folder names in res://sprites/.

# The 15 people locked in the facility.
const PARTICIPANTS := [
	"Asahi", "Hiyori", "Haruki", "Ren", "Shiori", "Yuto", "Nao", "Riko",
	"Akira", "Mei", "Daichi", "Yui", "Sora", "Toma", "Itsuki",
]

# The overseer. He is not one of the 15.
const OVERSEER := "Kaito"

# Colors for placeholder boxes and name tags.
const COLORS := {
	"Asahi": Color(0.25, 0.55, 0.9),
	"Hiyori": Color(0.85, 0.5, 0.2),
	"Kaito": Color(0.2, 0.45, 0.75),
	"Akira": Color(0.75, 0.2, 0.25),
	"???": Color(0.4, 0.4, 0.4),
}

static func is_character(who: String) -> bool:
	return who == OVERSEER or PARTICIPANTS.has(who)

static func color_of(who: String) -> Color:
	if COLORS.has(who):
		return COLORS[who]
	return Color.from_hsv(float(absi(who.hash()) % 360) / 360.0, 0.5, 0.8)

# True if two or more characters besides Asahi speak in this conversation
static func several_speakers(lines: Array) -> bool:
	var found := {}
	for line in lines:
		var who := str(line.get("speaker", ""))
		if who != "Asahi" and is_character(who):
			found[who] = true
	return found.size() >= 2

# ---------- Who have we met? (saved with the story) ----------

# Everyone is acquainted once the Prologue is over
static func knows(who: String) -> bool:
	return who == "Asahi" or not is_character(who) or Story.chapter > 0 \
		or Story.chapter_done.has("met:" + who)

static func shown_name(who: String) -> String:
	return who if knows(who) else "???"

# A line under their real name introduces them. "meet": "Ren" also does.
static func meet(line: Dictionary) -> void:
	var who := str(line.get("speaker", ""))
	if is_character(who) and str(line.get("name", who)) == who:
		Story.note("met:" + who)
	if line.has("meet"):
		Story.note("met:" + str(line["meet"]))
