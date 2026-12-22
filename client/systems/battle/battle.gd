class_name Battle
extends RefCounted
## One battle, played start to finish with nothing shown. Every rule lives here.

const WON := "All enemies defeated"
const LOST := "Party defeated"
const OUT_OF_TURNS := "Turn limit reached"
## The most units a party() may pick.
const PARTY_SLOTS := 3
## Statuses: poison hurts by its amount at each turn's start; weaken takes its amount in percent off the
## unit's hits; taunt makes the AIs aim their enemy moves at the unit.
const POISON := "poison"
const WEAKEN := "weaken"
const TAUNT := "taunt"
## What a cleanse takes off.
const HARMFUL: Array[String] = [POISON, WEAKEN]

var sides: Array[BattleSide] = []
## Side by side in side order; the dead stay.
var combatants: Array[Combatant] = []
var player_side: int
var max_turns: int
## The only source of randomness.
var rng: RandomNumberGenerator
## For the controllers, such as the StudentCode under "student_code".
var context: Dictionary
var turn: int = 0
## Called with (turn, max_turns) as each turn starts, on the battle's thread; unset by default.
var on_turn: Callable
var battle_log := BattleLog.new()
## The level's rules, judged on each move the player's side aims at an enemy; set by Level.create_battle.
var rules: Array[LevelRule] = []
## Set by Level.create_battle: the level's id, whether party() is asked, and the wage budget (-1: none).
var level_id: String = ""
var pick_party: bool = false
var budget: int = -1
## Who party() may pick: Recruit resources, from the battle context's "roster".
var roster: Array[Recruit] = []
## Moves every unit gets after its own; recruits picked by party() get them too.
var shared_moves: Array[Move] = []

var _resolving: Move = null


func _init(
	p_sides: Array[BattleSide],
	p_player_side: int,
	p_max_turns: int,
	p_rng: RandomNumberGenerator,
	p_context: Dictionary = {}
) -> void:
	sides = p_sides
	player_side = p_player_side
	max_turns = p_max_turns
	rng = p_rng
	context = p_context
	for side in sides:
		combatants.append_array(side.combatants)


## Plays the battle out and returns its result and events.
func run() -> BattleResult:
	var begun: Array[Controller] = []
	for side in sides:
		if side.controller in begun:
			continue
		begun.append(side.controller)
		var started := side.controller.begin(self)
		if started.has("abort"):
			return _aborted(started)
		if started.has("error"):
			_spawn_all()
			return _end(1, false, started.error, started.error)

	if pick_party:
		var picked := _pick_party()
		if picked.has("abort"):
			return _aborted(picked)
		if picked.has("error"):
			_spawn_all()
			return _end(1, false, picked.error, picked.error)
	for unit in combatants:
		if unit.unit.kit != null:
			unit.kit = unit.unit.kit.generate(self, unit)
	_spawn_all()

	for t in range(1, max_turns + 1):
		turn = t
		if on_turn.is_valid():
			on_turn.call(turn, max_turns)
		if t > 1:
			for unit in combatants:
				if unit.is_alive() and unit.unit.kit != null:
					var ticked := unit.unit.kit.tick(self, unit, unit.kit.duplicate(true))
					if ticked != unit.kit:
						unit.kit = ticked
						battle_log.kit(turn, unit, null)
			_tick_statuses()
			if _others_wiped_out():
				return _end(turn, true, WON)
			if living(player_side).is_empty():
				return _end(turn, false, LOST)

		for unit in turn_order():
			unit.intent = controller_of(unit).plan(self, unit)
			if not unit.intent.is_empty():
				battle_log.intent(turn, unit, unit.intent.move, unit.intent.targets)

		for actor in turn_order():
			if not actor.is_alive():
				continue
			actor.guard = 0
			var controller := controller_of(actor)
			var decision := controller.act(self, actor)
			if decision.has("abort"):
				return _aborted(decision)
			if decision.has("error"):
				return _end(turn, false, decision.error, decision.error)
			var move_id: String = decision.action.move
			var target_ids: Array = decision.action.targets
			var args: Array = decision.action.get("args", [])

			var problem := use_error(actor, move_id, target_ids, args)
			var move := actor.find_move(move_id)
			var targets := resolve_targets(actor, move, target_ids)
			if not problem.is_empty():
				var refusal := controller.refuse(self, actor, problem)
				if not refusal.is_empty():
					return _end(turn, false, refusal, refusal)
				if move != null and not targets.is_empty() and not targets.has(null):
					battle_log.action(turn, actor, move, targets)
				continue

			battle_log.action(turn, actor, move, targets, args)
			use(move, actor, targets, decision.action.get("answers", {}), args)

			if _others_wiped_out():
				return _end(turn, true, WON)
			if living(player_side).is_empty():
				return _end(turn, false, LOST)
	return _end(max_turns, false, OUT_OF_TURNS)


