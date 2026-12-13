class_name ParentGate
extends RefCounted
## The 4-digit code that protects the parent / coach area.
## The code is never stored: only a salted SHA-256 fingerprint, in
## user://parent.json. With no file the code is the default one (0000), which the
## parent area asks to change. After `max_failures` wrong codes in a row the gate
## stays shut for `lock_seconds` (also after the game is restarted).
## The current time is passed in, so tests never wait.

const DEFAULT_PATH := "user://parent.json"

## Where the fingerprint is stored (tests point it elsewhere).
var path := DEFAULT_PATH
## Values from data/parent.json.
var tuning: Dictionary

var _data: Dictionary = {}


func _init(data: Dictionary = {}) -> void:
	tuning = data if not data.is_empty() else GameData.read("parent.json")
	_data = {}


func _load() -> void:
	if _data.is_empty():
		_data = SaveSystem.read_json(path)


func _save() -> Error:
	return SaveSystem.write_json(path, _data)


## True when `code` has the right shape (exactly `pin_digits` digits).
func is_valid_pin(code: String) -> bool:
	if code.length() != int(tuning["pin_digits"]):
		return false
	for c in code:
		if c < "0" or c > "9":
			return false
	return true


## True while the code is still the default one.
func is_default() -> bool:
	_load()
	return String(_data.get("hash", "")).is_empty()


## Seconds before a new try is allowed (0 when it is allowed now).
func locked_for(now: float) -> float:
	_load()
	return maxf(0.0, float(_data.get("locked_until", 0.0)) - now)


## Checks a code typed at time `now` (seconds). Returns {ok, locked_for, left}:
## left = tries before the gate shuts for a while.
func check(code: String, now: float) -> Dictionary:
	_load()
	var wait := locked_for(now)
	if wait > 0.0:
		return {"ok": false, "locked_for": wait, "left": 0}
	if _matches(code):
		if int(_data.get("failures", 0)) != 0 or _data.has("locked_until"):
			_data["failures"] = 0
			_data.erase("locked_until")
			_save()
		return {"ok": true, "locked_for": 0.0, "left": int(tuning["max_failures"])}
	var failures := int(_data.get("failures", 0)) + 1
	var left := int(tuning["max_failures"]) - failures
	if left <= 0:
		_data["locked_until"] = now + float(tuning["lock_seconds"])
		failures = 0
		left = 0
	_data["failures"] = failures
	_save()
	return {"ok": false, "locked_for": locked_for(now), "left": left}


## Replaces the code (the parent is already inside the area). Returns OK, or
## ERR_INVALID_PARAMETER when `new_code` is not made of `pin_digits` digits.
func change(new_code: String) -> Error:
	if not is_valid_pin(new_code):
		return ERR_INVALID_PARAMETER
	_load()
	var salt := _new_salt()
	_data["salt"] = salt
	_data["hash"] = _fingerprint(salt, new_code)
	_data["failures"] = 0
	_data.erase("locked_until")
	return _save()


func _matches(code: String) -> bool:
	if not is_valid_pin(code):
		return false
	var stored := String(_data.get("hash", ""))
	if stored.is_empty():
		return code == String(tuning["default_pin"])
	return _fingerprint(String(_data.get("salt", "")), code) == stored


static func _fingerprint(salt: String, code: String) -> String:
	return (salt + ":" + code).sha256_text()


static func _new_salt() -> String:
	var crypto := Crypto.new()
	return crypto.generate_random_bytes(16).hex_encode()
