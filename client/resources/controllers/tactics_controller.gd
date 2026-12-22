class_name TacticsController
extends TelegraphController
## AI that telegraphs the first of its unit's `tactics` that holds this turn, then does it: rotations
## ("every 3rd turn"), low-hp moves and who to aim at are data on the UnitDef.


func plan(battle: Battle, unit: Combatant) -> Dictionary:
	for tactic in unit.unit.tactics:
		if not tactic.holds(unit, battle.turn):
			continue
		var move: Move = unit.find_move(tactic.move.id)
		var target := unit
		if move.target == Move.Target.ENEMY:
			target = battle.aim(unit, tactic.aim == Tactic.Aim.WEAKEST)
		elif move.target == Move.Target.ALLY:
			target = battle.weakest(battle.living(unit.side))
		if target == null:
			continue
		return {"move": move, "targets": [target] as Array[Combatant]}
	return super.plan(battle, unit)
