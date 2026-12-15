class_name WorldMap
extends Node2D
## The world map: each campaign level is a MapNode and each npc an NpcNode, in their chapter's region,
## joined by paths. The hero stands on a stop, walks along an open path in the direction pressed, and
## `interact` talks to the npc or starts the level it stands on. Story scenes play on "@ enter <chapter>"
## when the hero arrives in a chapter, "@ talk <npc>" and "@ before <level>". Built from Content, and
## rebuilt when it reloads. The camera keeps the hero centred. Props make each region feel lived in, the
## hero hops as it walks, the next level to play is marked, and a path lights up the first time it opens.

## The player chose the level they stand on (after its "before" scene, if one plays).
signal level_chosen(level_id: String)
## The hero reached another stop.
signal moved(stop_id: String)
## A moment a sound could go with ("step", "unlock"); nothing plays them yet.
signal cue(name: String)

const WALK_SPEED := 520.0  # pixels per second along a path
const AIM := 0.5  # a path is taken when the direction pressed is within ~60° of it
const REGION_PADDING := 110.0
const REGION_TOP := 170.0  # room for the chapter's heading above the hero
const REGION_CORNER := 18
const PATH_OPEN := Color(0.85, 0.8, 0.6)
const PATH_EDGE := Color(0.05, 0.05, 0.07, 0.55)  # the darker verge an open path is laid on
const PATH_CLOSED := Color(0.35, 0.35, 0.38)
const PATH_WIDTH := 5.0
const PATH_EDGE_WIDTH := 11.0
const PATH_STONE_GAP := 22.0  # the spacing of the stepping stones on an open path
const PATH_STONE := Color(0.95, 0.9, 0.72)
const REGION_BORDER := 0.15  # a region's border, lighter than its colour by this
const REGION_SHADOW := Color(0, 0, 0, 0.4)
const REGION_SHADOW_SIZE := 14
const NPC_PATH_WIDTH := 3.0
const HERO_LIFT := Vector2(0, -MapNode.RADIUS - 26)  # the hero stands above the stop's plate
const UNLOCK_KEY := KEY_F9
const HOP := 7.0  # how high the hero hops while walking
const HOP_RATE := 14.0  # radians per second: about two hops a step
const IDLE_BOB := 1.5
const IDLE_RATE := 2.0
const LIGHT_SECONDS := 1.2  # a newly opened path draws itself along in this time
const LIGHT_FADE := 0.6  # extra time for its glow to fade afterwards
const LIGHT := Color(1.0, 0.9, 0.5)

var campaign: Campaign
## Stop id (a level id or an npc id) -> its MapNode or NpcNode.
var nodes: Dictionary = {}
## The stop the hero stands on.
var at: String = ""
## Debug builds only: every level open, for walking around while testing; not saved.
var unlock_all: bool = false

var _moving := false
var _time := 0.0
## Level id -> true for the levels open at the last refresh; empty before the first.
var _was_open: Dictionary = {}
## Level id -> how far its newly opened path has lit, 0..1 drawing, then up to 1 + LIGHT_FADE fading.
var _lighting: Dictionary = {}

@onready var hero: Node2D = $Hero
@onready var camera: Camera2D = $Hero/Camera
@onready var hud: CanvasLayer = $Hud
@onready var dialogue: DialogueBox = $Hud/DialogueBox
@onready var props: MapProps = $Props


func _ready() -> void:
	unlock_all = OS.is_debug_build() and "--unlock-all" in OS.get_cmdline_user_args()
	$Hero/Sprite.position = HERO_LIFT
	dialogue.finished.connect(func() -> void: %Panel.show())
	Content.reloaded.connect(rebuild)
	rebuild()


