class_name SituationReader
extends RefCounted
## Names the game situation the child is in, from the team phase and who has
## the ball. These are the situations A–E of the design, read live from the
## match (never scripted):
##   build_up        A  our defender or keeper has the ball
##   teammate_attack C  a teammate carries the ball further up
##   counter_attack  D  we have just won the ball back
##   ball_lost       B  we have just lost the ball
##   defending       E  an opponent carries the ball toward us
##   loose_ball         nobody has the ball
##   restart            the ball is out of play
##   on_ball            the child has the ball

const LETTERS := {
	"build_up": "A", "ball_lost": "B", "teammate_attack": "C",
	"counter_attack": "D", "defending": "E",
}


## Situation name for the child `p` (see the list above).
static func read(state: MatchState, brain: TeamBrain, p: SimPlayer) -> String:
	if not state.in_play():
		return "restart"
	var carrier := state.carrier()
	var window := state.cfg.t("transition_window")
	if carrier == null:
		# A pass on its way still belongs to the team that played it.
		var passer := state.player(int(state.pending_pass.get("from", -1)))
		if passer == null:
			return "loose_ball"
		carrier = passer
	elif carrier.id == p.id:
		return "on_ball"
	if carrier.team == p.team:
		if state.clock - brain.won_ball_at < window:
			return "counter_attack"
		if carrier.is_keeper or carrier.role == "DEF":
			return "build_up"
		return "teammate_attack"
	if state.clock - brain.lost_ball_at < window:
		return "ball_lost"
	return "defending"


## Family of a situation: "attack", "defence", or the situation itself. The
## child's reaction time starts again only when the family changes.
static func family(situation: String) -> String:
	if situation in ["build_up", "teammate_attack", "counter_attack"]:
		return "attack"
	if situation in ["ball_lost", "defending"]:
		return "defence"
	return situation
