class_name NpcNode
extends Node2D
## Someone on the world map: their sprite on a small plate and their name, with a "!" while they have
## something new to say; dim while the level they stand near is locked.

const RADIUS := 24.0
const SPRITE_SCALE := 2.5
const PLATE := Color(0.09, 0.09, 0.11)
const RING := Color(0.6, 0.75, 1.0)
const LOCKED := Color(0.35, 0.35, 0.38)
const NEWS := Color(1.0, 0.85, 0.3)

var npc: MapNpc
## Who the npc is: name, look and colour.
var character: Character
var open: bool = false
var heard: bool = false

var _sprite: Sprite2D
var _label: Label
var _news: Label


## A stop for `new_npc`, drawn as `who` (a stand-in when null), closed until set_state says otherwise.
static func create(new_npc: MapNpc, who: Character) -> NpcNode:
	var node := NpcNode.new()
	node.npc = new_npc
	if who == null:
		who = Character.new()
		who.name = new_npc.id
	node.character = who
	node._sprite = Sprite2D.new()
	node._sprite.texture = LookCatalog.unit(who.look)
	node._sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node._sprite.scale = Vector2.ONE * SPRITE_SCALE
	node.add_child(node._sprite)
	node._label = _text(who.name, Vector2(-80, RADIUS + 4), 160)
	node.add_child(node._label)
	node._news = _text("!", Vector2(-10, -RADIUS - 30), 20)
	node._news.add_theme_color_override("font_color", NEWS)
	node._news.add_theme_font_size_override("font_size", 22)
	node.add_child(node._news)
	node.set_state(false, false)
	return node


## Shows the stop open or dim, and the "!" while open and not yet heard.
func set_state(new_open: bool, new_heard: bool) -> void:
	open = new_open
	heard = new_heard
	_sprite.modulate = character.color if open else LOCKED
	_label.modulate = Color.WHITE if open else LOCKED
	_news.visible = open and not heard
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, PLATE)
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 40, RING if open else LOCKED, 2.0)


static func _text(text: String, at: Vector2, width: float) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position = at
	label.size = Vector2(width, 24)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	return label
