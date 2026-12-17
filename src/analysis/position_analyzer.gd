class_name PositionAnalyzer
extends RefCounted
## Judges where the child stands, with or without the ball, from the live match.
##
## How a place is judged:
## - TeamBrain gives the child the job the team needs right now (support, run,
##   press, cover, mark, hold the zone, chase, keeper): the job an AI teammate
##   would get in his place.
## - The ideal point is computed exactly like the AI computes its own target
##   (AIPlayerController.target_for), so it moves with the ball, the teammates
##   and the opponents. Nothing is a fixed coordinate.
## - Quality compares VALUES, not just distances: in attack, the value of the
##   child's spot (open lane, space, distance, progress, crowding) against the
##   best spot. A different spot that is nearly as good is not an error.
## - Another valid choice is accepted: a depth run instead of a support spot,
##   marking another free opponent, covering when a teammate already presses.
##
## assess() returns {judged, situation, job, ideal, zone, quality, issue,
## alt_job, mark_id, details}. `issue` is an error code of
## data/analysis_tuning.json > issues, or "" when the place is fine.

var state: MatchState
var engine: TacticalEngine
var ai: AIPlayerController
var brains: Array[TeamBrain] = []
var sim: SimConfig
var cfg: AnalysisConfig
var _last_ideal: Dictionary = {}


func _init(manager: MatchManager, config: AnalysisConfig) -> void:
	state = manager.state
	engine = manager.engine
	ai = manager.ai
	brains = manager.brains
	sim = manager.cfg
	cfg = config


## Judges the place of `p` now (see the class comment).
func assess(p: SimPlayer) -> Dictionary:
	var brain := brains[p.team]
	var situation := SituationReader.read(state, brain, p)
	var out := {"judged": false, "situation": situation, "job": p.job, "ideal": p.pos,
		"zone": 0.0, "quality": 1.0, "issue": "", "alt_job": "", "mark_id": -1, "details": {}}
	if situation == "restart" or situation == "on_ball" or p.job == "carry" or p.job == "take":
		return out
	out["judged"] = true
	match p.job:
		"support", "run":
			_support(p, brain, out)
		"press":
			_press(p, brain, out)
		"cover":
			_cover(p, out)
		"mark":
			_mark(p, brain, out)
		"shape":
			_shape(p, brain, out)
		"chase", "receive":
			_chase(p, out)
		"keeper":
			_keeper(p, out)
		_:
			out["judged"] = false
	if out["judged"] and situation == "ball_lost" and not p.is_keeper and p.job != "press":
		_recovery(p, out)
	# Already running to the right place: he is reacting, that is not an error.
	if out["judged"] and float(out["quality"]) < cfg.t("quality_ok") and p.job != "chase" \
			and _closing(p, out["ideal"]) >= cfg.t("closing_speed"):
		out["quality"] = cfg.t("quality_ok")
		out["on_the_way"] = true
	if float(out["quality"]) >= cfg.t("quality_ok"):
		out["issue"] = ""
	return out


## How good it would be for `p` to stand at `point` now (tactical challenges):
## the same judgement as assess(), with the player put there for a moment.
func judge_point(p: SimPlayer, point: Vector2) -> Dictionary:
	var saved_pos := p.pos
	var saved_vel := p.vel
	var saved_ideal := _last_ideal.duplicate()
	p.pos = point
	p.vel = Vector2.ZERO
	var a := assess(p)
	p.pos = saved_pos
	p.vel = saved_vel
	_last_ideal = saved_ideal
	return a


# --- Attack: offer a solution ------------------------------------------------

