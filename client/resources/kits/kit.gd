class_name Kit
extends Resource
## A unit's own resources for its skills, such as mana or a rope; the student reads it as "kit" in the state.

## What the student's code reads to tell kits apart, such as "mana".
@export var id: String = ""
@export_multiline var description: String = ""


## Returns this unit's kit for a new battle as JSON-like data, drawn only from `battle.rng`.
func generate(_battle: Battle, _unit: Combatant) -> Dictionary:
	return {}


## Returns the kit as it is at the start of a turn, such as with a point of mana back; `kit` is a copy.
func tick(_battle: Battle, _unit: Combatant, kit: Dictionary) -> Dictionary:
	return kit
