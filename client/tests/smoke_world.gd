extends Node
## The world map and the story on it, no server: stops and paths from the campaign, walking node to node,
## chapter scenes once, npcs and their "!", a level's "before" scene, story scenes over a battle (open,
## replay moments, won and lost, compile errors), the dev unlock, a content reload, where the hero stands
## surviving a reload, old saves migrating, clicking a stop to walk there, Next after a win, zooming and looking around, and Esc on each screen; exits 1 on
## failure.

const FILE := "user://smoke_world.json"
const SETTINGS := "user://smoke_world_settings.cfg"

var _failures := 0


func _ready() -> void:
	_clean()
	Progress.use_file(FILE)
	Settings.use_file(SETTINGS)
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_world()
	var world := game.world
	_layout(world)
	_first_visit(game)
	await _walking(world)
	await _clicking(world)
	await _camera(world)
	await _looking(world)
	_talking(world)
	await _entering(game)
	await _battle_story(game)
	await _next_level(game)
	_dev_unlock(world)
	_reload(world)
	_saved_place(world)
	_escape(game)
	_migration()
	game.queue_free()
	_clean()
	Progress.use_file(Progress.DEFAULT_PATH)
	Settings.use_file(Settings.DEFAULT_PATH)
	print("ALL WORLD CHECKS PASSED" if _failures == 0 else "%d WORLD CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## One stop per stage and npc, every stage in a known chapter, every npc a character with a sprite and
## something to say, every chapter a scene on arrival, and no two chapters' regions overlap.
func _layout(world: WorldMap) -> void:
	_check("the shipped content has no problems", Content.errors, [] as Array[String])
	var stops: Array = world.campaign.stages.map(func(stage: CampaignStage) -> String: return stage.level)
	stops.append_array(world.campaign.npcs.map(func(npc: MapNpc) -> String: return npc.id))
	var drawn: Array = world.nodes.keys()
	stops.sort()
	drawn.sort()
	_check("a stop for every stage and npc", drawn, stops)
	for npc in world.campaign.npcs:
		var who := Content.character(npc.id)
		_check("%s: stands near a level" % npc.id, world.campaign.stage(npc.near) != null, true)
		_check("%s: is a character with a sprite" % npc.id, who != null and LookCatalog.unit(who.look) != null, true)
		_check("%s: has something to say" % npc.id, Story.pick("talk", npc.id) != null, true)
	for chapter in world.campaign.chapters:
		_check("%s: a scene plays on arriving" % chapter.id, Story.pick("enter", chapter.id) != null, true)
	var chapter_ids: Array = world.campaign.chapters.map(func(chapter: Chapter) -> String: return chapter.id)
	for stage in world.campaign.stages:
		_check("%s: its chapter exists" % stage.level, stage.chapter in chapter_ids, true)
		_check("%s: its node sits at its position" % stage.level, world.nodes[stage.level].position, stage.position)
	var chapters := world.campaign.chapters
	for i in chapters.size():
		for j in range(i + 1, chapters.size()):
			_check("regions %s and %s don't overlap" % [chapters[i].id, chapters[j].id],
				world.region_of(chapters[i]).intersects(world.region_of(chapters[j])), false)


## The first time on the map, the chapter's arrival scene plays and the hero can't walk until it is
## dismissed; once seen, it never plays again.
func _first_visit(game: Game) -> void:
	var world := game.world
	var arrive := Content.scene("basics.arrive")
	_check("the first visit plays the chapter's arrival", [world.dialogue.active, world.dialogue.text()],
		[true, arrive.line(0).text])
	_check("the speaker is shown by name (narration has none)", world.dialogue.speaker(), arrive.line(0).speaker)
	Input.action_press("move_right")
	world._process(0.0)
	Input.action_release("move_right")
	_check("no walking during a dialogue", [world._moving, world.at], [false, "ada"])
	var shown := _dismiss(world.dialogue)
	_check("every line is shown, then the box closes", [shown, world.dialogue.active], [arrive.lines.size(), false])
	_check("the scene is remembered", Progress.has_seen("scene:basics.arrive"), true)
	game.show_world()
	_check("and not played again", world.dialogue.active, false)


## A new player stands in Ada's camp with one way to walk, to the yard; each clear opens the next path, and stepping into a
## new chapter plays its arrival.
func _walking(world: WorldMap) -> void:
	_check("fresh: the hero stands in the camp, before the first level", world.at, "ada")
	_check("fresh: talking to Ada says where to go", Story.pick("talk", "ada").id, "ada.start")
	Input.action_press("move_right")
	world._process(0.0)
	Input.action_release("move_right")
	_check("fresh: D already walks somewhere", world._moving, true)
	while world._moving:
		await get_tree().process_frame
	_check("fresh: to the yard", world.at, "yard")
	_check("fresh: yard open, camp locked", [world.nodes.yard.state, world.nodes.camp.state],
		[MapNode.State.OPEN, MapNode.State.LOCKED])
	_check("fresh: no path out of the yard", [world.step(Vector2.RIGHT, false), world.at], [false, "yard"])
	_check("fresh: the objective is the yard", [world.objective(), world.info().objective], ["yard", "Next: %s" % world.nodes.yard.title])
	_check("props are scattered, clear of every stop", world.props.props.size() > 0 and world.props.props.all(
		func(prop: Dictionary) -> bool: return world.nodes.values().all(
			func(node: Node2D) -> bool: return node.position.distance_to(prop.at) >= MapProps.STOP_CLEARANCE)), true)
	Progress.mark_cleared("yard", 2)
	world.refresh()
	_check("the path to camp lights up, the next level is marked", [world._lighting.has("camp"), world.objective(),
		world.nodes.camp.next], [true, "camp", true])
	_check("after the yard: cleared with its turns", [world.nodes.yard.state, world.nodes.yard.best_turns], [MapNode.State.CLEARED, 2])
	_check("right walks to camp", [world.step(Vector2.RIGHT, false), world.at], [true, "camp"])
	_check("right from camp: the ford is still locked", world.step(Vector2.RIGHT, false), false)
	Progress.mark_cleared("camp", 4)
	Progress.mark_cleared("ford", 11)
	world.refresh()
	_check("right walks to the ford", [world.step(Vector2.RIGHT, false), world.at], [true, "ford"])
	_check("up-right walks to burrow", [world.step(Vector2(1, -1), false), world.at], [true, "burrow"])
	_check("a new chapter plays its arrival", [world.dialogue.active, world.dialogue.speaker()], [true, Content.scene("lists.arrive").line(0).speaker])
	_dismiss(world.dialogue)
	_check("right from burrow: ouroboros is still locked", world.step(Vector2.RIGHT, false), false)
	_check("down-left walks back to the ford", [world.step(Vector2(-1, 1), false), world.at], [true, "ford"])
	_check("down-right walks to nest", [world.step(Vector2(1, 1), false), world.at], [true, "nest"])
	_check("the arrays chapter's arrival plays", world.dialogue.speaker(), Content.scene("arrays.arrive").line(0).speaker)
	_dismiss(world.dialogue)
	_check("right from nest: pecking order is still locked", [world.step(Vector2.RIGHT, false), world.at], [false, "nest"])
	_check_contains("the panel names the chapter", world.describe(), "3. Arrays")
	_check_contains("the panel names the level", world.describe(), "Swarm Nest")


## A click on a stop walks there along open paths, through the stops between; a locked one stays put.
func _clicking(world: WorldMap) -> void:
	_check("a click finds the stop under it", [world.stop_at(world.nodes.camp.position + Vector2(5, 5)),
		world.stop_at(world.nodes.camp.position + Vector2(500, 500))], ["camp", ""])
	_check("the way to camp goes through the ford", world.way_to("camp"), ["ford", "camp"] as Array[String])
	_check("no way to a locked level", [world.walk_to("pecking_order", false), world.at], [false, "nest"])
	_check("walking to camp arrives there", [world.walk_to("camp", false), world.at], [true, "camp"])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = world.get_canvas_transform() * world.nodes.nest.position
	click.pressed = true
	world._unhandled_input(click)
	click = click.duplicate()
	click.pressed = false
	world._unhandled_input(click)
	_check("a click on nest starts the walk", world._moving, true)
	var started := Time.get_ticks_msec()
	while world._moving and Time.get_ticks_msec() - started < 5000:
		await get_tree().process_frame
	_check("and the hero arrives", [world._moving, world.at], [false, "nest"])


## Arriving at a stop never snaps the camera, even when the map repaints right after; it glides onto the hero.
func _camera(world: WorldMap) -> void:
	for i in 3:
		await get_tree().process_frame
	var before := world.camera.get_screen_center_position()
	world.step(Vector2(-1, -1), false)  # nest -> ford
	_check("arriving: the camera has not jumped yet", world.camera.get_screen_center_position().distance_to(before) < 1.0, true)
	for i in 90:
		await get_tree().process_frame
	_check("then it glides onto the hero", world.camera.get_screen_center_position().distance_to(world.hero.global_position) < 4.0, true)
	world.step(Vector2(1, 1), false)  # back to nest


## The wheel zooms (within limits, remembered in Settings) about the cursor, a drag past a few pixels looks
## around without leaving the map, Home and walking bring the view back onto the hero.
func _looking(world: WorldMap) -> void:
	var centre := get_viewport().get_visible_rect().size / 2
	world.set_zoom(1.0)
	world._look_around(_wheel(MOUSE_BUTTON_WHEEL_UP, centre))
	_check("a notch up zooms in", is_equal_approx(world.camera.zoom.x, WorldMap.ZOOM_STEP), true)
	_check("about the centre, the view stays on the hero", world.camera.offset.length() < 0.01, true)
	Settings.use_file(SETTINGS)
	_check("the zoom is remembered", is_equal_approx(Settings.map_zoom(), WorldMap.ZOOM_STEP), true)
	for i in 30:
		world._look_around(_wheel(MOUSE_BUTTON_WHEEL_DOWN, centre))
	_check("zooming out stops at the limit", world.camera.zoom.x, WorldMap.ZOOM_MIN)
	world.set_zoom(1.0)
	world._look_around(_wheel(MOUSE_BUTTON_WHEEL_UP, centre + Vector2(200, 0)))
	_check("zooming at the cursor keeps the point under it", world.camera.offset.x > 0.0, true)
	world.recentre(false)
	world.set_zoom(1.0)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = centre
	_check("a press is not a drag", world._look_around(press), false)
	_check("a small wiggle is not a drag", world._look_around(_motion(centre + Vector2(3, 0), Vector2(3, 0))), false)
	_check("a longer move drags", world._look_around(_motion(centre + Vector2(40, 0), Vector2(37, 0))), true)
	_check("the view moves against the drag", world.camera.offset, Vector2(-37, 0))
	press.pressed = false
	_check("releasing a drag is the drag's", world._look_around(press), true)
	world.look_by(Vector2(100000, 100000))
	var bounds := world._bounds()
	_check("the view stays over the map", (world.hero.position + world.camera.offset).is_equal_approx(bounds.end), true)
	var home := InputEventKey.new()
	home.physical_keycode = WorldMap.RECENTRE_KEY
	home.pressed = true
	_check("Home is the map's", world._look_around(home), true)
	await get_tree().create_timer(WorldMap.RECENTRE_SECONDS + 0.2).timeout
	_check("Home brings the view back to the hero", world.camera.offset.length() < 0.5, true)
	world.look_by(Vector2(-300, 0))
	world.step(Vector2(-1, -1), false)  # nest -> ford
	_check("walking brings the view back to the hero", world.camera.offset, Vector2.ZERO)
	world.step(Vector2(1, 1), false)
	_dismiss(world.dialogue)


## Esc closes a dialogue first, then leaves the map for the title, and from the title goes back to the map;
## a "start over?" on the title is taken back by Esc instead.
func _escape(game: Game) -> void:
	game.show_world()
	_dismiss(game.world.dialogue)
	game.world.dialogue.play(Content.scene("basics.arrive"))
	_esc()
	_check("Esc closes the dialogue", [game.world.dialogue.active, game.current == game.world], [false, true])
	_esc()
	_check("Esc on the map shows the title", game.current == game.title, true)
	if not Progress.is_new():
		game.title._on_new_game()
		_esc()
		_check("Esc takes back a start over", [game.current == game.title, game.title._confirming], [true, false])
	_esc()
	_check("Esc on the title goes back to the map", game.current == game.world, true)


func _esc() -> void:
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ESCAPE
	key.pressed = true
	get_viewport().push_input(key)
	key = key.duplicate()
	key.pressed = false
	get_viewport().push_input(key)


func _wheel(button: MouseButton, at: Vector2) -> InputEventMouseButton:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = button
	wheel.pressed = true
	wheel.position = at
	return wheel


func _motion(at: Vector2, moved: Vector2) -> InputEventMouseMotion:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.relative = moved
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	return motion


## An npc is a stop off a level: down from nest is Bea. Her "!" shows while she has a one-time scene to
## play, goes once it has played (her fallback lines are never news), and comes back when progress gives
## her something new to say.
func _talking(world: WorldMap) -> void:
	_check("down from nest walks to Bea", [world.step(Vector2.DOWN, false), world.at], [true, "bea"])
	_check_contains("the panel says to talk", world.describe(), "talks")
	_check("before talking, Bea has news", world.nodes.bea.heard, false)
	world._unhandled_input(_interact())
	_check("interact plays her first scene", [world.dialogue.active, world.dialogue.text()],
		[true, Content.scene("bea.hello").line(0).text])
	_dismiss(world.dialogue)
	_check("after it, no more news", world.nodes.bea.heard, true)
	world._unhandled_input(_interact())
	_check("asked again, her fallback lines play", world.dialogue.text(), Content.scene("bea.again").line(0).text)
	_dismiss(world.dialogue)
	_check("the fallback is never news", world.nodes.bea.heard, true)
	Progress.mark_cleared("nest", 8)
	world.refresh()
	_check("clearing nest gives her news again", world.nodes.bea.heard, false)
	world._unhandled_input(_interact())
	_check("and she says it", world.dialogue.text(), Content.scene("bea.scan").line(0).text)
	_dismiss(world.dialogue)
	_check("up walks back to nest", [world.step(Vector2.UP, false), world.at], [true, "nest"])


## Interact on a level plays its "before" scene the first time, then starts it; the battle's "open" scene
## plays over it and holds Leave; Leave comes back to the same node; the next time it starts at once.
func _entering(game: Game) -> void:
	var world := game.world
	world.step(Vector2(-1, -1), false)
	_check("up-left walks back to the ford", world.at, "ford")
	var chosen: Array = []
	world.level_chosen.connect(func(level: String) -> void: chosen.append(level))
	world._unhandled_input(_interact())
	_check("the first time, the level's before-scene plays first",
		[world.dialogue.active, world.dialogue.text(), chosen, game.current == world],
		[true, Content.scene("ford.before").line(0).text, [], true])
	_dismiss(world.dialogue)
	_check("then the level starts", [chosen, game.current == game.battle, game.battle.level], [["ford"], true, "ford"])
	await get_tree().process_frame
	var battle := game.battle
	var editor: CodeEdit = battle.code_panel.get_node("%Editor")
	var code := editor.text
	_check("the editor doesn't take the keyboard during it", editor.has_focus(), false)
	_check("the field shows both sides before any code runs",
		[battle.battle_display.card("knight") != null, battle.battle_display.card("e3") != null], [true, true])
	editor.grab_focus()  # even if it had it
	var line := battle.dialogue.index
	for i in 2:  # finish typing the line, then the next one
		_press_e(true)
		_press_e(true, true)
		_press_e(false)
	_check("E moves the dialogue on and types nothing", [battle.dialogue.index, editor.text == code], [line + 1, true])
	battle.dialogue.play(Content.scene("ford.open"))
	_check("the battle's open scene plays", [battle.dialogue.active, battle.dialogue.text()],
		[true, Content.scene("ford.open").line(0).text])
	battle.get_node("%Leave").pressed.emit()
	_check("Leave waits for the scene", game.current == battle, true)
	_dismiss(battle.dialogue)
	_check("the spotlight goes with it", battle.spotlight.visible, false)
	battle.get_node("%Leave").pressed.emit()
	_check("Leave comes back to the same node", [game.current == world, world.at], [true, "ford"])
	world._unhandled_input(_interact())
	await get_tree().process_frame
	_check("the next time it starts at once, with no scene",
		[chosen, world.dialogue.active, game.current == battle, battle.dialogue.active], [["ford", "ford"], false, true, false])
	battle.get_node("%Leave").pressed.emit()


## Over a battle: the open scene points at the editor (lit, with the box moved out of its way); a replay
## pauses for a scene on its first intent; a win plays its scene with the turns filled in and is counted
## once however often it replays; a loss and a compile error play theirs.
func _battle_story(game: Game) -> void:
	var battle := game.battle
	game.show_battle("camp")
	await get_tree().process_frame
	_check("camp's open scene plays", battle.dialogue.text(), Content.scene("camp.open").line(0).text)
	# Advance until a line with a spotlight shows, however many lines come before it.
	for _i in 12:
		if battle.spotlight.visible and battle.spotlight.lit == battle.code_panel.get_node("%Editor"):
			break
		battle.dialogue.advance()
	await get_tree().process_frame
	_check("a line pointing at the editor lights it",
		[battle.spotlight.visible, battle.spotlight.lit == battle.code_panel.get_node("%Editor"), battle.spotlight.target.has_area()], [true, true, true])
	_check("and moves the box to the top, out of its way", battle.dialogue.anchor_top, 0.0)
	_dismiss(battle.dialogue)

	battle.replay.load_battle(_fixture("camp"))
	while not battle.dialogue.active and battle.replay.step():
		pass
	_check("the first intent pauses the replay for a scene",
		[battle.dialogue.text(), battle._autoplay.paused], [Content.scene("camp.first_look").line(0).text, true])
	_dismiss(battle.dialogue)
	_check("and it carries on after", battle._autoplay.paused, false)
	battle.replay.skip_to_end()
	_check("a win plays its scene", battle.dialogue.text(), Content.scene("camp.won.first").line(0).text)
	battle.dialogue.advance()
	battle.dialogue.advance()
	_check_contains("with the turns filled in", battle.dialogue.text(), "4 turns")
	_dismiss(battle.dialogue)
	battle.replay.reset()
	battle.replay.skip_to_end()
	_check("a replay doesn't count the win twice", Progress.wins("camp"), 1)
	_dismiss(battle.dialogue)

	game.show_battle("yard")
	await get_tree().process_frame
	_dismiss(battle.dialogue)
	var level := Content.level("yard")
	var passes := func(_s: Dictionary) -> Dictionary: return {"action": "pass"}
	var lost := level.create_battle({StudentController.CONTEXT_KEY: ScriptedStudentCode.new(passes)}).run()
	var envelope := {"status": "ok", "message": "", "console": "", "result": lost.to_dict()}
	battle.replay.load_battle(envelope)
	battle.replay.skip_to_end()
	_check("running out of turns plays the level's first-loss scene",
		[battle.dialogue.text(), Progress.losses("yard")], [Content.scene("yard.lost.first").line(0).text, 1])
	_dismiss(battle.dialogue)
	battle.replay.load_battle(envelope)
	battle.replay.skip_to_end()
	_check("the next loss plays the repeat, with the count filled in",
		[battle.dialogue.speaker(), battle.dialogue.text()], ["Knight", "I passed again, commander. That's 2 fights without a swing."])
	_dismiss(battle.dialogue)
	battle.replay.load_battle(_fixture("compile_error"))
	_check("a compile error plays its lesson", battle.dialogue.text(), Content.scene("tutorial.compile_error").line(0).text)
	_check("pointing at the error", battle.spotlight.lit == battle.code_panel.get_node("%Error"), true)
	_dismiss(battle.dialogue)
	battle.get_node("%Leave").pressed.emit()


## After a win, Next names the map's next level and goes straight into it (through its before-scene).
func _next_level(game: Game) -> void:
	var world := game.world
	var battle := game.battle
	game.show_battle("camp")
	await get_tree().process_frame
	_dismiss(battle.dialogue)
	var next_button: Button = battle.get_node("%Next")
	_check("no Next before a win", next_button.visible, false)
	battle.replay.load_battle(_fixture("camp"))
	battle.replay.skip_to_end()
	_dismiss(battle.dialogue)
	var next := world.objective()
	_check("a win offers the next level", [next_button.visible, next_button.text],
		[true, "Next: %s ▸" % Content.level(next).title])
	next_button.pressed.emit()
	_dismiss(world.dialogue)
	await get_tree().process_frame
	_check("Next starts it", [game.current == battle, battle.level, world.at], [true, next, next])
	_dismiss(battle.dialogue)
	_check("and hides again there", next_button.visible, false)
	battle.get_node("%Leave").pressed.emit()
	Progress.set_location("ford")
	world.refresh()


## For testing, unlock_all opens every level and path; turned off, the hero is put back somewhere open.
func _dev_unlock(world: WorldMap) -> void:
	_check("back on the map at the ford", world.at, "ford")
	world.unlock_all = true
	world.refresh()
	_check("unlocked: every level open", world.nodes.values().filter(func(n: Node2D) -> bool:
		return n is MapNode and n.state == MapNode.State.LOCKED).size(), 0)
	world.step(Vector2(1, 1), false)
	_dismiss(world.dialogue)
	_check("unlocked: right from nest walks on to pecking order", [world.step(Vector2.RIGHT, false), world.at], [true, "pecking_order"])
	_check("unlocked: and on to the gatehouse", [world.step(Vector2.RIGHT, false), world.at], [true, "gatehouse"])
	_check_contains("unlocked: the panel says so", world.describe(), "[dev]")
	world.unlock_all = false
	world.refresh()
	_check("locked again: the hero is put back where the game starts", world.at, "ada")
	_check("a level never cleared, behind one that isn't, is locked", world.is_open("gatehouse"), false)
	Progress.mark_cleared("gatehouse", 9)
	_check("a cleared level stays open even when what it needs isn't cleared", world.is_open("gatehouse"), true)
	Progress.set_location("nest")
	world.refresh()


## Reloading content rebuilds the map with the hero where it was.
func _reload(world: WorldMap) -> void:
	var count := world.nodes.size()
	Content.reload()
	_check("a reload rebuilds every stop", world.nodes.size(), count)
	_check("and keeps the hero in place", world.at, "nest")


## Where the hero stands survives a reload; a saved node that is locked falls back to the start.
func _saved_place(world: WorldMap) -> void:
	Progress.use_file(FILE)
	_check("the node is saved", Progress.location(), "nest")
	world.refresh()
	_check("a reload puts the hero back on it", world.at, "nest")
	Progress.set_location("ouroboros")
	world.refresh()
	_check("a locked saved node falls back to where the game starts", world.at, "ada")


## A v1 save keeps its clears and drafts and gains a location, flags and results; v2 and v3 saves catch up.
func _migration() -> void:
	_write({"version": 1, "cleared": {"camp": {"turns": 4, "at": ""}}, "drafts": {"camp": "// mine"}})
	Progress.use_file(FILE)
	_check("v1: clears and drafts kept, no location yet",
		[Progress.best_turns("camp"), Progress.draft("camp", ""), Progress.location()], [4, "// mine", ""])
	_check("v1: not kept aside as broken", FileAccess.file_exists(FILE + ".bak"), false)
	Progress.set_location("burrow")
	_check("v1: saved back as the current version",
		JSON.parse_string(FileAccess.get_file_as_string(FILE)).version, float(Progress.VERSION))
	_write({"version": 2, "cleared": {}, "drafts": {}, "at": "nest"})
	Progress.use_file(FILE)
	_check("v2: keeps where the hero stood, has seen nothing", [Progress.location(), Progress.has_seen("scene:basics.arrive")], ["nest", false])
	_write({"version": 3, "cleared": {}, "drafts": {}, "at": "", "flags": {"scene:ada.hello": true}})
	Progress.use_file(FILE)
	_check("v3: keeps what was seen, no wins or losses yet", [Progress.has_seen("scene:ada.hello"), Progress.losses("camp")], [true, 0])


# --- Helpers ---

## Presses interact until the box closes, like a player would; returns how many lines were shown.
func _dismiss(box: DialogueBox) -> int:
	var shown := 0
	var last := -1
	while box.active:
		if box.index != last:
			shown += 1
			last = box.index
		box._input(_interact())
	return shown


## The E key itself, through the viewport as a keyboard sends it.
func _press_e(down: bool, echo: bool = false) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_E
	key.physical_keycode = KEY_E
	key.unicode = KEY_E + 32 if down else 0
	key.pressed = down
	key.echo = echo
	get_viewport().push_input(key)


func _interact() -> InputEventAction:
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	return press


func _fixture(name: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/%s.json" % name))


func _write(data: Dictionary) -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()


func _clean() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(FILE + suffix):
			DirAccess.remove_absolute(FILE + suffix)
	if FileAccess.file_exists(SETTINGS):
		DirAccess.remove_absolute(SETTINGS)


# --- Checks ---

func _check(label: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("ok: ", label)
	else:
		_failures += 1
		print("FAIL: %s (got %s, want %s)" % [label, actual, expected])


func _check_contains(label: String, actual: String, needle: String) -> void:
	_check(label + " (contains \"%s\")" % needle, needle in actual, true)
