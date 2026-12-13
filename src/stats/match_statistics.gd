class_name MatchStatistics
extends RefCounted
## The child's statistics for one match, from what really happened:
## - the match's event log (passes, controls, dribbles, shots, interceptions,
##   recoveries, tackles), counted only while the child was playing himself
##   (on autopilot his player's actions are the AI's, not his);
## - the coach (time well placed, by situation; good moves; errors; decisions);
## - what this class watches itself: the child's reaction after the ball is won
##   or lost (transitions), his runs (appels), and where he was (heat map).
## Then a tactical score out of 100 on six axes. A score without enough
## observations is -1 (shown as "—"), never made up.
##
## Call watch() after every MatchManager.step() and EducationalFeedback.step().

const PATH := "res://data/stats_tuning.json"
## The six axes of the tactical score, in display order.
const AXES := ["placement", "vision", "defence", "off_ball", "quick", "team"]

var tuning: Dictionary = {}
## Counts of the child's own actions (see summary()).
var counts := {
	"passes": 0, "passes_ok": 0, "controls": 0, "miscontrols": 0, "dribbles": 0,
	"shots": 0, "goals": 0, "interceptions": 0, "recoveries": 0, "tackles": 0, "saves": 0,
	"runs": 0, "runs_received": 0,
}
## Reactions to transitions: [{kind: "attack"|"defence", t, reaction (-1 = none)}].
var transitions: Array[Dictionary] = []
## Where the child stood: heat_cols x heat_rows cells, counted every heat_interval.
var heat := PackedInt32Array()
## Seconds the child played himself.
var played_seconds := 0.0

var _events_seen := 0
var _heat_timer := 0.0
var _possession := -1
var _pending: Dictionary = {}
var _last_assessment: Dictionary = {}
var _in_run := false
var _last_run_end := -100.0
var _last_run_t := -100.0
var _run_counted := false


func _init(data: Dictionary = {}) -> void:
	tuning = data
	if tuning.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		tuning = parsed if parsed is Dictionary else {}
	heat.resize(int(t("heat_cols")) * int(t("heat_rows")))


## A tuning number.
func t(key: String) -> float:
	if not tuning.has(key):
		push_error("MatchStatistics: missing tuning '%s'" % key)
		return 0.0
	return float(tuning[key])


## Watches one step of the match.
func watch(manager: MatchManager, coach: EducationalFeedback) -> void:
	var state := manager.state
	var child := manager.human()
	if child == null:
		return
	var dt := manager.cfg.t("fixed_dt")
	var playing := manager.controller.active
	if playing and state.in_play():
		played_seconds += dt
	_read_events(state, child, playing)
	_heat_timer -= dt
	if _heat_timer <= 0.0 and state.in_play():
		_heat_timer = t("heat_interval")
		_add_heat(state, child.pos)
	_watch_transition(state, child, playing)
	# A new assessment from the coach (5 times a second).
	var a := coach.last_assessment
	if not is_same(a, _last_assessment):
		_last_assessment = a
		if playing and not a.is_empty():
			_on_assessment(state, child, a, coach.cfg.t("quality_ok"))


func _read_events(state: MatchState, child: SimPlayer, playing: bool) -> void:
	while _events_seen < state.events.size():
		var e: Dictionary = state.events[_events_seen]
		_events_seen += 1
		if not playing or int(e["player"]) != child.id:
			continue
		match String(e["type"]):
			"pass":
				counts["passes"] += 1
			"pass_complete":
				counts["passes_ok"] += 1
			"control":
				counts["controls"] += 1
				_check_run_received(float(e["t"]))
			"miscontrol":
				counts["miscontrols"] += 1
			"dribble_beat":
				# Beating a defender while running with the ball (standing still
				# and shielding is not a dribble).
				if child.vel.length() >= t("dribble_min_speed"):
					counts["dribbles"] += 1
			"shot":
				counts["shots"] += 1
			"goal":
				if not bool(e.get("own_goal", false)) and int(e["team"]) == child.team:
					counts["goals"] += 1
					# A ball that goes in off him (a deflection, a pass) is a shot on target too.
					counts["shots"] = maxi(int(counts["shots"]), int(counts["goals"]))
			"interception":
				counts["interceptions"] += 1
			"recovery":
				counts["recoveries"] += 1
			"tackle_won":
				counts["tackles"] += 1
			"save":
				counts["saves"] += 1


