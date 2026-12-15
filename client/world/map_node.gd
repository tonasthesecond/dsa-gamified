class_name MapNode
extends Node2D
## One level on the world map: its monster's sprite on a plate, its title under it, and a ring
## that says whether it is locked (a padlock badge), open (the ring glows) or cleared (a tick badge).
## The next level to play gets a bouncing arrow over it.

enum State { LOCKED, OPEN, CLEARED }

const RADIUS := 34.0
const SPRITE_SCALE := 3.0  # a 16×16 sprite at 48 px
const PLATE := Color(0.09, 0.09, 0.11)
const RING := {State.LOCKED: Color(0.35, 0.35, 0.38), State.OPEN: Color(1.0, 0.85, 0.3), State.CLEARED: Color(0.45, 0.9, 0.5)}
const SPRITE := {State.LOCKED: Color(0.35, 0.35, 0.38), State.OPEN: Color(0.95, 0.4, 0.35), State.CLEARED: Color(0.65, 0.65, 0.7)}
const LABEL_WIDTH := 200.0
const SHADOW := Color(0, 0, 0, 0.35)
const SHADOW_OFFSET := Vector2(0, 5)
const PLATE_RIM := Color(0.2, 0.2, 0.24)  # the plate's bevel inside the ring
const GLOW_WIDTH := 10.0
const GLOW_ALPHA := 0.35  # the open ring's glow at its brightest
const GLOW_SECONDS := 1.2  # one breath of the glow
const BADGE_RADIUS := 10.0
const BADGE_AT := Vector2(RADIUS * 0.72, -RADIUS * 0.72)
const BADGE_INK := Color(0.09, 0.09, 0.11)
const MUTED := Color(0.6, 0.6, 0.65)
const ARROW_AT := Vector2(0, -RADIUS - 22)  # the tip of the "next" arrow
const ARROW_BOUNCE := 6.0

var level_id: String
var title: String
var state: State = State.LOCKED
var best_turns: int = 0
## True on the next level to play (the map's objective).
var next: bool = false

var _sprite: Sprite2D
var _label: Label
var _glow := 0.0  # 0..1, breathing while the level is open and not cleared yet


## A node for a level, showing `monster`'s sprite (a UnitDef name), locked until set_state says otherwise.
static func create(new_level_id: String, new_title: String, monster: String) -> MapNode:
	var node := MapNode.new()
	node.level_id = new_level_id
	node.title = new_title
	node._sprite = Sprite2D.new()
	node._sprite.texture = LookCatalog.unit(monster)
	node._sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node._sprite.scale = Vector2.ONE * SPRITE_SCALE
	node.add_child(node._sprite)
	node._label = Label.new()
	node._label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	node._label.size = Vector2(LABEL_WIDTH, 40)
	node._label.position = Vector2(-LABEL_WIDTH / 2, RADIUS + 6)
	node._label.add_theme_constant_override("outline_size", 4)
	node._label.add_theme_color_override("font_outline_color", Color.BLACK)
	node.add_child(node._label)
	node.set_state(State.LOCKED, 0)
	return node


## Shows the node locked, open or cleared (with its best turns).
func set_state(new_state: State, turns: int) -> void:
	state = new_state
	best_turns = turns
	_sprite.modulate = LookCatalog.tint_for(_sprite.texture, SPRITE[state])
	_label.text = title
	match state:
		State.LOCKED:
			_label.text += "\nlocked"
		State.CLEARED:
			_label.text += "\nbest %d turns" % turns
	_label.add_theme_color_override("font_color", MUTED if state == State.LOCKED else Color.WHITE)
	queue_redraw()


## Shows or hides the bouncing "next" arrow.
func set_next(is_next: bool) -> void:
	next = is_next
	queue_redraw()


func _ready() -> void:
	var breath := create_tween().set_loops()
	breath.tween_method(_set_glow, 0.0, 1.0, GLOW_SECONDS).set_trans(Tween.TRANS_SINE)
	breath.tween_method(_set_glow, 1.0, 0.0, GLOW_SECONDS).set_trans(Tween.TRANS_SINE)


func _draw() -> void:
	draw_circle(SHADOW_OFFSET, RADIUS + 2, SHADOW)
	if state == State.OPEN:
		var glow: Color = RING[state]
		glow.a = GLOW_ALPHA * _glow
		draw_arc(Vector2.ZERO, RADIUS + GLOW_WIDTH / 2, 0, TAU, 48, glow, GLOW_WIDTH)
	draw_circle(Vector2.ZERO, RADIUS, PLATE)
	draw_arc(Vector2.ZERO, RADIUS - 5, 0, TAU, 48, PLATE_RIM, 2.0)
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 48, RING[state], 3.0 if state == State.LOCKED else 4.0)
	match state:
		State.CLEARED:
			draw_circle(BADGE_AT, BADGE_RADIUS, RING[state])
			draw_polyline([BADGE_AT + Vector2(-5, 0), BADGE_AT + Vector2(-1, 4), BADGE_AT + Vector2(5, -4)], BADGE_INK, 2.5)
		State.LOCKED:
			draw_circle(BADGE_AT, BADGE_RADIUS, RING[state])
			draw_arc(BADGE_AT + Vector2(0, -1), 3.5, PI, TAU, 8, BADGE_INK, 2.0)
			draw_rect(Rect2(BADGE_AT + Vector2(-5, -1), Vector2(10, 7)), BADGE_INK)


func _set_glow(value: float) -> void:
	_glow = value
	if state == State.OPEN or next:
		queue_redraw()
