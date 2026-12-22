class_name PoisonEffect
extends StatusEffect
## Poisons the target: at each of the next `turns` turn starts it loses `percent` of a user stat (at least 1).

@export var stat: Stats.Stat = Stats.Stat.STRENGTH
@export var percent: int = 100


func status_id() -> String:
	return Battle.POISON


func amount(user: Combatant) -> int:
	return maxi(user.stats.scaled(stat, percent), 1)