func _add_heat(state: MatchState, pos: Vector2) -> void:
	var cols := int(t("heat_cols"))
	var rows := int(t("heat_rows"))
	# Always drawn as the child's team attacking to the right: after the
	# change of ends the pitch is turned round, so the left side stays the left.
	var sign := state.attack_sign(0)
	var cx := clampi(int((pos.x * sign / state.cfg.length + 0.5) * cols), 0, cols - 1)
	var cy := clampi(int((pos.y * sign / state.cfg.width + 0.5) * rows), 0, rows - 1)
	heat[cy * cols + cx] += 1


## Ball won or lost while the child plays: how long until he moves toward his
## new place? (Already well placed at the first look: nothing to react to, not
## counted. Standing still while badly placed: no reaction.)
func _watch_transition(state: MatchState, child: SimPlayer, playing: bool) -> void:
	if not state.in_play():
		_possession = -1
		return
	if _possession >= 0 and state.possession_team != _possession:
		if not _pending.is_empty():
			# The ball changed hands again before he could react: not counted.
			_pending = {}
		if playing and not child.is_keeper:
			_pending = {"kind": "attack" if state.possession_team == child.team else "defence",
				"t": state.clock, "reaction": -1.0}
	_possession = state.possession_team
	if not _pending.is_empty() and state.clock - float(_pending["t"]) > t("transition_window"):
		transitions.append(_pending)
		_pending = {}


func _on_assessment(state: MatchState, child: SimPlayer, a: Dictionary, quality_ok: float) -> void:
	if not _pending.is_empty() and bool(a.get("judged", false)):
		var since := state.clock - float(_pending["t"])
		if since >= t("transition_ignore"):
			var good := float(a["quality"]) >= quality_ok
			var ideal: Vector2 = a.get("ideal", child.pos)
			var to_ideal := ideal - child.pos
			var closing := to_ideal.length() > 0.5 and child.vel.dot(to_ideal.normalized()) >= t("closing_speed")
			if good and not bool(_pending.get("looked", false)):
				_pending = {}
			elif closing:
				_pending["reaction"] = since
				transitions.append(_pending)
				_pending = {}
			else:
				_pending["looked"] = true
	# A run (appel): the coach sees a depth run, and he sprints forward.
	var forward := child.vel.x * state.attack_sign(child.team)
	var running := (String(a.get("job", "")) == "run" or String(a.get("alt_job", "")) == "run") \
		and forward >= t("run_speed")
	if running and not _in_run and state.clock - _last_run_end >= t("run_gap"):
		counts["runs"] += 1
		_run_counted = false
	if running:
		_last_run_t = state.clock
	elif _in_run:
		_last_run_end = state.clock
	_in_run = running


func _check_run_received(at: float) -> void:
	if not _run_counted and at - _last_run_t <= t("run_receive_window"):
		counts["runs_received"] += 1
		_run_counted = true


