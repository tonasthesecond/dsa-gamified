class_name Tactic
extends Resource
## One line of a unit's playbook for TacticsController: a move, who it aims at, and when it holds.

## FIRST: the first opponent in turn order; WEAKEST: the opponent (or, for an ally move, the ally) with the
## least hp. A taunting opponent comes before either.
enum Aim { FIRST, WEAKEST }

@export var move: Move
@export var aim: Aim = Aim.FIRST
## Holds only on turns that are a multiple of this: 3 is turns 3, 6, 9...; 1 is every turn.
@export var every: int = 1
## Holds only while the unit's hp is under this percent of its max; 0 for any hp.
@export var hp_under: int = 0


## Returns true when this tactic may be picked for `unit` on `turn`.
func holds(unit: Combatant, turn: int) -> bool:
	if move == null or unit.find_move(move.id) == null:
		return false
	if every > 1 and turn % every != 0:
		return false
	if hp_under > 0 and unit.hp * 100 >= unit.max_hp * hp_under:
		return false
	return true
