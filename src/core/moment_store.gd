class_name MomentStore
extends RefCounted
## Keeps the important mistakes of the last matches on the phone
## (user://moments.dat), each with its clip, so the "Revoir mes erreurs" mode can
## show and replay them later. Only the newest `keep` moments are kept.
## Written to a temporary file first, then renamed (never half-written).

const DEFAULT_PATH := "user://moments.dat"
const VERSION := 1

## Where the moments are stored (tests point it elsewhere).
var path := DEFAULT_PATH
## How many moments are kept.
var keep := 12


## The saved moments, oldest first: [{card, date, first_name, role}].
func load_moments() -> Array:
	if not FileAccess.file_exists(path):
		return []
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []
	var data: Variant = file.get_var(false)
	file.close()
	if not (data is Dictionary) or int((data as Dictionary).get("version", 0)) != VERSION:
		push_warning("MomentStore: unreadable moments, starting fresh")
		return []
	return (data as Dictionary).get("moments", [])


## Adds `moments` after the saved ones and keeps the newest. Returns OK or the error.
func add(moments: Array) -> Error:
	if moments.is_empty():
		return OK
	var all := load_moments()
	all.append_array(moments)
	if all.size() > keep:
		all = all.slice(all.size() - keep)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_var({"version": VERSION, "moments": all}, false)
	file.close()
	var directory := DirAccess.open(path.get_base_dir())
	if directory == null:
		return DirAccess.get_open_error()
	if directory.file_exists(path.get_file()):
		directory.remove(path.get_file())
	return directory.rename(temporary.get_file(), path.get_file())


## The moments worth keeping from a match coach: errors of level 2 and 3 that
## still have their clip, as card data ({record, text, consequence}).
## `texts` turns a text key into French.
static func from_records(records: Array[Dictionary], texts: Callable, first_name: String, role: String) -> Array:
	var out: Array = []
	var date := Time.get_date_string_from_system()
	for record in records:
		if String(record.get("kind", "")) not in ["position", "decision"] or int(record.get("level", 0)) < 2:
			continue
		if (record.get("clip", {}) as Dictionary).is_empty():
			continue
		var consequence := String(record.get("consequence", ""))
		out.append({
			"card": {
				"record": record,
				"text": texts.call("coach.issues.%s.long" % record["code"]),
				"consequence": texts.call("coach.consequences.%s" % consequence) if not consequence.is_empty() else "",
			},
			"date": date, "first_name": first_name, "role": role,
		})
	return out
