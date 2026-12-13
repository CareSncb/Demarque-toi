class_name ExerciseSession
extends RefCounted
## A series of short situations, without any graphics:
## - "learn": a lesson of the learning mode (situations in a fixed order, the
##   coach helps more: see the level's grace);
## - "train": a theme (attack, runs, defence, press, keeper) at the child's level;
## - "challenge": tactical challenges. Each situation plays a moment, then
##   freezes: the child has a limited time to touch where he goes (or, with the
##   ball, whom he passes to). Only the quality of the decision gives stars.
##
## Phases: "intro" (objective shown) -> "play" -> "result" -> next ... "done".
## Challenges: "intro" -> "lead_in" -> "decide" -> "outcome" -> "result".

signal phase_changed(phase: String)

var mode := "train"
var option := ""
var role := "LEFT"
var level_index := 0
var ids: Array[String] = []
var seeds: Array[int] = []
var index := 0
var phase := "intro"
var generator: SituationGenerator
var difficulty: Difficulty
var acfg: AnalysisConfig
var sim_cfg: SimConfig
## The situation being played.
var current: Dictionary = {}
var manager: MatchManager
var coach: EducationalFeedback
var recorder: ReplayRecorder
var tracker: SituationJudge.Tracker
## One result per situation (the best when replayed).
var results: Array[Dictionary] = []
## Challenge: time left to decide (real seconds), and what was chosen.
var decide_left := 0.0
var decision: Dictionary = {}

var _start_clock := 0.0
var _phase_until := 0.0
var _goal_point: Variant = null


## `ids_list` in order; `base_seed` makes every situation different.
func _init(session_mode: String, session_option: String, child_role: String, level: int,
		ids_list: Array[String], base_seed: int, levels: Difficulty = null) -> void:
	mode = session_mode
	option = session_option
	role = child_role
	difficulty = levels if levels != null else Difficulty.load_default()
	level_index = difficulty.clamp_index(level)
	generator = SituationGenerator.new(difficulty)
	ids = ids_list
	for i in ids.size():
		seeds.append(base_seed * 31 + i * 7919)
	sim_cfg = difficulty.sim_config(level_index)
	acfg = difficulty.analysis_config(level_index)


## The list of situations of a mode: a lesson, a theme, or challenges.
static func ids_for(generator_data: Dictionary, session_mode: String, session_option: String,
		child_role: String, base_seed: int) -> Array[String]:
	var out: Array[String] = []
	match session_mode:
		"learn":
			# The lesson's situations this position can play, repeated to keep its length.
			for lesson: Dictionary in generator_data["lessons"]:
				if String(lesson["id"]) == session_option:
					var playable: Array[String] = []
					for id: String in lesson["situations"]:
						if _playable(generator_data, id, child_role):
							playable.append(id)
					for i in (lesson["situations"] as Array).size():
						if not playable.is_empty():
							out.append(playable[i % playable.size()])
		"train":
			var pool: Array[String] = []
			for id: String in generator_data["themes"].get(session_option, []):
				if _playable(generator_data, id, child_role):
					pool.append(id)
			if pool.is_empty():
				return out
			var count := int(generator_data["training_length"])
			for i in count:
				out.append(String(pool[(base_seed + i) % pool.size()]))
		"challenge":
			var pool: Array[String] = []
			for entry: Dictionary in generator_data["situations"]:
				if child_role in (entry["roles"] as Array):
					pool.append(String(entry["id"]))
			var count := int(generator_data["challenge_length"])
			for i in count:
				out.append(pool[(base_seed * 7 + i * 5) % pool.size()])
	return out


## True when situation `id` can be played from `child_role`.
static func _playable(generator_data: Dictionary, id: String, child_role: String) -> bool:
	for entry: Dictionary in generator_data["situations"]:
		if String(entry["id"]) == id:
			return child_role in (entry["roles"] as Array)
	return false


## The lessons this position can play (in order).
static func lessons_for(generator_data: Dictionary, child_role: String) -> Array:
	var out: Array = []
	for lesson: Dictionary in generator_data["lessons"]:
		for id: String in lesson["situations"]:
			if _playable(generator_data, id, child_role):
				out.append(lesson)
				break
	return out


