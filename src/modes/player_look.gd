class_name PlayerLook
extends RefCounted
## The child's own player: hair, hair colour, skin and accessory, kept in the
## profile ("look"). Accessories open with the trophies won, special hair
## colours with the daily challenges done (data/rewards.json). Cosmetic only.

const SKINS := [0, 1, 2, 3]


static func rewards() -> Dictionary:
	return GameData.read("rewards.json")


## What can be chosen, in order: {hair, hair_color, skin, accessory}.
static func options() -> Dictionary:
	var r := rewards()
	return {"hair": Array(PlayerData.HAIR_STYLES), "hair_color": (r["hair_colors"] as Dictionary).keys(),
		"skin": SKINS, "accessory": (r["accessories"] as Dictionary).keys()}


## How many trophies or daily challenges `value` of `kind` needs (0: free).
static func needs(kind: String, value: Variant) -> int:
	var r := rewards()
	match kind:
		"hair_color":
			return int(r["hair_colors"].get(String(value), 0))
		"accessory":
			return int(r["accessories"].get(String(value), 0))
	return 0


## True when the child has earned `value` of `kind`.
static func is_open(kind: String, value: Variant, trophies: int, daily_done: int) -> bool:
	var need := needs(kind, value)
	return need <= (daily_done if kind == "hair_color" else trophies)


## The look of the child's player: his choices over the base look (the
## player of his position), skipping anything not (or no longer) open.
static func merged(base: Dictionary, profile: Dictionary, trophies: int = 99, daily_done: int = 99) -> Dictionary:
	var look := base.duplicate()
	var chosen: Dictionary = profile.get("look", {})
	var choices := options()
	for kind: String in chosen:
		if not choices.has(kind):
			continue
		var value: Variant = chosen[kind]
		if kind == "skin":
			value = int(value)
		if value in (choices[kind] as Array) and is_open(kind, value, trophies, daily_done):
			look[kind] = value
	return look


## Number of trophies (and medals) the child has won.
static func earned(trophy_manager: TrophyManager) -> int:
	return (trophy_manager.data.get("earned", {}) as Dictionary).size()