## Builds the regions, level nodes and npcs from Content.campaign again.
func rebuild() -> void:
	campaign = Content.campaign
	for old in $Regions.get_children() + $Nodes.get_children():
		old.free()
	nodes.clear()
	$Hero/Sprite.texture = LookCatalog.unit("Hero")
	for chapter in campaign.chapters:
		var heading := Label.new()
		var region := region_of(chapter)
		heading.text = "%s\n%s" % [chapter.title, chapter.idea]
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
	for npc in campaign.npcs:
		var node := NpcNode.create(npc, Content.character(npc.id))
		node.position = npc.position
		$Nodes.add_child(node)
		nodes[npc.id] = node
	props.build(self)
	refresh()


func _process(delta: float) -> void:
	_animate_hero(delta)
	if _moving or dialogue.active:
		return
	var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if direction != Vector2.ZERO:
		step(direction)


func _unhandled_input(event: InputEvent) -> void:
	if dialogue.active or _moving:
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		enter()
	elif OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == UNLOCK_KEY:
		get_viewport().set_input_as_handled()
		unlock_all = not unlock_all
		refresh()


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
	cue.emit("step")
	var to: Vector2 = nodes[target].position
	if absf(to.x - hero.position.x) > 1.0:
		$Hero/Sprite.flip_h = to.x < hero.position.x
	var tween := create_tween()
	tween.tween_property(hero, "position", to, hero.position.distance_to(to) / WALK_SPEED)
	tween.tween_callback(func() -> void:
		_moving = false
		_arrive(target))
	return true


## The open stop joined to the hero's by a path that points most nearly along `direction`, or "".
func neighbour_toward(direction: Vector2) -> String:
	var best := ""
	var best_aim := AIM
	for other in campaign.neighbours(at):
		if not nodes.has(other) or not is_reachable(other):
			continue
		var aim := direction.normalized().dot((nodes[other].position - nodes[at].position).normalized())
		if aim >= best_aim:
			best = other
			best_aim = aim
	return best


## Talks to the npc the hero stands on, or starts its level (after its "before" scene, if one plays).
## Returns false on a level that isn't open.
func enter() -> bool:
	var npc := campaign.npc(at)
	if npc:
		_say(Story.pick("talk", npc.id, _context()), refresh)
		return true
	if at.is_empty() or not is_open(at):
		return false
	var level := at
	_say(Story.pick("before", level, _context()), func() -> void: level_chosen.emit(level))
	return true


## Plays the "@ enter" scene of the chapter the hero stands in, if one holds.
func greet() -> void:
	var chapter := campaign.chapter_of(at)
	if chapter:
		_say(Story.pick("enter", chapter.id, _context()), refresh)


# --- State ---

## True when the campaign lets the player into this level, it was cleared before (so a level added
## in front of it later never locks it again), or every level is open for testing.
func is_open(level: String) -> bool:
	return unlock_all or Progress.is_cleared(level) or campaign.is_unlocked(level, Progress.is_cleared)


## True when the hero may walk to this stop: an open level, or an npc near one.
func is_reachable(stop_id: String) -> bool:
	var npc := campaign.npc(stop_id)
	return is_open(npc.near if npc else stop_id)


## The next level to play: the first open, uncleared stage in campaign order, or "" when none is.
func objective() -> String:
	for stage in campaign.stages:
		if nodes.has(stage.level) and is_open(stage.level) and not Progress.is_cleared(stage.level):
			return stage.level
	return ""


## Repaints every stop and path from Progress, and puts the hero back where Progress says.
func refresh() -> void:
	for stop: String in nodes:
		var node: Node2D = nodes[stop]
		if node is NpcNode:
			node.set_state(is_reachable(stop), not Story.has_news("talk", stop, _context()))
		elif Progress.is_cleared(stop):
			node.set_state(MapNode.State.CLEARED, Progress.best_turns(stop))
		elif is_open(stop):
			node.set_state(MapNode.State.OPEN, 0)
		else:
			node.set_state(MapNode.State.LOCKED, 0)
	_light_new_paths()
	var saved := Progress.location()
	var stop := saved if nodes.has(saved) and is_reachable(saved) else campaign.stages[0].level
	# Snap only when the hero lands somewhere new (the map opening); a repaint after a walk or a talk
	# leaves the camera gliding.
	_place(stop, stop != at)
	queue_redraw()


