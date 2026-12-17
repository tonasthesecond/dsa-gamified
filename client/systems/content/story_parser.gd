class_name StoryParser
extends RefCounted
## Reads a .dlg file into StoryScenes. The format, one statement per line:
##   # a comment
##   === scene.id            starts a scene
##   @ talk ada              plays on this trigger (several allowed): talk, enter, before, open, replay, won, lost
##   ? once                  only if this holds (several allowed; `not` in front negates)
##   -> editor               the lines after it point at this ("-> none" stops pointing)
##   Ada: Hello.             a line; one without "Name: " is narration; {turns}, {best}, {wins} and
##                           {losses} in a line are filled in with this level's numbers
##   >> other.scene          after the last line, run straight into that scene (if its conditions hold)
##   => trial_mira           after the last line, start that level (on the map: a recruit's trial)
## Mistakes go to `errors` as "<file>:<line>: <what>".

const TRIGGERS := ["talk", "enter", "before", "open", "replay", "won", "lost"]
## Condition name -> how many words follow it (-1: one or two).
const CONDITIONS := {"once": 0, "cleared": 1, "seen": 1, "recruited": 1, "level": 1, "outcome": 1,
	"losses": 2, "wins": 2, "turns": 2, "event": -1}
const OPERATORS := ["<", "<=", "==", "!=", ">=", ">"]
const OUTCOMES := ["won", "lost", "out_of_turns", "error", "compile_error"]

var errors: Array[String] = []


## The scenes in `text`, read from `file` (a path relative to the content root, for messages).
func parse(text: String, file: String) -> Array[StoryScene]:
	var scenes: Array[StoryScene] = []
	var scene: StoryScene = null
	var pointing := ""
	var number := 0
	for raw in text.trim_prefix("\ufeff").split("\n"):
		number += 1
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var where := "%s:%d" % [file, number]
		if line.begins_with("==="):
			_finish(scene)
			scene = StoryScene.new()
			scene.id = line.trim_prefix("===").strip_edges()
			scene.source = where
			pointing = ""
			if scene.id.is_empty() or scene.id.contains(" "):
				_fail(where, "a scene id is one word, like \"camp.won\"")
			scenes.append(scene)
			continue
		if scene == null:
			_fail(where, "write \"=== scene.id\" before anything else")
			continue
		if line.begins_with("@"):
			var words := _words(line.substr(1))
			if words.size() != 2 or not words[0] in TRIGGERS:
				_fail(where, "a trigger is \"@ <%s> <id or *>\"" % "|".join(TRIGGERS))
			else:
				scene.triggers.append("%s %s" % [words[0], words[1]])
		elif line.begins_with("?"):
			var condition := _condition(_words(line.substr(1)), where)
			if not condition.is_empty():
				scene.conditions.append(condition)
		elif line.begins_with(">>"):
			scene.next = line.substr(2).strip_edges()
		elif line.begins_with("=>"):
			scene.fight = line.substr(2).strip_edges()
		elif line.begins_with("->"):
			pointing = line.substr(2).strip_edges()
			if pointing == "none":
				pointing = ""
		else:
			scene.lines.append(line)
			scene.focus.append(pointing)
	_finish(scene)
	return scenes


func _condition(words: PackedStringArray, where: String) -> Dictionary:
	var negated := not words.is_empty() and words[0] == "not"
	if negated:
		words = words.slice(1)
	if words.is_empty() or not CONDITIONS.has(words[0]):
		_fail(where, "a condition is one of: %s (\"not\" in front negates)" % ", ".join(CONDITIONS.keys()))
		return {}
	var name := words[0]
	var args := words.slice(1)
	var wanted: int = CONDITIONS[name]
	if wanted == 2 and (args.size() != 2 or not args[0] in OPERATORS or not args[1].is_valid_int()):
		_fail(where, "\"%s\" is compared like \"%s >= 2\"" % [name, name])
		return {}
	if (wanted >= 0 and args.size() != wanted) or (wanted < 0 and not args.size() in [1, 2]):
		_fail(where, "\"%s\" takes %s" % [name, "a field and maybe a value" if wanted < 0 else "%d word(s)" % wanted])
		return {}
	if name == "outcome" and not args[0] in OUTCOMES:
		_fail(where, "an outcome is one of %s" % ", ".join(OUTCOMES))
		return {}
	return {"not": negated, "name": name, "args": args}


func _finish(scene: StoryScene) -> void:
	if scene == null:
		return
	if scene.lines.is_empty():
		_fail(scene.source, "scene \"%s\" has no lines" % scene.id)


static func _words(text: String) -> PackedStringArray:
	return text.strip_edges().split(" ", false)


func _fail(where: String, message: String) -> void:
	errors.append("%s: %s" % [where, message])
