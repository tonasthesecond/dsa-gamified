class_name RopeKit
extends Kit
## A linked list of knots, each tied to an enemy: {"rope": {"head": "r3", "nodes": {"r1": {"target": "e2",
## "next": null}, ...}}}. The table is in id order, not rope order, so the student walks it from head.

## Tie a knot to every enemy at the start, in an order drawn from the rng.
@export var tied_at_start: bool = true



func _init() -> void:
	id = "rope"
	description = "Rope: a linked list of knots, each tied to an enemy. \"head\" is the first knot; each knot's \"next\" is the one after, null at the tail. The table is not in rope order."

func generate(battle: Battle, unit: Combatant) -> Dictionary:
	var rope := {"head": null, "nodes": {}}
	if not tied_at_start:
		return {"rope": rope}
	var targets: Array = battle.combatants.filter(func(c: Combatant) -> bool: return c.side != unit.side) \
		.map(func(c: Combatant) -> String: return c.id)
	for i in range(targets.size() - 1, 0, -1):
		var j := battle.rng.randi_range(0, i)
		var swapped: String = targets[j]
		targets[j] = targets[i]
		targets[i] = swapped
	var ids: Array = range(1, targets.size() + 1).map(func(n: int) -> String: return "r%d" % n)
	for i in range(ids.size() - 1, 0, -1):
		var j := battle.rng.randi_range(0, i)
		var swapped: String = ids[j]
		ids[j] = ids[i]
		ids[i] = swapped
	for i in targets.size():
		rope.nodes[ids[i]] = {"target": targets[i], "next": ids[i + 1] if i + 1 < ids.size() else null}
	rope.head = ids[0] if not ids.is_empty() else null
	var sorted := {}
	for id: String in _sorted_ids(rope.nodes):
		sorted[id] = rope.nodes[id]
	rope.nodes = sorted
	return {"rope": rope}


## Returns the knots' ids from head to tail.
static func order(rope: Dictionary) -> Array[String]:
	var found: Array[String] = []
	var nodes: Dictionary = rope.get("nodes", {})
	var at: Variant = rope.get("head")
	while at != null and nodes.has(at) and found.size() < nodes.size():
		found.append(at)
		at = nodes[at].next
	return found


## Returns a copy of `rope` with a knot tied to `target` at the tail, under the next free id.
static func appended(rope: Dictionary, target: String) -> Dictionary:
	var out := rope.duplicate(true)
	var number := 1
	while out.nodes.has("r%d" % number):
		number += 1
	var id := "r%d" % number
	var knots := order(out)
	out.nodes[id] = {"target": target, "next": null}
	if knots.is_empty():
		out.head = id
	else:
		out.nodes[knots[-1]].next = id
	var sorted := {}
	for key: String in _sorted_ids(out.nodes):
		sorted[key] = out.nodes[key]
	out.nodes = sorted
	return out


## Returns a copy of `rope` without the knot at `index` from head, its neighbours joined.
static func removed(rope: Dictionary, index: int) -> Dictionary:
	var out := rope.duplicate(true)
	var knots := order(out)
	var id := knots[index]
	if index == 0:
		out.head = out.nodes[id].next
	else:
		out.nodes[knots[index - 1]].next = out.nodes[id].next
	out.nodes.erase(id)
	return out


static func _sorted_ids(nodes: Dictionary) -> Array:
	var ids := nodes.keys()
	ids.sort_custom(func(a: String, b: String) -> bool: return int(a.substr(1)) < int(b.substr(1)))
	return ids
