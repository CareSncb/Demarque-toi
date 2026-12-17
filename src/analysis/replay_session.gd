class_name ReplaySession
extends RefCounted
## One situation played again from a clip, in a separate match: the real match
## is never touched.
##
## Modes:
## - "watch": what really happened (the child's recorded inputs), shown slowly
##   with the better place on the ground;
## - "solution": the same moment, but the child's player does what the coach
##   recommends (the team AI drives him); the other nine react to it;
## - "play": the child plays the moment again himself. At the end, result()
##   says whether he fixed the error.

## Emitted every analysis tick in watch/solution: the better place now.
signal guide_changed(guide: Dictionary)

var mode := "watch"
var record: Dictionary
var manager: MatchManager
var coach: EducationalFeedback
var cfg: AnalysisConfig
var t_from := 0.0
var t_end := 0.0

var _inputs: Array = []
var _step := 0
var _guide_timer := 0.0
## The ball has been in play during this replay (a restart at the start does not end it).
var _played := false
## Seconds the child had the ball while playing it again.
var _with_ball := 0.0


## `clip` from ReplayRecorder.clip_for(record).
func _init(clip: Dictionary, replay_mode: String, error_record: Dictionary,
		config: AnalysisConfig = null, sim_config: SimConfig = null) -> void:
	mode = replay_mode
	record = error_record
	cfg = config if config != null else AnalysisConfig.load_default()
	manager = MatchSnapshot.restore(clip["start"], sim_config)
	_inputs = clip["inputs"]
	t_from = float(clip["t_from"])
	var dt := manager.cfg.t("fixed_dt")
	t_end = float(clip["t_to"])
	if mode == "watch" or mode == "goal":
		t_end = minf(t_end, t_from + _inputs.size() * dt)
	coach = EducationalFeedback.new(manager, cfg)
	coach.cards_enabled = false
	match mode:
		"solution":
			manager.controller.restore({"move": Vector2.ZERO, "active": false, "pass": null, "shoot": false, "tackle": false})
		"play":
			manager.controller.restore({"move": Vector2.ZERO, "active": true, "pass": null, "shoot": false, "tackle": false})


## Speed at which this mode is shown (1 = real time).
func speed() -> float:
	if mode == "goal":
		return cfg.t("replay_goal_speed")
	return cfg.t("replay_play_speed") if mode == "play" else cfg.t("replay_watch_speed")


## One simulation step. In "play" the screen sets the controller before.
func step(dt: float) -> void:
	if finished():
		return
	if (mode == "watch" or mode == "goal") and _step < _inputs.size():
		manager.controller.restore(_inputs[_step])
	_step += 1
	manager.step(dt)
	if manager.state.in_play():
		_played = true
	if mode == "play":
		coach.step(dt)
		var child := manager.human()
		if child != null and manager.state.carrier_id == child.id:
			_with_ball += dt
	elif mode == "watch" or mode == "solution":
		_guide_timer -= dt
		if _guide_timer <= 0.0:
			_guide_timer = cfg.t("analysis_interval")
			_emit_guide()


## True once the moment is over (or the ball went out while replaying it).
func finished() -> bool:
	var state := manager.state
	if state.clock >= t_end - 0.0001 or state.finished:
		return true
	# Playing it again: a goal or the ball leaving the pitch ends the situation,
	# once the moment of the error is reached (a restart before it is played out).
	var moment := maxf(t_from + 1.0, float(record.get("t", t_from)))
	return mode == "play" and _played and not state.in_play() and state.clock > moment


## For "play": {success, good_ratio, judged, same_error}.
func result() -> Dictionary:
	var stats := coach.stats
	var judged := float(stats["judged_seconds"])
	var ratio := float(stats["good_seconds"]) / judged if judged > 0.0 else 1.0
	var same := false
	for r in coach.records:
		if String(r["kind"]) in ["position", "decision"] and int(r["level"]) >= 1:
			if String(r["code"]) == String(record["code"]) or int(r["level"]) >= 2:
				same = true
	# A child who got the ball is barely judged on placement: no error is enough.
	var had_ball := judged < cfg.t("replay_min_judged") and _with_ball >= cfg.t("replay_min_with_ball")
	var success := not same and judged > 0.0 and (ratio >= cfg.t("replay_success_quality") or had_ball)
	if judged <= 0.0:
		success = not same and had_ball
	return {"success": success, "good_ratio": ratio, "judged": judged, "same_error": same}


func _emit_guide() -> void:
	var p := manager.human()
	if p == null:
		return
	var a := coach.positions.assess(p)
	if not a["judged"]:
		# With the ball (a decision error): around the error, show the free teammate.
		var t := float(record.get("t", -100.0))
		var clock := manager.state.clock
		if String(record.get("kind", "")) == "decision" and clock > t - 2.5 and clock < t + 0.5:
			var ideal: Array = record["ideal"]
			guide_changed.emit({"ideal": Vector2(float(ideal[0]), float(ideal[1])), "zone": 1.0, "code": "", "level": 0, "mark_id": -1})
		else:
			guide_changed.emit({})
		return
	guide_changed.emit({"ideal": a["ideal"], "zone": a["zone"], "code": "", "level": 0, "mark_id": a["mark_id"]})
