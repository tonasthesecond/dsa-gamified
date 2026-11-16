class_name StoryScene
extends Dialogue
## One scene from a content/story/*.dlg file: the moments that play it (`triggers`), what must hold
## for it to play (`conditions`), and its lines. Story picks which scene plays.

## Unique across every .dlg file; Progress remembers "scene:<id>" once it has played to the end.
@export var id: String = ""
## Each "<kind> <arg>", such as "talk ada", "open camp" or "replay answer"; the arg may be "*".
@export var triggers: PackedStringArray = []
## Each {"not": bool, "name": String, "args": PackedStringArray}, all of which must hold.
@export var conditions: Array[Dictionary] = []
## The scene to run straight into after this one ("" for none), if its conditions hold then.
@export var next: String = ""
## The level to start once it has played ("" for none), such as a recruit's trial; on the map only.
@export var fight: String = ""
## Where it was written, for error messages: "story/lists.dlg:12".
@export var source: String = ""


## True when one of its triggers is `kind` with `arg`, or with "*".
func plays_on(kind: String, arg: String) -> bool:
	return triggers.has("%s %s" % [kind, arg]) or triggers.has("%s *" % kind)


## True when it plays only once per save.
func is_once() -> bool:
	return conditions.any(func(c: Dictionary) -> bool: return c.name == "once")
