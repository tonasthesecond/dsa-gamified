extends Node
## The save file, the campaign's locks, the editor's drafts and the screens, no server; exits 1 on failure.

const FILE := "user://smoke_progress.json"

var _failures := 0


func _ready() -> void:
	Content.add_root("res://tests/content")  # "demo", a level with no starter
	_clean()
	_save_file()
	_broken_files()
	_campaign()
	await _drafts()
	_views()
	await _editor()
	await _screens()
	_clean()
	Progress.use_file(Progress.DEFAULT_PATH)
	print("ALL PROGRESS CHECKS PASSED" if _failures == 0 else "%d PROGRESS CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Clears and drafts survive a reload; a slower win never replaces a faster one.
func _save_file() -> void:
	Progress.use_file(FILE)
	_check("fresh: nothing cleared", Progress.is_cleared("camp"), false)
	_check("fresh: no best turns", Progress.best_turns("camp"), 0)
	_check("fresh: the draft is the fallback", Progress.draft("camp", "starter"), "starter")
	Progress.mark_cleared("camp", 5)
	Progress.mark_cleared("camp", 7)
	_check("a slower win keeps the best", Progress.best_turns("camp"), 5)
	Progress.mark_cleared("camp", 3)
	_check("a faster win replaces it", Progress.best_turns("camp"), 3)
	Progress.save_draft("camp", "class Submission {}")
	Progress.use_file(FILE)
	_check("reload: still cleared", [Progress.is_cleared("camp"), Progress.best_turns("camp")], [true, 3])
	_check("reload: the draft is kept", Progress.draft("camp", "starter"), "class Submission {}")
	_check("reload: other levels untouched", Progress.is_cleared("burrow"), false)
	_check("no temp file left", FileAccess.file_exists(FILE + ".tmp"), false)
	Progress.record_result("camp", false)
	Progress.record_result("camp", false)
	Progress.record_result("camp", true)
	Progress.use_file(FILE)
	_check("wins and losses are counted per level", [Progress.wins("camp"), Progress.losses("camp"), Progress.losses("burrow")], [1, 2, 0])

	_check("the roster starts with the knight and the cleric", Progress.roster().map(func(r: Recruit) -> String: return r.id),
		["knight", "cleric"])
	Progress.recruit("wren")
	Progress.use_file(FILE)
	_check("a recruit stays recruited, in recruits.json's order", Progress.roster().map(func(r: Recruit) -> String: return r.id),
		["knight", "cleric", "wren"])
	var v4 := FileAccess.open(FILE, FileAccess.WRITE)
	v4.store_string(JSON.stringify({"version": 4, "cleared": {"camp": {"turns": 3}}, "drafts": {}, "at": "", "flags": {}, "results": {}}))
	v4.close()
	Progress.use_file(FILE)
	_check("a v4 save moves to v5: kept, with nobody recruited", [Progress.best_turns("camp"), Progress.has_recruited("wren")], [3, false])


## A corrupt or foreign file starts fresh and is kept as .bak, never lost.
func _broken_files() -> void:
	for contents: String in ["{not json", "[1, 2]", "{\"version\": 99, \"cleared\": {}, \"drafts\": {}}",
			"{\"version\": 1, \"cleared\": [], \"drafts\": {}}"]:
		_write(FILE, contents)
		Progress.use_file(FILE)
		_check("broken %s: starts fresh" % contents, Progress.is_cleared("camp"), false)
		_check("broken %s: kept as .bak" % contents, FileAccess.get_file_as_string(FILE + ".bak"), contents)
		Progress.mark_cleared("camp", 4)
		_check("broken %s: saves again" % contents, FileAccess.file_exists(FILE), true)
		DirAccess.remove_absolute(FILE + ".bak")


## Each stage opens once what it requires is cleared; every stage names a real level.
func _campaign() -> void:
	var campaign: Campaign = Content.campaign
	var cleared: Dictionary = {}
	var is_cleared := func(level_id: String) -> bool: return cleared.has(level_id)
	_check("the first stage is open", campaign.is_unlocked(campaign.stages[0].level, is_cleared), true)
	var known: Array[String] = []
	for stage in campaign.stages:
		_check("%s: its level exists" % stage.level, Content.level(stage.level) != null, true)
		for required in stage.requires:
			_check("%s: requires an earlier stage (%s)" % [stage.level, required], required in known, true)
		# Everything before it cleared but one requirement: locked; all of them: open.
		for missing in stage.requires:
			cleared.clear()  # in place: is_cleared holds this dictionary
			for level in known:
				if level != missing:
					cleared[level] = true
			_check("%s: locked while %s isn't cleared" % [stage.level, missing], campaign.is_unlocked(stage.level, is_cleared), false)
		cleared.clear()
		for level in known:
			cleared[level] = true
		_check("%s: open once everything before it is" % stage.level, campaign.is_unlocked(stage.level, is_cleared), true)
		known.append(stage.level)
		var spec: Level = Content.level(stage.level)
		_check("%s: has starter code" % stage.level, FileAccess.file_exists(spec.starter_code), true)
		if FileAccess.file_exists(spec.starter_code):
			_check_contains("%s: the starter is a Submission" % stage.level,
				FileAccess.get_file_as_string(spec.starter_code), "public class Submission implements Strategy")
	_check("a level outside the campaign is open", campaign.is_unlocked("demo", is_cleared), true)


## The editor shows the player's draft, else the level's starter, else CodePanel's; Leave saves the draft.
func _drafts() -> void:
	_clean()
	Progress.use_file(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	var screen: BattleScreen = game.battle
	screen.open("burrow")
	_check("no draft: the editor shows the level's starter", screen.code_panel.source(),
		Content.read_text("starters/burrow.java"))
	screen.open("demo")
	_check("no starter: the editor shows CodePanel's", screen.code_panel.source(), screen.code_panel.starter)
	screen.open("camp")
	Progress.save_draft("camp", "// mine")
	screen.open("camp")
	_check("a draft: the editor shows it", screen.code_panel.source(), "// mine")
	var old := "public class Submission implements Strategy {\n    public String decide(Map<String, Object> s) { return \"pass\"; }\n}\n"
	Progress.save_draft("camp", old)
	screen.open("camp")
	_check("an old String decide() draft loads as plain text", screen.code_panel.source(), old)
	screen.code_panel.set_source("// edited")
	screen.get_node("%Leave").pressed.emit()
	_check("leaving saves the draft", Progress.draft("camp", ""), "// edited")
	var panel := screen.code_panel
	var java := "user://smoke_export.java"
	panel.set_source("public class Submission implements Strategy { /* exported */ }")
	_check("Save .java writes the editor's code", [panel.write_code(java), FileAccess.get_file_as_string(java)],
		[OK, panel.source()])
	DirAccess.remove_absolute(java)
	screen.open("camp")
	var imported := "public class Submission implements Strategy { /* imported */ }"
	panel.take_imported(imported)
	_check("Open .java fills the editor and keeps it as the draft", [panel.source(), Progress.draft("camp", "")],
		[imported, imported])
	panel.take_imported("just some notes")
	_check_contains("a file without class Submission is refused", panel.get_node("%Error").text, "no class Submission")
	_check("and the editor keeps its code", panel.source().contains("imported"), true)
	panel.take_imported("class Submission " + "x".repeat(CodePanel.MAX_IMPORT_BYTES))
	_check_contains("a huge file is refused", panel.get_node("%Error").text, "too big")
	panel.show_waiting(2500)
	_check("a busy server: the status says it waits", panel.get_node("%Status").text, "Server busy, waiting for a turn… (2 s)")
	game.queue_free()


## Caret, scroll and font size survive a reload; a save without them (or with them broken) still loads.
func _views() -> void:
	_clean()
	Progress.use_file(FILE)
	_check("fresh: no view, theme font", [Progress.view("camp"), Progress.editor_font_size()], [{}, 0])
	Progress.save_view("camp", {"line": 7, "column": 3, "scroll": 2.5})
	Progress.set_editor_font_size(18)
	Progress.use_file(FILE)
	_check("reload: the view is kept", Progress.view("camp"), {"line": 7, "column": 3, "scroll": 2.5})
	_check("reload: the font size is kept", Progress.editor_font_size(), 18)
	var older := {"version": 5, "cleared": {}, "drafts": {"camp": "code"}, "at": "", "flags": {}, "results": {}, "recruited": {}}
	_write(FILE, JSON.stringify(older))
	Progress.use_file(FILE)
	_check("a save from before views loads as it was", [Progress.draft("camp", ""), Progress.view("camp"),
		Progress.editor_font_size(), FileAccess.file_exists(FILE + ".bak")], ["code", {}, 0, false])
	older.views = {"camp": "nonsense", "burrow": {"line": "x"}}
	older.font_size = "big"
	_write(FILE, JSON.stringify(older))
	Progress.use_file(FILE)
	_check("broken views and font size are ignored, the save kept", [Progress.draft("camp", ""), Progress.view("camp"),
		Progress.view("burrow"), Progress.editor_font_size()], ["code", {}, {"line": 0, "column": 0, "scroll": 0.0}, 0])
	_check("a save without a replay speed plays at 2x", Progress.replay_speed(), 2.0)
	Progress.set_replay_speed(4.0)
	Progress.use_file(FILE)
	_check("reload: the replay speed is kept", Progress.replay_speed(), 4.0)
	older.replay_speed = "fast"
	_write(FILE, JSON.stringify(older))
	Progress.use_file(FILE)
	_check("a broken replay speed is 2x, the save kept", [Progress.replay_speed(), Progress.draft("camp", "")], [2.0, "code"])


## The editor: auto-closed brackets, Ctrl+/ comments, Tab indents, text size, the caret kept per level, Reset to starter.
func _editor() -> void:
	_clean()
	Progress.use_file(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.title.get_node("%NewGame").pressed.emit()
	game.world.level_chosen.emit("camp")
	await get_tree().process_frame
	var screen: BattleScreen = game.battle
	var panel := screen.code_panel
	var editor: CodeEdit = panel.get_node("%Editor")
	_check("a level opens with Submit", panel.get_node("%Submit").text, "▶ Submit")
	_end_dialogue(screen)
	await get_tree().process_frame
	_check("the editor has the keyboard once the story is over", editor.has_focus(), true)
	_check("the replay starts at the kept speed (2x)", [panel.speed(),
		is_equal_approx(screen._autoplay.wait_time, screen.step_seconds / 2.0)], [2.0, true])
	var submit_key := InputEventKey.new()
	submit_key.keycode = KEY_ENTER
	submit_key.ctrl_pressed = true
	submit_key.pressed = true
	_check("Ctrl+Enter presses Submit wherever the focus is", panel.get_node("%Submit").shortcut.matches_event(submit_key), true)
	panel._set_state(CodePanel.State.SUBMITTING)
	_check("while the code is sent only Submit waits", [panel.get_node("%Submit").disabled, editor.editable,
		panel.get_node("%ResetCode").disabled], [true, true, false])
	panel.show_idle()
	editor.release_focus()
	panel.set_source("// edited")
	panel.edited.emit()
	_check("an edit waits a moment before saving", [screen._draft_timer.is_stopped(), Progress.draft("camp", "")],
		[false, ""])
	screen._draft_timer.timeout.emit()
	_check("then the draft is saved", Progress.draft("camp", ""), "// edited")
	panel.set_source("// closing")
	screen.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check("closing the window saves the draft", Progress.draft("camp", ""), "// closing")
	panel.show_decision({"turn": 1, "unit": "h1", "command": {"move": "attack"}, "console": "hi"}, "h1")
	_check("the decide() console starts as its title line", [panel._console.visible, panel._console_scroll.visible],
		[true, false])
	panel._console_output.button_pressed = true
	_check("Output shows what it printed", panel._console_scroll.visible, true)
	panel._console_output.button_pressed = false
	panel.show_decision({}, "")

	panel.set_source("class A {\n}\n")
	editor.grab_focus()
	editor.set_caret_line(0)
	editor.set_caret_column(9)
	_type("{")
	_check("{ closes itself", editor.get_line(0), "class A {{}")
	panel.set_source("void f() {}")
	editor.grab_focus()
	editor.set_caret_column(10)
	_key(KEY_ENTER)
	_check("Enter inside {} indents the new line and keeps } below", [editor.get_line(1), editor.get_line(2)], ["    ", "}"])
	panel.set_source("")
	editor.grab_focus()
	for typed in ["(", "[", "\""]:
		_type(typed)
	_check("( [ \" close themselves", editor.text, "([\"\"])")

	panel.set_source("int a;\n    int b;\nint c;")
	editor.select(0, 0, 1, 3)
	_key(KEY_SLASH, true)
	_check("Ctrl+/ comments the selected lines", editor.text, "// int a;\n//     int b;\nint c;")
	_key(KEY_SLASH, true)
	_check("Ctrl+/ again uncomments them", editor.text, "int a;\n    int b;\nint c;")
	editor.deselect()
	editor.set_caret_line(1)
	panel.toggle_comment()
	_check("no selection: the caret's line, at its indent", editor.get_line(1), "    // int b;")
	editor.undo()
	_check("one Ctrl+Z undoes it", editor.get_line(1), "    int b;")
	editor.select(0, 0, 2, 6)
	_key(KEY_TAB)
	_check("Tab indents the selection", editor.text, "    int a;\n        int b;\n    int c;")
	_key(KEY_TAB, false, true)
	_check("Shift+Tab unindents it", editor.text, "int a;\n    int b;\nint c;")

	var theme_size := panel.font_size()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.ctrl_pressed = true
	editor.gui_input.emit(wheel)
	_check("Ctrl+wheel up grows the text, and it is kept", [panel.font_size(), Progress.editor_font_size()],
		[theme_size + 1, theme_size + 1])
	_key(KEY_MINUS, true)
	_key(KEY_MINUS, true)
	_check("Ctrl+- shrinks it", panel.font_size(), theme_size - 1)
	panel.set_font_size(999)
	_check("the size stays within its limits", panel.font_size(), CodePanel.FONT_MAX)
	_key(KEY_0, true)
	_check("Ctrl+0 puts the theme's size back", [panel.font_size(), Progress.editor_font_size()], [theme_size, 0])
	Progress.set_editor_font_size(20)
	var sized: Game = load("res://main.tscn").instantiate()
	add_child(sized)
	await get_tree().process_frame
	_check("a new editor opens at the kept size", sized.battle.code_panel.font_size(), 20)
	sized.queue_free()

	var long := "\n".join(range(200).map(func(i: int) -> String: return "int v%d = %d;" % [i, i]))
	panel.set_source(long)
	editor.set_caret_line(150)
	editor.set_caret_column(6)
	editor.scroll_vertical = 140.0
	var where := panel.view()
	_end_dialogue(screen)
	screen.get_node("%Leave").pressed.emit()
	_check("leaving keeps the caret and scroll", Progress.view("camp"), where)
	game.world.level_chosen.emit("burrow")
	await get_tree().process_frame
	_check("another level starts at the top", editor.get_caret_line(), 0)
	_end_dialogue(screen)
	screen.get_node("%Leave").pressed.emit()
	game.world.level_chosen.emit("camp")
	await get_tree().process_frame
	await get_tree().process_frame
	_check("back on the level: caret and scroll as they were", panel.view(), where)

	var starter := screen.starter_for(Content.level("camp"))
	panel.ask_reset_to_starter()
	_check("Reset to starter asks first", [panel._confirm_reset.visible, panel.source()], [true, long])
	panel._confirm_reset.confirmed.emit()
	panel._confirm_reset.hide()
	_check("confirmed, the starter is back", panel.source(), starter)
	editor.undo()
	_check("and Ctrl+Z brings the code back", panel.source(), long)
	panel.set_source(starter)
	panel.ask_reset_to_starter()
	_check("already the starter: nothing to ask", panel._confirm_reset.visible, false)
	panel._show_run_again(true)
	_check("after a submit Submit reads Run again", panel.get_node("%Submit").text, "↻ Run again")
	screen.open("camp")
	_check("reopening the level reads Submit again", panel.get_node("%Submit").text, "▶ Submit")
	game.queue_free()


## Dismisses any story scene playing over the battle, which keeps Leave from leaving.
func _end_dialogue(screen: BattleScreen) -> void:
	while screen.dialogue.active:
		screen.dialogue.advance()


func _type(text: String) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.unicode = text.unicode_at(0)
	get_viewport().push_input(event)


func _key(keycode: Key, ctrl := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	get_viewport().push_input(event)


## The game opens on the title; Continue only with a save; a level opens its battle over a paused world and Leave returns.
func _screens() -> void:
	_clean()
	Progress.use_file(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	_check("opens on the title", [game.current == game.title, game.title.visible, game.world.visible], [true, true, false])
	_check("a new player: no Continue", game.title.get_node("%Continue").visible, false)
	_check("the world waits behind the title", game.world.can_process(), false)
	var server_status: ServerStatus = game.title.get_node("%ServerStatus")
	server_status.show_answer({})
	_check_contains("no /health answer: the title says so", server_status.text, "not answering")
	server_status.show_answer({"status": "ok", "instances": 8, "max_instances": 8})
	_check_contains("every battle slot in use: busy", server_status.text, "busy")
	server_status.show_answer({"status": "ok", "instances": 1, "max_instances": 8})
	_check("a free slot: ready", server_status.text, "● The server is ready.")
	game.title.get_node("%NewGame").pressed.emit()
	_check("New game shows the world", [game.current == game.world, game.world.visible, game.world.can_process()], [true, true, true])
	game.world.level_chosen.emit("camp")
	_check("a level opens its battle", [game.current == game.battle, game.battle.visible, game.battle.level], [true, true, "camp"])
	_check("the world waits behind a battle", [game.world.visible, game.world.can_process()], [false, false])
	game.battle.get_node("%Leave").pressed.emit()
	_check("Leave returns to the world", game.current == game.world, true)
	Progress.mark_cleared("camp", 4)
	game.show_title()
	_check("with a save: Continue, and what is cleared", [game.title.get_node("%Continue").visible, game.title.get_node("%Summary").text],
		[true, "1 of %d levels cleared" % game.world.campaign.stages.size()])
	game.title.get_node("%NewGame").pressed.emit()
	_check("with a save, New game asks first", [game.current == game.title, Progress.is_cleared("camp")], [true, true])
	game.title.get_node("%NewGame").pressed.emit()
	_check("pressed again, it starts over and keeps a backup",
		[game.current == game.world, Progress.is_new(), FileAccess.file_exists(FILE + ".bak")], [true, true, true])
	game.queue_free()


func _clean() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(FILE + suffix):
			DirAccess.remove_absolute(FILE + suffix)


func _write(file_path: String, contents: String) -> void:
	var file := FileAccess.open(file_path, FileAccess.WRITE)
	file.store_string(contents)
	file.close()


# --- Checks ---

func _check(label: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("ok: ", label)
	else:
		_failures += 1
		print("FAIL: %s (got %s, want %s)" % [label, actual, expected])


func _check_contains(label: String, actual: String, needle: String) -> void:
	_check(label + " (contains \"%s\")" % needle, needle in actual, true)
