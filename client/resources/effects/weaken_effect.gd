class_name WeakenEffect
extends StatusEffect
## Weakens the target: its hits do `percent` less while it lasts.

@export var percent: int = 30


func status_id() -> String:
	return Battle.WEAKEN


func amount(_user: Combatant) -> int:
	return percent