func _support(p: SimPlayer, brain: TeamBrain, out: Dictionary) -> void:
	var carrier := state.carrier()
	var from := carrier.pos if carrier != null else state.ball.pos
	var prev: Vector2 = _last_ideal.get(p.id, p.pos)
	var search := engine.support_search(p, from, brain.phase == "transition_attack", prev)
	var home: Vector2 = search["home"]
	var best_spot := engine.best_support_point(p, from, home, search["current"], search["min_ahead"])
	var ideal: Vector2 = best_spot["point"]
	_last_ideal[p.id] = ideal
	var best := engine.support_value(p, ideal, from, home)
	var mine := engine.support_value(p, p.pos, from, home)
	var gap: float = best["score"] - mine["score"]
	var quality := _band(gap, cfg.t("support_gap_ok"), cfg.t("support_gap_bad"))
	# First duty without the ball: the carrier must be able to see you. A closed
	# lane is never "fine" when an open spot exists, however far forward it is.
	var hidden := carrier != null and carrier.team == p.team \
		and float(mine["open"]) < cfg.t("hidden_open") \
		and float(best["open"]) - float(mine["open"]) > cfg.t("hidden_gain")
	if hidden:
		quality = minf(quality, cfg.t("quality_ok") - 0.15)
	# Counter-attack: staying behind the ball is not an offensive solution.
	var sign_x := state.attack_sign(p.team)
	var counter_behind := float(search["min_ahead"]) > -INF and (from.x - p.pos.x) * sign_x > cfg.t("recovery_ahead") \
		and p.vel.x * sign_x < cfg.t("closing_speed")
	if counter_behind:
		quality = minf(quality, cfg.t("quality_ok") - 0.15)
	# Too far for a pass a child can make, however free the space is.
	var far := carrier != null and carrier.team == p.team and p.pos.distance_to(from) > cfg.t("too_far_carrier") \
		and ideal.distance_to(from) < cfg.t("too_far_carrier")
	if far:
		quality = minf(quality, cfg.t("quality_ok") - 0.15)
	out["ideal"] = ideal
	out["zone"] = sim.t("support_grid_step") * 1.2
	out["details"] = {"mine": mine, "best": best, "gap": gap}
	# A depth run behind the opponents is a good answer too.
	var sign := state.attack_sign(p.team)
	# Rate the starting space independently of the team's requested route.
	var on_route := p.job == "run" and p.run_kind != ""
	if on_route or (carrier != null and carrier.assisted_by == p.id and p.job == "support"):
		var route: Vector2 = ai.target_for(p, brain, prev)["point"]
		out["ideal"] = route
		if _closing(p, route) >= cfg.t("closing_speed"):
			quality = maxf(quality, 0.9)
	var run := engine.run_point(p, from)
	if not run.is_empty():
		var run_point: Vector2 = run["point"]
		var running := _closing(p, run_point) >= cfg.t("closing_speed") and (p.pos.x - from.x) * sign > 0.0
		if p.pos.distance_to(run_point) < cfg.t("run_accept_distance") or running:
			if quality < 0.9:
				out["alt_job"] = "run" if p.job != "run" else ""
			quality = maxf(quality, 0.9)
		elif p.job == "run" and not on_route:
			out["ideal"] = run_point
	out["quality"] = quality
	if quality >= cfg.t("quality_ok"):
		return
	var situation: String = out["situation"]
	var dist := p.pos.distance_to(from)
	var behind := (p.pos.x - from.x) * sign < 0.0
	var forward_speed := p.vel.x * sign
	if situation == "counter_attack" and behind and forward_speed < cfg.t("closing_speed"):
		out["issue"] = "no_counter"
	elif carrier != null and carrier.team == p.team and dist < cfg.t("too_close_carrier"):
		out["issue"] = "too_close_carrier"
	elif float(mine["crowd"]) >= cfg.t("crowd_bad"):
		out["issue"] = "too_close_mate"
	elif hidden:
		out["issue"] = "hidden"
	elif far or dist > cfg.t("too_far_carrier"):
		out["issue"] = "too_far"
	else:
		out["issue"] = "better_spot"


# --- Defence: press, cover, mark, hold the zone ------------------------------

