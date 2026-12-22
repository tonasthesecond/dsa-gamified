extends Node
## Everything the game is made of, loaded from plain files: the campaign map, characters, story scenes,
## levels, units, moves, crit questions, starter code and sprites. Files live under content roots,
## later ones overriding earlier ones file by file: res://content (shipped), user://content, then
## `-- --content <dir>`. Debug builds reload with Ctrl+R. Mistakes are collected in `errors`, never fatal.

## Every file was read again; screens showing content should rebuild.
signal reloaded

const SHIPPED := "res://content"
const USER := "user://content"
const RELOAD_KEY := KEY_R  # with Ctrl
## Event types a "@ replay" trigger may name (docs/events.md).
const EVENT_TYPES := ["deploy", "spawn", "intent", "action", "damage", "heal", "guard", "blocked", "answer", "body",
	"kit", "fizzle", "death", "end"]

## Folders searched, first to last; a file in a later one replaces the same path in an earlier one.
var roots: PackedStringArray = []
## "<file>: <what>" for every mistake found by the last load.
var errors: Array[String] = []
var campaign: Campaign = Campaign.new()
## codex/index.json: {"pages": [{id, group, unlock}], "moves": {id: unlock}}; `unlock` lists level ids, and
## opening any of them unlocks the page.
var codex_index: Dictionary = {}

var _extra_roots: PackedStringArray = []
var _levels: Dictionary = {}  # id -> Level
var _units: Dictionary = {}  # id -> UnitDef
var _moves: Dictionary = {}  # id -> Move
var _problems: Dictionary = {}  # id -> Problem
var _characters: Dictionary = {}  # id -> Character
var _recruits: Dictionary = {}  # id -> Recruit, in file order
var _scenes: Array[StoryScene] = []


func _ready() -> void:
	reload()


func _unhandled_key_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if OS.is_debug_build() and key and key.pressed and not key.echo and key.keycode == RELOAD_KEY \
			and key.is_command_or_control_pressed():
		get_viewport().set_input_as_handled()
		reload()
		print("content: reloaded from %s, %d problem(s)" % [", ".join(roots), errors.size()])


## Adds a root searched after the others, such as res://tests/content for test-only levels, and reloads.
func add_root(path: String) -> void:
	if not path in _extra_roots:
		_extra_roots.append(path)
	reload()


## Reads every file again from the roots.
func reload() -> void:
	roots = [SHIPPED]
	if DirAccess.dir_exists_absolute(USER):
		roots.append(USER)
	var args := OS.get_cmdline_user_args()
	var flag := args.find("--content")
	if flag >= 0 and flag + 1 < args.size():
		roots.append(args[flag + 1])
	roots.append_array(_extra_roots)
	errors.clear()
	LookCatalog.clear()
	_load_all()
	_check()
	for problem in errors:
		push_warning("content: " + problem)
	reloaded.emit()


# --- Lookups ---

## The level with this id (its file name in levels/), or null.
func level(id: String) -> Level:
	return _levels.get(id)


## Every level id, sorted.
func level_ids() -> Array:
	var ids := _levels.keys()
	ids.sort()
	return ids


## The unit kind with this id (its file name in units/), or null.
func unit(id: String) -> UnitDef:
	return _units.get(id)


## Every unit kind.
func units() -> Array:
	return _units.values()


## The move with this id, or null.
func move(id: String) -> Move:
	return _moves.get(id)


## Every move.
func moves() -> Array:
	return _moves.values()


## The crit question or rule question with this id, or null.
func problem(id: String) -> Problem:
	return _problems.get(id)


## The character whose id or name is `who` (any case), or null.
func character(who: String) -> Character:
	var key := who.to_lower()
	if _characters.has(key):
		return _characters[key]
	for found: Character in _characters.values():
		if found.name.to_lower() == key:
			return found
	return null


## The recruit with this id (recruits.json), or null.
func recruit(id: String) -> Recruit:
	return _recruits.get(id)


## Every recruit, in recruits.json's order.
func recruits() -> Array:
	return _recruits.values()


## The recruit whose trial is this level, or null.
func recruit_for_trial(level_id: String) -> Recruit:
	for found: Recruit in _recruits.values():
		if found.trial == level_id:
			return found
	return null


## Every story scene, in file order (files sorted by path).
func scenes() -> Array[StoryScene]:
	return _scenes


## The scene with this id, or null.
func scene(id: String) -> StoryScene:
	for found in _scenes:
		if found.id == id:
			return found
	return null


# --- Files ---

## The path to read `relative` from (the last root that has it), or "" when no root does.
func resolve(relative: String) -> String:
	for i in range(roots.size() - 1, -1, -1):
		var path := roots[i].path_join(relative)
		if FileAccess.file_exists(path):
			return path
	return ""


## The text of `relative`, or "" when no root has it.
func read_text(relative: String) -> String:
	var path := resolve(relative)
	return "" if path.is_empty() else FileAccess.get_file_as_string(path)


