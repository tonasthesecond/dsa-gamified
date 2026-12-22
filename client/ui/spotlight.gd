class_name Spotlight
extends Control
## A dim layer over the screen with a lit, outlined hole around one rectangle: what a story line is
## pointing at. It takes every click while it shows (`clicked`), so nothing under it is pressed.

signal clicked

const DIM := Color(0, 0, 0, 0.55)
const LIGHT_DIM := Color(0, 0, 0, 0.25)  # when nothing is pointed at
const OUTLINE := Color(1.0, 0.85, 0.3)
const PADDING := 6.0

## The lit rectangle in this control's coordinates; empty for none.
var target: Rect2 = Rect2()
## The control being lit, followed every frame as it moves or is laid out; null for none.
var lit: Control = null

var _pulse: float = 0.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()


## Lights `control` (following it as it moves), or dims everything a little when it is null.
func point_at(control: Control) -> void:
	lit = control
	_follow()
	show()


func _process(delta: float) -> void:
	if not visible:
		return
	_follow()
	if target.has_area():
		_pulse = fmod(_pulse + delta * 3.0, TAU)
	queue_redraw()


func _follow() -> void:
	if lit == null or not is_instance_valid(lit) or not lit.is_visible_in_tree():
		target = Rect2()
		return
	var rect := lit.get_global_rect()
	target = Rect2(rect.position - global_position, rect.size).grow(PADDING)


func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		clicked.emit()


func _draw() -> void:
	var whole := Rect2(Vector2.ZERO, size)
	if not target.has_area():
		draw_rect(whole, LIGHT_DIM)
		return
	var hole := target.intersection(whole)
	draw_rect(Rect2(0, 0, size.x, hole.position.y), DIM)
	draw_rect(Rect2(0, hole.end.y, size.x, size.y - hole.end.y), DIM)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), DIM)
	draw_rect(Rect2(hole.end.x, hole.position.y, size.x - hole.end.x, hole.size.y), DIM)
	var glow := OUTLINE
	glow.a = 0.6 + 0.4 * sin(_pulse)
	draw_rect(hole, glow, false, 2.0)
