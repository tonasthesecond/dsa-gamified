class_name ResourceBuilder
extends RefCounted
## Builds Resources from JSON-like data: each key sets the exported property of the same name, enums by
## name ("strength"), colours as "#rrggbb", Vector2 as [x, y]. A Move, UnitDef or Problem is named by id
## and looked up through `lookup`; an Effect, Controller, Body or Problem written inline is
## {"type": <a name in TYPES>, ...its properties}, or just the type name. Mistakes go to `errors`.

## The mechanics content can name: class -> type name -> script. A new Effect, Controller, Body or
## Problem subclass is added here to be usable from content files.
const TYPES := {
	"Effect": {
		"damage": preload("res://resources/effects/damage_effect.gd"),
		"heal": preload("res://resources/effects/heal_effect.gd"),
		"guard": preload("res://resources/effects/guard_effect.gd"),
		"immunity": preload("res://resources/effects/immunity_effect.gd"),
		"bounce": preload("res://resources/effects/bounce_effect.gd"),
		"restore": preload("res://resources/effects/restore_effect.gd"),
		"poison": preload("res://resources/effects/poison_effect.gd"),
		"weaken": preload("res://resources/effects/weaken_effect.gd"),
		"taunt": preload("res://resources/effects/taunt_effect.gd"),
		"cleanse": preload("res://resources/effects/cleanse_effect.gd"),
	},
	"Controller": {
		"student": preload("res://resources/controllers/student_controller.gd"),
		"telegraph": preload("res://resources/controllers/telegraph_controller.gd"),
		"tactics": preload("res://resources/controllers/tactics_controller.gd"),
	},
	"Body": {
		"array": preload("res://resources/bodies/array_body.gd"),
		"sorted_array": preload("res://resources/bodies/sorted_array_body.gd"),
		"linked_list": preload("res://resources/bodies/linked_list_body.gd"),
		"cyclic_list": preload("res://resources/bodies/cyclic_list_body.gd"),
	},
	"Problem": {
		"middle_value": preload("res://resources/problems/middle_value_problem.gd"),
		"min_index": preload("res://resources/problems/min_index_problem.gd"),
		"target_index": preload("res://resources/problems/target_index_problem.gd"),
		"cycle_start": preload("res://resources/problems/cycle_start_problem.gd"),
		"lowest_hp_target": preload("res://resources/problems/lowest_hp_target_problem.gd"),
		"median_of_all": preload("res://resources/problems/median_of_all_problem.gd"),
	},
	"Kit": {
		"mana": preload("res://resources/kits/mana_kit.gd"),
		"rope": preload("res://resources/kits/rope_kit.gd"),
	},
	"MoveSkill": {
		"volley": preload("res://resources/skills/volley_skill.gd"),
		"tag": preload("res://resources/skills/tag_skill.gd"),
		"pull": preload("res://resources/skills/pull_skill.gd"),
	},
}
## Classes a file names by id instead of writing inline.
const BY_ID := ["Move", "UnitDef"]

## "<file>: <where>: <what>", one per mistake.
var errors: Array[String] = []
## Called as lookup(class_name, id) for a Move, UnitDef or Problem named by id; returns it or null.
var lookup: Callable
## Called as resolve(path) for a file property (a starter's .java); returns the path to load, or "".
var resolve: Callable

var _file: String = ""


## Builds a resource of `type_name` (a global class, such as "Level") from `data`, reporting mistakes
## against `file`; returns null when `data` is not usable at all.
func build(type_name: String, data: Variant, file: String) -> Resource:
	_file = file
	return _object(type_name, data, "", true)


# --- Values ---

