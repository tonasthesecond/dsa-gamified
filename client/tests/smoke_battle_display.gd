extends Node
## Checks every unit and move has art, then replays the smoke fixture into BattleDisplay.

func _ready() -> void:
	var failed := _check_art()
	var replay: ReplaySystem = $ReplaySystem
	($BattleDisplay as BattleDisplay).listen_to(replay)
	replay.load_battle(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/smoke.json")))
	replay.skip_to_end()
	print("ART FAIL" if failed else "ART OK")
	get_tree().quit(1 if failed else 0)


## Returns true when a UnitDef lacks a 16×16 sprite or a Move lacks an 8×8 icon.
func _check_art() -> bool:
	var failed := false
	for file in DirAccess.get_files_at("res://data/units"):
		var unit_def: UnitDef = load("res://data/units/" + file.trim_suffix(".remap"))
		failed = _expect(LookCatalog.unit(unit_def.name), 16, unit_def.name) or failed
	for file in DirAccess.get_files_at("res://data/moves"):
		var move: Move = load("res://data/moves/" + file.trim_suffix(".remap"))
		failed = _expect(LookCatalog.icon(move.id), 8, move.id) or failed
	return failed


func _expect(texture: Texture2D, side: int, key: String) -> bool:
	if texture == null or texture.get_size() != Vector2(side, side):
		printerr("art: %s needs a %dx%d sprite, got %s" % [key, side, side, texture.get_size() if texture else "none"])
		return true
	return false
