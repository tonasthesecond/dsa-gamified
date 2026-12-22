class_name MoveSkill
extends Resource
## A move's own question, about its user's kit or its targets: it picks what the move lands on, or fizzles it.

## What the student's code reads to tell skills apart, such as "volley".
@export var id: String = ""
@export_multiline var description: String = ""


## Returns {"targets": [Combatant]} for what the move lands on, with "why" when it lands on fewer than were
## named, or {"fizzle": why} when it does nothing. `targets` are the legal ones named; `args` the move's input.
func resolve(_battle: Battle, _user: Combatant, targets: Array[Combatant], _args: Array) -> Dictionary:
	return {"targets": targets}


## Runs after the move landed on `landed`: changes the user's kit through Battle.set_kit.
func after(_battle: Battle, _user: Combatant, _landed: Array[Combatant], _args: Array) -> void:
	pass
