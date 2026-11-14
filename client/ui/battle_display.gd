class_name BattleDisplay
extends Node
## Draws a replay on `stage` as LookCatalog sprites (a plain box when a unit has none);
## prints every event without one.

const LEFT_COLOR := Color(0.25, 0.45, 0.9)
const RIGHT_COLOR := Color(0.85, 0.3, 0.3)
const ACTING_COLOR := Color(1.0, 0.85, 0.2)
const DEAD_COLOR := Color(0.35, 0.35, 0.35)
const BOX_SIZE := Vector2(64, 64)  # a 16×16 sprite at 4×
const ICON_SIZE := Vector2(32, 32)  # an 8×8 move icon at 4×

## Needs %HeroColumn, %EnemyColumn and %Banner.
@export var stage: Control

var _boxes: Dictionary = {}  # unit id -> {view, icon, label, base, name, hp, max_hp, guard, alive}
var _left_team: String = ""
var _last_actor: String = ""


## Connects to every ReplaySystem signal.
func listen_to(replay: ReplaySystem) -> void:
	replay.battle_reset.connect(_on_reset)
	replay.spawned.connect(_on_spawned)
	replay.intent.connect(func(event: Dictionary) -> void: print("intent: %s" % event))
	replay.action.connect(_on_action)
	replay.effect_applied.connect(_on_effect_applied)
	replay.died.connect(_on_died)
	replay.ended.connect(_on_ended)
	replay.unknown_event.connect(func(event: Dictionary) -> void: print("unknown: %s" % event))


func _on_reset() -> void:
	for box: Dictionary in _boxes.values():
		box.view.get_parent().queue_free()
	_boxes.clear()
	_left_team = ""
	_last_actor = ""
	if stage:
		stage.get_node("%Banner").text = ""


func _on_spawned(event: Dictionary) -> void:
	print("spawn: %s" % event)
	if not stage:
		return
	if _left_team.is_empty():
		_left_team = event.team
	var left: bool = event.team == _left_team
	var holder := VBoxContainer.new()
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var view := _unit_view(event.name, left)
	var icon := TextureRect.new()
	icon.custom_minimum_size = ICON_SIZE
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	holder.add_child(label)
	holder.add_child(view)
	holder.add_child(icon)
	stage.get_node("%HeroColumn" if left else "%EnemyColumn").add_child(holder)
	_boxes[event.unit] = {
		"view": view, "icon": icon, "label": label, "base": view.self_modulate,
		"name": event.name, "hp": event.hp, "max_hp": event.maxHp, "guard": 0, "alive": true,
	}
	_refresh(event.unit)


func _on_action(event: Dictionary) -> void:
	print("action: %s" % event)
	if not stage:
		return
	if _boxes.has(_last_actor) and _boxes[_last_actor].alive:
		_boxes[_last_actor].view.self_modulate = _boxes[_last_actor].base
	if _boxes.has(_last_actor):
		_boxes[_last_actor].icon.texture = null
	_last_actor = event.unit
	_boxes[event.unit].view.self_modulate = ACTING_COLOR
	_boxes[event.unit].icon.texture = LookCatalog.icon(event.get("move", ""))
	_boxes[event.unit].guard = 0
	_refresh(event.unit)


func _on_effect_applied(event: Dictionary) -> void:
	print("%s: %s" % [event.type, event])
	if not stage:
		return
	var box: Dictionary = _boxes[event.unit]
	if event.has("hp"):
		box.hp = event.hp
	if event.type == "guard":
		box.guard = event.amount
	box.guard -= event.get("absorbed", 0)
	_refresh(event.unit)


func _on_died(event: Dictionary) -> void:
	print("death: %s" % event)
	if not stage:
		return
	var box: Dictionary = _boxes[event.unit]
	box.alive = false
	box.view.self_modulate = DEAD_COLOR
	box.label.text = "%s  KO" % box.name


func _on_ended(won: bool, reason: String) -> void:
	print("end: won=%s %s" % [won, reason])
	if stage:
		stage.get_node("%Banner").text = "%s: %s" % ["Victory" if won else "Defeat", reason]


## The unit's sprite tinted by side, or a plain box when LookCatalog has none.
func _unit_view(unit_name: String, left: bool) -> Control:
	var texture := LookCatalog.unit(unit_name)
	var view: Control
	if texture:
		var sprite := TextureRect.new()
		sprite.texture = texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.flip_h = not left
		view = sprite
	else:
		view = ColorRect.new()
	view.custom_minimum_size = BOX_SIZE
	view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	view.self_modulate = LEFT_COLOR if left else RIGHT_COLOR
	return view


func _refresh(id: String) -> void:
	var box: Dictionary = _boxes[id]
	if not box.alive:
		return
	box.label.text = "%s  %d/%d" % [box.name, box.hp, box.max_hp]
	if box.guard > 0:
		box.label.text += "  [guard %d]" % box.guard
