extends Node
## The world map, no server: stops and paths from the campaign, walking node to node, intros and npcs,
## entering a level, the dev unlock, where the hero stands surviving a reload, and old saves migrating;
## exits 1 on failure.

const FILE := "user://smoke_world.json"

var _failures := 0


func _ready() -> void:
	_clean()
	Progress.use_file(FILE)
	var game: Game = load("res://main.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	game.show_world()
	var world := game.world
	_layout(world)
	_first_visit(game)
	_walking(world)
	_talking(world)
	_entering(game)
	_dev_unlock(world)
	_saved_place(world)
	_migration()
	game.queue_free()
	_clean()
	Progress.use_file(Progress.DEFAULT_PATH)
	print("ALL WORLD CHECKS PASSED" if _failures == 0 else "%d WORLD CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## One stop per stage and npc, every stage in a known chapter, every npc near a level with art and words,
## and no two chapters' regions overlap.
func _layout(world: WorldMap) -> void:
	var stops: Array = world.campaign.stages.map(func(stage: CampaignStage) -> String: return stage.level)
	stops.append_array(world.campaign.npcs.map(func(npc: MapNpc) -> String: return npc.id))
	var drawn: Array = world.nodes.keys()
	stops.sort()
	drawn.sort()
	_check("a stop for every stage and npc", drawn, stops)
	for npc in world.campaign.npcs:
		_check("%s: stands near a level" % npc.id, world.campaign.stage(npc.near) != null, true)
		_check("%s: has a sprite" % npc.id, LookCatalog.unit(npc.look) != null, true)
		_check("%s: has something to say" % npc.id, npc.dialogue != null and not npc.dialogue.lines.is_empty(), true)
	for chapter in world.campaign.chapters:
		_check("%s: has an intro" % chapter.id, chapter.intro != null and not chapter.intro.lines.is_empty(), true)
	var chapter_ids: Array = world.campaign.chapters.map(func(chapter: Chapter) -> String: return chapter.id)
	for stage in world.campaign.stages:
		_check("%s: its chapter exists" % stage.level, stage.chapter in chapter_ids, true)
		_check("%s: its node sits at its position" % stage.level, world.nodes[stage.level].position, stage.position)
	var chapters := world.campaign.chapters
	for i in chapters.size():
		for j in range(i + 1, chapters.size()):
			_check("regions %s and %s don't overlap" % [chapters[i].id, chapters[j].id],
				world._region(chapters[i]).intersects(world._region(chapters[j])), false)


## The first time on the map, the chapter's intro plays and the hero can't walk until it is dismissed; once
## seen, it never plays again.
func _first_visit(game: Game) -> void:
	var world := game.world
	_check("the first visit plays the chapter's intro", [world.dialogue.active, world.dialogue.text()],
		[true, world.campaign.chapter_of("camp").intro.line(0).text])
	Input.action_press("move_down")  # Ada is down there, but the dialogue holds the hero
	world._process(0.0)
	Input.action_release("move_down")
	_check("no walking during a dialogue", [world.neighbour_toward(Vector2.DOWN), world._moving, world.at], ["ada", false, "camp"])
	var shown := _dismiss(world.dialogue)
	_check("every line is shown, then the box closes", [shown, world.dialogue.active],
		[world.campaign.chapter_of("camp").intro.lines.size(), false])
	_check("the intro is remembered", Progress.has_seen("chapter:basics"), true)
	game.show_world()
	_check("and not played again", world.dialogue.active, false)


## A new player stands on camp and can only go to Ada; clearing camp opens both chapters' first paths,
## and stepping into a new chapter plays its intro.
func _walking(world: WorldMap) -> void:
	_check("fresh: the hero stands on the first level", world.at, "camp")
	_check("fresh: camp open, burrow and nest locked",
		[world.nodes.camp.state, world.nodes.burrow.state, world.nodes.nest.state],
		[MapNode.State.OPEN, MapNode.State.LOCKED, MapNode.State.LOCKED])
	_check("fresh: no path out of camp", [world.step(Vector2.RIGHT, false), world.at], [false, "camp"])
	Progress.mark_cleared("camp", 4)
	world.refresh()
	_check("after camp: camp cleared with its turns", [world.nodes.camp.state, world.nodes.camp.best_turns], [MapNode.State.CLEARED, 4])
	_check("up-right walks to burrow", [world.step(Vector2(1, -1), false), world.at], [true, "burrow"])
	_check("a new chapter plays its intro", [world.dialogue.active, Progress.has_seen("chapter:lists")], [true, false])
	_dismiss(world.dialogue)
	_check("right from burrow: ouroboros is still locked", world.step(Vector2.RIGHT, false), false)
	_check("down-left walks back to camp", [world.step(Vector2(-1, 1), false), world.at], [true, "camp"])
	_check("down-right walks to nest", [world.step(Vector2(1, 1), false), world.at], [true, "nest"])
	_dismiss(world.dialogue)
	_check("right from nest: pecking order is still locked", [world.step(Vector2.RIGHT, false), world.at], [false, "nest"])
	_check_contains("the panel names the chapter", world.describe(), "3. Arrays")
	_check_contains("the panel names the level", world.describe(), "Swarm Nest")


## An npc is a stop off a level: down from nest is Bea, whose "!" goes once she has been heard out.
func _talking(world: WorldMap) -> void:
	_check("down from nest walks to Bea", [world.step(Vector2.DOWN, false), world.at], [true, "bea"])
	_check_contains("the panel says to talk", world.describe(), "talks")
	_check("before talking, Bea has news", world.nodes.bea.heard, false)
	world._unhandled_input(_interact())
	_check("interact talks", [world.dialogue.active, world.dialogue.text()], [true, world.campaign.npc("bea").dialogue.line(0).text])
	_dismiss(world.dialogue)
	_check("after talking, no more news", world.nodes.bea.heard, true)
	world._unhandled_input(_interact())
	_check("she can be asked again", world.dialogue.active, true)
	_dismiss(world.dialogue)
	_check("up walks back to nest", [world.step(Vector2.UP, false), world.at], [true, "nest"])


## The first time, interact plays the level's intro and then starts it; Leave comes back to the same node,
## and the next time it starts at once.
func _entering(game: Game) -> void:
	var chosen: Array = []
	game.world.level_chosen.connect(func(level: String) -> void: chosen.append(level))
	game.world._unhandled_input(_interact())
	_check("the first time, the level's intro plays first", [game.world.dialogue.active, chosen, game.current == game.world], [true, [], true])
	_dismiss(game.world.dialogue)
	_check("then the level starts", [chosen, game.current == game.battle, game.battle.level], [["nest"], true, "nest"])
	game.battle.code_panel.get_node("%Leave").pressed.emit()
	_check("Leave comes back to the same node", [game.current == game.world, game.world.at], [true, "nest"])
	game.world._unhandled_input(_interact())
	_check("the next time it starts at once", [chosen, game.world.dialogue.active, game.current == game.battle], [["nest", "nest"], false, true])
	game.battle.code_panel.get_node("%Leave").pressed.emit()


## For testing, unlock_all opens every level and path; turned off, the hero is put back somewhere open.
func _dev_unlock(world: WorldMap) -> void:
	world.unlock_all = true
	world.refresh()
	_check("unlocked: every level open", world.nodes.values().filter(func(n: Node2D) -> bool:
		return n is MapNode and n.state == MapNode.State.LOCKED).size(), 0)
	_check("unlocked: right from nest walks on to pecking order", [world.step(Vector2.RIGHT, false), world.at], [true, "pecking_order"])
	_check_contains("unlocked: the panel says so", world.describe(), "[dev]")
	world.unlock_all = false
	world.refresh()
	_check("locked again: the hero is put back on an open stop", world.at, "camp")
	Progress.set_location("nest")
	world.refresh()


## Where the hero stands survives a reload; a saved node that is locked falls back to the first level.
func _saved_place(world: WorldMap) -> void:
	Progress.use_file(FILE)
	_check("the node is saved", Progress.location(), "nest")
	world.refresh()
	_check("a reload puts the hero back on it", world.at, "nest")
	Progress.set_location("gatehouse")
	world.refresh()
	_check("a locked saved node falls back to the first level", world.at, "camp")


## A v1 save keeps its clears and drafts and gains a location and flags; a v2 save gains flags.
func _migration() -> void:
	var file := FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 1, "cleared": {"camp": {"turns": 4, "at": ""}}, "drafts": {"camp": "// mine"}}))
	file.close()
	Progress.use_file(FILE)
	_check("v1: clears and drafts kept, no location yet",
		[Progress.best_turns("camp"), Progress.draft("camp", ""), Progress.location()], [4, "// mine", ""])
	_check("v1: not kept aside as broken", FileAccess.file_exists(FILE + ".bak"), false)
	Progress.set_location("burrow")
	_check("v1: saved back as the current version",
		JSON.parse_string(FileAccess.get_file_as_string(FILE)).version, float(Progress.VERSION))
	file = FileAccess.open(FILE, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 2, "cleared": {}, "drafts": {}, "at": "nest"}))
	file.close()
	Progress.use_file(FILE)
	_check("v2: keeps where the hero stood, has seen nothing", [Progress.location(), Progress.has_seen("chapter:basics")], ["nest", false])


## Presses interact until the box closes, like a player would; returns how many lines were shown.
func _dismiss(box: DialogueBox) -> int:
	var shown := 0
	var last := -1
	while box.active:
		if box.index != last:
			shown += 1
			last = box.index
		box._unhandled_input(_interact())
	return shown


func _interact() -> InputEventAction:
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	return press


func _clean() -> void:
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(FILE + suffix):
			DirAccess.remove_absolute(FILE + suffix)


# --- Checks ---

func _check(label: String, actual: Variant, expected: Variant) -> void:
	if typeof(actual) == typeof(expected) and actual == expected:
		print("ok: ", label)
	else:
		_failures += 1
		print("FAIL: %s (got %s, want %s)" % [label, actual, expected])


func _check_contains(label: String, actual: String, needle: String) -> void:
	_check(label + " (contains \"%s\")" % needle, needle in actual, true)
