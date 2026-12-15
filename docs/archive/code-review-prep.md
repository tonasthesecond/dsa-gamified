# Code review prep: the battle turn loop

## The selection: `battle.gd:75-124` (50 consecutive lines, 26 highlighted)

The whole turn loop of `Battle.run()`, from `for t in range(...)` to the
function's last line. ★ marks the lines to highlight for the review.

Why this one:
- **Most integral.** Every level and every submission goes through it. The
  rest of the client either feeds it (content, `BattleRunner`, controllers) or
  replays what it logs (`ReplaySystem`, `BattleDisplay`).
- **Most costly.** Line 97 (`controller.act`) is one `/decide` HTTP round trip
  to the server per student unit per turn, which then runs the student's Java
  in a sandboxed node process. Everything else in a battle costs microseconds.
- It shows the main design ideas in one place: controllers (no `if enemy`),
  one legality check, one turn order, the event log.

```gdscript
 75 ★ 	for t in range(1, max_turns + 1):   # one iteration per turn, bounded by max_turns
 76 ★ 		turn = t   # the turn number the log and rules read
 77 ★ 		if on_turn.is_valid():
 78 ★ 			on_turn.call(turn, max_turns)   # progress to the UI thread
 79   		if t > 1:   # kit upkeep (resources/cooldowns) from turn 2
 80   			for unit in combatants:
 81   				if unit.is_alive() and unit.unit.kit != null:
 82   					var ticked := unit.unit.kit.tick(self, unit, unit.kit.duplicate(true))
 83   					if ticked != unit.kit:
 84   						unit.kit = ticked
 85   						battle_log.kit(turn, unit, null)
 86
 87 ★ 		for unit in turn_order():   # PLAN phase
 88 ★ 			unit.intent = controller_of(unit).plan(self, unit)   # AIs telegraph a move; a student's plan is {}
 89 ★ 			if not unit.intent.is_empty():
 90   				battle_log.intent(turn, unit, unit.intent.move, unit.intent.targets)
 91
 92 ★ 		for actor in turn_order():   # ACT phase: fastest first, ties by side order
 93   			if not actor.is_alive():
 94   				continue   # died earlier this turn
 95   			actor.guard = 0   # guard lasts until its owner's next action
 96 ★ 			var controller := controller_of(actor)   # AI or student: the loop can't tell which
 97 ★ 			var decision := controller.act(self, actor)   # THE COSTLY LINE: HTTP /decide for a student
 98 ★ 			if decision.has("abort"):   # our fault (server down, timeout): student not blamed
 99 ★ 				return _aborted(decision)
100 ★ 			if decision.has("error"):   # their fault (threw, null, bad command): lost + message
101 ★ 				return _end(turn, false, decision.error, decision.error)
102   			var move_id: String = decision.action.move
103   			var target_ids: Array = decision.action.targets
104   			var args: Array = decision.action.get("args", [])
105
106 ★ 			var problem := use_error(actor, move_id, target_ids, args)   # the ONLY legality check
107   			var move := actor.find_move(move_id)
108   			var targets := resolve_targets(actor, move, target_ids)
109 ★ 			if not problem.is_empty():
110 ★ 				var refusal := controller.refuse(self, actor, problem)   # the controller decides what illegal means
111 ★ 				if not refusal.is_empty():   # student: ends the battle. AI: "" so it fizzles
112 ★ 					return _end(turn, false, refusal, refusal)
113   				if move != null and not targets.is_empty() and not targets.has(null):
114   					battle_log.action(turn, actor, move, targets)   # still log the attempt, for the replay
115   				continue
116
117 ★ 			battle_log.action(turn, actor, move, targets, args)
118 ★ 			use(move, actor, targets, decision.action.get("answers", {}), args)   # effects go through logged primitives
119
120 ★ 			if _others_wiped_out():   # checked after EVERY action, not every turn
121 ★ 				return _end(turn, true, WON)
122 ★ 			if living(player_side).is_empty():
123 ★ 				return _end(turn, false, LOST)
124 ★ 	return _end(max_turns, false, OUT_OF_TURNS)   # no infinite battles
```

### What the highlights say (talking points)

1. **Turn skeleton (75-78).** One bounded loop; `on_turn` is how the UI thread
   hears progress while the battle runs on a worker.
2. **Plan, then act (87-92).** Enemies telegraph intent first; the student sees
   it in `state_for` and can react. That is the puzzle. Both phases use
   `turn_order()`, so the order is the same and fully determined.
