extends RefCounted
## Only persistent player preferences live here. Card order and selections stay local to each match.
const DEFAULTS := {
	"auto_start": true, "direct_self": true, "confirm_plays": false,
	"pace": 0, "ai_speed": 1, "sound_on": true, "sound_volume": 65
}
const LIMITS := {"pace": 2, "ai_speed": 2, "sound_volume": 100}
var _path: String


func _init(path: String = "user://preferences.cfg") -> void:
	_path = ProjectSettings.globalize_path(path)


func _valid(key: String, value: Variant) -> bool:
	if typeof(value) != typeof(DEFAULTS[key]):return false
	return key not in LIMITS or (value >= 0 and value <= LIMITS[key])


func load_into(ui) -> bool:
	var values := DEFAULTS.duplicate()
	var ok := true
	if FileAccess.file_exists(_path):
		var file := FileAccess.open(_path, FileAccess.READ)
		if file == null:
			ok = false
		else:
			# Read the primitive keys independently. A broken line or an older
			# file without a section must not invalidate its other preferences.
			for line in file.get_as_text().split("\n"):
				var pair := line.get_slice(";", 0).split("=", true, 1)
				if pair.size() != 2:continue
				var key := pair[0].strip_edges()
				if key not in DEFAULTS:continue
				var raw := pair[1].strip_edges()
				if key in LIMITS:
					if raw.length() <= 3 and raw.is_valid_int() and _valid(key, raw.to_int()):
						values[key] = raw.to_int()
				elif raw in ["true", "false"]:
					values[key] = raw == "true"
	for key in values:
		ui[key] = values[key]
	return ok


func save_from(ui) -> bool:
	var config := ConfigFile.new()
	for key in DEFAULTS:
		if not _valid(key, ui[key]):return false
		config.set_value("settings", key, ui[key])
	# Close and verify a sibling file before replacing the previous good copy.
	# Separate processes can run the game at the same time.
	var pending := _path + ".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(pending, FileAccess.WRITE)
	if file == null:return false
	var text := config.encode_to_text()
	var written := file.store_string(text)
	file.close()
	if written and FileAccess.get_file_as_string(pending) == text:
		if DirAccess.rename_absolute(pending, _path) == OK:return true
	DirAccess.remove_absolute(pending)
	return false
