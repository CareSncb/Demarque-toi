class_name EducationalFeedback
extends RefCounted
## The coach: turns the analyzers' findings into corrections a 7-year-old can
## use, at the rhythm of the game. No graphics here: it emits signals that the
## match screen draws.
##
## Rhythm, so the match is not interrupted every five seconds:
## - an error must last (`grace` per error, after a reaction allowance each time
##   the situation changes) before anything is shown: the child gets time to
##   react on his own;
## - level 1 (small placement error): a circle on the ground at the right place,
##   an arrow and a 2–3 word prompt, the game goes on. The full sentence only
##   when the same error comes back several times;
## - level 2 (wrong tactical decision): the same, plus the full sentence, at most
##   one sentence every `text_min_gap` seconds;
## - level 3 (the error directly hurt the team: his man scored, nobody came back
##   and the opponents shot...): kept for the next time the ball is out of play,
##   where a card shows the situation from above, the place he should have
##   taken, and why. At most one card every `card_min_gap` seconds.
## - when the child fixes his place by himself after a hint: a short praise.
##
## Every finding is kept in `records` (with a snapshot of all positions) and
## counted in `stats`, for the statistics, the replay and the parent area.

## {} hides the hint; else {ideal, zone, code, level, mark_id}.
signal hint_changed(hint: Dictionary)
## kind: "prompt" (2-3 words), "explain" (full sentence), "praise".
signal message(text: String, level: int, kind: String)
## {record, text, consequence}: show at a stoppage, pausing the game.
signal card_requested(card: Dictionary)

var manager: MatchManager
var state: MatchState
var cfg: AnalysisConfig
var positions: PositionAnalyzer
var decisions: DecisionAnalyzer
## Texts: Callable(key: String) -> String (GameData.text in the game).
var texts: Callable
var records: Array[Dictionary] = []
var stats := {
	"judged_seconds": 0.0, "good_seconds": 0.0, "by_situation": {},
	"good_moves": 0, "errors": {"1": 0, "2": 0, "3": 0},
	"decisions_good": 0, "risks_ok": 0, "cards": 0,
	"replays": 0, "replays_fixed": 0, "good_moves_by": {},
}
var last_assessment: Dictionary = {}
## False in a replayed situation: no correction card there.
var cards_enabled := true

var _timer := 0.0
var _context := ""
var _context_since := 0.0
var _current: Dictionary = {}
var _hint_on := false
var _hint_since := -100.0
var _last_hint_at := -100.0
var _last_text_at := -100.0
var _last_card_at := -100.0
var _last_praise_at := -100.0
var _last_good_decision_at := -100.0
var _repeats: Dictionary = {}
var _cards: Array[Dictionary] = []
var _events_seen := 0


func _init(match_manager: MatchManager, config: AnalysisConfig = null) -> void:
	manager = match_manager
	state = match_manager.state
	cfg = config if config != null else AnalysisConfig.load_default()
	positions = PositionAnalyzer.new(match_manager, cfg)
	decisions = DecisionAnalyzer.new(match_manager, cfg)
	decisions.snapshot_maker = snapshot
	texts = func(key: String) -> String: return key


## Call after every MatchManager.step(dt).
func step(dt: float) -> void:
	_read_events()
	if not state.in_play():
		_show_waiting_card()
	_timer -= dt
	if _timer > 0.0:
		return
	_timer = cfg.t("analysis_interval")
	var p := manager.human()
	# Before the child touches the controls his player is on autopilot: the
	# AI's choices are not his, so they are not judged.
	if p == null or not manager.controller.active:
		_drop_current()
		return
	if state.carrier_id == p.id:
		decisions.watch_carrier(p)
	var a := positions.assess(p)
	last_assessment = a
	if not a["judged"]:
		_drop_current()
		return
	# The reaction time starts again when the game situation changes (ball won,
	# lost, loose...), not at every small change of job inside it.
	var context := SituationReader.family(String(a["situation"]))
	if context != _context:
		_context = context
		_context_since = state.clock
	# The time to react after the situation changes is not counted either way.
	if state.clock - _context_since >= cfg.t("reaction_allowance"):
		_count(a, cfg.t("analysis_interval"))
	var code := String(a["issue"])
	if code.is_empty():
		_resolve(p)
		return
	if _current.is_empty():
		_current = {"code": code, "since": state.clock, "raised": false, "situation": String(a["situation"])}
	elif String(_current["code"]) != code:
		# Still badly placed, for another reason: the same bad moment goes on.
		_current["code"] = code
	var rule := cfg.issue(code)
	var start := maxf(float(_current["since"]), _context_since + cfg.t("reaction_allowance"))
	if not _current["raised"]:
		if state.clock - start >= float(rule["grace"]):
			_raise(code, int(rule["level"]), a, p)
	elif _hint_on:
		if state.clock - _hint_since > cfg.t("hint_max_seconds"):
			_hide_hint()
		else:
			hint_changed.emit({"ideal": a["ideal"], "zone": a["zone"], "code": code,
				"level": int(_current["record"]["level"]), "mark_id": a["mark_id"]})