## What the hud says about where the hero stands: `place`, `detail` (chapter and status) and `keys`.
func info() -> Dictionary:
	var chapter := campaign.chapter_of(at)
	var heading := "%s: %s" % [chapter.title, chapter.idea] if chapter else ""
	var npc := campaign.npc(at)
	var found := {"place": "", "detail": heading, "keys": ""}
	if npc:
		found.place = (nodes[at] as NpcNode).character.name
		found.keys = "Arrows/WASD walk   E talks   F1 Codex"
	else:
		var node: MapNode = nodes[at]
		found.place = node.title
		var status := "cleared, best %d turns" % node.best_turns if node.state == MapNode.State.CLEARED else "not cleared yet"
		found.detail = "%s  ·  %s" % [heading, status]
		found.keys = "Arrows/WASD walk   E fights   F1 Codex"
	if unlock_all:
		found.keys += "\n[dev] every level open (F9)"
	var next := objective()
	found.objective = "Next: %s" % (nodes[next] as MapNode).title if next else "Every level cleared"
	return found


## The hud's text as one string.
func describe() -> String:
	var found := info()
	return "\n".join([found.place, found.detail, found.keys])


# --- Drawing ---

func _draw() -> void:
	for chapter in campaign.chapters:
		var box := StyleBoxFlat.new()
		box.bg_color = chapter.color
		box.border_color = chapter.color.lightened(REGION_BORDER)
		box.set_border_width_all(2)
		box.set_corner_radius_all(REGION_CORNER)
		box.shadow_color = REGION_SHADOW
		box.shadow_size = REGION_SHADOW_SIZE
		box.draw(get_canvas_item(), region_of(chapter))
		ChapterBackdrop.paint_pattern(self, region_of(chapter).grow(-REGION_CORNER), chapter)
	for npc in campaign.npcs:
		if nodes.has(npc.near):
			var color := PATH_OPEN if is_reachable(npc.id) else PATH_CLOSED
			draw_dashed_line(nodes[npc.near].position, npc.position, color, NPC_PATH_WIDTH, 6.0)
	for stage in campaign.stages:
		for required in stage.requires:
			if not nodes.has(required):
				continue
			var from: Vector2 = nodes[required].position
			var to: Vector2 = stage.position
			var lit: float = _lighting.get(stage.level, 1.0 + LIGHT_FADE)
			if not is_open(stage.level) or lit < 1.0:
				draw_dashed_line(from, to, PATH_CLOSED, PATH_WIDTH, 12.0)
			if is_open(stage.level):
				_draw_road(from, from.lerp(to, minf(lit, 1.0)))
				if lit < 1.0 + LIGHT_FADE:
					_draw_light(from, to, lit)


## An open path: a dark verge, the path on it, and stepping stones along it.
func _draw_road(from: Vector2, to: Vector2) -> void:
	draw_line(from, to, PATH_EDGE, PATH_EDGE_WIDTH)
	draw_line(from, to, PATH_OPEN, PATH_WIDTH)
	var length := from.distance_to(to)
	var stones := int(length / PATH_STONE_GAP)
	for i in range(1, stones):
		draw_circle(from.lerp(to, float(i) / stones), PATH_WIDTH / 2 - 0.5, PATH_STONE)


## The glow over a path while it opens: brightest at its growing tip, then fading out over the whole path.
func _draw_light(from: Vector2, to: Vector2, lit: float) -> void:
	var glow := LIGHT
	if lit < 1.0:
		var tip := from.lerp(to, lit)
		glow.a = 0.5
		draw_line(from, tip, glow, PATH_EDGE_WIDTH)
		draw_circle(tip, PATH_EDGE_WIDTH, LIGHT)
	else:
		glow.a = 0.5 * (1.0 - (lit - 1.0) / LIGHT_FADE)
		draw_line(from, to, glow, PATH_EDGE_WIDTH)


