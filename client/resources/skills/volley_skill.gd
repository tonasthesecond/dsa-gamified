class_name VolleySkill
extends MoveSkill
## Arrows land in the order named while each target has at least the hp of the one before; the first one out of
## order stops the volley. Judged on hp before any arrow lands.



func _init() -> void:
	id = "volley"
	description = "Volley: arrows land in the order you name them while each target has at least the hp of the one before. The first one out of order stops the volley."

func resolve(_battle: Battle, _user: Combatant, targets: Array[Combatant], _args: Array) -> Dictionary:
	var landed: Array[Combatant] = []
	for target in targets:
		if not landed.is_empty() and target.hp < landed[-1].hp:
			return {"targets": landed, "why": "%s has %d hp, less than %s's %d before it: the volley stops." % [
				target.id, target.hp, landed[-1].id, landed[-1].hp]}
		landed.append(target)
	return {"targets": landed}
