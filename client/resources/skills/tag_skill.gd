class_name TagSkill
extends MoveSkill
## Ties a new knot to the target at the tail of the user's rope; a target already on the rope fizzles.



func _init() -> void:
	id = "tag"
	description = "Tag: ties a new knot to the target at the tail of your rope. Tagging someone already on it fizzles."

func resolve(_battle: Battle, user: Combatant, targets: Array[Combatant], _args: Array) -> Dictionary:
	var rope: Dictionary = user.kit.get("rope", {})
	for knot: String in RopeKit.order(rope):
		if rope.nodes[knot].target == targets[0].id:
			return {"fizzle": "%s is already on the rope, at %s." % [targets[0].id, knot]}
	return {"targets": targets}


func after(battle: Battle, user: Combatant, landed: Array[Combatant], _args: Array) -> void:
	battle.set_kit(user, "rope", RopeKit.appended(user.kit.rope, landed[0].id))
