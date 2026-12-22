class_name WorldMap
extends Node2D
## The world map: each campaign level is a MapNode and each npc an NpcNode, in their chapter's region,
## joined by paths. The hero stands on a stop, walks along an open path in the direction pressed, and
## `interact` talks to the npc or starts the level it stands on. Story scenes play on "@ enter <chapter>"
## when the hero arrives in a chapter, "@ talk <npc>" and "@ before <level>". Built from Content, and
## rebuilt when it reloads. The camera keeps the hero centred; the mouse wheel (or a pinch) zooms, a drag
## (or a two-finger pan) looks around, a click on a stop walks there along open paths (on the hero's own stop
## it enters), and walking or Home brings the camera back to the hero. Props make each region feel lived in, the
## hero hops as it walks, the next level to play is marked, and a path lights up the first time it opens.

## The player chose the level they stand on (after its "before" scene, if one plays).
signal level_chosen(level_id: String)
## The player asked to go back to the title screen.
signal menu_requested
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
const ZOOM_MIN := 0.5
const ZOOM_MAX := 2.0
const ZOOM_STEP := 1.15  # one wheel notch
const DRAG_START := 6.0  # pixels a held button moves before it becomes a drag
const PAN_GESTURE_SPEED := 12.0  # pixels per unit of a trackpad pan
const RECENTRE_KEY := KEY_HOME
const RECENTRE_SECONDS := 0.3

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
## Where a held mouse button went down, while it might become a drag; null otherwise.
var _press_at: Variant = null
var _dragging := false
var _recentring: Tween

@onready var hero: Node2D = $Hero
@onready var camera: Camera2D = $Hero/Camera
@onready var hud: CanvasLayer = $Hud
@onready var dialogue: DialogueBox = $Hud/DialogueBox
@onready var props: MapProps = $Props


func _ready() -> void:
	unlock_all = OS.is_debug_build() and "--unlock-all" in OS.get_cmdline_user_args()
	$Hero/Sprite.position = HERO_LIFT
	dialogue.finished.connect(func() -> void: %Panel.show())
	%MenuButton.pressed.connect(menu_requested.emit)
	%MenuButton.tooltip_text = Shortcuts.tip("Back to the title screen", "menu")
	set_zoom(Settings.map_zoom(), false)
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
	if _look_around(event):
		get_viewport().set_input_as_handled()
		return
	if dialogue.active or _moving:
		return
	var click := event as InputEventMouseButton
	if click and click.button_index == MOUSE_BUTTON_LEFT and not click.pressed:
		var stop := stop_at(get_canvas_transform().affine_inverse() * click.position)
		if not stop.is_empty():
			get_viewport().set_input_as_handled()
			if stop == at:
				enter()
			else:
				walk_to(stop)
		return
	if event.is_action_pressed("menu") and visible:
		get_viewport().set_input_as_handled()
		menu_requested.emit()
	elif event.is_action_pressed("interact"):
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
	recentre(animate)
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


## Walks along open paths to `stop`, through the stops between; returns false when no open way leads
## there. Without `animate` the hero arrives at once (tests).
func walk_to(stop: String, animate: bool = true) -> bool:
	var way := way_to(stop)
	if way.is_empty():
		return false
	recentre(animate)
	if not animate:
		_arrive(stop)
		return true
	_moving = true
	cue.emit("step")
	var tween := create_tween()
	var from := hero.position
	for next in way:
		var to: Vector2 = nodes[next].position
		tween.tween_callback(func() -> void:
			if absf(to.x - hero.position.x) > 1.0:
				$Hero/Sprite.flip_h = to.x < hero.position.x)
		tween.tween_property(hero, "position", to, from.distance_to(to) / WALK_SPEED)
		from = to
	tween.tween_callback(func() -> void:
		_moving = false
		_arrive(stop))
	return true


## The stops after the hero's on the shortest open way to `stop` (ending with it), or [] when there is none.
func way_to(stop: String) -> Array[String]:
	var came_from := {at: ""}
	var queue: Array[String] = [at]
	while not queue.is_empty() and not came_from.has(stop):
		var here: String = queue.pop_front()
		for other in campaign.neighbours(here):
			if nodes.has(other) and is_reachable(other) and not came_from.has(other):
				came_from[other] = here
				queue.append(other)
	var way: Array[String] = []
	if stop == at or not came_from.has(stop):
		return way
	var step_at := stop
	while step_at != at:
		way.push_front(step_at)
		step_at = came_from[step_at]
	return way


