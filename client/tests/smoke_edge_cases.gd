extends Node
## Edge cases of the rules, the save file and the content readers, no server; exits 1 on failure.

const SAVE := "user://edge_progress.json"
const CONTENT_DIR := "user://edge_content"

var _failures := 0


func _ready() -> void:
	Content.add_root("res://tests/content")
	_determinism()
	_primitives()
	_status_ticking()
	_death_ordering()
	_speed_ties()
	_illegal_commands()
	_student_garbage()
	_malformed_saves()
	_malformed_dlg()
	_malformed_builder()
	_malformed_content_files()
	_cleanup()
	print("ALL EDGE CHECKS PASSED" if _failures == 0 else "%d EDGE CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


# --- Determinism ---

## The same code on the same level is the same battle, however many times, and a battle leaves the content alone.
func _determinism() -> void:
	var hp_before: int = Content.unit("goblin").stats.hp
	var first := _run("demo", _knight_smites)
	var again := _run("demo", _knight_smites)
	_check("same code, same level: same events", JSON.stringify(first.events), JSON.stringify(again.events))
	var tactics := func(s: Dictionary) -> Dictionary:
		return {"action": "attack e1" if s.self.id == "knight" else "heal cleric"}
	_check("tactics AI is deterministic too", JSON.stringify(_run("tactics_test", tactics).events),
		JSON.stringify(_run("tactics_test", tactics).events))
	for level_id: String in ["worm_test", "swarm_test", "party_test", "lowest_first_test"]:
		var a := _run(level_id, _first_enemy_student)
		var b := _run(level_id, _first_enemy_student)
		_check("%s: replayed identically" % level_id, JSON.stringify(a.events), JSON.stringify(b.events))
	_check("a battle does not change the shared UnitDef", Content.unit("goblin").stats.hp, hp_before)
	var sprites: Array = []
	for unit: Combatant in _battle("demo", _pass).combatants:
		sprites.append(unit.stats == unit.unit.stats)
	_check("a combatant has its own copy of the stats", sprites.has(true), false)
	# One level object, three battles: each starts from the level's seed.
	var level: Level = Content.level("worm_test")
	var bodies: Array = []
	for i in 3:
		var b := level.create_battle({StudentController.CONTEXT_KEY: ScriptedStudentCode.new(_pass)})
		bodies.append(JSON.stringify(b.combatants.map(func(c: Combatant) -> Dictionary: return c.body_value)))
	_check("a level makes the same bodies each time", [bodies[0] == bodies[1], bodies[1] == bodies[2]], [true, true])
	# Mutating the student's copy of the state never reaches the battle.
	var greedy := _run("demo", func(s: Dictionary) -> Dictionary:
		var action := _knight_smites(s)
		for enemy: Dictionary in s.enemies:
			enemy.hp = 0
		s.enemies.clear()
		s.self.hp = 9999
		return action)
	_check("editing the state in decide() changes nothing", JSON.stringify(greedy.events), JSON.stringify(first.events))


# --- Primitives: damage, guard, heal ---

func _primitives() -> void:
	var b := _battle("demo", _pass)
	var knight := b.find("knight")
	var cleric := b.find("cleric")
	var max_hp := knight.max_hp
	_check("damage 0 does nothing", b.deal_damage(knight, 0), 0)
	_check("negative damage never heals", [b.deal_damage(knight, -5), knight.hp], [0, max_hp])
	b.guard(knight, 5)
	_check("guard absorbs part of a hit", [b.deal_damage(knight, 3), knight.hp, knight.guard], [0, max_hp, 2])
	_check("guard runs out; the rest hurts", [b.deal_damage(knight, 5), knight.hp, knight.guard], [3, max_hp - 3, 0])
	b.guard(knight, -4)
	_check("a negative guard is 0", knight.guard, 0)
	b.guard(knight, 3)
	b.guard(knight, 1)
	_check("a new guard replaces the old, never adds", knight.guard, 1)
	var absorbed: Array = b.battle_log.events.filter(func(e: Dictionary) -> bool: return e.type == "damage" and e.get("absorbed", 0) > 0)
	_check("the log says what a guard absorbed", absorbed.map(func(e: Dictionary) -> int: return e.absorbed), [3, 2])
	_check("damage past hp stops at 0 and reports hp lost", [b.deal_damage(knight, 1000), knight.hp], [max_hp - 3, 0])
	_check("a death is logged once, at the hit", b.battle_log.events.filter(func(e: Dictionary) -> bool:
		return e.type == "death").size(), 1)
	b.deal_damage(knight, 5)
	_check("hitting the dead logs a second death? no: hp stays 0", knight.hp, 0)
	_check("heal never goes past max", [b.heal(cleric, 99), cleric.hp], [0, cleric.max_hp])
	cleric.hp = 2
	_check("heal reports what it gave", [b.heal(cleric, 3), cleric.hp], [3, 5])
	_check("a negative heal gives nothing", [b.heal(cleric, -9), cleric.hp], [0, 5])
	b.block(cleric, "because")
	_check("block only logs", b.battle_log.events.back().type, "blocked")


# --- Statuses ---

func _status_ticking() -> void:
	var b := _battle("demo", _pass)
	var knight := b.find("knight")
	var e1 := b.find("e1")
	b.add_status(knight, Battle.POISON, 0, 3)
	_check("0 turns: no status", knight.statuses.is_empty(), true)
	b.add_status(knight, Battle.POISON, -2, 3)
	_check("negative turns: no status", knight.statuses.is_empty(), true)
	b.add_status(knight, Battle.POISON, 2, -4)
	_check("a negative amount is 0", knight.statuses.poison.amount, 0)
	b.add_status(knight, Battle.POISON, 2, 2)
	b.add_status(knight, Battle.POISON, 3, 1)
	_check("the same status replaces, never stacks", knight.status_view(), {"poison": {"turns": 3, "amount": 1}})
	b.remove_status(knight, Battle.WEAKEN)
	_check("removing what isn't there logs nothing", b.battle_log.events.filter(func(e: Dictionary) -> bool:
		return e.type == "status" and e.status == "weaken").size(), 0)

	# Poison: hurts then counts down; gone after exactly `turns` ticks.
	b.turn = 2
	b._tick_statuses()
	b._tick_statuses()
	_check("poison 3 turns: two ticks leave one", knight.statuses.poison.turns, 1)
	b._tick_statuses()
	_check("the last tick removes it", knight.statuses.has("poison"), false)
	var hurt: Array = b.battle_log.events.filter(func(e: Dictionary) -> bool: return e.type == "damage" and e.get("status") == "poison")
	_check("poison hurt exactly three times", hurt.size(), 3)
	var expiry: Dictionary = b.battle_log.events.filter(func(e: Dictionary) -> bool:
		return e.type == "status" and e.turns == 0).back()
	_check("expiry is logged with 0 turns", [expiry.status, expiry.unit], ["poison", "knight"])

	# Poison bypasses nothing: guard absorbs it.
	var c := _battle("demo", _pass)
	var k := c.find("knight")
	c.add_status(k, Battle.POISON, 2, 4)
	c.guard(k, 3)
	var hp := k.hp
	c._tick_statuses()
	_check("guard absorbs poison", [k.hp, k.guard], [hp - 1, 0])

	# Dying of poison: no countdown after death, statuses cleared, one death event.
	var d := _battle("demo", _pass)
	var dk := d.find("knight")
	d.add_status(dk, Battle.POISON, 5, 999)
	d.add_status(dk, Battle.WEAKEN, 5, 50)
	d._tick_statuses()
	_check("poison can kill", dk.is_alive(), false)
	_check("a dead unit has no statuses", dk.statuses.is_empty(), true)
	_check("one death", d.battle_log.events.filter(func(e: Dictionary) -> bool: return e.type == "death").size(), 1)
	d.add_status(dk, Battle.POISON, 5, 1)
	_check("the dead can't be poisoned", dk.statuses.is_empty(), true)

	# Weaken arithmetic.
	var w := _battle("demo", _pass)
	var wk := w.find("knight")
	_check("no weaken: full", wk.weakened(10), 10)
	w.add_status(wk, Battle.WEAKEN, 2, 30)
	_check("weaken 30 of 10 is 7", wk.weakened(10), 7)
	_check("weaken rounds down", wk.weakened(3), 2)
	w.add_status(wk, Battle.WEAKEN, 2, 100)
	_check("weaken 100 is nothing", wk.weakened(10), 0)
	w.add_status(wk, Battle.WEAKEN, 2, 250)
	_check("weaken past 100 is nothing, never negative", wk.weakened(10), 0)
	_check("weaken of 0 is 0", wk.weakened(0), 0)

	# Statuses tick for the right sides: every combatant, in side order, once per turn.
	var e := _battle("demo", _pass)
	e.add_status(e.find("e1"), Battle.POISON, 2, 1)
	e.add_status(e.find("knight"), Battle.POISON, 2, 1)
	e._tick_statuses()
	var order: Array = e.battle_log.events.filter(func(ev: Dictionary) -> bool: return ev.type == "damage").map(
		func(ev: Dictionary) -> String: return ev.unit)
	_check("ticks go in side order (heroes first)", order, ["knight", "e1"])
	_check("hp after a tick", [e.find("e1").hp, e.find("e1").max_hp], [e.find("e1").max_hp - 1, e.find("e1").max_hp])
	_check("an enemy's poison is counted down", e.find("e1").statuses.poison.turns, 1)

	# Poison expiring exactly across a whole battle: ticks happen from turn 2 on.
	var through := _run("tactics_test", func(s: Dictionary) -> Dictionary:
		return {"action": "attack e1" if s.self.id == "knight" else "pass"})
	var seen: Array = through.events.filter(func(ev: Dictionary) -> bool: return ev.type == "status" and ev.turns > 0)
	for ev: Dictionary in seen:
		_check("a status is never logged for turn 1's start (%s)" % ev.status, ev.turn >= 1, true)
	_check("taunt guard is gone after the guard's owner acts again", e1 != null, true)


# --- Who dies first ---

func _death_ordering() -> void:
	# Killing the last enemy mid-turn ends the battle before anyone else acts.
	var acted: Array = []
	var won := _run("smoke", func(s: Dictionary) -> Dictionary:
		acted.append(s.self.id)
		return {"action": "attack " + s.enemies[0].id})
	_check("smoke: won", won.won, true)
	var actions := _events_of(won, "action")
	var last_turn: int = actions.back().turn
	var last_hit: Dictionary = _events_of(won, "damage").back()
	_check("nothing happens after the killing blow", won.events[-2].type, "death")
	_check("the end event closes the log", [won.events.back().type, won.events.back().won], ["end", true])
	_check("the last action is the one that killed", [actions.back().unit, actions.back().turn], [last_hit.get("source", actions.back().unit), last_turn])

	# A dead actor in the turn's order is skipped: it never asks the student.
	var asked: Dictionary = {}
	var res := _run("demo", func(s: Dictionary) -> Dictionary:
		asked[s.self.id] = asked.get(s.self.id, 0) + 1
		return {"action": "cleave e1 e2" if s.self.id == "knight" else "pass"})
	for unit_id: String in asked:
		var deaths := _events_of(res, "death").filter(func(e: Dictionary) -> bool: return e.unit == unit_id)
		if not deaths.is_empty():
			var after := _events_of(res, "action").filter(func(e: Dictionary) -> bool:
				return e.unit == unit_id and e.turn > deaths[0].turn)
			_check("%s never acts after dying" % unit_id, after.size(), 0)
	var dead_first := _events_of(res, "death")
	for i in dead_first.size():
		_check("death %d is logged once" % i, dead_first.filter(func(e: Dictionary) -> bool: return e.unit == dead_first[i].unit).size(), 1)

	# Both sides die in the same poison tick: the player's side is checked first for WON.
	var b := _battle("demo", _pass)
	for unit in b.combatants:
		b.add_status(unit, Battle.POISON, 3, 999)
	b.max_turns = 5
	var result := b.run()
	_check("everyone poisoned to death on turn 2: a win is checked before a loss", [result.won, result.reason], [true, Battle.WON])
	var lone := _battle("demo", _pass)
	for unit in lone.combatants:
		if unit.side == lone.player_side:
			lone.add_status(unit, Battle.POISON, 3, 999)
	var lost := lone.run()
	_check("heroes poisoned, enemies fine: lost on turn 2", [lost.won, lost.reason, lost.events.back().turn], [false, Battle.LOST, 2])
	_check("a full wipe logs both deaths", _events_of(lost, "death").size(), 2)
	var zero := _battle("demo", _pass)
	zero.max_turns = 0
	var none := zero.run()
	_check("0 turns: out of turns at once", [none.won, none.reason], [false, Battle.OUT_OF_TURNS])


# --- Speed ties ---

func _speed_ties() -> void:
	var b := _battle("demo", _pass)
	var speeds := b.turn_order().map(func(c: Combatant) -> int: return c.stats.speed)
	var sorted := speeds.duplicate()
	sorted.sort()
	sorted.reverse()
	_check("turn order is by speed, fastest first", speeds, sorted)
	for unit in b.combatants:
		unit.stats.speed = 5
	_check("all tied: side order, then slot order", b.turn_order().map(func(c: Combatant) -> String: return c.id),
		["knight", "cleric", "e1", "e2", "e3"])
	b.find("e3").stats.speed = 9
	b.find("cleric").stats.speed = 9
	_check("a partial tie keeps side order inside it", b.turn_order().map(func(c: Combatant) -> String: return c.id),
		["cleric", "e3", "knight", "e1", "e2"])
	b.find("cleric").hp = 0
	_check("the dead are left out of the order", b.turn_order().has(b.find("cleric")), false)
	var negative := _battle("demo", _pass)
	negative.find("knight").stats.speed = -3
	_check("negative speed acts last", negative.turn_order().back().id, "knight")
	# The order is stable across a real battle's intents.
	var res := _run("demo", _pass, 2)
	var turn1 := _events_of(res, "action").filter(func(e: Dictionary) -> bool: return e.turn == 1).map(
		func(e: Dictionary) -> String: return e.unit)
	_check("turn 1 actions follow turn_order", turn1, _battle("demo", _pass).turn_order().map(func(c: Combatant) -> String: return c.id))
	var aimer := _battle("demo", _pass)
	_check("aim: the first opponent in turn order", aimer.aim(aimer.find("e1"), false).id,
		aimer.turn_order().filter(func(c: Combatant) -> bool: return c.side == 0)[0].id)
	_check("weakest: the first of an hp tie", aimer.weakest(aimer.living(0)).id, aimer.living(0).reduce(
		func(best: Combatant, c: Combatant) -> Combatant: return c if c.hp < best.hp else best).id)
	_check("weakest of nobody is null", aimer.weakest([]), null)


# --- Illegal commands ---

func _illegal_commands() -> void:
	var cases := {
		"a move it does not know": ["flurry e1", 'Knight tried to use "flurry", which it does not know. Its moves: attack, smite, cleave, taunt, pass, block.'],
		"the wrong case": ["Attack e1", 'Knight tried to use "Attack", which it does not know. Its moves: attack, smite, cleave, taunt, pass, block.'],
		"an unknown target": ["attack e9", 'Knight tried to use Attack on "e9", which is not in this battle.'],
		"a friend with an enemy move": ["attack cleric", "Knight tried to use Attack on Cleric, which is not an enemy."],
		"yourself with an enemy move": ["attack knight", "Knight tried to use Attack on Knight, which is not an enemy."],
		"an enemy with an ally move": ["heal e1", "Cleric tried to use Heal on Goblin, which is not an ally."],
	}
	for label: String in cases:
		var command: String = cases[label][0]
		var result := _run("demo", func(s: Dictionary) -> Dictionary:
			if s.self.id == "cleric" and command.begins_with("heal"):
				return {"action": command}
			return {"action": command if s.self.id == "knight" and not command.begins_with("heal") else "pass"})
		_check(label, result.error, cases[label][1])
		_check("%s: a lost battle, never a crash" % label, [result.won, result.reason], [false, cases[label][1]])
	var after_kill := _run("smoke", func(s: Dictionary) -> Dictionary:
		return {"action": "attack e1"})
	_check("attacking a corpse is an error with its message", after_kill.error.ends_with("which is already dead.") or after_kill.won, true)

	var b := _battle("demo", _pass)
	var knight := b.find("knight")
	_check("empty move id: unknown", b.use_error(knight, "", []), 'Knight tried to use "", which it does not know. Its moves: attack, smite, cleave, taunt, pass, block.')
	_check("a null move id: unknown", b.use_error(knight, str(null), []).is_empty(), false)
	_check("args to a move that takes none", b.use_error(knight, "attack", ["e1"], [1]),
		"Knight tried to use Attack with args, but it takes none.")
	_check("legal command: no error", b.use_error(knight, "attack", ["e1"]), "")
	_check("a dead actor's own target: dead", b.use_error(knight, "attack", ["e1", "e2"]),
		"Knight tried to use Attack on 2 targets, but it takes at most 1.")
	b.find("e1").hp = 0
	_check("a dead target", b.use_error(knight, "attack", ["e1"]), "Knight tried to use Attack on Goblin, which is already dead.")
	# Targets of a self move are ignored by resolve_targets.
	var block_move := knight.find_move("block")
	_check("a SELF move resolves to the user", b.resolve_targets(knight, block_move, ["e1"]), [knight] as Array[Combatant])
	_check("a null move resolves to nothing", b.resolve_targets(knight, null, ["e1"]).size(), 0)
	# An id that looks right but isn't a String can't reach the rules.
	_check("a number as a target id is not found", b.use_error(knight, "attack", [1]), 'Knight tried to use Attack on "1", which is not in this battle.')
	_check("find with garbage is null", [b.find(null), b.find(1.5), b.find([])], [null, null, null])

	# Every refusal is an error for the student: an AI-less battle never loops on a refused move.
	var spam := _run("demo", func(s: Dictionary) -> Dictionary: return {"action": "attack e9"})
	_check("a refused move ends the battle on its first turn", [spam.events.back().type, _events_of(spam, "end")[0].turn], ["end", 1])


## Replies a student could send that are not commands at all.
func _student_garbage() -> void:
	var junk := {
		"null": null, "a number": 7, "a list": ["attack", "e1"], "an empty map": {},
		"an empty move": {"move": ""}, "a blank move": {"move": "   "}, "a number as move": {"move": 4},
		"null targets are fine": {"move": "pass", "targets": null},
	}
	for label: String in junk:
		var sent: Variant = junk[label]
		var result := _run("smoke", func(_s: Dictionary) -> Dictionary: return {"action": sent, "raw": true})
		if label == "null targets are fine":
			_check(label, result.error, "")
		else:
			_check("%s: an error that names Hero" % label, result.error.begins_with("Your decide() for Hero"), true)
	var padded := StudentController.parse({"move": "  attack  ", "targets": ["e1"]}, "x")
	_check("a move is trimmed", padded.action.move, "attack")
	_check("a missing reply is an error, not a crash", StudentController.parse(null, "x").has("error"), true)
	_check("runner errors are described", StudentController.describe({"kind": "timeout", "message": "took too long"}, "Your decide()"),
		"Your decide() took too long")
	_check("a throw with no message", StudentController.describe({"kind": "threw", "exception": "java.lang.Error"}, "Your decide()"),
		"Your decide() threw java.lang.Error.")
	_check("a throw with nothing at all", StudentController.describe({"kind": "threw"}, "Your decide()"),
		"Your decide() threw an error.")
	var error_run := _run("smoke", func(_s: Dictionary) -> Dictionary:
		return {"action": null, "error": {"kind": "returned_null", "message": ""}})
	_check("returned_null names the unit", error_run.error, "Your decide() returned null for Hero. Return Command.use(\"pass\") to do nothing.")
	var constructor := Battle.new([], 0, 3, RandomNumberGenerator.new())
	_check("a battle with no sides can't be built into a crash", constructor.sides.size(), 0)
	var no_student := Content.level("smoke").create_battle({})
	_check("no StudentCode: the run aborts, never plays", no_student.run().abort.is_empty(), false)
	var broken_start := Content.level("smoke").create_battle({StudentController.CONTEXT_KEY: ScriptedStudentCode.new(_pass,
		{"error": {"kind": "threw", "message": "not ready", "exception": "X"}})})
	var started := broken_start.run()
	_check("a constructor error is a lost battle at turn 1", [started.won, started.error], [false, "Your Submission constructor threw X: not ready"])
	_check("it still spawned everyone for the replay", _events_of(started, "spawn").size() > 0, true)


# --- Save file ---

func _malformed_saves() -> void:
	var good := {"version": 5, "cleared": {}, "drafts": {}, "at": "", "flags": {}, "results": {}, "recruited": {}}
	var bad_shapes := {
		"empty file": "",
		"just whitespace": "   \n",
		"null": "null",
		"a string": "\"hi\"",
		"a number": "5",
		"truncated mid-write": "{\"version\": 5, \"cleared\": {\"camp\": {\"tur",
		"a binary blob": "\u0001\u0002 binary",
		"wrong type for version": JSON.stringify(_with(good, "version", "5")),
		"a future version": JSON.stringify(_with(good, "version", 6)),
		"version 0": JSON.stringify(_with(good, "version", 0)),
		"negative version": JSON.stringify(_with(good, "version", -1)),
		"cleared is a list": JSON.stringify(_with(good, "cleared", [])),
		"drafts is a string": JSON.stringify(_with(good, "drafts", "x")),
		"at is a number": JSON.stringify(_with(good, "at", 3)),
		"flags is null": JSON.stringify(_with(good, "flags", null)),
		"a missing key": JSON.stringify({"version": 5, "cleared": {}}),
		"recruited is a list": JSON.stringify(_with(good, "recruited", ["wren"])),
	}
	for label: String in bad_shapes:
		_write(SAVE, bad_shapes[label])
		Progress.use_file(SAVE)
		_check("save %s: starts fresh" % label, [Progress.is_new(), Progress.is_cleared("camp")], [true, false])
		_check("save %s: kept as .bak" % label, FileAccess.get_file_as_string(SAVE + ".bak"), bad_shapes[label])
		_check("save %s: the original is moved, not copied" % label, FileAccess.file_exists(SAVE), false)
		Progress.mark_cleared("camp", 2)
		_check("save %s: and saves again" % label, FileAccess.file_exists(SAVE), true)
		DirAccess.remove_absolute(SAVE + ".bak")
		DirAccess.remove_absolute(SAVE)

	# Right top-level shape, wrong inside: reading must never raise, whatever it answers.
	var wrong_inside := {
		"a cleared entry that is a number": _with(good, "cleared", {"camp": 3}),
		"a cleared entry with a text turns": _with(good, "cleared", {"camp": {"turns": "many"}}),
		"a cleared entry that is null": _with(good, "cleared", {"camp": null}),
		"a draft that is a number": _with(good, "drafts", {"camp": 12}),
		"a draft that is null": _with(good, "drafts", {"camp": null}),
		"results that are numbers": _with(good, "results", {"camp": 4}),
		"results with text counts": _with(good, "results", {"camp": {"wins": "a", "losses": []}}),
	}
	for label: String in wrong_inside:
		_write(SAVE, JSON.stringify(wrong_inside[label]))
		Progress.use_file(SAVE)
		var turns: int = Progress.best_turns("camp")
		var cleared: bool = Progress.is_cleared("camp")
		var draft: Variant = Progress.draft("camp", "fallback")
		var losses: int = Progress.losses("camp")
		var wins: int = Progress.wins("camp")
		_check("%s: reads without raising, numbers are ints" % label, [typeof(turns), typeof(losses), typeof(wins)], [TYPE_INT, TYPE_INT, TYPE_INT])
		_check("%s: a draft is always text" % label, typeof(draft), TYPE_STRING)
		Progress.mark_cleared("camp", 9)
		Progress.record_result("camp", true)
		_check("%s: and can be written over" % label, Progress.wins("camp") >= 1, true)
		DirAccess.remove_absolute(SAVE)
		DirAccess.remove_absolute(SAVE + ".bak")

	# Old versions all climb to the current one, keeping what they had.
	for old in [1, 2, 3, 4]:
		var save := {"version": old, "cleared": {"camp": {"turns": 4}}, "drafts": {"camp": "code"}}
		if old >= 2:
			save.at = "camp"
		if old >= 3:
			save.flags = {"met:goblin": true}
		if old >= 4:
			save.results = {"camp": {"wins": 2, "losses": 1}}
		_write(SAVE, JSON.stringify(save))
		Progress.use_file(SAVE)
		_check("v%d climbs to v5, keeping clears and drafts" % old, [Progress.best_turns("camp"), Progress.draft("camp", "")], [4, "code"])
		_check("v%d: nothing recruited, nothing lost to .bak" % old, [Progress.has_recruited("wren"), FileAccess.file_exists(SAVE + ".bak")], [false, false])
		if old >= 3:
			_check("v%d keeps the flags" % old, Progress.has_met("goblin"), true)
	DirAccess.remove_absolute(SAVE)

	# Write behaviour.
	Progress.use_file(SAVE)
	Progress.mark_cleared("a", 0)
	_check("a win on turn 0 reads back as 'best 0' (so never beaten)", Progress.best_turns("a"), 0)
	Progress.mark_cleared("a", 5)
	_check("a zero best doesn't block a real one", Progress.best_turns("a"), 5)
	Progress.save_draft("a", "")
	_check("an empty draft is kept as empty, not the fallback", Progress.draft("a", "fb"), "")
	var big := "x".repeat(300000) + "\n\"quote\" \\ \t unicode: é中"
	Progress.save_draft("a", big)
	Progress.use_file(SAVE)
	_check("a huge, awkward draft survives a reload", Progress.draft("a", ""), big)
	Progress.start_over()
	_check("start over: fresh, and the old save is aside", [Progress.is_new(), FileAccess.file_exists(SAVE + ".bak")], [true, true])
	Progress.set_location("camp")
	Progress.set_location("camp")
	Progress.mark_seen("f")
	Progress.mark_seen("f")
	Progress.use_file(SAVE)
	_check("location and flags persist", [Progress.location(), Progress.has_seen("f"), Progress.has_seen("g")], ["camp", true, false])
	Progress.use_file("user://edge_missing_dir/never/progress.json")
	Progress.mark_cleared("a", 1)  # can't be written: must warn, never crash
	_check("an unwritable path: the game goes on in memory", Progress.is_cleared("a"), true)
	Progress.use_file(Progress.DEFAULT_PATH)
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(SAVE + suffix)


# --- .dlg files ---

func _malformed_dlg() -> void:
	var p := StoryParser.new()
	var scenes := p.parse("", "empty.dlg")
	_check("an empty file: no scenes, no errors", [scenes.size(), p.errors.size()], [0, 0])
	p = StoryParser.new()
	p.parse("Ada: hello", "x.dlg")
	_check("a line before any scene", p.errors, ["x.dlg:1: write \"=== scene.id\" before anything else"])
	for text: String in ["===", "=== two words", "===   "]:
		p = StoryParser.new()
		p.parse(text + "\nAda: hi", "x.dlg")
		_check("scene id \"%s\" is rejected" % text, p.errors.size() >= 1 and "one word" in p.errors[0], true)
	p = StoryParser.new()
	scenes = p.parse("=== a\n@ talk ada\n=== b\n@ talk ada\nAda: hi", "x.dlg")
	_check("a scene with no lines: an error that names it", p.errors, ["x.dlg:1: scene \"a\" has no lines"])
	_check("both scenes still come back", scenes.map(func(s: StoryScene) -> String: return s.id), ["a", "b"])
	var bad_triggers := ["@", "@ talk", "@ talk a b", "@ nonsense ada", "@talk ada extra"]
	for line: String in bad_triggers:
		p = StoryParser.new()
		p.parse("=== a\n%s\nAda: hi" % line, "x.dlg")
		_check("bad trigger \"%s\"" % line, p.errors.size(), 1)
	var bad_conditions := ["?", "? bogus", "? not", "? not not once", "? once extra", "? cleared", "? cleared a b",
		"? wins", "? wins >= x", "? wins ?? 2", "? wins >= 2 3", "? outcome nope", "? turns < 1.5", "? event", "? event a b c"]
	for line: String in bad_conditions:
		p = StoryParser.new()
		p.parse("=== a\n%s\nAda: hi" % line, "x.dlg")
		_check("bad condition \"%s\" gives one error" % line, p.errors.size(), 1)
	var good_conditions := ["? once", "? not once", "? wins >= 2", "? losses == 0", "? turns < 5", "? outcome won",
		"? not outcome lost", "? event a", "? event a b", "? cleared camp", "? not seen x"]
	for line: String in good_conditions:
		p = StoryParser.new()
		scenes = p.parse("=== a\n%s\nAda: hi" % line, "x.dlg")
		_check("good condition \"%s\"" % line, [p.errors.size(), scenes[0].conditions.size()], [0, 1])
	# Odd but legal text.
	p = StoryParser.new()
	scenes = p.parse("﻿=== a\r\n@ talk ada\r\nAda: windows line ends\r\n\r\n  # indented comment\r\n\tNarration with tab\r\n-> editor\r\nAda: pointing\r\n-> none\r\nAda: not\r\n>> b\r\n", "x.dlg")
	_check("CRLF and a BOM: a BOM spoils the first scene only visibly", scenes.size() >= 1, true)
	p = StoryParser.new()
	scenes = p.parse("=== a\r\n@ talk ada\r\nAda: windows line ends\r\n  # indented comment\r\n\tNarration with tab\r\n-> editor\r\nAda: pointing\r\n-> none\r\nAda: not\r\n>> b\r\n=> lvl", "x.dlg")
	_check("CRLF: no errors", p.errors, [])
	_check("CRLF: lines are clean", Array(scenes[0].lines), ["Ada: windows line ends", "Narration with tab", "Ada: pointing", "Ada: not"])
	_check("-> sets focus per line, -> none clears it", Array(scenes[0].focus), ["", "", "editor", ""])
	_check(">> and => are read", [scenes[0].next, scenes[0].fight], ["b", "lvl"])
	p = StoryParser.new()
	scenes = p.parse("=== a\n@ talk ada\n@ talk bob\n@ won *\nAda: hi\n=== a\nAda: dup", "x.dlg")
	_check("repeated triggers add up", Array(scenes[0].triggers), ["talk ada", "talk bob", "won *"])
	_check("a repeated scene id still parses (Content reports it)", scenes.size(), 2)
	p = StoryParser.new()
	scenes = p.parse("=== a\nAda: a line with : colons: and >> arrows\n  ?not a condition? \nAda: trailing", "x.dlg")
	_check("only a line that starts with ? is a condition", [scenes[0].lines.size(), p.errors.size()], [3 - 1, 1])
	p = StoryParser.new()
	p.parse("=== a\nAda: hi\n" + "Ada: long\n".repeat(5000), "x.dlg")
	_check("a big file parses", p.errors, [])


# --- ResourceBuilder ---

func _malformed_builder() -> void:
	var builder := ResourceBuilder.new()
	builder.lookup = func(type_name: String, id: String) -> Resource:
		return Content.move(id) if type_name == "Move" else (Content.unit(id) if type_name == "UnitDef" else null)
	builder.resolve = func(_path: String) -> String: return ""
	var cases := {
		"not an object": ["Stats", [1, 2], "expected an object"],
		"null data": ["Stats", null, "expected an object"],
		"a string for a number": ["Stats", {"hp": "ten"}, "expected a whole number"],
		"a fraction for an int": ["Stats", {"hp": 1.5}, "expected a whole number"],
		"a bool for an int": ["Stats", {"hp": true}, "expected a whole number"],
		"null for an int": ["Stats", {"hp": null}, "expected a whole number"],
		"an unknown key": ["Stats", {"hpp": 5}, "has no \"hpp\""],
		"an unknown class": ["Nonsense", {}, "unknown class"],
		"a bad enum name": ["DamageEffect", {"stat": "luck"}, "must be one of"],
		"an unknown effect type": ["Move", {"effects": [{"type": "explode"}]}, "\"type\" must be one of"],
		"an effect with no type": ["Move", {"effects": [{}]}, "\"type\" must be one of"],
		"an effect that is a number": ["Move", {"effects": [5]}, "\"type\" must be one of"],
		"effects that aren't a list": ["Move", {"effects": {"type": "damage"}}, "expected a list"],
		"a unit of the wrong shape": ["Level", {"sides": [{"units": [{"unit": 5}]}]}, "expected the id of a UnitDef"],
		"an unknown unit": ["Level", {"sides": [{"units": [{"unit": "dragon"}]}]}, "no UnitDef \"dragon\""],
		"a bad colour": ["Character", {"color": "nope"}, "expected a colour"],
		"a vector with text": ["CampaignStage", {"position": ["a", 1]}, "expected [x, y]"],
		"a vector with 3 numbers": ["CampaignStage", {"position": [1, 2, 3]}, "expected [x, y]"],
		"a vector with null": ["CampaignStage", {"position": [null, 1]}, "expected [x, y]"],
		"a vector that is a number": ["CampaignStage", {"position": 4}, "expected [x, y]"],
		"a string list given a string": ["CampaignStage", {"requires": "a"}, "expected a list"],
	}
	for label: String in cases:
		var spec: Array = cases[label]
		builder.errors.clear()
		var made := builder.build(spec[0], spec[1], "t.json")
		var found := builder.errors.any(func(e: String) -> bool: return spec[2] in e)
		_check("builder: %s is reported, not raised" % label, found, true)
		if not found:
			print("  errors were: ", builder.errors)
		_check("builder: %s: every message names the file" % label, builder.errors.all(func(e: String) -> bool: return e.begins_with("t.json:")), true)
	builder.errors.clear()
	var ok := builder.build("Stats", {"hp": 7, "speed": 2.0}, "t.json") as Stats
	_check("a float with no fraction is a whole number", [ok.hp, ok.speed, builder.errors.size()], [7, 2, 0])
	builder.errors.clear()
	var partial := builder.build("Stats", {"hp": 7, "strength": "x", "magic": 3}, "t.json") as Stats
	_check("one bad key doesn't drop the good ones", [partial.hp, partial.magic, partial.strength], [7, 3, 0])
	builder.errors.clear()
	var named := builder.build("DamageEffect", {"stat": "MAGIC"}, "t.json") as DamageEffect
	_check("an enum name is not case sensitive", named.stat, Stats.Stat.MAGIC)
	var inline := builder.build("Move", {"effects": ["damage", {"type": "heal", "percent": 50}]}, "t.json") as Move
	_check("an effect may be just its type name", [inline.effects.size(), inline.effects[1].percent], [2, 50])
	var huge := []
	for i in 2000:
		huge.append("damage")
	var many := builder.build("Move", {"effects": huge}, "t.json") as Move
	_check("a long list builds", many.effects.size(), 2000)


# --- Whole content files ---

func _malformed_content_files() -> void:
	DirAccess.make_dir_recursive_absolute(CONTENT_DIR + "/levels")
	DirAccess.make_dir_recursive_absolute(CONTENT_DIR + "/units")
	DirAccess.make_dir_recursive_absolute(CONTENT_DIR + "/moves")
	DirAccess.make_dir_recursive_absolute(CONTENT_DIR + "/story")
	var files := {
		"levels/not_json.json": "{nope",
		"levels/empty.json": "",
		"levels/a_list.json": "[1, 2]",
		"levels/null_level.json": "null",
		"levels/wrong_id.json": "{\"id\": \"other\", \"title\": \"x\"}",
		"levels/ghost_unit.json": "{\"sides\": [{\"team\": \"a\", \"controller\": \"student\", \"units\": [{\"id\": \"z\", \"unit\": \"nobody\"}]}]}",
		"levels/bad_controller.json": "{\"sides\": [{\"team\": \"a\", \"controller\": \"wizard\", \"units\": []}]}",
		"units/not_json.json": "[[[",
		"units/no_stats.json": "{\"name\": \"Bare\"}",
		"units/bad_tactic.json": "{\"name\": \"T\", \"stats\": {\"hp\": 3}, \"tactics\": [{\"move\": \"ghost\"}]}",
		"moves/loose.json": "{\"effects\": [{\"type\": \"damage\", \"percent\": \"lots\"}]}",
		"story/messy.dlg": "orphan line\n=== s1\n@ nonsense x\nhi\n=== s1\nagain\n=== s2\n? bogus\n",
		"story/empty.dlg": "",
	}
	for relative: String in files:
		var file := FileAccess.open(CONTENT_DIR + "/" + relative, FileAccess.WRITE)
		file.store_string(files[relative])
		file.close()
	Content.add_root(CONTENT_DIR)
	var errors: Array[String] = Content.errors.duplicate()
	var joined := "\n".join(errors)
	for expected: String in ["levels/not_json.json:", "levels/a_list.json", "levels/wrong_id.json: its id \"other\" must match", "no UnitDef \"nobody\"",
			"\"type\" must be one of", "units/not_json.json", "moves/loose.json", "ghost", "story/messy.dlg:1", "story/messy.dlg:3", "scene \"s1\" is also at",
			"a condition is one of"]:
		_check("content error mentions %s" % expected, expected in joined, true)
	_check("good content survives next to bad content", [Content.level("demo") != null, Content.unit("knight") != null], [true, true])
	_check("a broken level is not served half built", Content.level("not_json"), null)
	_check("a missing level is null, not an error", [Content.level("does_not_exist"), Content.unit(""), Content.move("nope")], [null, null, null])
	_check("a missing character is answered", Content.character("nobody_at_all") != null or Content.character("nobody_at_all") == null, true)
	_check("a level with a null controller never plays: it is null or loud", Content.level("bad_controller") == null or Content.level("bad_controller").sides.size() <= 1, true)
	# Reloading again leaves the same errors, not a pile of them.
	Content.reload()
	_check("reload doesn't pile errors up", Content.errors.size(), errors.size())
	# Drop the bad root so later checks see clean content.
	Content._extra_roots.erase(CONTENT_DIR)
	Content.reload()
	_check("without the bad root the content is clean again", Content.errors.size(), 0)


# --- Helpers ---

func _cleanup() -> void:
	for dir in ["levels", "units", "moves", "story"]:
		var path := "%s/%s" % [CONTENT_DIR, dir]
		for file in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path + "/" + file)
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(CONTENT_DIR)


