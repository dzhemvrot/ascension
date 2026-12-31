extends Node

# Minimal settings store, in-memory only (no save file yet, per direction).
# Autoload this as "Settings" (add to project.godot's [autoload] section,
# below Music so AudioServer already has its buses set up):
#   Settings="*uid://<new uid, or just the res:// path>"
#
# Scope for this pass: master volume only. The VN toggles (auto mode, skip
# mode, text speed) already live on DialogueManager since that's the system
# that actually consumes them; SettingsMenu (scripts/settings_menu.gd) reads
# and writes both this autoload and DialogueManager, so the player only ever
# sees one menu regardless of where the values are stored internally.
#
# Expanding later: when the save/load system exists, serialize master_volume
# plus DialogueManager.auto_mode / skip_mode / text_speed_mult into it and
# call apply_master_volume() after loading.

signal settings_changed

const MASTER_BUS := "Master"

var master_volume := 1.0:   # 0.0 (silent) .. 1.0 (full)
	set(value):
		master_volume = clampf(value, 0.0, 1.0)
		apply_master_volume()
		settings_changed.emit()

func apply_master_volume() -> void:
	var idx := AudioServer.get_bus_index(MASTER_BUS)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(idx, master_volume <= 0.0001)
