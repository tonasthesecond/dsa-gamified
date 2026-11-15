class_name LinkedListBodyView
extends BodyView
## A `linked_list` body as nodes in list order, following `next` from `head`, with arrows
## and each node's id under it, ending in null; an answer marks its node.

const NODE := Vector2(24, 20)
const ARROW := 9.0
const ARROW_HEAD := 3.0
const HEAD_COLOR := Color(1.0, 1.0, 1.0)
const NULL_TEXT := "null"


## Returns the node ids in list order; stops at a missing node or a loop.
func order() -> Array:
	var nodes: Dictionary = body.get("nodes", {})
	var found: Array = []
	var at: Variant = body.get("head")
	while at != null and nodes.has(at) and not found.has(at):
		found.append(at)
		at = nodes[at].get("next")
	return found


func _measure() -> Vector2:
	var step := _node_width() + ARROW
	return Vector2(SMALL_SIZE * 3 + step * order().size() + _text_width(NULL_TEXT, SMALL_SIZE),
		SMALL_SIZE + 2 + NODE.y + 2 + SMALL_SIZE + 2)


func _draw() -> void:
	var nodes: Dictionary = body.get("nodes", {})
	var ids := order()
	var width := _node_width()
	var top := SMALL_SIZE + 2.0
	var x := SMALL_SIZE * 3.0  # room for "head" over the first node
	_text(Vector2(x - SMALL_SIZE, 0), width + SMALL_SIZE * 2, "head", SMALL_SIZE, MUTED)
	for i in ids.size():
		var cell := Rect2(Vector2(x, top), Vector2(width, NODE.y))
		_box(cell, HEAD_COLOR if i == 0 else FRAME)
		_mark(cell, i)
		_text(cell.position + Vector2(0, 3), width, str(nodes[ids[i]].get("value", "?")), VALUE_SIZE, INK)
		_text(Vector2(x, top + NODE.y + 2), width, str(ids[i]), SMALL_SIZE, MUTED)
		x += width
		_arrow(Vector2(x + 1, top + NODE.y / 2), Vector2(x + ARROW - 1, top + NODE.y / 2))
		x += ARROW
	_text(Vector2(x, top + 4), _text_width(NULL_TEXT, SMALL_SIZE), NULL_TEXT, SMALL_SIZE, MUTED)


func _arrow(from: Vector2, to: Vector2) -> void:
	draw_line(from, to, FRAME, 1.0)
	draw_line(to, to + Vector2(-ARROW_HEAD, -ARROW_HEAD), FRAME, 1.0)
	draw_line(to, to + Vector2(-ARROW_HEAD, ARROW_HEAD), FRAME, 1.0)


## Wide enough for the longest value.
func _node_width() -> float:
	var nodes: Dictionary = body.get("nodes", {})
	var widest := NODE.x
	for id: Variant in nodes:
		widest = maxf(widest, _text_width(str(nodes[id].get("value", "?")), VALUE_SIZE) + 8)
	return widest
