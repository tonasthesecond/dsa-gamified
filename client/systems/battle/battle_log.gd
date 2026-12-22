class_name BattleLog
extends RefCounted
## The events of one battle, in the vocabulary of docs/events.md.

var events: Array[Dictionary] = []


func spawn(unit: Combatant, team: String) -> void:
	var event := {"turn": 0, "type": "spawn", "unit": unit.id, "name": unit.display_name(),
		"team": team, "hp": unit.hp, "maxHp": unit.max_hp}
	if not unit.body_value.is_empty():
		event.body = unit.body_value.duplicate(true)
	if not unit.kit.is_empty():
		event.kit = unit.kit.duplicate(true)
	events.append(event)


## Who fights for the player, before the spawns: `picked` is false when party() left it to the level.
func deploy(party: Array, picked: bool, wages: int, budget: int) -> void:
	var event := {"turn": 0, "type": "deploy", "party": party.duplicate(), "picked": picked, "wages": wages}
	if budget >= 0:
		event.budget = budget
	events.append(event)


## A unit's whole kit after it changed; `source` is null for the change at the start of a turn.
func kit(turn: int, unit: Combatant, source: Move) -> void:
	events.append(_with_source({"turn": turn, "type": "kit", "unit": unit.id, "kit": unit.kit.duplicate(true)}, source))


## A move that did nothing, or (`partial`) landed on fewer targets than were named, and why.
func fizzle(turn: int, unit: Combatant, why: String, source: Move, partial: bool = false) -> void:
	var event := {"turn": turn, "type": "fizzle", "unit": unit.id, "why": why}
	if partial:
		event.partial = true
	events.append(_with_source(event, source))


func intent(turn: int, unit: Combatant, move: Move, targets: Array) -> void:
	events.append(_with_move({"turn": turn, "type": "intent", "unit": unit.id}, move, targets))


func action(turn: int, unit: Combatant, move: Move, targets: Array, args: Array = []) -> void:
	var event := _with_move({"turn": turn, "type": "action", "unit": unit.id}, move, targets)
	if not args.is_empty():
		event.args = args.duplicate()
	events.append(event)


func blocked(turn: int, target: Combatant, reason: String, source: Move) -> void:
	events.append(_with_source({"turn": turn, "type": "blocked", "unit": target.id, "reason": reason}, source))


func damage(turn: int, unit: Combatant, amount: int, absorbed: int, source: Move, status: String = "") -> void:
	var event := {"turn": turn, "type": "damage", "unit": unit.id, "amount": amount, "hp": unit.hp}
	if absorbed > 0:
		event.absorbed = absorbed
	if not status.is_empty():
		event.status = status
	events.append(_with_source(event, source))


func guard(turn: int, unit: Combatant, amount: int, source: Move) -> void:
	events.append(_with_source({"turn": turn, "type": "guard", "unit": unit.id, "amount": amount}, source))


## A status put on, ticked down or taken off a unit: `turns` left, 0 when it is gone.
func status(turn: int, unit: Combatant, id: String, turns: int, amount: int, source: Move) -> void:
	events.append(_with_source({"turn": turn, "type": "status", "unit": unit.id, "status": id,
		"turns": turns, "amount": amount}, source))


func heal(turn: int, unit: Combatant, amount: int, source: Move) -> void:
	events.append(_with_source({"turn": turn, "type": "heal", "unit": unit.id,
		"amount": amount, "hp": unit.hp}, source))


## How an answer to one question about a move on `target` was judged: a judgment from Battle,
## {question, problem, right, sent, expected, at?}.
func answer(turn: int, target: Combatant, judgment: Dictionary, source: Move) -> void:
	var event := {"turn": turn, "type": "answer", "unit": target.id}
	event.merge(judgment)
	events.append(_with_source(event, source))


## A unit's body after a crit re-rolled it.
func body(turn: int, unit: Combatant, source: Move) -> void:
	events.append(_with_source({"turn": turn, "type": "body", "unit": unit.id,
		"body": unit.body_value.duplicate(true)}, source))


func death(turn: int, unit: Combatant) -> void:
	events.append({"turn": turn, "type": "death", "unit": unit.id})


func end(turn: int, won: bool, reason: String) -> void:
	events.append({"turn": turn, "type": "end", "won": won, "reason": reason})


func _with_move(event: Dictionary, move: Move, targets: Array) -> Dictionary:
	event.action = move.id
	if move.target != Move.Target.SELF and not targets.is_empty():
		event.target = (targets[0] as Combatant).id
		if targets.size() > 1:
			event.targets = targets.map(func(t: Combatant) -> String: return t.id)
	return _with_source(event, move)


func _with_source(event: Dictionary, source: Move) -> Dictionary:
	if source != null:
		event.move = source.id
	return event
