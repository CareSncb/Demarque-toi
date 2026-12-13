class_name MatchHistory
extends RefCounted
## The history of the child's matches, kept on the phone (user://history.json):
## one entry per match played long enough, oldest first, the newest `keep`.
## Written to a temporary file first, then renamed (never half-written).

const DEFAULT_PATH := "user://history.json"
const VERSION := 1

## Where the history is stored (tests point it elsewhere).
var path := DEFAULT_PATH
## How many matches are kept.
var keep := 100


## All saved matches, oldest first.
func load_all() -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or int((parsed as Dictionary).get("version", 0)) != VERSION:
		push_warning("MatchHistory: unreadable history, starting fresh")
		return []
	return (parsed as Dictionary).get("matches", [])


## Adds one match. Returns OK or the file error.
func add(entry: Dictionary) -> Error:
	var all := load_all()
	all.append(entry)
	if all.size() > keep:
		all = all.slice(all.size() - keep)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify({"version": VERSION, "matches": all}))
	file.close()
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null:
		return DirAccess.get_open_error()
	if directory.file_exists(path.get_file()):
		directory.remove(path.get_file())
	return directory.rename(temporary.get_file(), path.get_file())


## A history entry for a finished (or left) match.
static func entry_for(summary: Dictionary, state: MatchState, child_team: int, role: String,
		level_id: String, first_name: String) -> Dictionary:
	var mine := int(state.score[child_team])
	var theirs := int(state.score[1 - child_team])
	var entry := summary.duplicate(true)
	entry["date"] = Time.get_date_string_from_system()
	entry["time"] = Time.get_time_string_from_system().substr(0, 5)
	entry["role"] = role
	entry["level"] = level_id
	entry["first_name"] = first_name
	entry["score"] = [mine, theirs]
	entry["result"] = "win" if mine > theirs else ("loss" if mine < theirs else "draw")
	entry["clock"] = state.clock
	return entry
