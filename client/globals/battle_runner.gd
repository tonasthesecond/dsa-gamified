extends Node
## Compiles a submission, plays a level against it on a worker thread, and emits the log.

## {status, message, console, decisions, result}; `result` is null unless status is "ok", and `decisions`
## is one {turn, unit, command, console} per decide() call (docs/events.md).
signal result_ready(envelope: Dictionary)
## The server could not be reached or answered nonsense.
signal submit_failed(reason: String)
## A turn of the battle being played started; nothing is replayed until it ends.
signal progress(turn: int, max_turns: int)
## The server answered busy (compiling or running others' battles) and is being retried; waited_ms so far.
signal waiting(waited_ms: int)

const MAX_CONSOLE_CHARS := 4000

var _thread: Thread


## Plays the level `level_id` (Content) against `source`; ignored while one is running.
func submit(source: String, level_id: String) -> void:
	if _thread != null:
		return
	var level := Content.level(level_id)
	if level == null:
		_fail.call_deferred("no level \"%s\" in content/levels/" % level_id)
		return
	var settings := Config.settings
	_thread = Thread.new()
	# Read on the main thread: the roster comes from the save file.
	var roster := Progress.roster()
	_thread.start(_play.bind(source, level, roster, settings.server_url,
		int(settings.timeout_sec * 1000), settings.decide_timeout_ms))


# Worker thread.
func _play(source: String, level: Level, roster: Array[Recruit], server_url: String,
		build_timeout_ms: int, decide_timeout_ms: int) -> void:
	var connection := ServerConnection.new(server_url)
	connection.on_busy = func(waited_ms: int) -> void:
		waiting.emit.call_deferred(waited_ms)
	var outcome := _build_and_run(connection, source, level, roster, build_timeout_ms, decide_timeout_ms)
	connection.close()
	_finish.call_deferred(outcome)


func _build_and_run(connection: ServerConnection, source: String, level: Level, roster: Array[Recruit],
		build_timeout_ms: int, decide_timeout_ms: int) -> Dictionary:
	var built := connection.post_when_free("/build", source, build_timeout_ms)
	if built.has("transport"):
		return built
	if built.get("status") != "ok":
		return {"envelope": _envelope(built.get("status"), built.get("message", ""), "", [], null)}

	var student_code := ServerStudentCode.new(connection, built.build, decide_timeout_ms)
	var battle := level.create_battle({StudentController.CONTEXT_KEY: student_code, "roster": roster})
	battle.on_turn = func(turn: int, max_turns: int) -> void:
		progress.emit.call_deferred(turn, max_turns)
	var result := battle.run()
	connection.post("/close?build=%s" % str(built.build).uri_encode(), "", 5000)

	if not result.abort.is_empty():
		if result.abort.get("transport", false):
			return {"transport": result.abort.abort}
		return {"envelope": _envelope("runtime_error", str(result.abort.abort), student_code.console,
			student_code.decisions, null)}
	return {"envelope": _envelope("ok", "", student_code.console, student_code.decisions,
		result.to_dict())}


func _envelope(status: String, message: String, console: String, decisions: Array[Dictionary],
		result: Variant) -> Dictionary:
	var entries: Array[Dictionary] = []
	for decision in decisions:
		var entry := decision.duplicate()
		entry.console = _trim(str(decision.console))
		entries.append(entry)
	return {"status": status, "message": message, "console": _trim(console), "decisions": entries,
		"result": result}


static func _trim(console: String) -> String:
	var trimmed := console.strip_edges()
	if trimmed.length() > MAX_CONSOLE_CHARS:
		trimmed = trimmed.substr(0, MAX_CONSOLE_CHARS) + "\n... [output truncated]"
	return trimmed


func _finish(outcome: Dictionary) -> void:
	_thread.wait_to_finish()
	_thread = null
	if outcome.has("transport"):
		_fail(outcome.transport)
	else:
		result_ready.emit(outcome.envelope)


func _fail(reason: String) -> void:
	submit_failed.emit(reason)
