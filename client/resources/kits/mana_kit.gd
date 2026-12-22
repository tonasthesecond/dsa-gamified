class_name ManaKit
extends Kit
## A number that moves cost and that comes back each turn: {"mana": 2, "maxMana": 6}.

@export var start: int = 2
@export var maximum: int = 6
## Mana back at the start of each turn, up to `maximum`.
@export var regen: int = 1



func _init() -> void:
	id = "mana"
	description = "Mana: a number your moves spend, back by 1 each turn up to maxMana. A move that costs more than you have fizzles."

func generate(_battle: Battle, _unit: Combatant) -> Dictionary:
	return {"mana": start, "maxMana": maximum}


func tick(_battle: Battle, _unit: Combatant, kit: Dictionary) -> Dictionary:
	kit.mana = mini(int(kit.get("mana", 0)) + regen, int(kit.get("maxMana", maximum)))
	return kit
