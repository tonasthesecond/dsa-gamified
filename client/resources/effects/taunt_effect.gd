class_name TauntEffect
extends StatusEffect
## Taunts with the target: while it lasts, the AIs aim their enemy moves at it.


func status_id() -> String:
	return Battle.TAUNT
