class_name ArrayBodyView
extends BodyView
## An `array` body as a row of cells, each value with its index under it; an answer marks its cell.

const CELL := Vector2(26, 20)
const INDEX_GAP := 2.0


## Returns the body's values in order.
func values() -> Array:
	return body.get("values", [])


func _measure() -> Vector2:
	return Vector2(_cell_width() * values().size(), CELL.y + INDEX_GAP + SMALL_SIZE + 2)


func _draw() -> void:
	var width := _cell_width()
	var found := values()
	for i in found.size():
		var cell := Rect2(Vector2(i * width, 0), Vector2(width + 1, CELL.y))  # +1: neighbours share a border
		_box(cell, FRAME)
		_text(cell.position + Vector2(0, 3), width, str(found[i]), VALUE_SIZE, INK)
		_text(Vector2(cell.position.x, CELL.y + INDEX_GAP), width, str(i), SMALL_SIZE, MUTED)
	for i in found.size():  # after every cell, so a neighbour never paints over the mark
		_mark(Rect2(Vector2(i * width, 0), Vector2(width + 1, CELL.y)), i)


## Wide enough for the longest value.
func _cell_width() -> float:
	var widest := CELL.x
	for value: Variant in values():
		widest = maxf(widest, _text_width(str(value), VALUE_SIZE) + 8)
	return widest
