class_name OtherMatches
extends RefCounted
## The other matches of a championship round, played step by step. In a thread
## they run to the end at once; in a web page (no threads) the match screen
## advances them a few steps each frame, keeping pace with the child's match.
## Same seeds, same steps: the results are the same either way.

var jobs: Array
var managers: Array[MatchManager] = []


func _init(round_jobs: Array) -> void:
	jobs = round_jobs
	for job: Dictionary in jobs:
		var m := MatchManager.new()
		m.setup(int(job["seed"]), "", job["cfg"])
		managers.append(m)


## Plays every match up to `clock` seconds, at most `max_steps` steps each.
func advance_to(clock: float, max_steps: int) -> void:
	for m in managers:
		var dt := m.cfg.t("fixed_dt")
		var steps := 0
		while steps < max_steps and not m.state.finished and m.state.clock < clock:
			m.step(dt)
			steps += 1


## True once every match is over.
func done() -> bool:
	for m in managers:
		if not m.state.finished:
			return false
	return true


## Plays what is left and returns the results. Empty if `cancel.stop` is set.
func finish(cancel: Dictionary = {}) -> Array:
	var results: Array = []
	for i in managers.size():
		var m := managers[i]
		var dt := m.cfg.t("fixed_dt")
		var steps := 0
		while not m.state.finished:
			m.step(dt)
			steps += 1
			if steps % 300 == 0 and bool(cancel.get("stop", false)):
				return []
		var job: Dictionary = jobs[i]
		results.append({"home": job["home"], "away": job["away"], "score": [int(m.state.score[0]), int(m.state.score[1])],
			"players": Championship.player_counts(m.state, {0: String(job["home"]), 1: String(job["away"])})})
	return results
