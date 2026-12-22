class_name LinkedListBodyView
extends BodyView
## A `linked_list` body as nodes in list order, following `next` from `head`, with arrows
## and each node's id under it, ending in null or in an arrow back to where it loops; an answer marks its node.

const NODE := Vector2(24, 20)
const ARROW := 9.0
const ARROW_HEAD := 3.0
const HEAD_COLOR := Color(1.0, 1.0, 1.0)
const NULL_TEXT := "null"
const LOOP_DROP := 5.0  # how far under the ids the loop-back arrow runs
const LOOP_COLOR := Color(1.0, 0.75, 0.35)


## Returns the node ids in list order, each once; stops at a missing node or where the list loops back.
func order() -> Array:
	return CyclicListBody.walk(body).order


## Returns the id the tail's `next` loops back to, or null when the list ends.
func loops_to() -> Variant:
	return CyclicListBody.walk(body).start


func _measure() -> Vector2:
	var count := order().size()
	var nodes_width := SMALL_SIZE * 3 + _node_width() * count + ARROW * maxi(count - 1, 0)
	var height := SMALL_SIZE + 2 + NODE.y + 2 + SMALL_SIZE + 2
	if loops_to() != null:
		return Vector2(nodes_width + ARROW, height + LOOP_DROP)
	return Vector2(nodes_width + ARROW + _text_width(NULL_TEXT, SMALL_SIZE), height)


func _draw() -> void:
	var nodes: Dictionary = body.get("nodes", {})
	var ids := order()
	var width := _node_width()
	var top := SMALL_SIZE + 2.0
	var x := SMALL_SIZE * 3.0  # room for "head" over the first node
	var middle := top + NODE.y / 2
	var cells: Array[Rect2] = []
	_text(Vector2(x - SMALL_SIZE, 0), width + SMALL_SIZE * 2, "head", SMALL_SIZE, MUTED)
	for i in ids.size():
		var cell := Rect2(Vector2(x, top), Vector2(width, NODE.y))
		cells.append(cell)
		_box(cell, HEAD_COLOR if i == 0 else FRAME)
		_mark(cell, i)
		_text(cell.position + Vector2(0, 3), width, str(nodes[ids[i]].get("value", "?")), VALUE_SIZE, INK)
		_text(Vector2(x, top + NODE.y + 2), width, str(ids[i]), SMALL_SIZE, MUTED)
		x += width
		if i < ids.size() - 1:
			_arrow([Vector2(x + 1, middle), Vector2(x + ARROW - 1, middle)])
			x += ARROW
	var back: Variant = loops_to()
	if back == null:
		_arrow([Vector2(x + 1, middle), Vector2(x + ARROW - 1, middle)])
		_text(Vector2(x + ARROW, top + 4), _text_width(NULL_TEXT, SMALL_SIZE), NULL_TEXT, SMALL_SIZE, MUTED)
		return
	# Out of the tail, down under the ids, back left, and up into the node it loops to.
	var into: Rect2 = cells[ids.find(back)]
	var under := top + NODE.y + 2 + SMALL_SIZE + LOOP_DROP
	var turn := x + ARROW / 2
	var up_x := into.position.x + 3  # left of the id under it, so the line never crosses text
	_arrow([Vector2(x + 1, middle), Vector2(turn, middle), Vector2(turn, under),
		Vector2(up_x, under), Vector2(up_x, top + NODE.y + 1)], LOOP_COLOR)


## A line through `points` with a head at the last one.
func _arrow(points: Array, color: Color = FRAME) -> void:
	for i in points.size() - 1:
		draw_line(points[i], points[i + 1], color, 1.0)
	var tip: Vector2 = points[-1]
	var back: Vector2 = (points[-2] - tip).normalized() * ARROW_HEAD
	draw_line(tip, tip + back + back.orthogonal(), color, 1.0)
	draw_line(tip, tip + back - back.orthogonal(), color, 1.0)


## Wide enough for the longest value.
func _node_width() -> float:
	var nodes: Dictionary = body.get("nodes", {})
	var widest := NODE.x
	for id: Variant in nodes:
		widest = maxf(widest, _text_width(str(nodes[id].get("value", "?")), VALUE_SIZE) + 8)
	return widest
