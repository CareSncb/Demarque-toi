class_name GameData
extends RefCounted
## Reads the JSON files of data/ once and keeps them: texts, view tuning, teams.

static var _cache: Dictionary = {}


## Parsed JSON dictionary of `res://data/<file_name>`, cached.
static func read(file_name: String) -> Dictionary:
	if _cache.has(file_name):
		return _cache[file_name]
	var path := "res://data/%s" % file_name
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: cannot read %s" % path)
		parsed = {}
	_cache[file_name] = parsed
	return parsed


## A French text by key; dotted keys go into sub-dictionaries ("roles.GK.name").
static func text(key: String) -> String:
	var node: Variant = read("strings_fr.json")
	for part in key.split("."):
		if node is Dictionary and (node as Dictionary).has(part):
			node = node[part]
		else:
			push_warning("GameData: missing text '%s'" % key)
			return key
	return String(node)


## A list of French texts by dotted key (for example "league.ranks").
static func texts(key: String) -> Array:
	var node: Variant = read("strings_fr.json")
	for part in key.split("."):
		if node is Dictionary and (node as Dictionary).has(part):
			node = node[part]
		else:
			return []
	return node if node is Array else []


## A number from data/view_tuning.json.
static func view(key: String) -> float:
	var tuning := read("view_tuning.json")
	if not tuning.has(key):
		push_error("GameData: missing view tuning '%s'" % key)
		return 0.0
	return float(tuning[key])


## The two teams of data/teams.json (index 0 = the child's team).
static func teams() -> Array[TeamData]:
	var list: Array[TeamData] = []
	for entry: Variant in read("teams.json").get("teams", []):
		list.append(TeamData.from_dict(entry))
	return list


static func quality() -> Dictionary:
	var config := read("view_tuning.json")
	var profiles: Dictionary = config["quality_levels"]
	return profiles.get(config["quality"], profiles["medium"])
