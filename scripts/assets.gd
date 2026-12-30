extends Node

const ROOT := "res://sprites/"
var _cache := {}

# Assets.sprite("Asahi")            -> sprites/asahi/idle.png
# Assets.sprite("Asahi", "angry")   -> sprites/asahi/angry.png, or idle if missing
# Returns null if there's no art, so callers keep their placeholder.
func sprite(who: String, emotion := "idle") -> Texture2D:
	var key := who.to_lower() + "/" + emotion
	if _cache.has(key):
		return _cache[key]
	var tex: Texture2D = null
	var path := ROOT + key + ".png"
	if ResourceLoader.exists(path):
		tex = load(path)
	elif emotion != "idle":
		tex = sprite(who, "idle")
	_cache[key] = tex
	return tex
