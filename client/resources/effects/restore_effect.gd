class_name RestoreEffect
extends Effect
## Gives back `amount` of `key` in the user's kit, such as mana, up to the kit's `max` key ("maxMana") if it has one.

@export var key: String = "mana"
@export var amount: int = 2


func apply(battle: Battle, user: Combatant, _target: Combatant, _move_context: MoveContext) -> void:
	var cap_key := "max" + key.capitalize().replace(" ", "")
	var now := int(user.kit.get(key, 0)) + amount
	if user.kit.has(cap_key):
		now = mini(now, int(user.kit[cap_key]))
	battle.set_kit(user, key, now)
