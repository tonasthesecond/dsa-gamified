extends Node
## Headless playtest tool: `-- --level <id> --source <file.java>` plays one level through the server and prints a readable log. Exit 0 if won.

const PROGRESS_FILE := "user://play_level_progress.json"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var level_id := _arg(args, "--level")
	var source_path := _arg(args, "--source")
	Progress.use_file(PROGRESS_FILE)
	if level_id == "" or source_path == "" or Content.level(level_id) == null:
		print("usage: -- --level <id> --source <file.java>   (levels: %s)" % ", ".join(
			Content.campaign.stages.map(func(s: CampaignStage) -> String: return s.level)))
		get_tree().quit(2)
		return
	_print_level(Content.level(level_id))
	var source := FileAccess.get_file_as_string(source_path)
	BattleRunner.submit(source, level_id)
	var outcome: Array = []
	BattleRunner.result_ready.connect(func(e: Dictionary) -> void: outcome.assign(["ok", e]), CONNECT_ONE_SHOT)
	BattleRunner.submit_failed.connect(func(r: String) -> void: outcome.assign(["failed", r]), CONNECT_ONE_SHOT)
	while outcome.is_empty():
		await get_tree().process_frame
	var won := _report(outcome)
	DirAccess.remove_absolute(PROGRESS_FILE)
	get_tree().quit(0 if won else 1)


## What the player sees before writing code: the briefing and every unit's moves, as the game's Codex words them.
func _print_level(level: Level) -> void:
	print("=== %s ===\n%s\nshared moves: %s" % [level.title, level.briefing, ", ".join(level.shared_moves.map(func(m: Move) -> String: return m.id))])
	var seen := {}
	for side: LevelSide in level.sides:
		for entry: LevelUnit in side.units:
			if seen.has(entry.unit.name):
				continue
			seen[entry.unit.name] = true
			print("[%s] %s hp=%s" % [side.team, entry.unit.name, entry.unit.stats.hp])
			for move: Move in entry.unit.moves:
				print("   %s: %s" % [move.id, move.description])
	print("=== battle ===")


func _report(outcome: Array) -> bool:
	if outcome[0] == "failed":
		print("SERVER PROBLEM: ", outcome[1])
		return false
	var env: Dictionary = outcome[1]
	print("status: %s %s" % [env.status, env.message])
	if str(env.console) != "":
		print("console:\n", env.console)
	var result: Variant = env.result
	if result == null:
		return false
	for ev: Dictionary in result.events:
		var line := "t%s %s" % [ev.get("turn"), ev.type]
		for key: String in ["unit", "action", "move", "target", "targets", "amount", "absorbed", "hp", "kit", "status", "right", "sent", "expected", "why", "reason", "won"]:
			if ev.has(key):
				line += " %s=%s" % [key, ev[key]]
		print(line)
	print("RESULT: won=%s reason=%s error=%s" % [result.won, result.reason, result.error])
	return result.won


func _arg(args: PackedStringArray, name: String) -> String:
	var at := args.find(name)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""
