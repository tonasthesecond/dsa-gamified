class_name MapNode
extends Node2D
## One level on the world map: its monster's sprite on a plate, its title under it, and a ring
## that says whether it is locked, open or cleared.

enum State { LOCKED, OPEN, CLEARED }

const RADIUS := 34.0
const SPRITE_SCALE := 3.0  # a 16×16 sprite at 48 px
const PLATE := Color(0.09, 0.09, 0.11)
const RING := {State.LOCKED: Color(0.35, 0.35, 0.38), State.OPEN: Color(1.0, 0.85, 0.3), State.CLEARED: Color(0.45, 0.9, 0.5)}
const SPRITE := {State.LOCKED: Color(0.35, 0.35, 0.38), State.OPEN: Color(0.95, 0.4, 0.35), State.CLEARED: Color(0.65, 0.65, 0.7)}
const LABEL_WIDTH := 200.0
const MUTED := Color(0.6, 0.6, 0.65)

var level_id: String
var title: String
var state: State = State.LOCKED
var best_turns: int = 0

var _sprite: Sprite2D
var _label: Label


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
	_sprite.modulate = SPRITE[state]
	_label.text = title
	match state:
		State.LOCKED:
			_label.text += "\nlocked"
		State.CLEARED:
			_label.text += "\nbest %d turns" % turns
	_label.add_theme_color_override("font_color", MUTED if state == State.LOCKED else Color.WHITE)
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, PLATE)
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 48, RING[state], 3.0 if state == State.LOCKED else 4.0)
