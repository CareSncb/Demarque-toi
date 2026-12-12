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
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "  "))
	file.close()
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null:
		return DirAccess.get_open_error()
	if directory.file_exists(path.get_file()):
		directory.remove(path.get_file())
	return directory.rename(temporary.get_file(), path.get_file())