## The spawn events of everyone in the level's own line-up, for showing the field before any code runs.
## Only on a battle that will not be run: it draws kits from `rng`.
func preview() -> Array:
	for unit in combatants:
		if unit.unit.kit != null:
			unit.kit = unit.unit.kit.generate(self, unit)
	_spawn_all()
	return battle_log.events


# --- Queries ---


## Returns the living, fastest first; ties keep side order.
func turn_order() -> Array[Combatant]:
	var order: Array[Combatant] = []
	for unit in combatants:
		if unit.is_alive():
			order.append(unit)
	order.sort_custom(
		func(a: Combatant, b: Combatant) -> bool:
			if a.stats.speed != b.stats.speed:
				return a.stats.speed > b.stats.speed
			return combatants.find(a) < combatants.find(b)
	)
	return order


## Returns the controller of a unit's side.
func controller_of(unit: Combatant) -> Controller:
	return sides[unit.side].controller


## Returns the living combatants of one side.
func living(side: int) -> Array[Combatant]:
	var result: Array[Combatant] = []
	for unit in sides[side].combatants:
		if unit.is_alive():
			result.append(unit)
	return result


## Returns the first living opponent in turn order, or null.
func first_living_opponent(unit: Combatant) -> Combatant:
	for other in turn_order():
		if other.side != unit.side:
			return other
	return null


## Returns who an AI aims an enemy move at: the first taunting opponent in turn order, else the one with
## the least hp when `weakest`, else the first; null when none is standing.
func aim(unit: Combatant, weakest_first: bool) -> Combatant:
	var opponents: Array[Combatant] = []
	for other in turn_order():
		if other.side != unit.side:
			if other.statuses.has(TAUNT):
				return other
			opponents.append(other)
	return weakest(opponents) if weakest_first else (opponents[0] if not opponents.is_empty() else null)


## Returns the unit with the least hp, the first of a tie; null for none.
func weakest(units: Array[Combatant]) -> Combatant:
	var found: Combatant = null
	for unit in units:
		if found == null or unit.hp < found.hp:
			found = unit
	return found


## Returns the combatant with this id, or null.
func find(id: Variant) -> Combatant:
	if not id is String:
		return null
	for unit in combatants:
		if unit.id == id:
			return unit
	return null


## Returns who a move lands on: the user for a SELF move, else each id's combatant.
func resolve_targets(user: Combatant, move: Move, target_ids: Array) -> Array[Combatant]:
	var targets: Array[Combatant] = []
	if move == null:
		return targets
	if move.target == Move.Target.SELF:
		targets.append(user)
		return targets
	for id: Variant in target_ids:
		targets.append(find(id))
	return targets


