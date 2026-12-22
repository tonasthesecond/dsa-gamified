class_name TargetIndexProblem
extends Problem
## The position of the body's `target` in its sorted `values`, counting from 0.


func expected(_battle: Battle, _user: Combatant, target: Combatant) -> Variant:
	var found := target.body_values()
	return found.find(target.body_value.get("target")) if not found.is_empty() else null


func position(_battle: Battle, user: Combatant, target: Combatant) -> int:
	var answer: Variant = expected(null, user, target)
	return answer if answer != null else -1
