extends Resource
class_name TeamData
## A named team: identity, kit colours and its eleven players.

var id: String = ""
var names: Dictionary = {}
var mottos: Dictionary = {}
## Kit colours as Color values: main, secondary, shorts, socks; plus "pattern".
var kit: Dictionary = {}
## True for the child's own team.
var is_home: bool = false
var players: Array[PlayerData] = []
## Alternative shirts the child can unlock (profile "kit_style" index), as
## partial kits over `kit`: index 0 is usually empty (the club colours).
var kit_variants: Array[Dictionary] = []
## The kit worn when the other team's shirt is too close in colour.
var away_kit: Dictionary = {}
## Colour distance (RGB, 0..1.73) under which two shirts count as clashing.
const CLASH_DISTANCE: float = 0.3

## Build a team from one JSON entry.
static func from_dict(data: Dictionary) -> TeamData:
	var team := TeamData.new()
	team.id = String(data.get("id", ""))
	team.names = data.get("name", {})
	team.mottos = data.get("motto", {})
	team.is_home = bool(data.get("home", false))
	var raw_kit: Dictionary = data.get("kit", {})
	for key: String in ["main", "secondary", "shorts", "socks"]:
		team.kit[key] = Color(String(raw_kit.get(key, "#ffffff")))
	team.kit["pattern"] = String(raw_kit.get("pattern", "plain"))
	# Goalkeeper shirt: plain, in its own colours so the keeper stands out.
	team.kit["keeper"] = Color(String(raw_kit.get("keeper", "#23a36e")))
	team.kit["keeper_secondary"] = Color(String(raw_kit.get("keeper_secondary", "#10202a")))
	for variant: Variant in data.get("kit_variants", []):
		if variant is Dictionary:
			team.kit_variants.append(_parse_partial_kit(variant))
	if data.get("away_kit") is Dictionary:
		team.away_kit = _parse_partial_kit(data["away_kit"])
	for entry: Variant in data.get("players", []):
		if entry is Dictionary:
			team.players.append(PlayerData.from_dict(entry))
	return team

static func _parse_partial_kit(raw: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	for key: String in ["main", "secondary", "shorts", "socks", "keeper", "keeper_secondary"]:
		if raw.has(key):
			result[key] = Color(String(raw[key]))
	if raw.has("pattern"):
		result["pattern"] = String(raw["pattern"])
	return result

## A copy of this team wearing `overrides` over its kit (same players).
func wearing(overrides: Dictionary) -> TeamData:
	var copy := TeamData.new()
	copy.id = id
	copy.names = names
	copy.mottos = mottos
	copy.is_home = is_home
	copy.players = players
	copy.kit_variants = kit_variants
	copy.away_kit = away_kit
	copy.kit = kit.duplicate()
	copy.kit.merge(overrides, true)
	return copy

## This team in the profile's unlocked shirt `index` (out of range: club colours).
func with_kit_variant(index: int) -> TeamData:
	if index < 0 or index >= kit_variants.size():
		return self
	return wearing(kit_variants[index])

## True when this team's shirt is too close in colour to `other`'s.
func clashes_with(other: TeamData) -> bool:
	var a: Color = kit.get("main", Color.WHITE)
	var b: Color = other.kit.get("main", Color.WHITE)
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < CLASH_DISTANCE

## This team, in its away kit when its shirt clashes with `home`'s.
func against(home: TeamData) -> TeamData:
	if away_kit.is_empty() or not clashes_with(home):
		return self
	return wearing(away_kit)

## Team name in the requested language.
func display_name(language: String) -> String:
	return String(names.get(language, names.get("fr", id)))

## Player occupying an 11-a-side roster slot, or null.
func player_in_slot(roster_slot: String) -> PlayerData:
	for player: PlayerData in players:
		if player.slot == roster_slot:
			return player
	return null

## Players in the order of `positions` (ScenarioData.positions_for(team_size)),
## using `lineup_map[str(team_size)]` to translate a format position id into a
## roster slot. When `avatar` is given it takes the place of the player at
## `avatar_position_id`. Missing players appear as null so indices always match.
func lineup(team_size: int, positions: Array, lineup_map: Dictionary, avatar: PlayerData = null, avatar_position_id: String = "") -> Array[PlayerData]:
	var mapping: Dictionary = lineup_map.get(str(team_size), {})
	var result: Array[PlayerData] = []
	for position: Variant in positions:
		var position_id := String((position as Dictionary).get("id", ""))
		if avatar != null and position_id == avatar_position_id:
			result.append(avatar)
			continue
		result.append(player_in_slot(String(mapping.get(position_id, position_id))))
	return result

## The player whose place the avatar takes, used as the mentor shown in the HUD.
func mentor_for(team_size: int, position_id: String, lineup_map: Dictionary) -> PlayerData:
	var mapping: Dictionary = lineup_map.get(str(team_size), {})
	return player_in_slot(String(mapping.get(position_id, position_id)))
