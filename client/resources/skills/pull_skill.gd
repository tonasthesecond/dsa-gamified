class_name PullSkill
extends MoveSkill
## Pulls the knot `args[0]` places from the rope's head (0 is the head): hits the enemy tied to it and cuts the knot
## out. Past the end, or a knot whose enemy is already down, fizzles.



func _init() -> void:
	id = "pull"
	description = "Pull: args(k) pulls the knot k places from your rope's head (0 is the head), hitting whoever it is tied to and cutting the knot out. Past the end, or a knot whose enemy is down, fizzles."

func resolve(battle: Battle, user: Combatant, _targets: Array[Combatant], args: Array) -> Dictionary:
	var rope: Dictionary = user.kit.get("rope", {})
	var knots := RopeKit.order(rope)
	var index := int(args[0])
	if index < 0 or index >= knots.size():
		return {"fizzle": "the rope has %d knot%s, so there is no knot %d." % [
			knots.size(), "" if knots.size() == 1 else "s", index]}
	var target := battle.find(rope.nodes[knots[index]].target)
	if target == null or not target.is_alive():
		return {"fizzle": "knot %d is tied to %s, who is already down." % [index, rope.nodes[knots[index]].target]}
	return {"targets": [target] as Array[Combatant]}


func after(battle: Battle, user: Combatant, _landed: Array[Combatant], args: Array) -> void:
	battle.set_kit(user, "rope", RopeKit.removed(user.kit.rope, int(args[0])))