## The file names in `folder` across every root with this extension, sorted, each once.
func list(folder: String, extension: String) -> PackedStringArray:
	var names: Dictionary = {}
	for root in roots:
		var dir := root.path_join(folder)
		if not DirAccess.dir_exists_absolute(dir):
			continue
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() == extension:
				names[file] = true
	var sorted := PackedStringArray(names.keys())
	sorted.sort()
	return sorted


# --- Loading ---

func _load_all() -> void:
	_levels.clear()
	_units.clear()
	_moves.clear()
	_problems.clear()
	_characters.clear()
	_recruits.clear()
	_scenes.clear()
	var builder := ResourceBuilder.new()
	builder.lookup = func(type_name: String, id: String) -> Resource:
		match type_name:
			"Move": return _moves.get(id)
			"UnitDef": return _units.get(id)
			"Problem": return _problems.get(id)
		return null
	builder.resolve = resolve

	var problems: Dictionary = _json("problems.json", {})
	for id: String in problems:
		var made := builder.build("Problem", problems[id], "problems.json") as Problem
		if made:
			made.id = id
			_problems[id] = made
	_folder(builder, "moves", "Move", _moves)
	_folder(builder, "units", "UnitDef", _units)
	_folder(builder, "levels", "Level", _levels)
	var characters: Dictionary = _json("characters.json", {})
	for id: String in characters:
		var made := builder.build("Character", characters[id], "characters.json") as Character
		if made:
			made.id = id
			_characters[id] = made
	var recruits: Dictionary = _json("recruits.json", {})
	for id: String in recruits:
		var made := builder.build("Recruit", recruits[id], "recruits.json") as Recruit
		if made:
			made.id = id
			_recruits[id] = made
	var built := builder.build("Campaign", _json("campaign.json", {}), "campaign.json") as Campaign
	campaign = built if built else Campaign.new()
	errors.append_array(builder.errors)
	codex_index = _json("codex/index.json", {})

	var parser := StoryParser.new()
	for file in list("story", "dlg"):
		_scenes.append_array(parser.parse(read_text("story/" + file), "story/" + file))
	errors.append_array(parser.errors)


## Builds every `<id>.json` in `folder` as a `type_name`; a Move's id is its file name.
func _folder(builder: ResourceBuilder, folder: String, type_name: String, into: Dictionary) -> void:
	for file in list(folder, "json"):
		var id := file.get_basename()
		var relative := folder.path_join(file)
		var made := builder.build(type_name, _json(relative, null), relative)
		if made == null:
			continue
		if "id" in made:
			if str(made.id).is_empty():
				made.id = id
			elif made.id != id:
				errors.append("%s: its id \"%s\" must match the file name" % [relative, made.id])
		into[id] = made


func _json(relative: String, fallback: Variant) -> Variant:
	var path := resolve(relative)
	if path.is_empty():
		if fallback != null:
			errors.append("%s: missing" % relative)
		return fallback
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		errors.append("%s:%d: %s" % [relative, json.get_error_line(), json.get_error_message()])
		return fallback
	return json.data


# --- Checks across files ---

func _check() -> void:
	var chapter_ids: Array = campaign.chapters.map(func(c: Chapter) -> String: return c.id)
	for stage in campaign.stages:
		if not _levels.has(stage.level):
			errors.append("campaign.json: stage \"%s\" has no levels/%s.json" % [stage.level, stage.level])
		if not stage.chapter in chapter_ids:
			errors.append("campaign.json: stage \"%s\" is in an unknown chapter \"%s\"" % [stage.level, stage.chapter])
		var level_units: Array = CodexPages.enemies_in(_levels.get(stage.level)).map(func(u: UnitDef) -> String: return u.id)
		for unit_id in stage.introduces:
			if not unit_id in level_units:
				errors.append("campaign.json: stage \"%s\" introduces \"%s\", which is not an enemy in it" % [stage.level, unit_id])
		for required in stage.requires:
			if campaign.stage(required) == null:
				errors.append("campaign.json: stage \"%s\" requires \"%s\", which is not a stage" % [stage.level, required])
	for unit_id: String in _units:
		var def: UnitDef = _units[unit_id]
		for i in def.tactics.size():
			var tactic: Tactic = def.tactics[i]
			if tactic.move != null and not tactic.move in def.moves:
				errors.append("units/%s.json: tactics[%d]: \"%s\" is not in its moves" % [unit_id, i, tactic.move.id])
	for file in list("codex/units", "txt"):
		if not _units.has(file.get_basename()):
			errors.append("codex/units/%s: there is no units/%s.json" % [file, file.get_basename()])
	if not campaign.start.is_empty() and campaign.stage(campaign.start) == null and campaign.npc(campaign.start) == null:
		errors.append("campaign.json: start \"%s\" is not a stage or an npc" % campaign.start)
	_check_codex()
	for npc in campaign.npcs:
		if character(npc.id) == null:
			errors.append("campaign.json: npc \"%s\" is not in characters.json" % npc.id)
		if campaign.stage(npc.near) == null:
			errors.append("campaign.json: npc \"%s\" stands near \"%s\", which is not a stage" % [npc.id, npc.near])
	for found: Recruit in _recruits.values():
		if character(found.id) == null:
			errors.append("recruits.json: \"%s\" is not in characters.json" % found.id)
		if found.unit == null:
			errors.append("recruits.json: \"%s\" has no unit" % found.id)
		if not found.starts:
			var trial: Level = _levels.get(found.trial)
			if trial == null:
				errors.append("recruits.json: \"%s\" joins by trial \"%s\", which is not in levels/" % [found.id, found.trial])
			elif trial.recruits != found.id:
				errors.append("levels/%s.json: a trial for \"%s\" needs \"recruits\": \"%s\"" % [found.trial, found.id, found.id])
	for id: String in _levels:
		var found: Level = _levels[id]
		if not found.recruits.is_empty() and recruit(found.recruits) == null:
			errors.append("levels/%s.json: \"recruits\": \"%s\" is not in recruits.json" % [id, found.recruits])
	var seen_ids: Dictionary = {}
	for found in _scenes:
		if seen_ids.has(found.id):
			errors.append("%s: scene \"%s\" is also at %s" % [found.source, found.id, seen_ids[found.id]])
		seen_ids[found.id] = found.source
	var reached: Dictionary = {}
	for found in _scenes:
		reached[found.next] = true
	for found in _scenes:
		_check_scene(found, chapter_ids, seen_ids)
		if found.triggers.is_empty() and not reached.has(found.id):
			errors.append("%s: scene \"%s\" has no \"@ trigger\" and no \">>\" leads to it, so it never plays" % [found.source, found.id])


