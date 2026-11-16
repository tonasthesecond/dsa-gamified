class_name Story
extends RefCounted
## Picks the story scene for a moment of play: the first scene, in file order, that plays on the trigger
## and whose conditions all hold. `context` carries what the moment knows: "level", "turns", "outcome"
## ("won", "lost", "out_of_turns", "error" for a runtime error, "compile_error") and "event" (a replay event). Progress remembers each
## scene once it has played to its end, under flag(scene).


## The scene to play for trigger `kind` (talk, enter, before, open, replay, won, lost) with `arg`, or null.
static func pick(kind: String, arg: String, context: Dictionary = {}) -> StoryScene:
	for scene in Content.scenes():
		if scene.plays_on(kind, arg) and holds(scene, context):
			return scene
	return null


## True when the scene that would play now plays only once and hasn't yet: an npc's "!". A scene that
## repeats (no "? once"), such as an npc's fallback lines, is never news.
static func has_news(kind: String, arg: String, context: Dictionary = {}) -> bool:
	var scene := pick(kind, arg, context)
	return scene != null and scene.is_once() and not Progress.has_seen(flag(scene))


## The scene `scene` runs straight into (its ">>"), if there is one and it holds in `context`; else null.
static func follow(scene: StoryScene, context: Dictionary = {}) -> StoryScene:
	if scene.next.is_empty():
		return null
	var next := Content.scene(scene.next)
	return next if next != null and holds(next, context) else null


## `scene` with {turns}, {best}, {wins} and {losses} in its lines filled in from `context` and Progress.
static func fill(scene: StoryScene, context: Dictionary) -> StoryScene:
	var level: String = context.get("level", "")
	var values := {"turns": str(context.get("turns", "?")), "best": str(Progress.best_turns(level)),
		"wins": str(Progress.wins(level)), "losses": str(Progress.losses(level))}
	var filled: StoryScene = scene.duplicate()
	filled.lines = PackedStringArray(Array(scene.lines).map(func(line: String) -> String: return line.format(values)))
	return filled


## The Progress flag set once `scene` has played to its end.
static func flag(scene: StoryScene) -> String:
	return "scene:" + scene.id


## True when every condition of `scene` holds in `context`.
static func holds(scene: StoryScene, context: Dictionary) -> bool:
	for condition in scene.conditions:
		if _holds(scene, condition, context) == condition.not:
			return false
	return true


static func _holds(scene: StoryScene, condition: Dictionary, context: Dictionary) -> bool:
	var args: PackedStringArray = condition.args
	var level: String = context.get("level", "")
	match condition.name:
		"once":
			return not Progress.has_seen(flag(scene))
		"cleared":
			return Progress.is_cleared(args[0])
		"seen":
			return Progress.has_seen("scene:" + args[0])
		"recruited":
			return Progress.has_recruited(args[0])
		"level":
			return level == args[0]
		"outcome":
			return context.get("outcome", "") == args[0]
		"losses":
			return _compare(Progress.losses(level), args[0], int(args[1]))
		"wins":
			return _compare(Progress.wins(level), args[0], int(args[1]))
		"turns":
			return context.has("turns") and _compare(int(context.turns), args[0], int(args[1]))
		"event":
			var event: Dictionary = context.get("event", {})
			if not event.has(args[0]):
				return false
			if args.size() == 1:
				return not event[args[0]] in [null, false, "", 0]
			return _text(event[args[0]]) == args[1]
	return false


static func _compare(value: int, operator: String, against: int) -> bool:
	match operator:
		"<": return value < against
		"<=": return value <= against
		"==": return value == against
		"!=": return value != against
		">=": return value >= against
		">": return value > against
	return false


## An event value as a .dlg file would write it: true, null, 4.
static func _text(value: Variant) -> String:
	if value == null:
		return "null"
	if value is float and value == floorf(value):
		return str(int(value))
	return str(value)
