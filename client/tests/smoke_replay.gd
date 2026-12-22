extends Node
## Replays the fixtures through ReplaySystem and prints every signal; checks that stepping, skipping and
## replaying again all end in the same state. Exits 1 on failure.

const FIXTURES := ["res://tests/fixtures/demo.json", "res://tests/fixtures/compile_error.json"]

var _failures := 0

@onready var replay: ReplaySystem = $ReplaySystem


func _ready() -> void:
	for info: Dictionary in replay.get_script().get_script_signal_list():
		var signal_name: String = info.name
		replay.connect(signal_name, func(a: Variant = null, b: Variant = null) -> void:
			print("%s: %s" % [signal_name, a if b == null else [a, b]]))
	for path: String in FIXTURES:
		print("--- ", path)
		replay.load_battle(JSON.parse_string(FileAccess.get_file_as_string(path)))
		replay.skip_to_end()
		for id in replay.unit_ids():
			print("  %s %s" % [id, replay.unit_state(id)])
	_check_same_end("res://tests/fixtures/demo.json")
	print("ALL REPLAY CHECKS PASSED" if _failures == 0 else "%d REPLAY CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## Stepping one by one, skipping, and skipping again after a reset reach the same units and turn.
func _check_same_end(path: String) -> void:
	replay.load_battle(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var steps := 0
	while replay.step():
		steps += 1
	var stepped := _snapshot()
	_check("stepping applies every event", [steps, replay.is_finished()], [replay.cursor, true])
	_check("a finished replay does not step", replay.step(), false)
	replay.reset()
	_check("reset goes back to the start", [replay.cursor, replay.turn, replay.unit_ids()], [0, 0, []])
	replay.skip_to_end()
	_check("skipping ends where stepping did", _snapshot(), stepped)
	_check("and is no longer skipping", replay.skipping, false)
	replay.reset()
	for i in 5:
		replay.step()
	replay.skip_to_end()
	_check("skipping midway ends there too", _snapshot(), stepped)


func _snapshot() -> Dictionary:
	var units := {}
	for id in replay.unit_ids():
		units[id] = replay.unit_state(id)
	return {"cursor": replay.cursor, "turn": replay.turn, "units": units}


func _check(label: String, actual: Variant, expected: Variant) -> void:
	if actual != expected:
		_failures += 1
		print("FAIL %s: got %s, expected %s" % [label, actual, expected])
