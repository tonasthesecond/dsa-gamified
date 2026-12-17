extends Node
## The content files, no server: the shipped files load clean; a later root overrides a file; mistakes in
## JSON, .dlg and cross-references come back as messages naming the file; and Story picks scenes by
## trigger and conditions. Exits 1 on failure.

const ROOT := "user://smoke_content_root"
const FILE := "user://smoke_content.json"

var _failures := 0


func _ready() -> void:
	_clean()
	Progress.use_file(FILE)
	_shipped()
	_builder()
	_parser()
	_overrides()
	_story()
	_clean()
	Progress.use_file(Progress.DEFAULT_PATH)
	Content.reload()
	print("ALL CONTENT CHECKS PASSED" if _failures == 0 else "%d CONTENT CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## What ships loads with no problems, and every level, unit and move it names is there.
func _shipped() -> void:
	_check("shipped content: no problems", Content.errors, [] as Array[String])
	_check("a level by id", Content.level("camp").title, "1-2 Goblin Camp")
	_check("its starter resolves to a file", Content.level("camp").starter_code, "res://content/starters/camp.java")
	_check("a unit by id, with its moves", Content.unit("worm").moves.map(func(m: Move) -> String: return m.id), ["attack", "coil"])
	_check("a unit's tactics, moves by id and aims by name", Content.unit("goblin").tactics.map(func(t: Tactic) -> Array:
		return [t.move.id, t.aim, t.every]), [["cheap_shot", Tactic.Aim.WEAKEST, 3], ["attack", Tactic.Aim.FIRST, 1]])
	_check("a move's id is its file name", Content.move("heal").id, "heal")
	_check("a crit question by id", Content.problem("middle") is MiddleValueProblem, true)
	_check("a character by name, any case", Content.character("ADA").id, "ada")
	_check("a missing level is null, not an error", Content.level("nope"), null)


## ResourceBuilder: enums by name, nested types, references by id, and every mistake named with its place.
func _builder() -> void:
	var builder := ResourceBuilder.new()
	builder.lookup = func(type_name: String, id: String) -> Resource:
		return Content.move(id) if type_name == "Move" else null
	builder.resolve = Content.resolve
	var move := builder.build("Move", {"name": "Zap", "target": "ally", "max_targets": 2,
		"effects": [{"type": "damage", "stat": "magic", "percent": 150}, "guard"]}, "moves/zap.json") as Move
	_check("enums by name", [move.target, (move.effects[0] as DamageEffect).stat], [Move.Target.ALLY, Stats.Stat.MAGIC])
	_check("a type written as just its name", move.effects[1] is GuardEffect, true)
	_check("a good file: no errors", builder.errors, [] as Array[String])
	builder.build("UnitDef", {"name": "Oops", "hp": 3, "moves": ["attack", "meteor"], "stats": {"speed": 1.5},
		"body": {"type": "tree"}}, "units/oops.json")
	_check_has("an unknown key names the class and lists its keys", builder.errors, "units/oops.json: hp: UnitDef has no \"hp\"")
	_check_has("a missing reference names the id", builder.errors, "units/oops.json: moves[1]: no Move \"meteor\"")
	_check_has("a wrong number type", builder.errors, "units/oops.json: stats.speed: expected a whole number")
	_check_has("an unknown type lists the known ones", builder.errors, "units/oops.json: body: \"type\" must be one of array, sorted_array, linked_list, cyclic_list")


## StoryParser: the format, and a mistake reported with its file and line.
func _parser() -> void:
	var parser := StoryParser.new()
	var scenes := parser.parse("# a comment\n\n=== one\n@ talk ada\n? once\n? not cleared camp\n? losses >= 2\n-> editor\nAda: Hi.\n-> none\nNarration here.\n>> two\n\n=== two\nPip: Bye.\n", "story/t.dlg")
	_check("two scenes, no errors", [scenes.size(), parser.errors], [2, [] as Array[String]])
	var one := scenes[0]
	_check("its trigger and conditions", [one.triggers, one.conditions.map(func(c: Dictionary) -> String: return c.name)],
		[PackedStringArray(["talk ada"]), ["once", "cleared", "losses"]])
	_check("not negates", one.conditions[1].not, true)
	_check("lines with what they point at", [one.line(0), one.line(1)],
		[{"speaker": "Ada", "text": "Hi.", "focus": "editor"}, {"speaker": "", "text": "Narration here.", "focus": ""}])
	_check("its next scene", one.next, "two")
	parser.parse("Ada: before any scene\n=== bad\n@ dance ada\n? losses many\n? hungry\n=== empty\n@ talk ada\n", "story/bad.dlg")
	_check_has("a line before any scene", parser.errors, "story/bad.dlg:1:")
	_check_has("an unknown trigger", parser.errors, "story/bad.dlg:3: a trigger is")
	_check_has("a bad comparison", parser.errors, "story/bad.dlg:4: \"losses\" is compared like")
	_check_has("an unknown condition", parser.errors, "story/bad.dlg:5: a condition is one of")
	_check_has("a scene with no lines", parser.errors, "story/bad.dlg:6: scene \"empty\" has no lines")


## A root added later replaces a shipped file of the same path, adds new ones, and can break cross-references.
func _overrides() -> void:
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("levels"))
	DirAccess.make_dir_recursive_absolute(ROOT.path_join("story"))
	var camp: Dictionary = JSON.parse_string(Content.read_text("levels/camp.json"))
	camp.title = "Overridden Camp"
	_write(ROOT.path_join("levels/camp.json"), JSON.stringify(camp))
	_write(ROOT.path_join("story/zz_extra.dlg"), "=== extra.hello\n@ talk ada\nNobody: Hello.\n>> nowhere\n")
	Content.add_root(ROOT)
	_check("the later root's file wins", Content.level("camp").title, "Overridden Camp")
	_check("other levels still come from the shipped root", Content.level("burrow").title, "2-1 Worm Burrow")
	_check("a new story file is read", Content.scene("extra.hello") != null, true)
	_check_has("an unknown speaker is reported", Content.errors, "scene \"extra.hello\": \"Nobody\" is not in characters.json")
	_check_has("a >> to nowhere is reported", Content.errors, "\">> nowhere\": no such scene")
	_write(ROOT.path_join("levels/camp.json"), "{\"title\": ")
	Content.reload()
	_check_has("broken JSON names the file and line", Content.errors, "levels/camp.json:")
	_check("and that level is missing, not the game", [Content.level("camp"), Content.level("burrow") != null], [null, true])


