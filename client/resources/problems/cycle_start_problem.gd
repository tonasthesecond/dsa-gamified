class_name CycleStartProblem
extends Problem
## The id of the node where the target's list loops back, the first node reached twice following
## `next` from head; null when the list ends. Null is an answer here, not a missing one.


func expected(_battle: Battle, _user: Combatant, target: Combatant) -> Variant:
	return CyclicListBody.walk(target.body_value).start


func position(_battle: Battle, _user: Combatant, target: Combatant) -> int:
	var walked := CyclicListBody.walk(target.body_value)
	return walked.order.find(walked.start) if walked.start != null else -1


## Right when the answer is the start's id, or null for a list that ends.
func is_correct(battle: Battle, user: Combatant, target: Combatant, answer: Variant) -> bool:
	var right: Variant = expected(battle, user, target)
	var given: Variant = normalized(answer)
	return typeof(given) == typeof(right) and given == right