# --- Pieces ---

## Starts lighting the path into each level that opened since the last refresh (not the first refresh,
## nor the dev unlock).
func _light_new_paths() -> void:
	var first := _was_open.is_empty()
	var now := {}
	for stage in campaign.stages:
		if is_open(stage.level):
			now[stage.level] = true
			if not first and not unlock_all and not _was_open.has(stage.level) and not stage.requires.is_empty():
				_lighting[stage.level] = 0.0
				cue.emit("unlock")
				var tween := create_tween()
				tween.tween_method(func(value: float) -> void:
					_lighting[stage.level] = value
					queue_redraw(), 0.0, 1.0 + LIGHT_FADE, LIGHT_SECONDS + LIGHT_FADE)
				tween.tween_callback(func() -> void: _lighting.erase(stage.level))
	_was_open = now


## The hero hops while walking and breathes while standing.
func _animate_hero(delta: float) -> void:
	_time += delta
	var sprite: Sprite2D = $Hero/Sprite
	if _moving:
		sprite.position = HERO_LIFT - Vector2(0, absf(sin(_time * HOP_RATE)) * HOP)
	else:
		sprite.position = HERO_LIFT - Vector2(0, (sin(_time * IDLE_RATE) + 1.0) / 2.0 * IDLE_BOB)


func _arrive(stop: String) -> void:
	_place(stop, false)
	moved.emit(stop)
	greet()


## Puts the hero on `stop`; `snap` jumps the camera there too (opening the map), else it glides
## after the hero as it does while walking.
func _place(stop: String, snap: bool = true) -> void:
	at = stop
	hero.position = nodes[stop].position
	for other: String in nodes:
		if nodes[other] is NpcNode:
			nodes[other].face(hero.position)
	if snap:
		camera.reset_smoothing()
	Progress.set_location(stop)
	var found := info()
	%Place.text = found.place
	%Detail.text = found.detail
	%Keys.text = found.keys
	%Objective.text = found.objective
	var next := objective()
	for level: String in nodes:
		if nodes[level] is MapNode:
			nodes[level].set_next(level == next and level != at)


## Plays `scene` (if any), then calls `then` (if valid); Progress remembers the scene once its last line
## is dismissed, so a scene cut short plays again.
func _say(scene: StoryScene, then: Callable) -> void:
	if scene == null:
		if then.is_valid():
			then.call()
		return
	%Panel.hide()
	dialogue.finished.connect(func() -> void:
		Progress.mark_seen(Story.flag(scene))
		if not scene.fight.is_empty():
			level_chosen.emit(scene.fight)
			return
		_say(Story.follow(scene, _context()), then), CONNECT_ONE_SHOT)
	dialogue.play(Story.fill(scene, _context()))


## What a scene's conditions can ask about on the map: the level stood on, if any.
func _context() -> Dictionary:
	return {"level": at if campaign.stage(at) else ""}


## The rectangle a chapter's region covers: its levels and the npcs near them, padded.
func region_of(chapter: Chapter) -> Rect2:
	var points: Array[Vector2] = []
	for stage in campaign.stages:
		if stage.chapter == chapter.id:
			points.append(stage.position)
	for npc in campaign.npcs:
		if campaign.chapter_of(npc.id) == chapter:
			points.append(npc.position)
	if points.is_empty():
		return Rect2()
	var box := Rect2(points[0], Vector2.ZERO)
	for point in points:
		box = box.expand(point)
	return box.grow_individual(REGION_PADDING, REGION_TOP, REGION_PADDING, REGION_PADDING)


func _level(level_id: String) -> Level:
	return Content.level(level_id)


## The UnitDef name of the level's first enemy, which the node shows.
func _monster(level_id: String) -> String:
	var spec := _level(level_id)
	for side_index in spec.sides.size():
		if side_index != spec.player_side and not spec.sides[side_index].units.is_empty():
			return spec.sides[side_index].units[0].unit.name
	return ""
