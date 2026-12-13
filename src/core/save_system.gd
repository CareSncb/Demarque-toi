class_name SaveSystem
extends RefCounted
## Local, versioned save of the child's profile (user://profile.json).
## Writes to a temporary file first, then renames it, so a crash while saving
## never leaves a half-written profile. Later steps add statistics and trophies.

const VERSION := 1
const DEFAULT_PATH := "user://profile.json"

## Where the profile is stored (tests point it elsewhere).
var path := DEFAULT_PATH


## The saved profile, or a fresh one: {version, first_name, role}.
func load_profile() -> Dictionary:
	var fresh := {"version": VERSION, "first_name": "", "role": "LEFT"}
	if not FileAccess.file_exists(path):
		return fresh
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveSystem: unreadable profile, starting fresh")
		return fresh
	var profile: Dictionary = fresh.duplicate()
	profile.merge(parsed, true)
	profile["version"] = VERSION
	return profile


## Saves `profile`. Returns OK or the file error.
func save_profile(profile: Dictionary) -> Error:
	var data := profile.duplicate()
	data["version"] = VERSION
	return write_json(path, data)


## A JSON dictionary saved with write_json, or {} when missing or unreadable.
static func read_json(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("SaveSystem: unreadable %s, starting fresh" % file_path)
		return {}
	return parsed


## Writes `data` as JSON safely: a temporary file first, then a rename.
static func write_json(file_path: String, data: Dictionary) -> Error:
	var temporary := file_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	var directory := DirAccess.open(file_path.get_base_dir())
	if directory == null:
		return DirAccess.get_open_error()
	if directory.file_exists(file_path.get_file()):
		directory.remove(file_path.get_file())
	return directory.rename(temporary.get_file(), file_path.get_file())