## The training themes this position can play.
static func themes_for(generator_data: Dictionary, child_role: String) -> Array[String]:
	var out: Array[String] = []
	for theme: String in generator_data["themes"]:
		for id: String in generator_data["themes"][theme]:
			if _playable(generator_data, id, child_role):
				out.append(theme)
				break
	return out


## Number of situations.
func count() -> int:
	return ids.size()


## Builds situation `index` (again, for a replay of the same one).
func prepare() -> void:
	current = generator.generate(ids[index], seeds[index], role, level_index)
	manager = MatchSnapshot.restore(current["snapshot"], sim_cfg)
	coach = EducationalFeedback.new(manager, acfg)
	coach.cards_enabled = false
	recorder = ReplayRecorder.new(acfg)
	tracker = SituationJudge.Tracker.new()
	_start_clock = manager.state.clock
	decision = {}
	_goal_point = null
	_set_phase("intro")


## The child is ready: the situation starts.
func begin() -> void:
	if mode == "challenge":
		_phase_until = _start_clock + float(generator.data["challenge_lead_in"])
		_set_phase("lead_in")
	else:
		_phase_until = _start_clock + float(current["duration"])
		_set_phase("play")


## True while the simulation moves (the screen steps it).
func running() -> bool:
	return phase in ["play", "lead_in", "outcome"]


## Game speed of this level (1 = real time).
func speed() -> float:
	return float(difficulty.level(level_index)["game_speed"])


## One simulation step (the screen sets the child's controller before, in "play").
func step(dt: float) -> void:
	if not running():
		return
	if phase == "outcome" and _goal_point != null:
		# The child's choice is carried out by his player.
		var child := manager.human()
		var gap: Vector2 = (_goal_point as Vector2) - child.pos
		manager.controller.set_move(gap.normalized() if gap.length() > 0.4 else Vector2.ZERO)
	recorder.before_step(manager)
	manager.step(dt)
	coach.step(dt)
	tracker.watch(manager, acfg.t("press_ok_distance"))
	var state := manager.state
	var over := state.clock >= _phase_until - 0.0001
	if phase == "play" and not over:
		over = _ended_early()
	if not over:
		return
	match phase:
		"lead_in":
			decide_left = float(difficulty.level(level_index)["decision_seconds"])
			_set_phase("decide")
		"play":
			_finish(SituationJudge.judge(current["spec"], manager, coach, tracker, generator.data["stars"]))
		"outcome":
			_finish(decision.duplicate())


## The situation is over before its time: a goal, the ball out, or the
## objective plainly reached or lost.
func _ended_early() -> bool:
	var state := manager.state
	if not state.in_play():
		return true
	for i in range(tracker.start_events, state.events.size()):
		var type := String(state.events[i]["type"])
		if type in ["goal", "shot"]:
			return true
	return false


## Challenge: real time passes while the child thinks (not slowed by the level).
func tick_decision(real_delta: float) -> void:
	if phase != "decide":
		return
	decide_left -= real_delta
	if decide_left <= 0.0:
		decide_left = 0.0
		_answer({"in_time": false, "quality": 0.0, "point": null, "kind": "timeout"})


## Challenge: the child touched `point` on the pitch.
func decide(point: Vector2) -> void:
	if phase != "decide":
		return
	var child := manager.human()
	var analyzer := coach.positions
	if manager.state.carrier_id == child.id:
		_answer(_judge_pass(child, point))
		return
	var now := analyzer.assess(child)
	var a: Dictionary
	if String(now["job"]) in ["chase", "receive"]:
		# A loose ball: the right answer is where to meet it (judged by distance,
		# a still picture cannot show who gets there first).
		a = now.duplicate()
		var dist := point.distance_to(now["ideal"])
		a["quality"] = clampf(1.0 - (dist - float(now["zone"])) / acfg.t("challenge_chase_range"), 0.0, 1.0)
		a["issue"] = "" if float(a["quality"]) >= acfg.t("quality_ok") else "not_chasing"
	else:
		a = analyzer.judge_point(child, point)
		# A challenge asks for the best spot: in attack the value gap is read more
		# strictly than during a match (a depth run stays a good answer).
		var details: Dictionary = a.get("details", {})
		if details.has("gap") and String(a.get("alt_job", "")) != "run":
			var strict := 1.0 - clampf((float(details["gap"]) - acfg.t("challenge_gap_ok")) / (acfg.t("challenge_gap_bad") - acfg.t("challenge_gap_ok")), 0.0, 1.0)
			a["quality"] = minf(float(a["quality"]), strict)
	_answer({"in_time": true, "quality": float(a["quality"]) if a["judged"] else 0.5, "point": point,
		"ideal": a["ideal"], "zone": a["zone"], "kind": "place", "issue": a["issue"]})