## Everything about the match, as plain data (saved in the history):
## {counts, coach, transitions, tactical, overall, heat, errors, played_seconds}.
func summary(coach: EducationalFeedback) -> Dictionary:
	var cs: Dictionary = coach.stats
	var position_errors := {"1": 0, "2": 0, "3": 0}
	var decision_errors := 0
	var crowd_errors := 0
	var errors: Array = []
	var defence_moves := 0
	var moves_by: Dictionary = cs.get("good_moves_by", {})
	for name: String in tuning["defence_situations"]:
		defence_moves += int(moves_by.get(name, 0))
	for r in coach.records:
		var kind := String(r.get("kind", ""))
		if kind not in ["position", "decision"]:
			continue
		var level := str(int(r["level"]))
		if kind == "position":
			position_errors[level] = int(position_errors[level]) + 1
		else:
			decision_errors += 1
		if String(r["code"]) in (tuning["crowd_codes"] as Array):
			crowd_errors += 1
		var at: Array = r.get("child", [0.0, 0.0])
		var ideal: Array = r.get("ideal", at)
		var snap: Dictionary = r.get("snapshot", {})
		# sign: turn x and y by it so the child's team attacks to the right.
		errors.append({"kind": kind, "code": r["code"], "level": int(r["level"]), "t": float(r["t"]),
			"situation": r.get("situation", ""), "x": float(at[0]), "y": float(at[1]),
			"ideal": [_round(float(ideal[0])), _round(float(ideal[1]))],
			"sign": float(snap.get("attack_sign", 1.0)), "snapshot": compact_snapshot(snap)})
	var coach_part := {
		"judged_seconds": float(cs["judged_seconds"]), "good_seconds": float(cs["good_seconds"]),
		"by_situation": (cs["by_situation"] as Dictionary).duplicate(true),
		"good_moves": int(cs["good_moves"]), "decisions_good": int(cs["decisions_good"]),
		"risks_ok": int(cs["risks_ok"]), "position_errors": position_errors,
		"decision_errors": decision_errors, "crowd_errors": crowd_errors,
		"replays": int(cs["replays"]), "replays_fixed": int(cs["replays_fixed"]),
		"good_moves_defence": defence_moves,
	}
	var trans := {"attack": [0, 0], "defence": [0, 0], "reaction_total": 0.0, "reactions": 0}
	for tr in transitions:
		var pair: Array = trans[tr["kind"]]
		pair[0] += 1
		var reaction := float(tr["reaction"])
		if reaction >= 0.0:
			trans["reaction_total"] = float(trans["reaction_total"]) + reaction
			trans["reactions"] = int(trans["reactions"]) + 1
			if reaction <= t("reaction_good_seconds"):
				pair[1] += 1
	var out := {
		"counts": counts.duplicate(), "coach": coach_part, "transitions": trans,
		"heat": Array(heat), "heat_cols": int(t("heat_cols")), "heat_rows": int(t("heat_rows")),
		"errors": errors, "played_seconds": played_seconds,
	}
	out["tactical"] = tactical(out, tuning)
	out["overall"] = overall(out["tactical"])
	return out


## The six scores out of 100 (-1 = not enough seen) from a summary's data.
## A coach snapshot made small enough for the history (positions to 0.1 m):
## same shape as EducationalFeedback.snapshot(), so SituationDiagram draws it.
static func compact_snapshot(snap: Dictionary) -> Dictionary:
	if snap.is_empty():
		return {}
	var players: Array = []
	for p: Dictionary in snap.get("players", []):
		players.append({"id": int(p["id"]), "team": int(p["team"]), "x": _round(float(p["x"])),
			"y": _round(float(p["y"])), "human": bool(p.get("human", false)), "keeper": bool(p.get("keeper", false))})
	var ball: Array = snap.get("ball", [0.0, 0.0])
	var ideal: Array = snap.get("ideal", [])
	var out := {"t": _round(float(snap.get("t", 0.0))), "ball": [_round(float(ball[0])), _round(float(ball[1]))],
		"players": players, "attack_sign": float(snap.get("attack_sign", 1.0))}
	if ideal.size() == 2:
		out["ideal"] = [_round(float(ideal[0])), _round(float(ideal[1]))]
	return out


static func _round(value: float) -> float:
	return snappedf(value, 0.1)


