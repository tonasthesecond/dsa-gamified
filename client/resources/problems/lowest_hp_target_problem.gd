class_name LowestHpTargetProblem
extends Problem
## Right when the target has the least hp of the user's living opponents; ties all count.


func takes_answer() -> bool:
	return false


## One right target: the id of the first opponent in turn order with the least hp.
func expected(battle: Battle, user: Combatant, _target: Combatant) -> Variant:
	var lowest: Combatant = null
	for unit in battle.turn_order():
		if unit.side != user.side and (lowest == null or unit.hp < lowest.hp):
			lowest = unit
	return lowest.id if lowest else null


func is_correct(battle: Battle, user: Combatant, target: Combatant, _answer: Variant) -> bool:
	for unit in battle.turn_order():
		if unit.side != user.side and unit.hp < target.hp:
			return false
	return true
