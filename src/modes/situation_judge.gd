class_name SituationJudge
extends RefCounted
## Gives 0 to 3 stars to a played situation, from what really happened:
## - the time the coach judged the child well placed (after his reaction time);
## - the situation's objective, read from the match events and positions
##   (received the ball, the team won it back, no shot conceded, pressed the
##   carrier, got behind the last defender, completed a pass...);
## - the errors the coach found (a level-2 error costs a star, a level-3 error
##   or a goal conceded caps the result at one star).

## Watches one situation while it is played; call watch() after every step.
class Tracker:
	extends RefCounted
	var start_events := 0
	var reached_carrier := false
	var behind_line := false
	var child_ahead_of_ball := false

	func watch(manager: MatchManager, press_ok: float) -> void:
		var state := manager.state
		var child := manager.human()
		if child == null:
			return
		var own := state.attack_sign(child.team)
		var c := state.carrier()
		if c != null and c.team != child.team and child.pos.distance_to(c.pos) <= press_ok:
			reached_carrier = true
		var deepest := -INF
		for o in state.outfield(1 - child.team):
			deepest = maxf(deepest, o.pos.x * own)
		if child.pos.x * own > deepest + 0.3:
			behind_line = true
		if child.pos.x * own > state.ball.pos.x * own + 1.0:
			child_ahead_of_ball = true


## {stars, objective_met, good_ratio, judged, errors2, errors3, conceded, message}
## for a situation that has just ended.
static func judge(rule: Dictionary, manager: MatchManager, coach: EducationalFeedback,
		tracker: Tracker, settings: Dictionary) -> Dictionary:
	var state := manager.state
	var child := manager.human()
	var events: Array[Dictionary] = []
	for i in range(tracker.start_events, state.events.size()):
		events.append(state.events[i])
	var mine := child.team
	var received := false
	var team_shot := false
	var shot_against := false
	var conceded := false
	var won_back := false
	var first_control := -1
	var passed_ok := false
	var lost_it := false
	for e in events:
		var type := String(e["type"])
		var team := int(e.get("team", -1))
		match type:
			"pass_complete":
				if int(e.get("to", -1)) == child.id:
					received = true
				if int(e.get("player", -1)) == child.id:
					passed_ok = true
			"shot":
				if team == mine:
					team_shot = true
				else:
					shot_against = true
			"goal":
				if team != mine:
					conceded = true
				else:
					team_shot = true
			"recovery", "interception", "possession_change":
				if team == mine:
					won_back = true
				elif int(e.get("from", -1)) == child.id:
					lost_it = true
			"tackle_won":
				if team != mine and int(e.get("against", -1)) == child.id:
					lost_it = true
			"control":
				if first_control < 0:
					first_control = team
	if state.carrier_id >= 0 and state.carrier().team != mine and state.possession_team != mine:
		# The ball is with the opponents at the end.
		if String(rule["objective"]) == "pass":
			lost_it = true
	var met := false
	match String(rule["objective"]):
		"support":
			met = received or (state.possession_team == mine and not won_back_by_them(events, mine))
		"counter":
			met = team_shot or received or tracker.child_ahead_of_ball
		"run":
			met = tracker.behind_line or received
		"recover":
			met = won_back or not shot_against
		"defend":
			met = not shot_against and not conceded
		"press":
			met = tracker.reached_carrier or won_back
		"win_ball":
			met = first_control == mine
		"pass":
			met = passed_ok and not lost_it
		"keeper":
			met = not conceded
	var stats := coach.stats
	var judged := float(stats["judged_seconds"])
	var ratio := float(stats["good_seconds"]) / judged if judged > 0.0 else 0.0
	var errors2 := 0
	var errors3 := 0
	for r in coach.records:
		if String(r["kind"]) in ["position", "decision"]:
			if int(r["level"]) >= 3:
				errors3 += 1
			elif int(r["level"]) == 2:
				errors2 += 1
	var place_stars := 1
	if judged >= float(settings["min_judged"]):
		place_stars = 2 if ratio >= float(settings["good_ratio_two"]) else (1 if ratio >= float(settings["good_ratio_one"]) else 0)
	elif int(stats["decisions_good"]) > 0:
		place_stars = 2
	var stars := place_stars + (1 if met else 0)
	if errors2 > 0:
		stars -= 1
	if errors3 > 0 or conceded:
		stars = mini(stars, 1)
	stars = clampi(stars, 0, 3)
	return {"stars": stars, "objective_met": met, "good_ratio": ratio, "judged": judged,
		"errors2": errors2, "errors3": errors3, "conceded": conceded,
		"message": "modes.stars_%d" % stars}


static func won_back_by_them(events: Array[Dictionary], mine: int) -> bool:
	for e in events:
		if String(e["type"]) in ["interception", "possession_change", "recovery"] and int(e.get("team", -1)) != mine:
			return true
	return false


## Stars of a challenge answer: only the quality of the decision counts, not
## how fast it was given (a good decision in time is a good decision).
static func challenge_stars(quality: float, in_time: bool) -> int:
	if not in_time:
		return 0
	if quality >= 0.85:
		return 3
	if quality >= 0.6:
		return 2
	if quality >= 0.35:
		return 1
	return 0
