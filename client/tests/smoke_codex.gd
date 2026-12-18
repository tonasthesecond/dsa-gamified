extends Node
## The Codex, no server: its pages from content (basics, moves, a page per monster met with a worked
## example), its markup, opening and closing over a paused game, and a level that introduces a monster
## opening its page once, after the opening story. Exits 1 on failure.

const FILE := "user://smoke_codex.json"

var _failures := 0


func _ready() -> void:
	_clean()
	Progress.use_file(FILE)
	_pages()
	_markup()
	await _overlay()
	await _first_meeting()
	_clean()
	Progress.use_file(Progress.DEFAULT_PATH)
	print("ALL CODEX CHECKS PASSED" if _failures == 0 else "%d CODEX CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## The basics are always there; a monster's page only once it is met; every page's BBCode is balanced.
func _pages() -> void:
	var nobody := CodexPages.all(func(_id: String) -> bool: return false)
	_check("nobody met: the basics, in order", nobody.filter(func(p: Dictionary) -> bool: return p.group == CodexPages.BASICS)
		.map(func(p: Dictionary) -> String: return p.id), ["strategy", "functions", "recipes", "state", "moves", "java"])
	var move_ids := func(pages: Array[Dictionary]) -> Array:
		return pages.filter(func(p: Dictionary) -> bool: return p.group == CodexPages.MOVES).map(func(p: Dictionary) -> String: return p.id)
	_check("nobody met: a page per move the party can use, none of the monsters' own",
		["move:taunt" in move_ids.call(nobody), "move:block" in move_ids.call(nobody), "move:cheap_shot" in move_ids.call(nobody)], [true, true, false])
	_check("the move pages come after the basics", nobody[6].group, CodexPages.MOVES)
	_check_contains("a move page: its example call", _page(nobody, "move:cleave").text, "Command.use(\"cleave\").at(\"e1\", \"e2\")")
	_check_contains("a move page: a self move names no target", _page(nobody, "move:taunt").text, "Command.use(\"taunt\");")
	_check_contains("a move page: its cost", _page(nobody, "move:chill").text, "2 mana")
	_check_contains("a move page: who knows it", _page(nobody, "move:cleanse").text, "Cleric")
	var moves := _page(nobody, "moves")
	for move: Move in Content.moves():
		_check_contains("the moves page has %s" % move.id, moves.text, move.name)
	var everyone := CodexPages.all(func(_id: String) -> bool: return true)
	var monster_ids: Array = everyone.filter(func(p: Dictionary) -> bool: return p.group == CodexPages.MONSTERS) \
		.map(func(p: Dictionary) -> String: return p.id)
	_check("every enemy kind has a page, in campaign order", monster_ids.slice(0, 4),
		["unit:dummy", "unit:goblin", "unit:slime", "unit:wraith"])
	_check("no hero gets a monster page", "unit:knight" in monster_ids or "unit:cleric" in monster_ids, false)
	_check("everyone met: a page for every move", move_ids.call(everyone).size(), Content.moves().size())
	_check_contains("a monster's move: seen as an intent", _page(everyone, "move:cheap_shot").text, "cheap_shot knight")
	_check_contains("a monster's page: how it fights", _page(everyone, "unit:goblin").text, "every 3rd turn")
	var worm := _page(everyone, "unit:worm")
	_check_contains("the worm's page: its body", worm.text, "singly linked list")
	_check_contains("the worm's page: its crit", worm.text, "middle")
	_check_contains("the worm's page: the written example", worm.text, "two pointers")
	# The example's answer is the real one for the example body.
	var example := CodexPages._example(Content.unit("worm"))
	var answer: Variant = Content.unit("worm").crit.expected(null, null, example)
	_check_contains("the worm's page: the example's answer", worm.text, ".crit(%s)" % JSON.stringify(answer))
	_check_contains("a list that may loop: null can be the answer", _page(everyone, "unit:ouroboros").text, "cycle_start")
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	add_child(label)
	for found in everyone:
		label.text = found.text
		var shown := label.get_parsed_text()
		_check("%s: no markup left showing" % found.id, ["[code]", "[/", "[b]", "**", "```"].any(
			func(tag: String) -> bool: return tag in shown), false)
	label.queue_free()


func _markup() -> void:
	var bb := CodexPages.to_bbcode("## Head\n- item with `int[] a` and **bold**\n```\nint[] x = {1};\n```")
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	add_child(label)
	label.text = bb
	_check("markup: what shows", label.get_parsed_text(), "Head\n  • item with int[] a and bold\n\tint[] x = {1};   Copy")
	label.queue_free()
	_check("an unpaired backtick stays", CodexPages.to_bbcode("a ` b"), "a ` b")
	_check("a link", CodexPages.to_bbcode("see %s" % CodexPages.link("move:heal", "Heal")), "see [url=move:heal]Heal[/url]")
	var nobody := CodexPages.all(func(_id: String) -> bool: return false)
	_check_contains("the moves page links a move with a page", _page(nobody, "moves").text, "[url=move:heal]")
	_check("but not one without", "[url=move:cheap_shot]" in _page(nobody, "moves").text, false)
	var everyone := CodexPages.all(func(_id: String) -> bool: return true)
	_check_contains("a monster's moves link to their pages", _page(everyone, "unit:goblin").text, "[url=move:cheap_shot]")
	_check("a link to a written page", CodexPages.to_bbcode("{{state|The state}}"), "[url=state]The state[/url]")
	_check("a link to a heading", CodexPages.to_bbcode("{{state#rules|Rules}}"), "[url=state#rules]Rules[/url]")
	_check("a heading's anchor", CodexPages.anchor(" Reading it in Java! "), "reading_it_in_java")
	var two := "a\n```\nint x;\nint y;\n```\nb\n```\nreturn x;\n```"
	_check("code blocks: their lines, for Copy", CodexPages.code_blocks(two), ["int x;\nint y;", "return x;"] as Array[String])
	_check("a Copy link per block", [CodexPages.to_bbcode(two).count("[url=copy:"), "[url=copy:1]" in CodexPages.to_bbcode(two)], [2, true])
	for found in everyone:
		_check("%s: a Copy link for each code block" % found.id, found.text.count("[url=copy:"), found.code.size())
	var functions := _page(nobody, "functions")
	for needle in ["Command.use(\"attack\").at(\"e1\").crit(4)", ".rule(\"median\", 5.5)", ".args(2)",
			"public List<String> party(Map<String, Object> scouting)", "public Map<String, Object> decide(Map<String, Object> state)",
			"body.get(\"head\")", "kit.get(\"mana\")"]:
		_check("the functions page: %s" % needle, functions.code.any(func(code: String) -> bool: return needle in code), true)


## Opens on a page over a paused tree; F1 and Esc close it and the tree goes on.
func _overlay() -> void:
	Codex.open("state")
	_check("open: on the page asked for", [Codex.is_open(), Codex.page_id, get_tree().paused], [true, "state", true])
	Codex.open("unit:nobody")
	_check("a page that isn't there: stays where it was", Codex.page_id, "state")
	var esc := InputEventAction.new()
	esc.action = "menu"
	esc.pressed = true
	Input.parse_input_event(esc)
	await get_tree().process_frame
	_check("Esc closes it and the game goes on", [Codex.is_open(), get_tree().paused], [false, false])
	var f1 := InputEventAction.new()
	f1.action = "codex"
	f1.pressed = true
	Input.parse_input_event(f1)
	await get_tree().process_frame
	_check("F1 opens it on the last page", [Codex.is_open(), Codex.page_id], [true, "state"])
	_check("search: a move's page by its name", Codex.matching("cleanse").any(
		func(p: Dictionary) -> bool: return p.id == "move:cleanse"), true)
	_check("search: nothing for nonsense", Codex.matching("zzqx").size(), 0)
	_check("search: empty is every page", Codex.matching("  ").size(), Codex.pages.size())
	Codex.show_page("functions")
	await get_tree().process_frame
	var bar := Codex._text.get_v_scroll_bar()
	_check("a long page scrolls", bar.max_value > bar.page, true)
	bar.value = bar.max_value
	Codex.show_page("functions")
	_check("the same page again keeps its scroll", bar.value > 0, true)
	Codex.show_page("state")
	_check("a new page opens at its top", bar.value, 0.0)
	Codex.show_page("state#rules")
	await get_tree().process_frame
	_check("a link to a heading scrolls to it", [Codex.page_id, bar.value > 0], ["state", true])
	Codex.show_page("functions")
	Codex._on_meta("copy:0")
	_check("Copy: says so", Codex._keys.text, "Copied")
	Codex._on_meta("strategy")
	_check("a link to a written page opens it", Codex.page_id, "strategy")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	Codex._root.get_child(0).gui_input.emit(wheel)
	_check("the wheel over the backdrop doesn't close it", Codex.is_open(), true)
	Codex.close()


## Opening Worm Burrow the first time meets the worms and marks the worm new in the briefing, its name a
## link to its page; the Codex doesn't open by itself.
func _first_meeting() -> void:
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	_check("not met before", Progress.has_met("worm"), false)
	game.show_battle("burrow")
	for i in 120:
		await get_tree().process_frame
		if game.battle.dialogue.active:
			game.battle.dialogue.advance()
	var briefing: RichTextLabel = game.battle.get_node("%Briefing")
	_check("met on opening the level", Progress.has_met("worm"), true)
	_check("the Codex doesn't open by itself", Codex.is_open(), false)
	_check("the briefing links the worm and marks it new",
		["[url=unit:worm]" in briefing.text, "NEW" in briefing.text], [true, true])
	briefing.meta_clicked.emit("unit:worm")
	_check("its link opens its page", [Codex.is_open(), Codex.page_id], [true, "unit:worm"])
	Codex.close()
	game.battle.leave()
	game.show_battle("burrow")
	for i in 30:
		await get_tree().process_frame
		if game.battle.dialogue.active:
			game.battle.dialogue.advance()
	_check("the second time, still linked but not new",
		["[url=unit:worm]" in briefing.text, "NEW" in briefing.text], [true, false])
	game.battle.leave()
	game.show_battle("camp")
	await get_tree().process_frame
	_check("a level that introduces nobody still meets its enemies", Progress.has_met("goblin"), true)
	game.queue_free()


func _page(pages: Array[Dictionary], id: String) -> Dictionary:
	for found in pages:
		if found.id == id:
			return found
	return {"text": ""}


func _clean() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(FILE + suffix):
			DirAccess.remove_absolute(FILE + suffix)


func _check(label: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("ok: ", label)
	else:
		_failures += 1
		print("FAIL: %s (got %s, want %s)" % [label, actual, expected])


func _check_contains(label: String, actual: String, needle: String) -> void:
	_check(label + " (contains \"%s\")" % needle, needle in actual, true)