## The Codex index names only pages, moves and levels that exist.
func _check_codex() -> void:
	var unlocks := {}
	for entry: Dictionary in codex_index.get("pages", []):
		unlocks["page \"%s\"" % entry.get("id", "")] = entry.get("unlock", [])
		if resolve("codex/%s.txt" % entry.get("id", "")).is_empty():
			errors.append("codex/index.json: page \"%s\" has no codex/%s.txt" % [entry.get("id", ""), entry.get("id", "")])
	for id: String in codex_index.get("moves", {}):
		unlocks["move \"%s\"" % id] = codex_index.moves[id]
		if not _moves.has(id):
			errors.append("codex/index.json: no move \"%s\"" % id)
	for what: String in unlocks:
		for level_id: String in unlocks[what]:
			if not _levels.has(level_id):
				errors.append("codex/index.json: %s unlocks at \"%s\", which is not in levels/" % [what, level_id])


## True when a "? recruited <id>" condition names no recruit.
func condition_needs_recruit(found: StoryScene) -> bool:
	return found.conditions.any(func(c: Dictionary) -> bool:
		return c.name == "recruited" and recruit(c.args[0]) == null)


func _check_scene(found: StoryScene, chapter_ids: Array, scene_ids: Dictionary) -> void:
	for trigger: String in found.triggers:
		var kind := trigger.get_slice(" ", 0)
		var arg := trigger.get_slice(" ", 1)
		if arg == "*":
			continue
		var known: bool
		match kind:
			"talk": known = campaign.npc(arg) != null
			"enter": known = arg in chapter_ids
			"replay": known = arg in EVENT_TYPES
			_: known = _levels.has(arg)
		if not known:
			errors.append("%s: \"@ %s\": no such %s" % [found.source, trigger,
				{"talk": "npc", "enter": "chapter", "replay": "event type"}.get(kind, "level")])
	for condition in found.conditions:
		var arg: String = condition.args[0] if not condition.args.is_empty() else ""
		if condition.name in ["cleared", "level"] and not _levels.has(arg):
			errors.append("%s: \"? %s %s\": no such level" % [found.source, condition.name, arg])
		if condition.name == "seen" and not scene_ids.has(arg):
			errors.append("%s: \"? seen %s\": no such scene" % [found.source, arg])
	if not found.fight.is_empty() and not _levels.has(found.fight):
		errors.append("%s: \"=> %s\": no such level" % [found.source, found.fight])
	var off_map := Array(found.triggers).any(func(t: String) -> bool: return not t.get_slice(" ", 0) in ["talk", "enter", "before"])
	if not found.fight.is_empty() and off_map:
		errors.append("%s: scene \"%s\" starts a fight, so it can only play on the map (talk, enter, before)" % [found.source, found.id])
	if condition_needs_recruit(found):
		errors.append("%s: scene \"%s\": \"? recruited\" names someone not in recruits.json" % [found.source, found.id])
	if not found.next.is_empty() and not scene_ids.has(found.next):
		errors.append("%s: \">> %s\": no such scene" % [found.source, found.next])
	for i in found.lines.size():
		var speaker: String = found.line(i).speaker
		if not speaker.is_empty() and character(speaker) == null:
			errors.append("%s: scene \"%s\": \"%s\" is not in characters.json" % [found.source, found.id, speaker])