## Returns why this use of a move is illegal, or "" if it is legal: its targets, and its args by count and kind.
## Whether the args are right is the move's skill's question, not this one.
func use_error(user: Combatant, move_id: String, target_ids: Array, args: Array = []) -> String:
	var move := user.find_move(move_id)
	if move == null:
		var known := ", ".join(user.moves.map(func(m: Move) -> String: return m.id))
		return '%s tried to use "%s", which it does not know. Its moves: %s.' % [user.display_name(), move_id, known]
	if args.size() != move.args.size():
		if move.args.is_empty():
			return (
				"%s tried to use %s with args, but it takes none."
				% [user.display_name(), move.name]
			)
		return (
			"%s tried to use %s with %d arg%s, but it takes %d: %s."
			% [
				user.display_name(),
				move.name,
				args.size(),
				"" if args.size() == 1 else "s",
				move.args.size(),
				", ".join(move.args)
			]
		)
	for i in args.size():
		var whole: bool = (args[i] is int) or (args[i] is float and args[i] == floorf(args[i]))
		if move.args[i] in ["index", "int"] and not whole:
			return (
				"%s tried to use %s with %s as arg %d, which should be a whole number."
				% [user.display_name(), move.name, JSON.stringify(args[i]), i]
			)
		if move.args[i] == "id" and not args[i] is String:
			return (
				"%s tried to use %s with %s as arg %d, which should be an id."
				% [user.display_name(), move.name, JSON.stringify(args[i]), i]
			)
	var count := move.target_count()
	if count == 0 and not target_ids.is_empty():
		return (
			"%s tried to use %s on someone, but it takes no target."
			% [user.display_name(), move.name]
		)
	if count > 0 and target_ids.is_empty():
		return "%s tried to use %s without a target." % [user.display_name(), move.name]
	if target_ids.size() > count:
		return (
			"%s tried to use %s on %d targets, but it takes at most %d."
			% [user.display_name(), move.name, target_ids.size(), count]
		)
	for i in target_ids.size():
		var target := find(target_ids[i])
		if target == null:
			return (
				'%s tried to use %s on "%s", which is not in this battle.'
				% [user.display_name(), move.name, target_ids[i]]
			)
		var what := (
			"%s tried to use %s on %s, " % [user.display_name(), move.name, target.display_name()]
		)
		if target_ids.find(target_ids[i]) < i:
			return what + "which it already named."
		if not target.is_alive():
			return what + "which is already dead."
		if move.target == Move.Target.ENEMY and target.side == user.side:
			return what + "which is not an enemy."
		if move.target == Move.Target.ALLY and target.side != user.side:
			return what + "which is not an ally."
	return ""


## Returns what the student sees for this unit: {turn, self, allies, enemies}.
func state_for(unit: Combatant) -> Dictionary:
	var allies: Array = []
	var enemies: Array = []
	for other in turn_order():
		(allies if other.side == unit.side else enemies).append(_view(other))
	var rule_views: Array = []
	for rule in rules:
		rule_views.append(
			{"id": rule.id, "description": rule.description, "answer": rule.problem.takes_answer()}
		)
	return {
		"turn": turn, "self": _view(unit), "allies": allies, "enemies": enemies, "rules": rule_views
	}


## Returns what party() sees: the level, the slots and budget, the roster, the enemies and the rules.
func scouting() -> Dictionary:
	var enemies: Array = []
	for unit in turn_order():
		if unit.side != player_side:
			enemies.append(_view(unit))
	var members: Array = []
	for recruit in roster:
		var view := _unit_def_view(recruit.unit)
		view.id = recruit.id
		view.wage = recruit.wage
		view.skill = recruit.skill if not recruit.skill.is_empty() else null
		members.append(view)
	var rule_views: Array = []
	for rule in rules:
		rule_views.append(
			{"id": rule.id, "description": rule.description, "answer": rule.problem.takes_answer()}
		)
	return {
		"level": level_id,
		"slots": PARTY_SLOTS,
		"budget": budget if budget >= 0 else null,
		"roster": members,
		"enemies": enemies,
		"rules": rule_views
	}


# --- Moves and primitives ---


