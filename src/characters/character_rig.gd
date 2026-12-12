extends Node3D
class_name CharacterRig
## The visual side of a footballer: body, face, hair, kit and animations.
## PlayerCharacter decides WHAT happens (state machine); a rig decides HOW it
## looks. The manga rig (step 3) extends this class; tests use a recording rig.
##
## Every method has a harmless default so a rig only overrides what it supports.

## Anchor names a rig can report for effects and camera framing.
const ANCHORS: Array[String] = ["head", "chest", "right_foot", "left_foot", "ball_carry"]

## Build or recolour the body from the player's look and team kit.
func apply_look(_player: PlayerData, _team: TeamData) -> void:
	pass

## Start the animation for `state_name` (a PlayerCharacter.State key in lower
## case, e.g. "shot"), cross-fading over `blend_seconds`. A one-shot action is
## stretched to last `duration` seconds (0 = natural length). `clip_name`
## replaces the state's default clip (techniques use their own animation).
func play_state(_state_name: String, _blend_seconds: float, _duration: float = 0.0, _clip_name: String = "") -> void:
	pass

## Fraction (0-1) of an action clip at which the ball is touched.
func contact_fraction(_clip: String) -> float:
	return 0.5

## Blend idle, jog and sprint from 0.0 (standing) to 1.0 (top speed).
func set_locomotion(_speed_ratio: float) -> void:
	pass

## Show a facial expression name (neutral, focused, fierce, joy, sad, shout...).
func set_expression(_expression: String) -> void:
	pass

## World position of an anchor; the rig origin when the rig has no such anchor.
func anchor_position(_anchor: String) -> Vector3:
	return global_position
