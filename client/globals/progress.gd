extends Node
## The save file: cleared levels, wins and losses, code drafts and where the caret was in them, where the
## player stands on the map, what they have seen, who they have recruited, the editor's text size and the replay speed, in user://
## (IndexedDB on web). An older version is migrated forward; an unreadable file is kept as .bak.

const VERSION := 5
const DEFAULT_PATH := "user://progress.json"
const DEFAULT_REPLAY_SPEED := 2.0

var path: String = DEFAULT_PATH
var _data: Dictionary = _fresh()


func _ready() -> void:
	use_file(DEFAULT_PATH)


## Switches to another save file and loads it; tests use their own.
func use_file(file_path: String) -> void:
	path = file_path
	_data = _read(file_path)


## True once a battle on this level has been won.
func is_cleared(level_id: String) -> bool:
	return _data.cleared.has(level_id)


## The fewest turns a win on this level took, or 0 if it is not cleared.
func best_turns(level_id: String) -> int:
	return _count(_data.cleared.get(level_id, {}).get("turns"))


## Records a win, keeping the fewest turns.
func mark_cleared(level_id: String, turns: int) -> void:
	var best := best_turns(level_id)
	if best > 0 and best <= turns:
		return
	_data.cleared[level_id] = {"turns": turns, "at": Time.get_datetime_string_from_system(true)}
	_save()


## Counts one finished battle on this level, won or lost.
func record_result(level_id: String, won: bool) -> void:
	var counts: Dictionary = _data.results.get(level_id, {"wins": 0, "losses": 0})
	counts["wins" if won else "losses"] = _count(counts.get("wins" if won else "losses")) + 1
	_data.results[level_id] = counts
	_save()


## How many battles on this level were lost.
func losses(level_id: String) -> int:
	return _count(_data.results.get(level_id, {}).get("losses"))


## How many battles on this level were won.
func wins(level_id: String) -> int:
	return _count(_data.results.get(level_id, {}).get("wins"))


## True while nothing is cleared and no code is saved: a new player.
func is_new() -> bool:
	return _data.cleared.is_empty() and _data.drafts.is_empty()


## Starts a new game; the current save is kept aside as .bak, so no code is ever lost.
func start_over() -> void:
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	_data = _fresh()


## A fresh game, keeping the current save under a timestamped name so repeated resets lose nothing.
func wipe() -> void:
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, "%s.%d.bak" % [path, int(Time.get_unix_time_from_system() * 1000)])
	_data = _fresh()


## The level whose map node the player stands on, or "" before they have moved.
func location() -> String:
	return _data.at


## Remembers the map node the player stands on.
func set_location(level_id: String) -> void:
	if _data.at == level_id:
		return
	_data.at = level_id
	_save()


## True once something marked with this flag has happened, such as a dialogue played to its end.
func has_seen(flag: String) -> bool:
	return _data.flags.has(flag)


## Remembers that something happened, so it isn't repeated.
func mark_seen(flag: String) -> void:
	if has_seen(flag):
		return
	_data.flags[flag] = true
	_save()


## True once the player has opened a level with this kind of unit against them; its Codex page is open.
func has_met(unit_id: String) -> bool:
	return has_seen("met:" + unit_id)


## Remembers meeting this kind of unit (a "met:<id>" flag).
func meet(unit_id: String) -> void:
	mark_seen("met:" + unit_id)


## True once the player has opened this level's battle screen (or cleared it, in an older save).
func has_opened(level_id: String) -> bool:
	return has_seen("opened:" + level_id) or is_cleared(level_id)


## Remembers opening this level, which unlocks its Codex pages.
func mark_opened(level_id: String) -> void:
	mark_seen("opened:" + level_id)


## True once this recruit has joined by winning their trial.
func has_recruited(id: String) -> bool:
	return _data.recruited.has(id)


## Adds a recruit to the roster.
func recruit(id: String) -> void:
	if has_recruited(id):
		return
	_data.recruited[id] = true
	_save()


## Who party() may pick: every recruit who starts on the roster or has joined, in recruits.json's order.
func roster() -> Array[Recruit]:
	var members: Array[Recruit] = []
	for found: Recruit in Content.recruits():
		if found.starts or has_recruited(found.id):
			members.append(found)
	return members


## The player's last code for this level, or `fallback` if there is none.
func draft(level_id: String, fallback: String) -> String:
	return _data.drafts.get(level_id, fallback)


## Keeps the player's code for this level.
func save_draft(level_id: String, source: String) -> void:
	if _data.drafts.get(level_id) == source:
		return
	_data.drafts[level_id] = source
	_save()