## Runs a legal move: pays its cost and asks its skill what it lands on (or fizzles it), then runs its effects on
## each target in order.
func use(
	move: Move,
	user: Combatant,
	targets: Array[Combatant],
	answers: Dictionary = {},
	args: Array = []
) -> void:
	_resolving = move
	for key: String in move.cost:
		var has := int(user.kit.get(key, 0))
		if has < int(move.cost[key]):
			battle_log.fizzle(
				turn,
				user,
				(
					"%s needs %d %s; %s has %d."
					% [move.name, move.cost[key], key, user.display_name(), has]
				),
				move
			)
			_resolving = null
			return
	if move.skill != null:
		var resolved := move.skill.resolve(self, user, targets, args)
		if resolved.has("fizzle"):
			battle_log.fizzle(turn, user, resolved.fizzle, move)
			_resolving = null
			return
		targets = resolved.targets
		if resolved.has("why"):
			battle_log.fizzle(turn, user, resolved.why, move, true)
	for key: String in move.cost:
		spend(user, key, int(move.cost[key]))
	for target in targets:
		var move_context := MoveContext.new()
		# Judged before anything lands, so a crit is about the body the student saw.
		var right: Array[LevelRule] = []
		var wrong: Array[LevelRule] = []
		var judgments: Dictionary = {}  # LevelRule -> its judgment
		for rule in _rules_for(move, user):
			judgments[rule] = _judge(rule.id, rule.problem, user, target, answers.get(rule.id))
			(right if judgments[rule].right else wrong).append(rule)
		var crit := _crit_judgment(move, user, target, answers)

		# Each answer is logged just before what it causes.
		for rule in wrong:
			battle_log.answer(turn, target, judgments[rule], move)
			_apply(rule.when_wrong, user, target, move_context)
		_apply(move.effects, user, target, move_context)
		if not crit.is_empty():
			battle_log.answer(turn, target, crit, move)
		# A target the move already killed takes no bonus: no second damage or death.
		if crit.get("right", false) and not move_context.halted and target.is_alive():
			_apply(move.crit_effects, user, target, move_context)
			if target.is_alive() and target.unit.body != null:
				target.reroll_body(rng)
				battle_log.body(turn, target, move)
		for rule in right:
			battle_log.answer(turn, target, judgments[rule], move)
			if target.is_alive():
				_apply(rule.when_right, user, target, move_context)
	if move.skill != null:
		move.skill.after(self, user, targets, args)
	_resolving = null


## Hurts a combatant through its guard; returns the hp it lost. `status` names the status ticking, if one is.
func deal_damage(target: Combatant, amount: int, status: String = "") -> int:
	amount = maxi(amount, 0)
	var absorbed := mini(amount, target.guard)
	target.guard -= absorbed
	amount -= absorbed
	var before := target.hp
	target.hp = maxi(target.hp - amount, 0)
	battle_log.damage(turn, target, amount, absorbed, _resolving, status)
	if not target.is_alive():
		battle_log.death(turn, target)
	return before - target.hp


## Heals a combatant up to its max; returns how much it got.
func heal(target: Combatant, amount: int) -> int:
	var healed := mini(maxi(amount, 0), target.max_hp - target.hp)
	target.hp += healed
	battle_log.heal(turn, target, healed, _resolving)
	return healed


## Logs that a move bounced off a combatant.
func block(target: Combatant, reason: String) -> void:
	battle_log.blocked(turn, target, reason, _resolving)


## Sets a combatant's guard until its next action.
func guard(target: Combatant, amount: int) -> void:
	target.guard = maxi(amount, 0)
	battle_log.guard(turn, target, target.guard, _resolving)


## Puts a status on a combatant for `turns` turn starts, replacing one of the same id, and logs it.
func add_status(target: Combatant, status: String, turns: int, amount: int) -> void:
	if not target.is_alive() or turns <= 0:
		return
	target.statuses[status] = {"turns": turns, "amount": maxi(amount, 0), "source": _resolving}
	battle_log.status(turn, target, status, turns, target.statuses[status].amount, _resolving)


## Takes a status off a combatant and logs it with 0 turns left; does nothing when it has none.
func remove_status(target: Combatant, status: String) -> void:
	if not target.statuses.has(status):
		return
	var amount: int = target.statuses[status].amount
	target.statuses.erase(status)
	battle_log.status(turn, target, status, 0, amount, _resolving)