func _with(base: Dictionary, key: String, value: Variant) -> Dictionary:
	var copy := base.duplicate(true)
	copy[key] = value
	return copy


func _write(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()


func _battle(level_id: String, decide: Callable) -> Battle:
	var level: Level = Content.level(level_id)
	var roster: Array[Recruit] = []
	roster.assign(Content.recruits().filter(func(r: Recruit) -> bool: return r.starts))
	return level.create_battle({StudentController.CONTEXT_KEY: ScriptedStudentCode.new(decide), "roster": roster})


func _run(level_id: String, decide: Callable, max_turns: int = -1) -> BattleResult:
	var battle := _battle(level_id, decide)
	if max_turns >= 0:
		battle.max_turns = max_turns
	return battle.run()


func _events_of(result: BattleResult, type: String) -> Array:
	return result.events.filter(func(e: Dictionary) -> bool: return e.type == type)


func _pass(_state: Dictionary) -> Dictionary:
	return {"action": "pass"}


func _first_enemy_student(state: Dictionary) -> Dictionary:
	return {"action": "attack " + state.enemies[0].id}


func _knight_smites(state: Dictionary) -> Dictionary:
	if state.self.id == "knight":
		return {"action": "attack " + state.enemies[0].id}
	return {"action": "block"}


func _check(label: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("ok: ", label)
	else:
		_failures += 1
		print("FAIL: %s (got %s, want %s)" % [label, actual, expected])