func _object(type_name: String, data: Variant, where: String, top: bool = false) -> Resource:
	# Inside another file, a Move or UnitDef is named by id, and a Problem by id unless written inline.
	if not top and (type_name in BY_ID or (type_name == "Problem" and data is String)):
		if not data is String:
			return _fail(where, "expected the id of a %s, got %s" % [type_name, JSON.stringify(data)])
		var found: Resource = lookup.call(type_name, data)
		if found == null:
			return _fail(where, "no %s \"%s\"" % [type_name, data])
		return found
	var script: Script = null
	if TYPES.has(type_name):
		var kind: Variant = data if data is String else (data.get("type") if data is Dictionary else null)
		if not kind is String or not TYPES[type_name].has(kind):
			return _fail(where, "\"type\" must be one of %s" % ", ".join(TYPES[type_name].keys()))
		script = TYPES[type_name][kind]
		if data is String:
			data = {}
	else:
		script = _global_script(type_name)
		if script == null:
			return _fail(where, "unknown class %s" % type_name)
	if not data is Dictionary:
		return _fail(where, "expected an object for a %s" % type_name)
	var made: Resource = script.new()
	var properties := _properties(made)
	for key: String in data:
		if key == "type" and TYPES.has(type_name):
			continue
		var at := key if where.is_empty() else "%s.%s" % [where, key]
		if not properties.has(key):
			_fail(at, "%s has no \"%s\" (it has %s)" % [type_name, key, ", ".join(properties.keys())])
			continue
		var value: Variant = _value(properties[key], data[key], at, made.get(key))
		if value != null:
			made.set(key, value)
	return made


func _value(property: Dictionary, data: Variant, where: String, current: Variant) -> Variant:
	match property.type:
		TYPE_INT:
			if property.hint == PROPERTY_HINT_ENUM and data is String:
				var names: Array = Array(property.hint_string.split(",")).map(
					func(n: String) -> String: return n.get_slice(":", 0).strip_edges().to_lower())
				var index := names.find(data.to_lower())
				if index < 0:
					return _fail(where, "must be one of %s" % ", ".join(names))
				return index
			if not (data is float or data is int) or data != floorf(data):
				return _fail(where, "expected a whole number")
			return int(data)
		TYPE_FLOAT:
			if not (data is float or data is int):
				return _fail(where, "expected a number")
			return float(data)
		TYPE_BOOL:
			if not data is bool:
				return _fail(where, "expected true or false")
			return data
		TYPE_STRING:
			if not data is String:
				return _fail(where, "expected text")
			if property.hint == PROPERTY_HINT_FILE and not data.is_empty():
				var found: String = resolve.call(data)
				if found.is_empty():
					return _fail(where, "no file \"%s\"" % data)
				return found
			return data
		TYPE_COLOR:
			if not data is String or not Color.html_is_valid(data):
				return _fail(where, "expected a colour like \"#33aa66\"")
			return Color.html(data)
		TYPE_VECTOR2:
			if not data is Array or data.size() != 2 or not (data[0] is float or data[0] is int) \
					or not (data[1] is float or data[1] is int):
				return _fail(where, "expected [x, y]")
			return Vector2(data[0], data[1])
		TYPE_PACKED_STRING_ARRAY:
			if not data is Array:
				return _fail(where, "expected a list")
			return PackedStringArray(data.map(func(item: Variant) -> String: return str(item)))
		TYPE_OBJECT:
			return _object(property.hint_string, data, where)
		TYPE_ARRAY:
			if not data is Array:
				return _fail(where, "expected a list")
			var element := str(property.hint_string).get_slice(":", 1) if ":" in property.hint_string else str(property.hint_string)
			var list: Array = current.duplicate() if current is Array else []
			list.clear()
			for i in data.size():
				var item: Variant
				if element == "String" or element.is_empty():
					item = str(data[i])
				else:
					item = _object(element, data[i], "%s[%d]" % [where, i])
				if item != null:
					list.append(item)
			return list
		TYPE_DICTIONARY:
			if not data is Dictionary:
				return _fail(where, "expected an object, like {\"mana\": 3}")
			return Problem.normalized(data)
	return _fail(where, "can't be set from a file")


func _properties(made: Resource) -> Dictionary:
	var found := {}
	for property in made.get_property_list():
		if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and property.usage & PROPERTY_USAGE_STORAGE:
			found[property.name] = property
	return found


static func _global_script(type_name: String) -> Script:
	for entry in ProjectSettings.get_global_class_list():
		if entry.class == type_name:
			return load(entry.path)
	return null


func _fail(where: String, message: String) -> Variant:
	errors.append("%s: %s%s" % [_file, "" if where.is_empty() else where + ": ", message])
	return null