func _press(p: SimPlayer, brain: TeamBrain, out: Dictionary) -> void:
	var c := state.carrier()
	if c == null:
		out["judged"] = false
		return
	# A teammate is already on the ball: covering is the right answer then.
	for mate in state.teammates(p):
		if not mate.is_keeper and mate.pos.distance_to(c.pos) < cfg.t("double_press_distance"):
			_cover(p, out)
			out["alt_job"] = "cover"
			return
	var spot: Vector2 = ai.target_for(p, brain, p.pos)["point"]
	var quality := _band(p.pos.distance_to(spot), cfg.t("press_ok_distance"), cfg.t("press_bad_distance"))
	if _closing(p, spot) >= cfg.t("closing_speed"):
		quality = maxf(quality, 0.8)
	out["ideal"] = spot
	out["zone"] = cfg.t("press_ok_distance") * 0.6
	out["quality"] = quality
	out["mark_id"] = c.id
	out["issue"] = "not_pressing"


func _cover(p: SimPlayer, out: Dictionary) -> void:
	var c := state.carrier()
	if c == null:
		out["judged"] = false
		return
	var goal := state.own_goal(p.team)
	var to_goal := (goal - c.pos).normalized()
	var spot := engine.clamp_to_pitch(c.pos + to_goal * sim.t("cover_distance"), 0.5)
	if not p.traits.is_empty():
		spot = ai.cover_point(p, c)
	var quality := _band(p.pos.distance_to(spot), cfg.t("cover_ok_distance"), cfg.t("cover_bad_distance"))
	# Anywhere behind the presser, between the ball and our goal, also covers.
	var rel := p.pos - c.pos
	var depth := rel.dot(to_goal)
	var lateral := absf(rel.dot(to_goal.orthogonal()))
	if depth > 2.0 and depth < 7.5 and lateral < 3.0:
		quality = maxf(quality, 0.85)
	out["ideal"] = spot
	out["zone"] = cfg.t("cover_ok_distance") * 0.6
	out["quality"] = quality
	out["issue"] = "no_cover"
	if _double_press(p, c):
		out["quality"] = minf(quality, 0.2)
		out["issue"] = "double_press"


func _mark(p: SimPlayer, brain: TeamBrain, out: Dictionary) -> void:
	var o := state.player(p.mark_id)
	if o == null:
		_shape(p, brain, out)
		return
	# Judged against the AI's own marking spot: goal-side of the man, and closer
	# to the zone when the man is far from the ball (then he is not dangerous).
	var spot := ai.mark_spot(p)
	var quality := _band(p.pos.distance_to(spot), cfg.t("mark_ok_distance"), cfg.t("mark_bad_distance"))
	var dangerous := o.pos.distance_to(state.ball.pos) < sim.t("mark_release_distance")
	out["ideal"] = spot
	out["zone"] = cfg.t("mark_ok_distance") * 0.5
	out["mark_id"] = o.id
	if quality >= cfg.t("quality_ok"):
		if not dangerous or _goal_side(p, o):
			out["quality"] = quality
		else:
			out["quality"] = 0.45
			out["issue"] = "wrong_side"
		return
	# Marking another dangerous opponent that nobody marks is a good choice too.
	var other := _free_opponent_marked_by(p)
	if other != null:
		out["quality"] = 0.8
		out["alt_job"] = "mark"
		out["mark_id"] = other.id
		return
	out["quality"] = quality
	out["issue"] = "man_free" if dangerous else "left_zone"


func _shape(p: SimPlayer, brain: TeamBrain, out: Dictionary) -> void:
	var ideal: Vector2 = ai.target_for(p, brain, p.pos)["point"]
	var quality := _band(p.pos.distance_to(ideal), cfg.t("shape_ok_distance"), cfg.t("shape_bad_distance"))
	# When the opponents have the ball, staying up the pitch (in front of the
	# ball and of his zone) leaves the team short at the back.
	var c0 := state.carrier()
	if c0 != null and c0.team != p.team and _ahead_of(p, ideal) > cfg.t("recovery_ahead"):
		quality = minf(quality, 0.4)
	out["ideal"] = ideal
	out["zone"] = cfg.t("shape_ok_distance") * 0.5
	out["quality"] = quality
	out["issue"] = "left_zone"
	var c := state.carrier()
	if c != null and c.team != p.team and _double_press(p, c):
		out["quality"] = minf(quality, 0.2)
		out["issue"] = "double_press"


