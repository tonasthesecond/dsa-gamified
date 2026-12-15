class_name StatusEffect
extends Effect
## Puts a status on the target for `turns` turn starts, replacing one it already has; a subclass names
## the status and its amount.

## Turn starts it lasts: 2 is the rest of this turn and all of the next.
@export var turns: int = 2


## The status id, one of Battle's (POISON, WEAKEN, TAUNT).
func status_id() -> String:
	return ""


## The status's amount, from the user.
func amount(_user: Combatant) -> int:
	return 0


func apply(battle: Battle, user: Combatant, target: Combatant, _move_context: MoveContext) -> void:
	battle.add_status(target, status_id(), turns, amount(user))