## Where the caret and scroll were in this level's code, {line, column, scroll}, or {} if never kept.
func view(level_id: String) -> Dictionary:
	var saved: Variant = _data.views.get(level_id)
	if not saved is Dictionary:
		return {}
	var scroll: Variant = saved.get("scroll")
	return {"line": _count(saved.get("line")), "column": _count(saved.get("column")),
		"scroll": float(scroll) if scroll is float or scroll is int else 0.0}


## Keeps where the caret and scroll are in this level's code.
func save_view(level_id: String, where: Dictionary) -> void:
	if _data.views.get(level_id) == where:
		return
	_data.views[level_id] = where
	_save()


## The code editor's font size, or 0 for the theme's. A preference, kept here until settings.cfg holds them.
func editor_font_size() -> int:
	return _count(_data.font_size)


## Keeps the code editor's font size; 0 is the theme's.
func set_editor_font_size(size: int) -> void:
	if editor_font_size() == size:
		return
	_data.font_size = size
	_save()


## The replay speed last picked, as a multiple of the normal pace; 2 until the player picks one.
func replay_speed() -> float:
	var speed: Variant = _data.get("replay_speed")
	return float(speed) if (speed is float or speed is int) and speed > 0 else DEFAULT_REPLAY_SPEED


## Keeps the replay speed for the next battles.
func set_replay_speed(speed: float) -> void:
	if is_equal_approx(replay_speed(), speed):
		return
	_data.replay_speed = speed
	_save()


# --- File ---

func _fresh() -> Dictionary:
	return {"version": VERSION, "cleared": {}, "drafts": {}, "at": "", "flags": {}, "results": {}, "recruited": {},
		"views": {}, "font_size": 0, "replay_speed": DEFAULT_REPLAY_SPEED}


func _read(file_path: String) -> Dictionary:
	if not FileAccess.file_exists(file_path):
		return _fresh()
	var parsed: Variant = _with_extras(_migrated(JSON.parse_string(FileAccess.get_file_as_string(file_path))))
	if parsed is Dictionary and parsed.get("version") is float and parsed.version == float(VERSION) \
			and parsed.get("cleared") is Dictionary and parsed.get("drafts") is Dictionary and parsed.get("at") is String \
			and parsed.get("flags") is Dictionary and parsed.get("results") is Dictionary \
			and parsed.get("recruited") is Dictionary and _well_formed(parsed):
		return parsed
	# Unreadable or from another version: keep it aside rather than lose it.
	DirAccess.rename_absolute(file_path, file_path + ".bak")
	push_warning("progress: %s was unreadable, kept as %s.bak" % [file_path, file_path])
	return _fresh()


## Brings an older save up to VERSION, one version at a time; anything else is returned as it was.
static func _migrated(parsed: Variant) -> Variant:
	if not parsed is Dictionary or not parsed.get("version") is float:
		return parsed
	if parsed.get("version") == 1.0:  # v2 added where the player stands
		parsed.version = 2.0
		parsed.at = ""
	if parsed.get("version") == 2.0:  # v3 added what the player has seen
		parsed.version = 3.0
		parsed.flags = {}
	if parsed.get("version") == 3.0:  # v4 added wins and losses per level
		parsed.version = 4.0
		parsed.results = {}
	if parsed.get("version") == 4.0:  # v5 added who has been recruited
		parsed.version = 5.0
		parsed.recruited = {}
	return parsed


## Fills in the optional keys a save may lack or hold wrongly (views, font_size, replay_speed), so they never
## reject it.
static func _with_extras(parsed: Variant) -> Variant:
	if parsed is Dictionary:
		if not parsed.get("views") is Dictionary:
			parsed.views = {}
		if not parsed.get("font_size") is float:
			parsed.font_size = 0
		if not parsed.get("replay_speed") is float or parsed.replay_speed <= 0:
			parsed.replay_speed = DEFAULT_REPLAY_SPEED
	return parsed


## A number read from a save as a whole number; anything else is 0.
static func _count(value: Variant) -> int:
	return int(value) if value is float or value is int else 0


## True when what the accessors read inside a save has the type they expect.
static func _well_formed(data: Dictionary) -> bool:
	for entry: Variant in data.cleared.values():
		if not entry is Dictionary:
			return false
	for entry: Variant in data.drafts.values():
		if not entry is String:
			return false
	for entry: Variant in data.results.values():
		if not entry is Dictionary:
			return false
	return true


func _save() -> void:
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("progress: could not write %s: %s" % [temp, error_string(FileAccess.get_open_error())])
		return
	file.store_string(JSON.stringify(_data, "\t"))
	file.close()
	DirAccess.rename_absolute(temp, path)
