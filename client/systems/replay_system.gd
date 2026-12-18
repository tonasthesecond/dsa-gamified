class_name ReplaySystem
extends Node
## Replays a battle's envelope one event at a time, out through signals.

signal battle_loaded
## The envelope was not a battle; `line` is the compiler's Submission.java line, or -1.
signal submission_failed(message: String, line: int)
signal battle_reset
signal spawned(event: Dictionary)
signal intent(event: Dictionary)
signal action(event: Dictionary)
signal died(event: Dictionary)
signal ended(won: bool, reason: String)
## Any event a move caused (it carries `move`): damage, heal, blocked, guard, or a new one.
signal effect_applied(event: Dictionary)
## A new event type without `move`; replay carries on.
signal unknown_event(event: Dictionary)
## Any event, after the signal for its type.
signal stepped(event: Dictionary)

## The events that each get a beat of autoplay; the rest (spawns, intents, an action's effects) show at
## once with the beat before them.
const BEATS := ["action", "death", "end"]

const _COMPILER_LINE := "Submission\\.java:(\\d+):"

var envelope: Dictionary = {}
var cursor: int = 0
var turn: int = 0
## True while skip_to_end applies events, so views can leave out effects.
var skipping: bool = false

var _events: Array = []
var _units: Dictionary = {}  # unit id -> {name, team, hp, max_hp, alive, body}
var _unit_order: Array[String] = []


## Loads an envelope from BattleRunner and resets to the start.
func load_battle(new_envelope: Dictionary) -> void:
	envelope = _whole_numbers_to_int(new_envelope)
	_events = []
	_clear_state()
	if envelope.get("status") != "ok":
		var message := str(envelope.get("message", ""))
		submission_failed.emit(message, _compiler_line(message))
		return
	var result: Variant = envelope.get("result")
	if not result is Dictionary or not result.get("events") is Array:
		submission_failed.emit("status ok without a battle", -1)
		return
	_events = result.events
	battle_loaded.emit()
	reset()


## Applies the next event; returns false once the battle is over.
func step() -> bool:
	if is_finished():
		return false
	var event: Dictionary = _events[cursor]
	cursor += 1
	turn = event.turn
	match event.type:
		"spawn":
			_units[event.unit] = {
				"name": event.name, "team": event.team,
				"hp": event.hp, "max_hp": event.maxHp, "alive": true,
				"body": event.get("body"),
				"kit": event.get("kit"),
			}
			_unit_order.append(event.unit)
			spawned.emit(event)
		"intent":
			intent.emit(event)
		"action":
			action.emit(event)
		"death":
			_units[event.unit].alive = false
			died.emit(event)
		"end":
			ended.emit(event.won, event.reason)
		"deploy":
			pass  # who fights; the spawns that follow put them on the stage
		"kit", "fizzle":
			if event.type == "kit":
				_units[event.unit].kit = event.kit
			effect_applied.emit(event)
		_ when event.has("move"):
			if event.has("hp"):
				_units[event.unit].hp = event.hp
			if event.type == "body":
				_units[event.unit].body = event.body
			effect_applied.emit(event)
		_:
			unknown_event.emit(event)
	stepped.emit(event)
	return true


## Returns true when the next event gets a beat of its own (see BEATS), or when there is none.
func next_is_beat() -> bool:
	return is_finished() or str(_events[cursor].get("type", "")) in BEATS


## Applies every remaining event.
func skip_to_end() -> void:
	skipping = true
	while step():
		pass
	skipping = false


## Goes back to before the first event.
func reset() -> void:
	_clear_state()
	battle_reset.emit()


## Returns true when every event is applied.
func is_finished() -> bool:
	return cursor >= _events.size()


## Returns the ids spawned so far.
func unit_ids() -> Array[String]:
	return _unit_order.duplicate()


## Returns {name, team, hp, max_hp, alive, body} for a unit; `body` is null without one.
func unit_state(id: String) -> Dictionary:
	return _units.get(id, {}).duplicate()


## Returns the decide() call behind `unit`'s action on `at_turn`, {turn, unit, command, console}, or {}.
func decision(at_turn: int, unit: String) -> Dictionary:
	for entry: Variant in envelope.get("decisions", []):
		if entry is Dictionary and int(entry.get("turn", -1)) == at_turn and str(entry.get("unit")) == unit:
			return entry
	return {}


## Returns the last decide() call, or {}: the one that failed when the code threw or answered badly.
func last_decision() -> Dictionary:
	var decisions: Variant = envelope.get("decisions", [])
	return decisions.back() if decisions is Array and not decisions.is_empty() else {}


func _clear_state() -> void:
	cursor = 0
	turn = 0
	_units.clear()
	_unit_order.clear()


static func _compiler_line(message: String) -> int:
	var regex := RegEx.create_from_string(_COMPILER_LINE)
	var found := regex.search(message)
	return int(found.get_string(1)) if found else -1


# JSON parses every number as a float; every number in the log is an int.
static func _whole_numbers_to_int(value: Variant) -> Variant:
	if value is float and value == floorf(value):
		return int(value)
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _whole_numbers_to_int(value[key])
		return out
	if value is Array:
		var out := []
		for item: Variant in value:
			out.append(_whole_numbers_to_int(item))
		return out
	return value
