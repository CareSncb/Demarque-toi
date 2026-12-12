extends Resource
class_name PlayerData
## One named footballer: identity, look, statistics and signature technique.
## Loaded from `res://data/teams.json`; the child's avatar is also a
## PlayerData, built from the saved profile.

## Hair shapes the manga rig can build.
const HAIR_STYLES: Array[String] = ["spiky", "swept", "buzz", "side_part", "curly", "braids", "tied_back", "long_band", "mohawk"]
## Base body meshes (Quaternius Universal Base Characters).
const BODIES: Array[String] = ["male", "female"]
const BUILDS: Array[String] = ["slim", "athletic", "sturdy"]
const EYES: Array[String] = ["sharp", "round", "narrow", "bright"]
const BROWS: Array[String] = ["thick", "thin", "angled"]
const ACCESSORIES: Array[String] = ["none", "headband", "wristbands", "nose_tape", "captain_band", "gloves"]

var id: String = ""
var number: int = 0
## Slot id in the 11-a-side line-up (gk, lb, lcb, rcb, rb, dm, lcm, rcm, lw, st, rw).
var slot: String = ""
var first_name: String = ""
var nicknames: Dictionary = {}
var bios: Dictionary = {}
## Appearance: body (male/female, default male), height (scale around 1.0),
## build, skin (0-3), hair, hair_color, eyes, brows, accessory.
var look: Dictionary = {}
## Statistic name -> value between the tuning's stats.min and stats.max.
var stats: Dictionary = {}
var signature: String = ""
var captain: bool = false
## True for the child's own avatar.
var is_avatar: bool = false

## Build a player from one JSON entry.
static func from_dict(data: Dictionary) -> PlayerData:
	var player := PlayerData.new()
	player.id = String(data.get("id", ""))
	player.number = int(data.get("number", 0))
	player.slot = String(data.get("slot", ""))
	player.first_name = String(data.get("name", ""))
	player.nicknames = data.get("nickname", {})
	player.bios = data.get("bio", {})
	player.look = data.get("look", {})
	player.stats = data.get("stats", {})
	player.signature = String(data.get("signature", ""))
	player.captain = bool(data.get("captain", false))
	return player

## Nickname in the requested language, falling back to French then the first name.
func nickname(language: String) -> String:
	return String(nicknames.get(language, nicknames.get("fr", first_name)))

## One-line description in the requested language.
func bio(language: String) -> String:
	return String(bios.get(language, bios.get("fr", "")))

## Value of one statistic, or `fallback` when the player has none.
func stat(key: String, fallback: int = 50) -> int:
	return int(stats.get(key, fallback))

## Multiplier applied to the base run speed, from the "speed" statistic.
## Formula: lerp(movement.run_speed_factor_at_min, movement.run_speed_factor_at_max,
## (speed - stats.min) / (stats.max - stats.min)).
func run_speed_factor(tuning: Dictionary) -> float:
	var stat_rules: Dictionary = tuning.get("stats", {})
	var movement: Dictionary = tuning.get("movement", {})
	var low := float(stat_rules.get("min", 40))
	var high := float(stat_rules.get("max", 99))
	var t := clampf((float(stat("speed")) - low) / maxf(high - low, 1.0), 0.0, 1.0)
	return lerpf(float(movement.get("run_speed_factor_at_min", 0.9)), float(movement.get("run_speed_factor_at_max", 1.1)), t)
