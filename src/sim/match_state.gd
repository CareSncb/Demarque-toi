class_name MatchState
extends RefCounted
## Everything that describes a match at one instant: players, ball, possession,
## score, clock, restart and the event log. No logic beyond simple queries.

var cfg: SimConfig
var players: Array[SimPlayer] = []
var ball := BallPhysics.new()
## Id of the player who has the ball at his feet, or -1 when it is loose.
var carrier_id := -1
## Team that last controlled the ball (possession), and the last toucher.
var possession_team := 0
var last_touch_team := -1
var last_touch_id := -1
var score: Array[int] = [0, 0]
## Match clock in seconds (running clock) and the half being played (1-based).
var clock := 0.0
var half := 1
var finished := false
## Restart in progress (empty while the ball is in play):
## {kind, team, spot, timer, taker}.
var restart: Dictionary = {}
## Pass or shot travelling: {from, team, target_id, time} / {from, team, time}.
var pending_pass: Dictionary = {}
var pending_shot: Dictionary = {}
## Every event: {t, type, team, player, ...}.
var events: Array[Dictionary] = []
## Events that happened before this state was restored from a snapshot (their
## log is not copied): events_before + events.size() is the count so far.
var events_before := 0
var rng := RandomNumberGenerator.new()
var tick := 0


## +1 when `team` attacks toward +x, -1 otherwise.
func attack_sign(team: int) -> float:
	return 1.0 if team == 0 else -1.0


## Centre of the goal `team` attacks.
func opp_goal(team: int) -> Vector2:
	return Vector2(attack_sign(team) * cfg.half_length, 0.0)


## Centre of the goal `team` defends.
func own_goal(team: int) -> Vector2:
	return -opp_goal(team)


## The player with that id, or null.
func player(id: int) -> SimPlayer:
	if id >= 0 and id < players.size():
		return players[id]
	return null


## The ball carrier, or null when the ball is loose.
func carrier() -> SimPlayer:
	return player(carrier_id)


## The keeper of `team`.
func keeper(team: int) -> SimPlayer:
	for p in players:
		if p.team == team and p.is_keeper:
			return p
	return null


## All players of `team`.
func team_players(team: int) -> Array[SimPlayer]:
	var list: Array[SimPlayer] = []
	for p in players:
		if p.team == team:
			list.append(p)
	return list


## Field players (no keeper) of `team`.
func outfield(team: int) -> Array[SimPlayer]:
	var list: Array[SimPlayer] = []
	for p in players:
		if p.team == team and not p.is_keeper:
			list.append(p)
	return list


## Teammates of `p` (without `p`).
func teammates(p: SimPlayer) -> Array[SimPlayer]:
	var list: Array[SimPlayer] = []
	for other in players:
		if other.team == p.team and other.id != p.id:
			list.append(other)
	return list


## True when `point` is inside the keeper area of the goal `team` defends.
func in_own_area(team: int, point: Vector2) -> bool:
	var goal := own_goal(team)
	return absf(point.x - goal.x) <= cfg.area_depth and absf(point.y) <= cfg.area_width * 0.5


## Fraction 0..1 of the way from `team`'s own goal line to the opposing goal line.
func progress_of(team: int, point: Vector2) -> float:
	return clampf((point.x * attack_sign(team) + cfg.half_length) / cfg.length, 0.0, 1.0)


## True while the ball is in play.
func in_play() -> bool:
	return restart.is_empty() and not finished


## Appends an event to the log.
func log_event(type: String, team: int, player_id: int, data: Dictionary = {}) -> void:
	var entry := {"t": snappedf(clock, 0.01), "type": type, "team": team, "player": player_id}
	entry.merge(data)
	events.append(entry)


## Events of one type.
func events_of(type: String) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for e in events:
		if e["type"] == type:
			list.append(e)
	return list


## A number that changes when any position changes (determinism checks).
func state_hash() -> int:
	var parts: PackedStringArray = []
	for p in players:
		parts.append("%.3f,%.3f" % [p.pos.x, p.pos.y])
	parts.append("%.3f,%.3f,%.3f" % [ball.pos.x, ball.pos.y, ball.height])
	parts.append("%d-%d-%d" % [score[0], score[1], events_before + events.size()])
	return ",".join(parts).hash()