# --- Internals ---


## Rules only judge the player's side: the AIs never answer, so a gate would stop every enemy hit.
## Takes `amount` of `key` from a unit's kit, never below 0, and logs the kit.
func spend(unit: Combatant, key: String, amount: int) -> void:
	unit.kit[key] = maxi(int(unit.kit.get(key, 0)) - amount, 0)
	battle_log.kit(turn, unit, _resolving)


## Sets `key` in a unit's kit to `value` and logs the kit.
func set_kit(unit: Combatant, key: String, value: Variant) -> void:
	unit.kit[key] = value
	battle_log.kit(turn, unit, _resolving)


# --- Party ---


## Asks the player side's controller who fights. Null keeps the side's own units; a list replaces them, if it
## is legal. Logs a deploy either way. Returns {}, {"error": message} or {"abort": ...}.
func _pick_party() -> Dictionary:
	var side: BattleSide = sides[player_side]
	var reply := side.controller.pick_party(self, scouting())
	if reply.has("abort") or reply.has("error"):
		return reply
	var picked: Variant = reply.get("party")
	if picked == null:
		var own: Array = side.combatants.map(func(c: Combatant) -> String: return c.id)
		battle_log.deploy(own, false, _wages(own), budget)
		return {}
	var problem := party_error(picked)
	if not problem.is_empty():
		return {"error": problem}
	var units: Array[Combatant] = []
	for id: String in picked:
		var recruit := _recruit(id)
		units.append(
			Combatant.new(id, recruit.unit, player_side, recruit.unit.stats.hp, shared_moves)
		)
	side.combatants = units
	combatants.clear()
	for each in sides:
		combatants.append_array(each.combatants)
	battle_log.deploy(picked, true, _wages(picked), budget)
	return {}


## Returns why a party() reply can't fight, or "" if it can.
func party_error(picked: Variant) -> String:
	var who := "Your party()"
	if not picked is Array:
		return "%s returned something that is not a List of ids." % who
	var ids: Array = picked
	if ids.is_empty():
		return "%s picked nobody. Return null to take the level's own party." % who
	if ids.size() > PARTY_SLOTS:
		return "%s picked %d, but a party has at most %d." % [who, ids.size(), PARTY_SLOTS]
	var roster_ids: Array = roster.map(func(r: Recruit) -> String: return r.id)
	for i in ids.size():
		if not ids[i] is String or not ids[i] in roster_ids:
			return (
				"%s picked %s, who is not on your roster. It has: %s."
				% [who, JSON.stringify(ids[i]), ", ".join(roster_ids)]
			)
		if ids.find(ids[i]) < i:
			return "%s picked %s twice." % [who, ids[i]]
	if budget >= 0 and _wages(ids) > budget:
		return "%s costs %d in wages, but this level's budget is %d." % [who, _wages(ids), budget]
	return ""


func _wages(ids: Array) -> int:
	var total := 0
	for id: Variant in ids:
		var recruit := _recruit(str(id))
		total += recruit.wage if recruit != null else 0
	return total


func _recruit(id: String) -> Recruit:
	for recruit in roster:
		if recruit.id == id:
			return recruit
	return null


## At a turn's start: poison hurts, then every status has a turn less, logged under the move that put it on.
func _tick_statuses() -> void:
	for unit in combatants:
		for status: String in unit.statuses.keys():
			if not unit.is_alive():
				break
			var entry: Dictionary = unit.statuses[status]
			_resolving = entry.source
			if status == POISON:
				deal_damage(unit, int(entry.amount), status)
			if not unit.is_alive():
				break
			entry.turns -= 1
			if entry.turns <= 0:
				remove_status(unit, status)
			else:
				battle_log.status(turn, unit, status, entry.turns, entry.amount, _resolving)
			_resolving = null
		if not unit.is_alive():
			unit.statuses.clear()
	_resolving = null


func _spawn_all() -> void:
	for unit in combatants:
		battle_log.spawn(unit, sides[unit.side].team)