3. **Strategy (96-97).** `controller_of(actor).act(...)`: no `if enemy`. The AI
   answers locally, the student over the network.
4. **Two failure kinds (98-101).** `abort` = our fault, no result, the student
   isn't blamed. `error` = theirs: a lost battle with a readable message,
   never a crash or a 500.
5. **Check (106, 109-112).** `use_error` is the only legality check;
   `refuse` lets each controller say what illegal means (student loses, AI
   fizzles because its target died first).
6. **Apply and end (118, 120-124).** `use` runs the effects; win/loss is checked
   after every action so the battle ends the instant it's decided.

## The functions it calls (not part of the 50; have them ready)

Open these if asked "what does X do?". Line numbers are real; `...` is skipped.

#### `Controller.act` for the student (`student_controller.gd:29-39`): line 97
Sends the unit's view to the server, records the decision for the UI, turns a
runner error into a sentence, and validates the command with `parse`.

```gdscript
 29   func act(battle: Battle, unit: Combatant) -> Dictionary:
 30   	var student_code := _student_code(battle)
 31   	var reply := student_code.decide(battle.state_for(unit))
 32   	if reply.has("abort"):
 33   		return reply
 34   	student_code.decisions.append({"turn": battle.turn, "unit": unit.id,
 35   		"command": reply.get("action"), "console": str(reply.get("console", ""))})
 36   	var who := "Your decide() for %s" % unit.display_name()
 37   	if reply.get("error") != null:
 38   		return {"error": describe(reply.error, who, unit)}
 39   	return parse(reply.get("action"), who)
```

#### The network call it makes (`server_student_code.gd:36-40`)
```gdscript
 36   func decide(state: Dictionary) -> Dictionary:
 37   	var reply := _call("/decide?instance=%s" % _instance.uri_encode(), JSON.stringify(state, "", false))
 38   	if reply.has("abort"):
 39   		return reply
 40   	return {"action": reply.action, "error": reply.error, "console": str(reply.get("console", ""))}
```

#### `parse`: validates the student's command (`student_controller.gd:49-82`)
Unknown keys, non-string targets, a missing move: all become an `error`, never
a crash. Wrong *answers* (crit, rules) are kept as sent: only judged later.

```gdscript
 49   static func parse(command: Variant, who: String) -> Dictionary:
 50   	if not command is Dictionary:
 51   		return {"error": "%s returned %s, not a command. Build one with Command.use(\"attack\").at(\"e1\")." % [
 52   			who, _kind_of(command)]}
 53   	var map: Dictionary = command
 54   	for key: Variant in map:
 55   		if not str(key) in COMMAND_KEYS:
 56   			return {"error": "%s returned a command with \"%s\", which a command does not have. It has: %s." % [
 57   				who, key, ", ".join(COMMAND_KEYS)]}
 58   	var move: Variant = map.get("move")
 59   	if not move is String or (move as String).strip_edges().is_empty():
 60   		return {"error": "%s returned a command with no \"move\". Use Command.use(\"pass\") to do nothing." % who}
 61   	var targets: Variant = map.get("targets", [])
 62   	if targets == null:
 63   		targets = []
 64   	if not targets is Array or (targets as Array).any(func(t: Variant) -> bool: return not t is String):
 65   		return {"error": "%s returned \"targets\" that are not a list of ids, such as [\"e1\"]." % who}
 ...
 76   	var answers: Dictionary = (rules as Dictionary).duplicate(true)
 77   	if map.has("crit"):
 78   		answers["crit"] = map.crit
 79   	var action := {"move": (move as String).strip_edges(), "targets": targets, "args": args}
 80   	if not answers.is_empty():
 81   		action.answers = answers
 82   	return {"action": action}
```

#### `refuse`: who decides what illegal means (line 110)
Base `Controller` returns the problem (so the battle ends); the AI returns `""`.

```gdscript
 27   ## Returns the error an illegal action ends the battle with, or "" to let it fizzle.
 28   func refuse(_battle: Battle, _unit: Combatant, problem: String) -> String:
 29   	return problem

 20   ## Its target died first; the move fizzles.
 21   func refuse(_battle: Battle, _unit: Combatant, _problem: String) -> String:
 22   	return ""
```

