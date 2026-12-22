class_name CleanseEffect
extends Effect
## Takes every harmful status (Battle.HARMFUL: poison, weaken) off the target.


func apply(battle: Battle, _user: Combatant, target: Combatant, _move_context: MoveContext) -> void:
	for status in Battle.HARMFUL:
		battle.remove_status(target, status)