## A situation played again from a card: result from ReplaySession.result().
func note_replay(record: Dictionary, result: Dictionary) -> void:
	stats["replays"] = int(stats["replays"]) + 1
	var fixed: bool = result["success"]
	if fixed:
		stats["replays_fixed"] = int(stats["replays_fixed"]) + 1
	record["replayed"] = int(record.get("replayed", 0)) + 1
	record["fixed_in_replay"] = bool(record.get("fixed_in_replay", false)) or fixed


## Positions of everyone now, plus the recommended point: kept with each finding
## so it can be drawn later (correction card, parent area). Plain numbers only.
func snapshot(ideal: Vector2) -> Dictionary:
	var players: Array = []
	for q in state.players:
		players.append({"id": q.id, "team": q.team, "x": q.pos.x, "y": q.pos.y,
			"human": q.is_human, "keeper": q.is_keeper})
	return {"t": state.clock, "ball": [state.ball.pos.x, state.ball.pos.y],
		"players": players, "ideal": [ideal.x, ideal.y], "attack_sign": state.attack_sign(0)}


## Share of judged time spent well placed (0..1), overall or for one situation.
func time_in_zone(situation: String = "") -> float:
	if situation.is_empty():
		return float(stats["good_seconds"]) / maxf(float(stats["judged_seconds"]), 0.001)
	var pair: Array = stats["by_situation"].get(situation, [0.0, 0.0])
	return float(pair[1]) / maxf(float(pair[0]), 0.001)


# --- Placement findings --------------------------------------------------------

func _raise(code: String, level: int, a: Dictionary, p: SimPlayer) -> void:
	var record := _record("position", code, level, a["ideal"], a)
	record["zone"] = a["zone"]
	record["mark_id"] = a["mark_id"]
	# When the bad moment began: the replay starts a little before.
	record["since"] = float(_current["since"])
	_current["raised"] = true
	_current["record"] = record
	_repeats[code] = int(_repeats.get(code, 0)) + 1
	if level >= 2 or state.clock - _last_hint_at >= cfg.t("hint_cooldown"):
		_show_hint(a, code, level)
	var wants_sentence := level >= 2 or int(_repeats[code]) >= int(cfg.t("level1_text_after_repeats"))
	if wants_sentence and state.clock - _last_text_at >= cfg.t("text_min_gap"):
		_last_text_at = state.clock
		message.emit(_text("coach.issues.%s.long" % code), level, "explain")
	elif _hint_on:
		message.emit(_text("coach.issues.%s.short" % code), level, "prompt")


func _resolve(p: SimPlayer) -> void:
	if _current.is_empty():
		return
	var moving := p.vel.length() > 1.0
	if moving and state.clock - float(_current["since"]) >= cfg.t("reaction_allowance"):
		# He fixed a real error himself: a relevant move without the ball.
		stats["good_moves"] = int(stats["good_moves"]) + 1
		var by: Dictionary = stats["good_moves_by"]
		var where := String(_current.get("situation", ""))
		by[where] = int(by.get(where, 0)) + 1
	var was_hinted: bool = _current.get("raised", false) and _hint_on
	if was_hinted and moving and state.clock - _hint_since <= cfg.t("hint_max_seconds") + cfg.t("praise_window") \
			and state.clock - _last_praise_at >= cfg.t("praise_cooldown"):
		var code := String(_current["code"])
		var praise := _text("coach.issues.%s.praise" % code)
		if not praise.is_empty():
			_last_praise_at = state.clock
			message.emit(praise, 0, "praise")
			records.append({"kind": "good_move", "code": code, "t": state.clock, "level": 0})
	_hide_hint()
	_current = {}


func _drop_current() -> void:
	_hide_hint()
	_current = {}
	_context = ""


func _show_hint(a: Dictionary, code: String, level: int) -> void:
	_hint_on = true
	_hint_since = state.clock
	_last_hint_at = state.clock
	hint_changed.emit({"ideal": a["ideal"], "zone": a["zone"], "code": code, "level": level,
		"mark_id": a["mark_id"]})


func _hide_hint() -> void:
	if _hint_on:
		_hint_on = false
		hint_changed.emit({})


# --- Decisions with the ball and consequences -----------------------------------

func _read_events() -> void:
	var p := manager.human()
	while _events_seen < state.events.size():
		var e: Dictionary = state.events[_events_seen]
		_events_seen += 1
		if p == null:
			continue
		if manager.controller.active and e.type == "combination" and p.id in e.participants and state.clock - _last_praise_at >= cfg.t("praise_cooldown"):
			_last_praise_at = state.clock
			message.emit(_text("combinations." + String(e.kind)), 0, "praise")
		if manager.controller.active:
			for verdict in decisions.on_event(e, p):
				_on_verdict(verdict)
		_check_consequences(e, p)


