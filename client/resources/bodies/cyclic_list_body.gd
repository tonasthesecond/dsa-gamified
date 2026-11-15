class_name CyclicListBody
extends LinkedListBody
## A singly linked list whose tail may link back to an earlier node, closing a cycle;
## the same JSON as a LinkedListBody, so following `next` until null may never end.

## The chance that the tail links back into the list instead of ending.
@export_range(0.0, 1.0) var cycle_chance: float = 0.75


func generate(rng: RandomNumberGenerator) -> Dictionary:
	var body := super.generate(rng)
	if rng.randf() >= cycle_chance:
		return body
	var order: Array = walk(body).order
	var start := rng.randi_range(0, order.size() - 1)
	body.nodes[order[-1]].next = order[start]
	return body


## Returns {order, start}: the node ids from head, each once, and the id `next` loops back to, or null when the list ends.
static func walk(body: Dictionary) -> Dictionary:
	var nodes: Dictionary = body.get("nodes", {})
	var order: Array = []
	var at: Variant = body.get("head")
	while at != null and nodes.has(at) and not order.has(at):
		order.append(at)
		at = nodes[at].get("next")
	return {"order": order, "start": at if order.has(at) else null}
