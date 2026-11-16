class_name ScriptedStudentCode
extends StudentCode
## A student written in GDScript, for tests: `decide_fn(state)` returns the whole reply. An "action"
## written as text, "attack e1 | crit 4 | median 5.5", is turned into the Map a student would send,
## unless the reply has "raw": true.

var _decide_fn: Callable
var _start_reply: Dictionary
## `party_fn(scouting)` returns party()'s whole reply; unset, party() returns null.
var party_fn: Callable


func _init(decide_fn: Callable, start_reply: Dictionary = {"error": null}) -> void:
	_decide_fn = decide_fn
	_start_reply = start_reply


func party(scouting: Dictionary) -> Dictionary:
	if not party_fn.is_valid():
		return {"party": null, "error": null}
	var reply: Dictionary = party_fn.call(scouting.duplicate(true))
	if not reply.has("error"):
		reply.error = null
	return reply


func start() -> Dictionary:
	return _start_reply


func decide(state: Dictionary) -> Dictionary:
	var reply: Dictionary = _decide_fn.call(state.duplicate(true))
	if not reply.has("error"):
		reply.error = null
	if reply.get("action") is String and not reply.get("raw", false):
		reply.action = command(reply.action)
	reply.erase("raw")
	return reply


## Returns "cleave e1 e2 | crit 4 | median 5.5" as {"move", "targets", "crit", "rules"}; an answer is
## read as JSON, else kept as text. Blank text stays a blank String, so tests can still send one.
static func command(text: String) -> Variant:
	var sections := text.split("|")
	var words := Array(sections[0].strip_edges().split(" ", false)).map(func(w: String) -> String: return w.strip_edges())
	words = words.filter(func(w: String) -> bool: return not w.is_empty())
	if words.is_empty():
		return text
	var map := {"move": words[0], "targets": words.slice(1)}
	for section in sections.slice(1):
		var parts := section.strip_edges().split(" ", false, 1)
		if parts.is_empty():
			continue
		var json := JSON.new()
		var answer: Variant = null
		if parts.size() > 1:
			answer = json.data if json.parse(parts[1]) == OK else parts[1]
		if parts[0] == "crit":
			map.crit = answer
		else:
			if not map.has("rules"):
				map.rules = {}
			map.rules[parts[0]] = answer
	return map