func _on_verdict(v: Dictionary) -> void:
	var kind := String(v["kind"])
	if kind == "risk":
		stats["risks_ok"] = int(stats["risks_ok"]) + 1
		records.append({"kind": "risk", "code": v["code"], "t": v["t"], "level": 0})
		return
	if kind == "good":
		stats["decisions_good"] = int(stats["decisions_good"]) + 1
		records.append({"kind": "good_decision", "code": v["code"], "t": v["t"], "level": 0})
		if state.clock - _last_good_decision_at >= cfg.t("good_decision_praise_cooldown") \
				and state.clock - _last_praise_at >= cfg.t("praise_cooldown") * 0.5:
			_last_good_decision_at = state.clock
			_last_praise_at = state.clock
			message.emit(_text("coach.good_decisions.%s" % v["code"]), 0, "praise")
		return
	var code := String(v["code"])
	var level := int(cfg.issue(code)["level"])
	var record := _record("decision", code, level, v["ideal"], {"situation": "on_ball", "job": "carry"})
	if not (v.get("snapshot", {}) as Dictionary).is_empty():
		record["snapshot"] = v["snapshot"]
	if state.clock - _last_text_at >= cfg.t("text_min_gap") * 0.5:
		_last_text_at = state.clock
		message.emit(_text("coach.issues.%s.long" % code), level, "explain")


## Upgrades a recent finding to level 3 when the play it allowed happened.
func _check_consequences(e: Dictionary, p: SimPlayer) -> void:
	var type := String(e["type"])
	var team := int(e.get("team", -1))
	if team == p.team or team < 0:
		return
	var actor := int(e.get("player", -1))
	var window := cfg.t("consequence_window")
	for record in records:
		if not record.has("consequences") or int(record["level"]) >= 3:
			continue
		if state.clock - float(record["t"]) > window:
			continue
		var tag := ""
		for wanted: String in record["consequences"]:
			var mark := int(record.get("mark_id", -1))
			match wanted:
				"shot", "goal", "dribble_beat":
					if type == wanted:
						tag = wanted
				"man_shot":
					if type == "shot" and actor == mark:
						tag = wanted
				"man_goal":
					if type == "goal" and actor == mark:
						tag = wanted
				"man_received":
					if type == "pass_complete" and int(e.get("to", -1)) == mark:
						tag = wanted
				"recovery_lost":
					if type in ["recovery", "possession_change", "interception"]:
						tag = wanted
			if not tag.is_empty():
				break
		if tag.is_empty():
			continue
		stats["errors"][str(record["level"])] = int(stats["errors"][str(record["level"])]) - 1
		record["level"] = 3
		record["consequence"] = tag
		record["consequence_t"] = state.clock
		stats["errors"]["3"] = int(stats["errors"]["3"]) + 1
		_cards.append({"record": record, "queued_at": state.clock})
		return


func _show_waiting_card() -> void:
	if not cards_enabled:
		_cards.clear()
		return
	while not _cards.is_empty():
		var card: Dictionary = _cards.pop_front()
		var record: Dictionary = card["record"]
		var text := _text("coach.issues.%s.long" % record["code"])
		var consequence := _text("coach.consequences.%s" % record["consequence"])
		var stale := state.clock - float(card["queued_at"]) > 20.0
		if not stale and state.clock - _last_card_at >= cfg.t("card_min_gap"):
			_last_card_at = state.clock
			stats["cards"] = int(stats["cards"]) + 1
			card_requested.emit({"record": record, "text": text, "consequence": consequence})
			_cards.clear()
			return
		if state.clock - _last_text_at >= cfg.t("text_min_gap") * 0.5:
			_last_text_at = state.clock
			message.emit("%s %s" % [text, consequence], 3, "explain")


# --- Bookkeeping -------------------------------------------------------------------

func _record(kind: String, code: String, level: int, ideal: Vector2, a: Dictionary) -> Dictionary:
	var p := manager.human()
	var record := {"kind": kind, "code": code, "level": level, "t": state.clock,
		"situation": a.get("situation", ""), "job": a.get("job", ""),
		"child": [p.pos.x, p.pos.y], "ideal": [ideal.x, ideal.y],
		"consequences": cfg.issue(code)["consequences"], "consequence": "",
		"snapshot": snapshot(ideal)}
	records.append(record)
	stats["errors"][str(level)] = int(stats["errors"][str(level)]) + 1
	return record


func _count(a: Dictionary, seconds: float) -> void:
	var good := float(a["quality"]) >= cfg.t("quality_ok")
	stats["judged_seconds"] = float(stats["judged_seconds"]) + seconds
	if good:
		stats["good_seconds"] = float(stats["good_seconds"]) + seconds
	var by: Dictionary = stats["by_situation"]
	var pair: Array = by.get(a["situation"], [0.0, 0.0])
	pair[0] = float(pair[0]) + seconds
	if good:
		pair[1] = float(pair[1]) + seconds
	by[a["situation"]] = pair


func _text(key: String) -> String:
	return String(texts.call(key))
