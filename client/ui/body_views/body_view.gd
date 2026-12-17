class_name BodyView
extends Control
## A unit's body (its data structure) drawn on its UnitCard, one subclass per Body kind,
## with the place an answer pointed at marked; this base class draws a kind it has no view for as a plain tag.

const INK := Color(0.9, 0.9, 0.92)
const MUTED := Color(0.55, 0.55, 0.6)
const FRAME := Color(0.6, 0.6, 0.66)
const FILL := Color(0.08, 0.08, 0.1)
const REROLL_COLOR := Color(1.0, 0.85, 0.2)  # the flash when a crit re-rolls the body
const REROLL_SECONDS := 0.5
const DEAD_ALPHA := 0.35
const RIGHT_COLOR := Color(0.45, 1.0, 0.55)
const WRONG_COLOR := Color(1.0, 0.4, 0.35)
const VALUE_SIZE := 14
const SMALL_SIZE := 10

## The body as logged: the same JSON the student sees.
var body: Dictionary = {}
## The position marked by the last answer (in the body's own order), or -1.
var marked: int = -1
## Whether that answer was right: the mark is green when it was, red when not.
var marked_right: bool = false

var _flash: Tween


## The view for a body's `kind`; a kind without one gets this base class's tag.
static func create(new_body: Dictionary) -> BodyView:
	var view: BodyView
	match new_body.get("kind"):
		"array", "sorted_array":
			view = ArrayBodyView.new()
		"linked_list":
			view = LinkedListBodyView.new()
		_:
			view = BodyView.new()
	view.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.show_body(new_body, false)
	return view


## Draws a new body; with `animate` it flashes, as after a crit's re-roll.
func show_body(new_body: Dictionary, animate: bool) -> void:
	body = new_body
	marked = -1
	custom_minimum_size = _measure()
	queue_redraw()
	if _flash:
		_flash.kill()
	modulate = REROLL_COLOR if animate else Color.WHITE
	if animate:
		_flash = create_tween()
		_flash.tween_property(self, "modulate", Color.WHITE, REROLL_SECONDS)


## Marks where the right answer sits; replaces any earlier mark, and a new body clears it.
func mark(at: int, right: bool) -> void:
	marked = at
	marked_right = right
	queue_redraw()


## Fades the body out with its unit.
func set_dead() -> void:
	if _flash:
		_flash.kill()
	modulate = Color(1, 1, 1, DEAD_ALPHA)


# --- For subclasses ---

## Returns the size the body needs; called whenever it changes.
func _measure() -> Vector2:
	return Vector2(_text_width(_tag(), SMALL_SIZE) + 8, SMALL_SIZE + 8)


func _draw() -> void:
	_box(Rect2(Vector2.ZERO, size), FRAME)
	_text(Vector2(0, 4), size.x, _tag(), SMALL_SIZE, MUTED)


## Text centred in `width` from `top_left`; the top of the text sits at `top_left.y`.
func _text(top_left: Vector2, width: float, text: String, font_size: int, color: Color) -> void:
	var font := get_theme_default_font()
	draw_string(font, top_left + Vector2(0, font.get_ascent(font_size)), text,
		HORIZONTAL_ALIGNMENT_CENTER, width, font_size, color)


## Returns how wide `text` draws.
func _text_width(text: String, font_size: int) -> float:
	return get_theme_default_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## Draws the mark around one cell, if `index` is the marked one.
func _mark(rect: Rect2, index: int) -> void:
	if index == marked:
		draw_rect(rect.grow(1), RIGHT_COLOR if marked_right else WRONG_COLOR, false, 2.0)


## An outlined, filled cell.
func _box(rect: Rect2, outline: Color) -> void:
	draw_rect(rect, FILL)
	draw_rect(rect, outline, false, 1.0)


func _tag() -> String:
	return "?%s" % body.get("kind", "")