func _rules_for(move: Move, user: Combatant) -> Array[LevelRule]:
	if move.target != Move.Target.ENEMY or user.side != player_side:
		return []
	return rules


## The crit answer's judgment, or empty when the move can't crit this target or the student sent none.
func _crit_judgment(
	move: Move, user: Combatant, target: Combatant, answers: Dictionary
) -> Dictionary:
	var problem: Problem = target.unit.crit
	if move.target != Move.Target.ENEMY or move.crit_effects.is_empty() or problem == null:
		return {}
	if not answers.has("crit"):
		return {}
	return _judge("crit", problem, user, target, answers.crit)


## How one answer was judged, as the `answer` event logs it; `at` only when the answer is one place in the target's body.
func _judge(
	question: String, problem: Problem, user: Combatant, target: Combatant, sent: Variant
) -> Dictionary:
	var judgment := {
		"question": question,
		"problem": problem.id,
		"right": problem.is_correct(self, user, target, sent),
		"sent": Problem.normalized(sent),
		"expected": Problem.normalized(problem.expected(self, user, target))
	}
	var at := problem.position(self, user, target)
	if at >= 0:
		judgment.at = at
	return judgment


func _apply(
	effects: Array[Effect], user: Combatant, target: Combatant, move_context: MoveContext
) -> void:
	for effect in effects:
		if move_context.halted:
			break
		effect.apply(self, user, target, move_context)


func _others_wiped_out() -> bool:
	for unit in combatants:
		if unit.side != player_side and unit.is_alive():
			return false
	return true


func _view(unit: Combatant) -> Dictionary:
	var view := {
		"id": unit.id,
		"name": unit.display_name(),
		"hp": unit.hp,
		"maxHp": unit.max_hp,
		"strength": unit.stats.strength,
		"magic": unit.stats.magic,
		"speed": unit.stats.speed,
		"guard": unit.guard,
		"statuses": unit.status_view(),
		"intent": unit.intent_command(),
		"moves": _move_views(unit.moves),
		"body": unit.body_value.duplicate(true) if not unit.body_value.is_empty() else null,
		"crit":
		(
			{"id": unit.unit.crit.id, "description": unit.unit.crit.description}
			if unit.unit.crit != null
			else null
		)
	}
	view.unit = unit.unit.id
	view.kit = unit.kit.duplicate(true) if not unit.kit.is_empty() else null
	return view


## A kind of unit before any battle, for scouting: no id, hp at full, no intent or body.
func _unit_def_view(def: UnitDef) -> Dictionary:
	var all: Array[Move] = []
	all.append_array(def.moves)
	all.append_array(shared_moves)
	return {
		"name": def.name,
		"unit": def.id,
		"hp": def.stats.hp,
		"maxHp": def.stats.hp,
		"strength": def.stats.strength,
		"magic": def.stats.magic,
		"speed": def.stats.speed,
		"moves": _move_views(all),
		"kit": {"id": def.kit.id, "description": def.kit.description} if def.kit != null else null
	}


func _move_views(list: Array[Move]) -> Array:
	var views: Array = []
	for move in list:
		var view := {
			"id": move.id,
			"name": move.name,
			"description": move.description,
			"target": Move.TARGET_NAMES[move.target],
			"targets": move.target_count()
		}
		if not move.args.is_empty():
			view.args = move.args.duplicate()
		if not move.cost.is_empty():
			view.cost = move.cost.duplicate()
		if move.skill != null:
			view.skill = {"id": move.skill.id, "description": move.skill.description}
		views.append(view)
	return views


func _end(at_turn: int, won: bool, reason: String, error: String = "") -> BattleResult:
	battle_log.end(at_turn, won, reason)
	var result := BattleResult.new()
	result.won = won
	result.reason = reason
	result.error = error
	result.events = battle_log.events
	return result


func _aborted(why: Dictionary) -> BattleResult:
	var result := BattleResult.new()
	result.abort = why
	result.events = battle_log.events
	return result