## Story.pick: the first scene that holds, in order; once; outcomes, counts and events; {turns} filled in.
func _story() -> void:
	DirAccess.remove_absolute(ROOT.path_join("levels/camp.json"))
	DirAccess.remove_absolute(ROOT.path_join("story/zz_extra.dlg"))
	# Files are read in name order, so "aa_" comes before every shipped story file.
	_write(ROOT.path_join("story/aa_extra.dlg"), "\n".join([
		"=== t.event", "@ replay answer", "? level camp", "? event right false", "? event question crit", "Cleric: Missed.",
		"=== t.many", "@ lost camp", "? losses >= 2", "Ada: {losses} losses, best {best}, {turns} turns.",
		"=== t.error", "@ lost camp", "? outcome error", "? once", "Ada: It crashed.",
		"=== t.any", "@ lost *", "Ada: Lost.",
	]))
	Content.reload()
	_check("the shipped content plus this file is clean", Content.errors, [] as Array[String])
	var ctx := {"level": "camp", "outcome": "error", "turns": 7}
	_check("the first scene that holds plays", Story.pick("lost", "camp", ctx).id, "t.error")
	Progress.mark_seen("scene:t.error")
	_check("once: not after it has played", Story.pick("lost", "camp", ctx).id, "t.any")
	Progress.record_result("camp", false)
	Progress.record_result("camp", false)
	Progress.mark_cleared("camp", 5)
	var many := Story.pick("lost", "camp", ctx)
	_check("counts from Progress", many.id, "t.many")
	_check("{placeholders} filled in", Story.fill(many, ctx).line(0).text, "2 losses, best 5, 7 turns.")
	_check("'*' matches any level", Story.pick("lost", "burrow", {"level": "burrow"}).id, "t.any")
	var miss := {"type": "answer", "question": "crit", "right": false}
	_check("event fields match as written", Story.pick("replay", "answer", {"level": "camp", "event": miss}).id, "t.event")
	var other := Story.pick("replay", "answer", {"level": "nest", "event": miss})
	_check("and every condition must hold", other == null or other.id != "t.event", true)


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _clean() -> void:
	for path in [FILE, FILE + ".bak", FILE + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	for folder in ["levels", "story"]:
		var dir := ROOT.path_join(folder)
		if DirAccess.dir_exists_absolute(dir):
			for file in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir.path_join(file))
			DirAccess.remove_absolute(dir)
	if DirAccess.dir_exists_absolute(ROOT):
		DirAccess.remove_absolute(ROOT)


func _check(label: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("ok: ", label)
	else:
		_failures += 1
		print("FAIL: %s (got %s, want %s)" % [label, actual, expected])


## Passes when one of `messages` contains `needle`.
func _check_has(label: String, messages: Array, needle: String) -> void:
	_check(label, messages.any(func(m: String) -> bool: return needle in m), true)
	if not messages.any(func(m: String) -> bool: return needle in m):
		print("  looked for: %s\n  in: %s" % [needle, messages])