## With the ball ("à qui passer ?"): the chosen pass compared to the best pass
## the AI sees (its success and what it gains).
func _judge_pass(child: SimPlayer, point: Vector2) -> Dictionary:
	var best := -INF
	var best_target := point
	var values := {}
	for o in manager.ai.score_options(child):
		if String(o["kind"]) != "pass":
			continue
		values[int(o["to"])] = float(o["value"])
		if float(o["value"]) > best:
			best = float(o["value"])
			best_target = manager.state.player(int(o["to"])).pos
	var receiver: SimPlayer = null
	for mate in manager.state.teammates(child):
		if receiver == null or mate.pos.distance_to(point) < receiver.pos.distance_to(point):
			receiver = mate
	var chosen: float = values.get(receiver.id, best - 1.0) if receiver != null else best - 1.0
	var quality := 0.0 if best == -INF else clampf(1.0 - (best - chosen) / (acfg.t("decision_margin") * 2.0), 0.0, 1.0)
	return {"in_time": true, "quality": quality, "point": receiver.pos if receiver != null else point,
		"ideal": best_target, "zone": 1.2, "kind": "pass", "receiver": receiver.id if receiver != null else -1}

func _answer(answer: Dictionary) -> void:
	decision = answer
	decision["stars"] = SituationJudge.challenge_stars(float(answer["quality"]), bool(answer["in_time"]))
	decision["message"] = "modes.stars_%d" % int(decision["stars"]) if bool(answer["in_time"]) else "modes.too_late"
	var child := manager.human()
	if String(answer["kind"]) == "pass" and int(answer.get("receiver", -1)) >= 0:
		manager.controller.request_pass((answer["point"] as Vector2))
	elif answer["point"] != null:
		_goal_point = answer["point"]
	else:
		manager.controller.set_move(Vector2.ZERO)
	child.think_timer = 0.0
	_phase_until = manager.state.clock + float(generator.data["challenge_outcome"])
	_set_phase("outcome")


func _finish(result: Dictionary) -> void:
	result["id"] = String(current["id"])
	result["clip"] = recorder.clip(_start_clock, manager.state.clock)
	result["record"] = {"kind": "position", "code": _main_code(), "level": 1, "t": manager.state.clock,
		"since": _start_clock, "ideal": [0.0, 0.0]}
	if index < results.size():
		if int(result["stars"]) >= int(results[index]["stars"]):
			results[index] = result
	else:
		results.append(result)
	_set_phase("result")


## The error to explain for this situation: the last one the coach found, else
## the situation's own theme.
func _main_code() -> String:
	for i in range(coach.records.size() - 1, -1, -1):
		var r := coach.records[i]
		if String(r["kind"]) in ["position", "decision"]:
			return String(r["code"])
	return ""


## The result of the situation just played.
func last_result() -> Dictionary:
	return results[mini(index, results.size() - 1)] if not results.is_empty() else {}


## Next situation, or "done".
func next() -> void:
	index += 1
	if index >= ids.size():
		_set_phase("done")
	else:
		prepare()


## Plays the same situation again (same seed: same start).
func retry() -> void:
	prepare()


## Total stars of the series.
func total_stars() -> int:
	var total := 0
	for r in results:
		total += int(r["stars"])
	return total


func _set_phase(name: String) -> void:
	phase = name
	phase_changed.emit(name)
