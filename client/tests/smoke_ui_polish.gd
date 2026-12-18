extends Node
## The battle screen's replay controls, no server: pause, speed, step pausing, the timeline's scrubbing
## and log (following the replay, not fighting a scroll back), Play again at the end, the briefing's
## scrolling, Esc back to the map, and the layout at 1280x720 and 1920x1080; exits 1 on failure.

const FILE := "user://smoke_ui_polish.json"
const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080)]

var _failures := 0


func _ready() -> void:
	Progress.use_file(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_battle("camp")
	await get_tree().process_frame
	var battle := game.battle
	battle.dialogue.finished.emit()
	if battle.dialogue.active:
		battle.dialogue.advance()
	_dismiss(battle)
	battle.replay.load_battle(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/camp.json")))
	_dismiss(battle)
	await _controls(battle)
	_scrubbing(battle)
	_beats(battle)
	await _log_follows(battle)
	_play_again(battle)
	await _briefing_scrolls(battle)
	_errors(battle.code_panel)
	for size in SIZES:
		await _layout(game, size)
	_one_story_per_replay(battle)
	_hover_delay(battle)
	await _escape(game)
	game.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	Progress.use_file(Progress.DEFAULT_PATH)
	print("ALL UI POLISH CHECKS PASSED" if _failures == 0 else "%d UI POLISH CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func _dismiss(battle: BattleScreen) -> void:
	while battle.dialogue.active:
		battle.dialogue.advance()


func _controls(battle: BattleScreen) -> void:
	var panel := battle.code_panel
	_check("the replay plays on load", battle._autoplay.is_stopped(), false)
	panel.get_node("%Pause").button_pressed = true
	_check("Pause stops the autoplay", battle._autoplay.is_stopped(), true)
	_check("and the button offers Play", panel.get_node("%Pause").text.begins_with("▶"), true)
	panel.get_node("%Pause").button_pressed = false
	_check("Play resumes it", battle._autoplay.is_stopped(), false)
	panel.get_node("%Speed").select(3)
	panel.get_node("%Speed").item_selected.emit(3)
	_check("4x speed shortens the step", is_equal_approx(battle._autoplay.wait_time, battle.step_seconds / 4.0), true)
	panel.get_node("%Speed").select(1)
	panel.get_node("%Speed").item_selected.emit(1)
	var cursor := battle.replay.cursor
	panel.get_node("%Step").pressed.emit()
	_check("Step pauses and advances one event", [battle._autoplay.is_stopped(), battle.replay.cursor],
		[true, cursor + 1])
	_check("the timeline follows", panel.timeline._count_label.text.begins_with("%d /" % battle.replay.cursor), true)
	for key in [KEY_F4, KEY_F6, KEY_F7, KEY_F8]:
		var found := false
		for button: Button in [panel.get_node("%Pause"), panel.get_node("%Step"), panel.get_node("%Skip"), panel.get_node("%Reset")]:
			var event: InputEventKey = button.shortcut.events[0] if button.shortcut else null
			found = found or (event != null and event.keycode == key)
		_check("a button answers key %d" % key, found, true)


func _scrubbing(battle: BattleScreen) -> void:
	var replay := battle.replay
	var total: int = replay.envelope.result.events.size()
	var timeline := battle.code_panel.timeline
	timeline.scrubbed.emit(total)
	_check("scrubbing to the end finishes the fight", [replay.is_finished(), battle.battle_display.stage.get_node("%Banner").text.is_empty()],
		[true, false])
	_check("the summary shows then", timeline._summary.visible, true)
	_dismiss(battle)
	timeline.scrubbed.emit(3)
	_check("scrubbing back rewinds", replay.cursor, 3)
	_check("and clears the banner", battle.battle_display.stage.get_node("%Banner").text, "")
	_check("a log line per action", timeline._log.item_count > 0, true)
	timeline._on_log_selected(timeline._log.item_count - 1)
	_check("a log line jumps to its event", replay.cursor, timeline._log_rows[-1])
	_check("the log line text names the unit", ReplayTimeline.describe(
		{"type": "action", "turn": 2, "unit": "h1", "move": "attack", "target": "e1"}, {"h1": "Knight"}), "T2  Knight: attack > e1")


## An autoplay tick plays one beat: spawns, intents and an action's effects ride along with the event
## before them, so only actions, deaths and the end wait a step.
func _beats(battle: BattleScreen) -> void:
	var replay := battle.replay
	var events: Array = replay.envelope.result.events
	var spawns := events.filter(func(e: Dictionary) -> bool: return e.type == "spawn").size()
	battle.scrub_to(0)
	battle.play_beat()
	_check("the first beat puts every unit on the stage", replay.unit_ids().size(), spawns)
	var ticks := 1
	var stops_on_beats := true
	while ticks <= events.size():
		if not battle.dialogue.active:
			stops_on_beats = stops_on_beats and replay.next_is_beat()
		_dismiss(battle)
		if not battle.play_beat():
			break
		ticks += 1
	_check("each beat stops before an action, a death or the end", stops_on_beats, true)
	_check("beats are fewer than events", [replay.is_finished(), ticks < events.size()], [true, true])
	_dismiss(battle)


## The open log keeps the replay's line in view, stays put once scrolled away from it, and follows a jump.
func _log_follows(battle: BattleScreen) -> void:
	var timeline := battle.code_panel.timeline
	var log: ItemList = timeline._log
	timeline._log_button.button_pressed = true
	log.custom_minimum_size.y = 60
	timeline.scrubbed.emit(0)
	await get_tree().process_frame
	await get_tree().process_frame
	var bar := log.get_v_scroll_bar()
	if bar.max_value <= bar.page:
		_check("the log is long enough to scroll", bar.max_value > bar.page, true)
		return
	timeline.scrubbed.emit(battle.replay.envelope.result.events.size() - 1)
	await get_tree().process_frame
	_check("a jump brings the line into view", [bar.value > 0.0, timeline.is_following()], [true, true])
	timeline.scrubbed.emit(0)
	battle._pause(false)
	for i in 40:
		battle._autoplay.timeout.emit()
		await get_tree().process_frame
	_check("the log follows the replay", [bar.value > 0.0, timeline.is_following()], [true, true])
	bar.value = 0
	_check("scrolled away it stops following", timeline.is_following(), false)
	for i in 10:
		battle._autoplay.timeout.emit()
		await get_tree().process_frame
	_check("and the replay leaves the scroll alone", bar.value, 0.0)
	battle.code_panel.skip_pressed.emit()
	await get_tree().process_frame
	_check("Skip brings the end into view", timeline.is_following(), true)
	timeline._log_button.button_pressed = false
	log.custom_minimum_size.y = 120


## At the end the button offers Play, which plays the fight again from the start.
func _play_again(battle: BattleScreen) -> void:
	var pause: Button = battle.code_panel.get_node("%Pause")
	battle.replay.skip_to_end()
	_check("the end offers Play", [pause.button_pressed, pause.text.begins_with("▶")], [true, true])
	pause.button_pressed = false
	_check("Play at the end replays from the start", [battle.replay.cursor, battle._autoplay.is_stopped()], [0, false])
	_dismiss(battle)


## A briefing longer than its panel scrolls, and opening a level starts it at the top.
func _briefing_scrolls(battle: BattleScreen) -> void:
	var briefing: RichTextLabel = battle.get_node("%Briefing")
	var text := briefing.text
	briefing.text = "\n".join(range(200).map(func(i: int) -> String: return "line %d" % i))
	await get_tree().process_frame
	await get_tree().process_frame
	var bar := briefing.get_v_scroll_bar()
	_check("a long briefing scrolls", [briefing.scroll_active, briefing.fit_content, bar.max_value > bar.page],
		[true, false, true])
	briefing.text = text


## Esc goes back to the map, even with the cursor in the editor.
func _escape(game: Game) -> void:
	var battle := game.battle
	_dismiss(battle)
	var left := [false]
	battle.closed.connect(func() -> void: left[0] = true, CONNECT_ONE_SHOT)
	battle.code_panel.get_node("%Editor").grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	get_viewport().push_input(key)
	await get_tree().process_frame
	_check("Esc from the editor leaves for the map", left[0], true)


## A replay plays at most one once-only story scene; a later battle may play the next.
func _one_story_per_replay(battle: BattleScreen) -> void:
	_dismiss(battle)
	Progress.use_file(FILE + ".story")
	var fight: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/camp.json"))
	battle.replay.load_battle(fight)
	battle._pause(true)
	battle._replay_once_played = true
	var last: int = fight.result.events.size() - 1  # the end event plays the won scene
	while not battle.dialogue.active and battle.replay.cursor < last and battle.replay.step():
		pass
	_check("after one once-only scene, the replay runs on", battle.dialogue.active, false)
	battle.replay.load_battle(fight)
	battle._pause(true)
	while not battle.dialogue.active and battle.replay.cursor < last and battle.replay.step():
		pass
	_check("a new battle may play one", [battle.dialogue.active, battle._replay_once_played], [true, true])
	_dismiss(battle)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE + ".story"))
	Progress.use_file(FILE)


## A unit's popup waits a moment, so moving the mouse across the stage stays quiet.
func _hover_delay(battle: BattleScreen) -> void:
	var card: UnitCard = battle.battle_display.card("knight")
	var hover: HoverComponent = null
	for child in card.get_children():
		if child is HoverComponent:
			hover = child
	_check("a unit card's popup waits %s s" % UnitCard.HOVER_DELAY, hover != null and hover.delay == UnitCard.HOVER_DELAY, true)


func _errors(panel: CodePanel) -> void:
	panel.show_transport_error("connection refused")
	var error: Label = panel.get_node("%Error")
	_check("a transport error says what to try", "Is it running?" in error.text, true)
	_check("and its tooltip holds all of it", error.tooltip_text, error.text)
	panel.show_battle()


## The panels fit the window and the controls sit inside it.
func _layout(game: Game, size: Vector2i) -> void:
	get_window().content_scale_size = Vector2i.ZERO
	get_window().size = size
	await get_tree().process_frame
	await get_tree().process_frame
	var battle := game.battle
	var view := Rect2(Vector2.ZERO, Vector2(size))
	if DisplayServer.get_name() != "headless":
		view = get_viewport().get_visible_rect()
	for path in ["%Submit", "%Pause", "%Step", "%Speed", "%Skip", "%Reset"]:
		var control: Control = battle.code_panel.get_node(path)
		_check("%s: %s inside the window" % [size, path], view.encloses(control.get_global_rect()), true)
	var shot := OS.get_environment("UI_SHOT_DIR")
	if not shot.is_empty() and DisplayServer.get_name() != "headless":
		get_viewport().get_texture().get_image().save_png("%s/battle_%dx%d.png" % [shot, size.x, size.y])


func _check(label: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failures += 1
		print("FAIL %s: got %s, expected %s" % [label, actual, expected])