static func tactical(s: Dictionary, tune: Dictionary) -> Dictionary:
	var c: Dictionary = s["counts"]
	var k: Dictionary = s["coach"]
	var tr: Dictionary = s["transitions"]
	var out := {}
	var judged := float(k["judged_seconds"])
	# Placement: share of the judged time well placed.
	out["placement"] = roundi(100.0 * float(k["good_seconds"]) / judged) if judged >= float(tune["min_judged_seconds"]) else -1
	# Vision: passes that arrive, and good choices with the ball.
	var passes := int(c["passes"])
	var choices_good := int(k["decisions_good"]) + int(k["risks_ok"])
	var choices := choices_good + int(k["decision_errors"])
	var parts: Array[float] = []
	if passes >= int(tune["min_passes_for_ratio"]):
		parts.append(float(c["passes_ok"]) / passes)
	if choices > 0:
		parts.append(float(choices_good) / choices)
	out["vision"] = roundi(100.0 * _mean(parts)) if passes + choices >= int(tune["min_ball_actions"]) and not parts.is_empty() else -1
	# Defence and moves without the ball: well placed in those situations, plus actions.
	var side := func(names: Array) -> Array:
		var total := 0.0
		var good := 0.0
		for name: String in names:
			var pair: Array = (k["by_situation"] as Dictionary).get(name, [0.0, 0.0])
			total += float(pair[0])
			good += float(pair[1])
		return [total, good]
	var defence: Array = side.call(tune["defence_situations"])
	if float(defence[0]) >= float(tune["min_side_seconds"]):
		var actions := int(c["interceptions"]) + int(c["recoveries"]) + int(c["tackles"])
		var bonus := minf(actions * float(tune["defence_action_bonus"]), float(tune["defence_bonus_max"]))
		out["defence"] = mini(100, roundi(100.0 * float(defence[1]) / float(defence[0]) + bonus))
	else:
		out["defence"] = -1
	var attack: Array = side.call(tune["attack_situations"])
	if float(attack[0]) >= float(tune["min_side_seconds"]):
		var moves := int(k["good_moves"]) + int(c["runs"])
		var bonus := minf(moves * float(tune["move_bonus"]), float(tune["move_bonus_max"]))
		out["off_ball"] = mini(100, roundi(100.0 * float(attack[1]) / float(attack[0]) + bonus))
	else:
		out["off_ball"] = -1
	# Quick decisions: reacting in time when the ball is won or lost.
	var total_tr := int((tr["attack"] as Array)[0]) + int((tr["defence"] as Array)[0])
	var good_tr := int((tr["attack"] as Array)[1]) + int((tr["defence"] as Array)[1])
	out["quick"] = roundi(100.0 * good_tr / total_tr) if total_tr >= int(tune["min_transitions"]) else -1
	# Team play: being a solution for the teammates (well placed in attack),
	# passing to them, and not crowding the same space.
	if float(attack[0]) >= float(tune["min_side_seconds"]):
		var solution := float(attack[1]) / float(attack[0])
		var crowd := minf(1.0, float(k["crowd_errors"]) / float(tune["crowd_errors_full"])) * float(tune["crowd_penalty"])
		var w := float(tune["team_pass_weight"])
		var value := solution
		if passes >= int(tune["min_passes_for_ratio"]):
			value = w * float(c["passes_ok"]) / passes + (1.0 - w) * solution
		out["team"] = roundi(100.0 * value * (1.0 - crowd))
	else:
		out["team"] = -1
	return out


## Mean of the known scores (-1 when none is known).
static func overall(scores: Dictionary) -> int:
	var known: Array[float] = []
	for axis: String in AXES:
		if int(scores.get(axis, -1)) >= 0:
			known.append(float(scores[axis]))
	return roundi(_mean(known)) if not known.is_empty() else -1


static func _mean(values: Array[float]) -> float:
	var total := 0.0
	for v in values:
		total += v
	return total / maxf(values.size(), 1.0)
