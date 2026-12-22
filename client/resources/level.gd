class_name Level
extends Resource
## A battle as data: sides, seed and turn limit.

## Its file name in content/levels/; set by Content.
@export var id: String = ""
## Shown on the overworld and the battle screen.
@export var title: String = ""
## What the player reads before the first submit: the goal and what is new here.
@export_multiline var briefing: String = ""
## The code the editor opens with before the player has a draft, a .java in data/starters/; empty for CodePanel's.
@export_file("*.java") var starter_code: String = ""
@export var rng_seed: int = 0
@export var max_turns: int = 20
@export var player_side: int = 0
## Moves every unit gets after its own, such as pass and block.
@export var shared_moves: Array[Move] = []
## Side order breaks speed ties.
@export var sides: Array[LevelSide] = []
## Questions on top of the units' crits, judged on every move the player's side aims at an enemy.
@export var rules: Array[LevelRule] = []
## Ask the student's party() who fights, from the roster; the player side's units are the party when it says null.
@export var pick_party: bool = false
## The most the party's wages may add up to; -1 for no limit.
@export var budget: int = -1
## A recruit's trial: winning adds this recruit to the roster.
@export var recruits: String = ""


## Builds a Battle ready to run; `context` is handed to the controllers.
func create_battle(context: Dictionary = {}) -> Battle:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var battle_sides: Array[BattleSide] = []
	for index in sides.size():
		var spec: LevelSide = sides[index]
		var units: Array[Combatant] = []
		for slot in spec.units:
			var max_hp := slot.unit.stats.hp
			if slot.bonus_max_hp > 0:
				max_hp += rng.randi_range(0, slot.bonus_max_hp)
			var unit := Combatant.new(slot.id, slot.unit, index, max_hp, shared_moves)
			unit.reroll_body(rng)
			units.append(unit)
		battle_sides.append(BattleSide.new(spec.team, spec.controller, units))
	var battle := Battle.new(battle_sides, player_side, max_turns, rng, context)
	battle.rules = rules
	battle.level_id = id
	battle.pick_party = pick_party
	battle.budget = budget
	battle.shared_moves = shared_moves
	var roster: Array = context.get("roster", [])
	battle.roster.assign(roster)
	return battle
