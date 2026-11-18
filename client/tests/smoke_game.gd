extends Node
## The whole client: submits the starter code, then a broken one. Needs the server.

const PROGRESS_FILE := "user://smoke_game_progress.json"


func _ready() -> void:
	# Its own save file, so the broken code it submits never becomes the player's draft.
	DirAccess.remove_absolute(PROGRESS_FILE)
	Progress.use_file(PROGRESS_FILE)
	var game: Game = preload("res://main.tscn").instantiate()
	add_child(game)
	var battle_screen: BattleScreen = game.battle
	var code_panel := battle_screen.code_panel
	var submit: Button = code_panel.get_node("%Submit")

	# The title asks /health; this test needs the server, so it must say ready.
	var server_status: ServerStatus = game.title.get_node("%ServerStatus")
	var asked_at := Time.get_ticks_msec()
	while server_status.text.begins_with("Checking") and Time.get_ticks_msec() - asked_at < 6000:
		await get_tree().process_frame
	print("title server status: ", server_status.text)
	if server_status.text != "● The server is ready.":
		push_error("the title did not see the server as ready")
		get_tree().quit(1)
		return

	battle_screen.open("gatehouse")
	print("briefing:\n", battle_screen.get_node("%Briefing").text)

	# A draft from before commands were Maps: kept, with an offer to take the new starter.
	var old := "public class Submission implements Strategy {\n    public String decide(Map<String, Object> s) { return \"pass\"; }\n}\n"
	Progress.save_draft("camp", old)
	battle_screen.open("camp")
	var kept := code_panel.source() == old and code_panel._notice.visible
	code_panel._notice.get_child(0).get_child(1).pressed.emit()
	var reset := code_panel.source() == battle_screen.starter_for(Content.level("camp")) and not code_panel._notice.visible
	Progress.save_draft("camp", code_panel.source())  # as leaving would
	print("old draft: kept with a notice %s, reset to the starter %s" % [kept, reset])
	if not (kept and reset):
		push_error("the old-draft notice did not work")
		get_tree().quit(1)
		return
	battle_screen.open(Config.settings.default_level)

	var turns: Array[int] = []
	BattleRunner.progress.connect(func(turn: int, _max_turns: int) -> void: turns.append(turn))
	var status: Label = code_panel.get_node("%Status")
	submit.pressed.emit()
	print("code panel state: ", CodePanel.State.keys()[code_panel.state], ", status: ", status.text)
	await _left_submitting(code_panel)
	print("progress turns seen: ", turns, ", last status: ", status.text)
	print("code panel state: ", CodePanel.State.keys()[code_panel.state])
	if code_panel.state == CodePanel.State.REPLAYING:
		# Stepping to the first student action shows its decide() call under the editor.
		while not code_panel._console.visible and battle_screen.replay.step():
			pass
		print("decision console: ", code_panel._console_title.text if code_panel._console.visible else "<hidden>")
		if not code_panel._console.visible or not code_panel._console_title.text.begins_with("Turn "):
			push_error("the decision console did not show a decide() call")
			get_tree().quit(1)
			return
		code_panel.get_node("%Skip").pressed.emit()
		var editor: TextEdit = code_panel.get_node("%Editor")
		editor.text = editor.text.replace("return", "return return")
		submit.pressed.emit()
		await _left_submitting(code_panel)
		print("code panel state: %s, error: %s" % [CodePanel.State.keys()[code_panel.state], code_panel.get_node("%Error").text])
	DirAccess.remove_absolute(PROGRESS_FILE)
	get_tree().quit()


func _left_submitting(code_panel: CodePanel) -> void:
	while code_panel.state == CodePanel.State.SUBMITTING:
		await get_tree().process_frame
