class_name StudentController
extends Controller
## Asks the student's code, through the battle context's StudentCode.

const CONTEXT_KEY := "student_code"


func begin(battle: Battle) -> Dictionary:
	var student_code := _student_code(battle)
	if student_code == null:
		return {"abort": "no StudentCode in the battle context under \"%s\"" % CONTEXT_KEY}
	var reply := student_code.start()
	if reply.has("abort"):
		return reply
	if reply.get("error") != null:
		return {"error": describe(reply.error, "Your Submission constructor")}
	return {}


func pick_party(battle: Battle, scouting: Dictionary) -> Dictionary:
	var reply := _student_code(battle).party(scouting)
	if reply.has("abort"):
		return reply
	if reply.get("error") != null:
		return {"error": describe(reply.error, "Your party()")}
	return {"party": reply.get("party")}


func act(battle: Battle, unit: Combatant) -> Dictionary:
	var student_code := _student_code(battle)
	var reply := student_code.decide(battle.state_for(unit))
	if reply.has("abort"):
		return reply
	student_code.decisions.append({"turn": battle.turn, "unit": unit.id,
		"command": reply.get("action"), "console": str(reply.get("console", ""))})
	var who := "Your decide() for %s" % unit.display_name()
	if reply.get("error") != null:
		return {"error": describe(reply.error, who, unit)}
	return parse(reply.get("action"), who)


## The keys a command may have; anything else is a typo worth an error.
const COMMAND_KEYS: Array[String] = ["move", "targets", "crit", "rules", "args"]


## Returns a command Map, {"move": "attack", "targets": ["e1"], "crit": 4, "rules": {"median": 5.5},
## "args": [0, 3]}, as {"action": {move, targets, answers, args}}, or an error. Answers are the crit
## under "crit" and each rule under its id, kept as sent, so a wrong one is only wrong, never an error.
static func parse(command: Variant, who: String) -> Dictionary:
	if not command is Dictionary:
		return {"error": "%s returned %s, not a command. Build one with Command.use(\"attack\").at(\"e1\")." % [
			who, _kind_of(command)]}
	var map: Dictionary = command
	for key: Variant in map:
		if not str(key) in COMMAND_KEYS:
			return {"error": "%s returned a command with \"%s\", which a command does not have. It has: %s." % [
				who, key, ", ".join(COMMAND_KEYS)]}
	var move: Variant = map.get("move")
	if not move is String or (move as String).strip_edges().is_empty():
		return {"error": "%s returned a command with no \"move\". Use Command.use(\"pass\") to do nothing." % who}
	var targets: Variant = map.get("targets", [])
	if targets == null:
		targets = []
	if not targets is Array or (targets as Array).any(func(t: Variant) -> bool: return not t is String):
		return {"error": "%s returned \"targets\" that are not a list of ids, such as [\"e1\"]." % who}
	var rules: Variant = map.get("rules", {})
	if rules == null:
		rules = {}
	if not rules is Dictionary:
		return {"error": "%s returned \"rules\" that are not a Map of rule id to answer." % who}
	var args: Variant = map.get("args", [])
	if args == null:
		args = []
	if not args is Array:
		return {"error": "%s returned \"args\" that are not a list." % who}
	var answers: Dictionary = (rules as Dictionary).duplicate(true)
	if map.has("crit"):
		answers["crit"] = map.crit
	var action := {"move": (move as String).strip_edges(), "targets": targets, "args": args}
	if not answers.is_empty():
		action.answers = answers
	return {"action": action}


static func _kind_of(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL: return "null"
		TYPE_STRING: return "a String (\"%s\")" % value
		TYPE_ARRAY: return "a List"
		_: return "a " + type_string(typeof(value))


## Returns a runner error as one sentence for the player.
static func describe(error: Dictionary, who: String, unit: Combatant = null) -> String:
	var message: String = error.get("message", "")
	match error.get("kind"):
		"threw":
			var exception: String = error.get("exception", "")
			var text := "%s threw %s" % [who, exception if not exception.is_empty() else "an error"]
			return text + (": " + message if not message.is_empty() else ".")
		"returned_null":
			return "Your decide() returned null for %s. Return Command.use(\"pass\") to do nothing." % (
				unit.display_name() if unit != null else "a unit")
		"crashed":
			return "%s crashed: %s" % [who, message]
		_:
			return "%s %s" % [who, message]


func _student_code(battle: Battle) -> StudentCode:
	return battle.context.get(CONTEXT_KEY)
