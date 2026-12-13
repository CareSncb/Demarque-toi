class_name DecisionAnalyzer
extends RefCounted
## Judges the child's choices with the ball against the options the AI scores
## at the same moment (AIPlayerController.score_options: same lanes, same
## pressure, same values).
##
## A risk is not an error:
## - a pass is only "pass_blocked" when its lane was nearly closed AND a clearly
##   better, safe pass existed AND it was really intercepted. The same pass that
##   gets through is counted as a justified risk ("risk"), without a reproach;
## - a long shot is only "shot_too_far" when its chance was tiny, a good pass
##   existed and it did not go in;
## - losing the ball is only "keep_too_long" when an opponent was on the child
##   and a free teammate was available.
##
## on_event() returns verdicts {kind: "error" | "good" | "risk", code, t,
## ideal, snapshot}: `ideal` is where the better option was (the free teammate).

var state: MatchState
var ai: AIPlayerController
var engine: TacticalEngine
var cfg: AnalysisConfig
## Callable(ideal: Vector2) -> Dictionary giving a snapshot of the pitch.
var snapshot_maker: Callable

var _options: Array[Dictionary] = []
var _options_time := -100.0
var _pressure := 0.0
var _pending: Array[Dictionary] = []


func _init(manager: MatchManager, config: AnalysisConfig) -> void:
	state = manager.state
	ai = manager.ai
	engine = manager.engine
	cfg = config


## Remembers the options of the child `p` while he has the ball.
func watch_carrier(p: SimPlayer) -> void:
	_options = ai.score_options(p)
	_options_time = state.clock
	_pressure = engine.pressure_on(p)


## Reads one match event; returns the verdicts it settles (often none).
func on_event(e: Dictionary, child: SimPlayer) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if child == null:
		return out
	var type := String(e["type"])
	var by_child := int(e.get("player", -1)) == child.id
	if type == "pass" and by_child:
		_judge_pass(e, child, out)
	elif type == "shot" and by_child:
		_judge_shot(e, child, out)
	elif type == "tackle_won" and int(e.get("against", -1)) == child.id:
		_judge_loss(child, out)
	_settle(e, child, out)
	return out


func _fresh_options(child: SimPlayer) -> Array[Dictionary]:
	if state.clock - _options_time > 0.4:
		_options = ai.score_options(child)
		_options_time = state.clock
		_pressure = engine.pressure_on(child)
	return _options


func _best_pass(options: Array[Dictionary], skip_id: int) -> Dictionary:
	var best: Dictionary = {}
	for option in options:
		if option["kind"] != "pass" or int(option["to"]) == skip_id:
			continue
		if best.is_empty() or float(option["value"]) > float(best["value"]):
			best = option
	return best


func _judge_pass(e: Dictionary, child: SimPlayer, out: Array[Dictionary]) -> void:
	var options := _fresh_options(child)
	var lane := float(e.get("lane", 1.0))
	var to := int(e.get("to", -1))
	var chosen_value := -1.0
	var top := -INF
	for option in options:
		top = maxf(top, float(option["value"]))
		if option["kind"] == "pass" and int(option["to"]) == to:
			chosen_value = float(option["value"])
	var alternative := _best_pass(options, to)
	var better := not alternative.is_empty() \
		and float(alternative["success"]) >= cfg.t("good_alternative_success") \
		and float(alternative["value"]) - chosen_value >= cfg.t("decision_margin")
	if lane < cfg.t("bad_lane") and better:
		var mate := state.player(int(alternative["to"]))
		_pending.append({"code": "pass_blocked", "t": state.clock, "from": child.id,
			"ideal": mate.pos, "snapshot": _snap(mate.pos)})
	elif lane >= 0.7 and chosen_value >= top - cfg.t("decision_margin") * 0.5:
		_pending.append({"code": "pass", "good": true, "t": state.clock, "from": child.id})


func _judge_shot(e: Dictionary, child: SimPlayer, out: Array[Dictionary]) -> void:
	var options := _fresh_options(child)
	var at := Vector2(float(e.get("x", child.pos.x)), float(e.get("y", child.pos.y)))
	var quality: float = engine.shot_quality(at, child.team)["quality"]
	var shot_value := -1.0
	for option in options:
		if option["kind"] == "shot":
			shot_value = float(option["value"])
	var alternative := _best_pass(options, -1)
	var better := not alternative.is_empty() \
		and float(alternative["success"]) >= cfg.t("good_alternative_success") \
		and float(alternative["value"]) - shot_value >= cfg.t("decision_margin")
	if quality < cfg.t("bad_shot_quality") and better:
		var mate := state.player(int(alternative["to"]))
		_pending.append({"code": "shot_too_far", "t": state.clock, "from": child.id,
			"ideal": mate.pos, "snapshot": _snap(mate.pos)})
	elif quality >= 0.25:
		out.append({"kind": "good", "code": "shot", "t": state.clock})


func _judge_loss(child: SimPlayer, out: Array[Dictionary]) -> void:
	if state.clock - _options_time > 1.0:
		return
	var alternative := _best_pass(_options, -1)
	if alternative.is_empty() or _pressure < cfg.t("keep_too_long_pressure"):
		return
	# The pass must have been safe AND worth more than keeping the ball.
	var keep_value := 0.0
	for option in _options:
		if option["kind"] != "pass":
			keep_value = maxf(keep_value, float(option["value"]))
	if float(alternative["success"]) < cfg.t("good_alternative_success") or float(alternative["value"]) <= keep_value:
		return
	var mate := state.player(int(alternative["to"]))
	out.append({"kind": "error", "code": "keep_too_long", "t": state.clock,
		"ideal": mate.pos, "snapshot": _snap(mate.pos)})


## Settles waiting choices with the outcome of the play.
func _settle(e: Dictionary, child: SimPlayer, out: Array[Dictionary]) -> void:
	if _pending.is_empty():
		return
	var type := String(e["type"])
	var still: Array[Dictionary] = []
	for choice in _pending:
		var code := String(choice["code"])
		var done := false
		if code == "pass_blocked" or code == "pass":
			if type == "interception" and int(e.get("from", -1)) == child.id:
				done = true
				if code == "pass_blocked":
					out.append(_error(choice))
			elif type == "pass_complete" and int(e.get("player", -1)) == child.id:
				done = true
				out.append({"kind": "good" if code == "pass" else "risk", "code": "pass", "t": choice["t"]})
			elif type in ["pass_out", "restart", "goal", "shot"]:
				done = true
		elif code == "shot_too_far":
			if type == "goal":
				done = true
				out.append({"kind": "risk", "code": "shot", "t": choice["t"]})
			elif type in ["save", "shot_missed", "block", "restart", "possession_change", "recovery"]:
				done = true
				out.append(_error(choice))
		if not done and state.clock - float(choice["t"]) < 4.0:
			still.append(choice)
	_pending = still


func _error(choice: Dictionary) -> Dictionary:
	return {"kind": "error", "code": choice["code"], "t": choice["t"],
		"ideal": choice["ideal"], "snapshot": choice["snapshot"]}


func _snap(ideal: Vector2) -> Dictionary:
	return snapshot_maker.call(ideal) if snapshot_maker.is_valid() else {}
