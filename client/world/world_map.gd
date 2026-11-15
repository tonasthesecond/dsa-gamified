class_name WorldMap
extends Node2D
## The world map: each campaign level is a MapNode in its chapter's region, joined by paths along
## `requires`. The hero stands on a node, walks along an open path in the direction pressed, and
## `interact` asks Game to start the level it stands on. The camera keeps the hero centred.

## The player chose the level they stand on.
signal level_chosen(level_id: String)
## The hero reached another node.
signal moved(level_id: String)

const WALK_SPEED := 520.0  # pixels per second along a path
const AIM := 0.5  # a path is taken when the direction pressed is within ~60° of it
const REGION_PADDING := 110.0
const REGION_TOP := 170.0  # room for the chapter's heading above the hero
const REGION_CORNER := 18
const PATH_OPEN := Color(0.85, 0.8, 0.6)
const PATH_CLOSED := Color(0.35, 0.35, 0.38)
const PATH_WIDTH := 5.0
const HERO_LIFT := Vector2(0, -MapNode.RADIUS - 26)  # the hero stands above the node's plate

var campaign: Campaign = preload("res://data/campaign.tres")
## Level id -> its MapNode.
var nodes: Dictionary = {}
## The level whose node the hero stands on.
var at: String = ""

var _moving := false

@onready var hero: Node2D = $Hero
@onready var camera: Camera2D = $Hero/Camera
@onready var hud: CanvasLayer = $Hud


func _ready() -> void:
	$Hero/Sprite.texture = LookCatalog.unit("Hero")
	$Hero/Sprite.position = HERO_LIFT
	for chapter in campaign.chapters:
		var heading := Label.new()
		heading.text = "%s\n%s" % [chapter.title, chapter.idea]
		var region := _region(chapter)
		heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # before the width, or the label keeps its one-line width
		heading.position = region.position + Vector2(16, 12)
		heading.size = Vector2(region.size.x - 32, 0)
		heading.modulate = Color(1, 1, 1, 0.75)
		$Regions.add_child(heading)
	for stage in campaign.stages:
		var node := MapNode.create(stage.level, _level(stage.level).title, _monster(stage.level))
		node.position = stage.position
		$Nodes.add_child(node)
		nodes[stage.level] = node
	refresh()


func _process(_delta: float) -> void:
	if _moving:
		return
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if direction != Vector2.ZERO:
		step(direction)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact") and not _moving:
		get_viewport().set_input_as_handled()
		enter()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_node_ready():
		hud.visible = visible  # a CanvasLayer does not hide with its parent


# --- Moving ---

## Walks to the open neighbour that lies closest to `direction`; returns false when none does.
## Without `animate` the hero arrives at once (tests).
func step(direction: Vector2, animate: bool = true) -> bool:
	var target := neighbour_toward(direction)
	if target.is_empty():
		return false
	if not animate:
		_arrive(target)
		return true
	_moving = true
	var to: Vector2 = nodes[target].position
	var tween := create_tween()
	tween.tween_property(hero, "position", to, hero.position.distance_to(to) / WALK_SPEED)
	tween.tween_callback(func() -> void:
		_moving = false
		_arrive(target))
	return true


## The open level joined to the hero's by a path that points most nearly along `direction`, or "".
func neighbour_toward(direction: Vector2) -> String:
	var best := ""
	var best_aim := AIM
	for other in campaign.neighbours(at):
		if not nodes.has(other) or not is_open(other):
			continue
		var aim := direction.normalized().dot((nodes[other].position - nodes[at].position).normalized())
		if aim >= best_aim:
			best = other
			best_aim = aim
	return best


## Starts the level the hero stands on, if it is open; returns whether it did.
func enter() -> bool:
	if at.is_empty() or not is_open(at):
		return false
	level_chosen.emit(at)
	return true


# --- State ---

## True when the campaign lets the player into this level.
func is_open(level: String) -> bool:
	return campaign.is_unlocked(level, Progress.is_cleared)


## Repaints every node and path from Progress, and puts the hero back where Progress says.
func refresh() -> void:
	for level: String in nodes:
		var node: MapNode = nodes[level]
		if Progress.is_cleared(level):
			node.set_state(MapNode.State.CLEARED, Progress.best_turns(level))
		elif is_open(level):
			node.set_state(MapNode.State.OPEN, 0)
		else:
			node.set_state(MapNode.State.LOCKED, 0)
	var saved := Progress.location()
	_place(saved if nodes.has(saved) and is_open(saved) else campaign.stages[0].level)
	queue_redraw()


## What the panel at the bottom says about where the hero stands.
func describe() -> String:
	var chapter := campaign.chapter_of(at)
	var node: MapNode = nodes[at]
	var status := "best %d turns" % node.best_turns if node.state == MapNode.State.CLEARED else "not cleared yet"
	return "%s: %s\n%s, %s\nArrows or WASD walk along a path. E or Enter starts the fight." % [
		chapter.title if chapter else "", chapter.idea if chapter else "", node.title, status]


# --- Drawing ---

func _draw() -> void:
	for chapter in campaign.chapters:
		var box := StyleBoxFlat.new()
		box.bg_color = chapter.color
		box.set_corner_radius_all(REGION_CORNER)
		box.draw(get_canvas_item(), _region(chapter))
	for stage in campaign.stages:
		for required in stage.requires:
			if not nodes.has(required):
				continue
			var from: Vector2 = nodes[required].position
			var to: Vector2 = stage.position
			if is_open(stage.level):
				draw_line(from, to, PATH_OPEN, PATH_WIDTH)
			else:
				draw_dashed_line(from, to, PATH_CLOSED, PATH_WIDTH, 12.0)


# --- Pieces ---

func _arrive(level: String) -> void:
	_place(level)
	moved.emit(level)


func _place(level: String) -> void:
	at = level
	hero.position = nodes[level].position
	camera.reset_smoothing()
	Progress.set_location(level)
	%Info.text = describe()


## The rectangle a chapter's region covers: its nodes, padded.
func _region(chapter: Chapter) -> Rect2:
	var box := Rect2()
	var first := true
	for stage in campaign.stages:
		if stage.chapter != chapter.id:
			continue
		box = Rect2(stage.position, Vector2.ZERO) if first else box.expand(stage.position)
		first = false
	return box.grow_individual(REGION_PADDING, REGION_TOP, REGION_PADDING, REGION_PADDING)


func _level(level_id: String) -> Level:
	return load("res://data/levels/%s.tres" % level_id)


## The UnitDef name of the level's first enemy, which the node shows.
func _monster(level_id: String) -> String:
	var spec := _level(level_id)
	for side_index in spec.sides.size():
		if side_index != spec.player_side and not spec.sides[side_index].units.is_empty():
			return spec.sides[side_index].units[0].unit.name
	return ""