## The stop drawn at `point` (map coordinates), or "".
func stop_at(point: Vector2) -> String:
	for stop: String in nodes:
		var radius: float = MapNode.RADIUS if nodes[stop] is MapNode else NpcNode.RADIUS
		if nodes[stop].position.distance_to(point) <= radius:
			return stop
	return ""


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


## Puts the hero on `level_id` and enters it: the chapter's "@ enter" scene if one holds, then the
## level's "before" scene, then level_chosen. The battle's Next button.
func go_to(level_id: String) -> void:
	if not nodes.has(level_id) or not is_open(level_id):
		return
	Progress.set_location(level_id)
	refresh()
	var chapter := campaign.chapter_of(at)
	_say(Story.pick("enter", chapter.id, _context()) if chapter else null, func() -> void:
		refresh()
		enter())


## Plays the "@ enter" scene of the chapter the hero stands in, if one holds.
func greet() -> void:
	var chapter := campaign.chapter_of(at)
	if chapter:
		_say(Story.pick("enter", chapter.id, _context()), refresh)


# --- Camera ---

## The camera's zoom, clamped to ZOOM_MIN..ZOOM_MAX; `remember` keeps it in Settings.
func set_zoom(zoom: float, remember: bool = true) -> void:
	camera.zoom = Vector2.ONE * clampf(zoom, ZOOM_MIN, ZOOM_MAX)
	if remember:
		Settings.set_map_zoom(camera.zoom.x)


## Zooms by `factor`, keeping the map point under `screen_point` (viewport pixels) where it is.
func zoom_by(factor: float, screen_point: Vector2) -> void:
	var before := camera.zoom.x
	set_zoom(before * factor)
	var from_centre := screen_point - get_viewport().get_visible_rect().size / 2
	look_by(from_centre / before - from_centre / camera.zoom.x)


## Moves the view by `amount` map pixels, staying over the map.
func look_by(amount: Vector2) -> void:
	if _recentring:
		_recentring.kill()
	var bounds := _bounds()
	var target := (hero.position + camera.offset + amount).clamp(bounds.position, bounds.end)
	camera.offset = target - hero.position


## Brings the view back onto the hero: a quick glide, or at once without `animate`.
func recentre(animate: bool = true) -> void:
	if _recentring:
		_recentring.kill()
	if not animate or not is_inside_tree():
		camera.offset = Vector2.ZERO
		return
	_recentring = create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_recentring.tween_property(camera, "offset", Vector2.ZERO, RECENTRE_SECONDS)


## Zooming, dragging and Home; true when `event` was one of them.
func _look_around(event: InputEvent) -> bool:
	var button := event as InputEventMouseButton
	if button:
		if button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var notches := button.factor if button.factor > 0.0 else 1.0
			var up := button.button_index == MOUSE_BUTTON_WHEEL_UP
			zoom_by(pow(ZOOM_STEP, notches if up else -notches), button.position)
			return true
		if button.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			var was_drag := _dragging
			_press_at = button.position if button.pressed else null
			_dragging = false
			return was_drag
		return false
	var motion := event as InputEventMouseMotion
	if motion and _press_at != null:
		if motion.button_mask == 0:
			_press_at = null
			return false
		if not _dragging and motion.position.distance_to(_press_at) < DRAG_START:
			return false
		_dragging = true
		look_by(-motion.relative / camera.zoom.x)
		return true
	if event is InputEventMagnifyGesture:
		zoom_by(event.factor, event.position)
		return true
	if event is InputEventPanGesture:
		look_by(event.delta * PAN_GESTURE_SPEED / camera.zoom.x)
		return true
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.physical_keycode == RECENTRE_KEY:
		recentre()
		return true
	return false


## The whole map: every chapter's region together.
func _bounds() -> Rect2:
	var bounds := Rect2(hero.position, Vector2.ZERO)
	for chapter in campaign.chapters:
		var region := region_of(chapter)
		if region.has_area():
			bounds = bounds.merge(region)
	return bounds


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
	var stop := saved if nodes.has(saved) and is_reachable(saved) else campaign.start_stop()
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
		if not npc.place.is_empty():
			found.place = "%s: %s" % [npc.place, found.place]
		found.keys = "Arrows/WASD or click to walk   E talks   F1 Codex"
	else:
		var node: MapNode = nodes[at]
		found.place = node.title
		var status := "cleared, best %d turns" % node.best_turns if node.state == MapNode.State.CLEARED else "not cleared yet"
		found.detail = "%s  ·  %s" % [heading, status]
		found.keys = "Arrows/WASD or click to walk   E fights the level   F1 Codex"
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
		recentre(false)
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
