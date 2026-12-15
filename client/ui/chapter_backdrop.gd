class_name ChapterBackdrop
extends Control
## A chapter's look behind the battle stage: its colour as a top-lit gradient and a faint pattern of
## its own (basics: a yard's flagstones, lists: nodes joined by arrows, arrays: rows of cells).
## `paint_pattern` draws the same pattern into any canvas item, such as a world map region.

const TILE := 40.0  # one repeat of a pattern, in pixels
const LIGHTEN := 0.08  # the gradient's top over the chapter colour
const DARKEN := 0.45  # and its bottom under it
const PATTERN_LIGHTEN := 0.4
const PATTERN_ALPHA := 0.16  # on the map
const STAGE_PATTERN_ALPHA := 0.07  # behind the units, fainter so it never competes with their bodies
const LINE_WIDTH := 2.0
## The look outside any chapter (test levels).
const NO_CHAPTER := Color(0.13, 0.13, 0.16)

## The chapter whose look this draws; null draws a plain gradient.
var chapter: Chapter:
	set(value):
		chapter = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)


func _draw() -> void:
	var base := chapter.color if chapter else NO_CHAPTER
	var rect := Rect2(Vector2.ZERO, size)
	var top := base.lightened(LIGHTEN)
	var bottom := base.darkened(DARKEN)
	draw_polygon([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)],
		[top, top, bottom, bottom])
	if chapter:
		paint_pattern(self, rect, chapter, STAGE_PATTERN_ALPHA)


## Draws `chapter`'s pattern over `rect` on `item` (call from its _draw); unknown chapters get none.
static func paint_pattern(item: CanvasItem, rect: Rect2, for_chapter: Chapter, alpha: float = PATTERN_ALPHA) -> void:
	var ink := for_chapter.color.lightened(PATTERN_LIGHTEN)
	ink.a = alpha
	match for_chapter.id:
		"basics":
			_flagstones(item, rect, ink)
		"lists":
			_links(item, rect, ink)
		"arrays":
			_cells(item, rect, ink)


# --- Patterns ---

## Staggered stone slabs, every other row shifted half a slab.
static func _flagstones(item: CanvasItem, rect: Rect2, ink: Color) -> void:
	var slab := Vector2(TILE * 1.5, TILE * 0.75)
	var row := 0
	var y := rect.position.y
	while y + slab.y <= rect.end.y:
		var x := rect.position.x + (slab.x / 2 if row % 2 else 0.0)
		while x + slab.x <= rect.end.x:
			item.draw_rect(Rect2(Vector2(x, y), slab).grow(-3), ink, false, LINE_WIDTH)
			x += slab.x
		y += slab.y
		row += 1


## Rows of list nodes, each with an arrow to the next, rows shifted so they read as a weave.
static func _links(item: CanvasItem, rect: Rect2, ink: Color) -> void:
	var radius := TILE * 0.18
	var step := TILE * 1.6
	var row := 0
	var y := rect.position.y + TILE * 0.75
	while y + radius <= rect.end.y:
		var x := rect.position.x + TILE * 0.5 + (step / 2 if row % 2 else 0.0)
		while x + radius <= rect.end.x:
			var at := Vector2(x, y)
			item.draw_arc(at, radius, 0, TAU, 16, ink, LINE_WIDTH)
			var next := at + Vector2(step, 0)
			if next.x + radius <= rect.end.x:
				var tip := next - Vector2(radius + 3, 0)
				item.draw_line(at + Vector2(radius + 3, 0), tip, ink, LINE_WIDTH)
				item.draw_line(tip, tip + Vector2(-6, -4), ink, LINE_WIDTH)
				item.draw_line(tip, tip + Vector2(-6, 4), ink, LINE_WIDTH)
			x += step
		y += TILE * 1.25
		row += 1


## Strips of array cells with gaps between, each strip starting at a different column.
static func _cells(item: CanvasItem, rect: Rect2, ink: Color) -> void:
	var cell := TILE * 0.7
	var row := 0
	var y := rect.position.y + TILE * 0.5
	while y + cell <= rect.end.y:
		var x := rect.position.x + TILE * 0.5 + cell * (row * 3 % 5)
		var run := 0
		while x + cell <= rect.end.x:
			if run < 6:
				item.draw_rect(Rect2(Vector2(x, y), Vector2(cell, cell)), ink, false, LINE_WIDTH)
			run = (run + 1) % 8  # six cells, then a gap of two
			x += cell
		y += cell * 2
		row += 1