#### `turn_order` (`battle.gd:131-139`): lines 87, 92
Speed descending; the tie-break on position makes it a total order, so the same
code + level always gives the same battle (`sort_custom` isn't stable).

```gdscript
131   func turn_order() -> Array[Combatant]:
132   	var order: Array[Combatant] = []
133   	for unit in combatants:
134   		if unit.is_alive():
135   			order.append(unit)
136   	order.sort_custom(func(a: Combatant, b: Combatant) -> bool:
137   		if a.stats.speed != b.stats.speed:
138   			return a.stats.speed > b.stats.speed
139   		return combatants.find(a) < combatants.find(b))
```

#### `use_error` (`battle.gd:188-227`, abridged): line 106
Move known? Arg count and kind? Target count, alive, not duplicated, right
side? Returns a sentence or `""`. Whether args are *right* is the move's skill's
question, not this one.

```gdscript
188   func use_error(user: Combatant, move_id: String, target_ids: Array, args: Array = []) -> String:
189   	var move := user.find_move(move_id)
190   	if move == null:
191   		return "%s tried to use \"%s\", which it does not know." % [user.display_name(), move_id]
192   	if args.size() != move.args.size():
    ...
205   	var count := move.target_count()
206   	if count == 0 and not target_ids.is_empty():
207   		return "%s tried to use %s on someone, but it takes no target." % [user.display_name(), move.name]
208   	if count > 0 and target_ids.is_empty():
209   		return "%s tried to use %s without a target." % [user.display_name(), move.name]
210   	if target_ids.size() > count:
211   		return "%s tried to use %s on %d targets, but it takes at most %d." % [
212   			user.display_name(), move.name, target_ids.size(), count]
    ...
221   		if not target.is_alive():
222   			return what + "which is already dead."
223   		if move.target == Move.Target.ENEMY and target.side == user.side:
224   			return what + "which is not an enemy."
225   		if move.target == Move.Target.ALLY and target.side != user.side:
226   			return what + "which is not an ally."
227   	return ""
```

#### `use` (`battle.gd:269-317`, abridged): line 118
Pays the cost, asks the skill (may fizzle), judges crit and rule answers
*before* anything lands, then applies effects per target.

```gdscript
269   func use(move: Move, user: Combatant, targets: Array[Combatant], answers: Dictionary = {}, args: Array = []) -> void:
270   	_resolving = move
271   	for key: String in move.cost:
272   		var has := int(user.kit.get(key, 0))
273   		if has < int(move.cost[key]):
274   			battle_log.fizzle(turn, user, "%s needs %d %s; %s has %d." % [
275   				move.name, move.cost[key], key, user.display_name(), has], move)
276   			_resolving = null
277   			return
278   	if move.skill != null:
279   		var resolved := move.skill.resolve(self, user, targets, args)
280   		if resolved.has("fizzle"):
281   			battle_log.fizzle(turn, user, resolved.fizzle, move)
282   			_resolving = null
283   			return
284   		targets = resolved.targets
285   		if resolved.has("why"):
286   			battle_log.fizzle(turn, user, resolved.why, move, true)
    ...
304   		_apply(move.effects, user, target, move_context)
305   		if not crit.is_empty():
306   			battle_log.answer(turn, target, crit, move)
307   		if crit.get("right", false) and not move_context.halted:
308   			_apply(move.crit_effects, user, target, move_context)
309   			if target.is_alive() and target.unit.body != null:
310   				target.reroll_body(rng)
```

#### `deal_damage`: the primitive effects call
Clamp, guard absorbs first, hp floored at 0, logged. Returns hp actually lost.

```gdscript
321   func deal_damage(target: Combatant, amount: int) -> int:
322   	amount = maxi(amount, 0)
323   	var absorbed := mini(amount, target.guard)
324   	target.guard -= absorbed
325   	amount -= absorbed
326   	var before := target.hp
327   	target.hp = maxi(target.hp - amount, 0)
328   	battle_log.damage(turn, target, amount, absorbed, _resolving)
329   	if not target.is_alive():
330   		battle_log.death(turn, target)
331   	return before - target.hp
```

#### `_others_wiped_out`: line 120
O(n) with an early exit.

```gdscript
475   func _others_wiped_out() -> bool:
476   	for unit in combatants:
477   		if unit.side != player_side and unit.is_alive():
478   			return false
479   	return true
```

## Other code worth knowing

| Where | What |
|---|---|
| `battle.gd:131` `turn_order` | speed sort with explicit tie-break |
| `battle.gd:188` `use_error` | the legality rules |
| `battle.gd:269` `use` | cost, skill, rules and crit judging, effects |
| `battle.gd:321` `deal_damage` | guard absorbs first, hp floored at 0 |
| `student_controller.gd:49` `parse` | validates the student's command Map |
| `controller.gd` / `telegraph_controller.gd` | the strategy interface + the AI |
| `globals/battle_runner.gd:46` | `/build`, run on a worker thread, `/close` |
| `server/.../Sandbox.java` | bwrap, no network, cgroup memory/pid caps |

## Likely questions and answers

**Design**

- *Why is the loop the same for player and enemy?* Strategy pattern: each
  side has a `Controller` (`TelegraphController` AI, `StudentController`
  student). The loop never knows which; adding a new AI is a new subclass,
  not a new branch here.
- *Why two loops (plan, then act)?* Enemies telegraph their intent at the
  start of the turn; the student sees it in `state_for` (`intent`) and can
  react. That's the core puzzle.
- *Why does the client own the rules and not the server?* The server only
  compiles and runs untrusted Java; it knows nothing about the game. Rules,
  content and replay stay in one place (Godot), and the server stays small
  and easy to sandbox.
- *Why `{}` dictionaries with `"error"` / `"abort"` instead of exceptions?*
  GDScript has no exceptions. A tagged result makes every exit explicit at the
  call site, which is what lines 98–101 are.
- *Why log the action even when refused (113–114)?* So the replay shows the
  attempt (e.g. the AI swinging at a corpse) instead of a silent skip. Only
  when the move and targets actually exist, or the display would get nulls.

**Correctness**

- *Determinism?* Same code + level = same battle. All randomness comes from
  `battle.rng` (seeded); turn order is a total order (speed, then position in
  `combatants`) because Godot's `sort_custom` isn't stable. That's what makes
  replays and the recorded test fixtures work.
- *What if a unit dies mid-turn?* `turn_order()` was taken at the start of
  the loop, so line 93 skips the dead. A target that died earlier makes
  `use_error` say "already dead".
- *Why reset `guard` at line 95?* Guard lasts "until the unit's next action",
  so it's cleared right before it acts again.
- *Can a student break it with weird input?* `parse` rejects non-Maps, unknown
  keys, non-string targets; `use_error` rejects the rest. Wrong *answers*
  (crit, rules) are never errors, only a missed reward.
- *Infinite battle?* Bounded by `max_turns` (≤ 50) → `OUT_OF_TURNS` loss.

**Cost / complexity** (it's a DSA course, expect this)

- *Complexity of a turn?* n units (≤ ~8). `turn_order` is O(n log n) sorts
  but the tie-break `combatants.find` is O(n), so O(n² log n); called twice
  per turn. `find(id)` is a linear scan. Negligible at n ≤ 8; with large n
  you'd precompute an index map (id → combatant, Dictionary, O(1)) and sort
  once per turn.
- *So what is actually expensive?* Line 97. Each student `act` is an HTTP
  round trip plus running Java-compiled-to-JS in node. Hence the budget:
  winning runs under ~30 `/decide` calls, `max_turns` ≤ 50, party ≤ 3
  (worst case ≈ 151 calls). Compile (`/build`, TeaVM) is the other big cost,
  once per submission, capped at 20 s.
- *Why a worker thread?* The loop blocks on the network; running it on the
  main thread would freeze the game. `systems/battle/` uses no nodes or
  `await` so it's thread-safe; signals go back with `call_deferred`.
- *Why not batch all decisions in one request?* The student's code needs the
  state *after* each action (hp, deaths, intents), so decisions are
  inherently sequential.

**Security** (server side, may come up)

- Student code is untrusted: compiled by javac without the server classpath,
  to JS by TeaVM, run in node inside bwrap (`--unshare-all`: no network,
  read-only fs, fresh `/tmp`), optional cgroup (320 MB, 16 pids), per-call
  timeouts. Source is never logged. A nonce in the protocol stops student
  output from faking a reply.

**What would you improve?** (have one honest answer ready)

- `run()` is long; the action step (92–123) could be its own `_act(actor)`
  returning an optional result.
- Index `combatants` by id instead of linear `find`.
- The dictionary-shaped results (`{"error"}`, `{"abort"}`) aren't type-checked;
  a small `Decision` class would catch typos at parse time.