## After losing the ball: a player still ahead of the ball who is not coming
## back is the classic error of situation B.
func _recovery(p: SimPlayer, out: Dictionary) -> void:
	var sign := state.attack_sign(p.team)
	var ahead := _ahead_of(p, out["ideal"])
	var coming_back := -p.vel.x * sign
	if ahead > cfg.t("recovery_ahead") and coming_back < cfg.t("recovery_speed"):
		out["quality"] = minf(float(out["quality"]), 0.25)
		out["issue"] = "no_recovery"


# --- Loose ball and keeper ----------------------------------------------------

func _chase(p: SimPlayer, out: Dictionary) -> void:
	var point: Vector2 = engine.intercept(p)["point"]
	var closing := _closing(p, point)
	var quality := 1.0
	if p.job == "chase" and p.pos.distance_to(point) > cfg.t("chase_ok_distance") and closing < cfg.t("closing_speed"):
		quality = 0.3
	elif p.job == "receive" and closing < -1.0:
		quality = 0.4
	out["ideal"] = point
	out["zone"] = cfg.t("chase_ok_distance")
	out["quality"] = quality
	out["issue"] = "not_chasing"


func _keeper(p: SimPlayer, out: Dictionary) -> void:
	var ideal: Vector2 = ai.keeper_target(p)["point"]
	var ball_far := clampf(state.ball.pos.distance_to(state.own_goal(p.team)) / 20.0, 0.0, 1.0)
	var ok_distance := cfg.t("keeper_ok_distance") * (1.0 + ball_far)
	out["ideal"] = ideal
	out["zone"] = cfg.t("keeper_ok_distance") * 0.6
	out["quality"] = _band(p.pos.distance_to(ideal), ok_distance, cfg.t("keeper_bad_distance"))
	out["issue"] = "keeper_place"


# --- Helpers -------------------------------------------------------------------

## 1 when `value` <= ok, 0 when >= bad, linear between.
static func _band(value: float, ok: float, bad: float) -> float:
	return clampf(1.0 - (value - ok) / maxf(bad - ok, 0.01), 0.0, 1.0)


## How far (m) `p` is in front of both the ball and his recommended point,
## toward the opponents' goal (<= 0 when he is level or behind).
func _ahead_of(p: SimPlayer, ideal: Vector2) -> float:
	var sign := state.attack_sign(p.team)
	var front := maxf(state.ball.pos.x * sign, ideal.x * sign)
	return p.pos.x * sign - front


## Speed of `p` toward `point` (m/s, negative when moving away).
func _closing(p: SimPlayer, point: Vector2) -> float:
	var dir := point - p.pos
	if dir.length() < 0.01:
		return 0.0
	return p.vel.dot(dir.normalized())


## True when `p` stands between `o` and his own goal (with a small margin).
func _goal_side(p: SimPlayer, o: SimPlayer) -> bool:
	var sign := state.attack_sign(p.team)
	return (o.pos.x - p.pos.x) * sign >= -cfg.t("goal_side_margin")


## True when `p` and the team's presser are both on the carrier `c`.
func _double_press(p: SimPlayer, c: SimPlayer) -> bool:
	var near := cfg.t("double_press_distance")
	if p.pos.distance_to(c.pos) >= near:
		return false
	for mate in state.teammates(p):
		if not mate.is_keeper and mate.pos.distance_to(c.pos) < near and mate.job == "press":
			return true
	return false


## An opponent (not the carrier) that `p` marks well and no teammate marks.
func _free_opponent_marked_by(p: SimPlayer) -> SimPlayer:
	var carrier_id := state.carrier_id
	for o in state.outfield(1 - p.team):
		if o.id == carrier_id or o.id == p.mark_id:
			continue
		if p.pos.distance_to(o.pos) > cfg.t("mark_ok_distance") or not _goal_side(p, o):
			continue
		var taken := false
		for mate in state.teammates(p):
			if mate.pos.distance_to(o.pos) < cfg.t("mark_ok_distance"):
				taken = true
		if not taken:
			return o
	return null
