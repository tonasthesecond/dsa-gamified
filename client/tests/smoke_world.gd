extends Node
## The world map, no server: nodes and paths from the campaign, walking node to node, entering a level,
## where the hero stands surviving a reload, and a v1 save migrating; exits 1 on failure.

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
	_walking(world)
	_entering(game)
	_saved_place(world)
	_migration()
	game.queue_free()
	_clean()
	Progress.use_file(Progress.DEFAULT_PATH)
	print("ALL WORLD CHECKS PASSED" if _failures == 0 else "%d WORLD CHECK(S) FAILED" % _failures)
	get_tree().quit(1 if _failures > 0 else 0)


## One node per stage, every stage in a known chapter, and no two chapters' regions overlap.
func _layout(world: WorldMap) -> void:
	var levels: Array = world.campaign.stages.map(func(stage: CampaignStage) -> String: return stage.level)
	var drawn: Array = world.nodes.keys()
	levels.sort()
	drawn.sort()
	_check("a node for every stage", drawn, levels)
	var chapter_ids: Array = world.campaign.chapters.map(func(chapter: Chapter) -> String: return chapter.id)
	for stage in world.campaign.stages:
		_check("%s: its chapter exists" % stage.level, stage.chapter in chapter_ids, true)
		_check("%s: its node sits at its position" % stage.level, world.nodes[stage.level].position, stage.position)
	var chapters := world.campaign.chapters
	for i in chapters.size():
		for j in range(i + 1, chapters.size()):
			_check("regions %s and %s don't overlap" % [chapters[i].id, chapters[j].id],
				world._region(chapters[i]).intersects(world._region(chapters[j])), false)


## A new player stands on camp and can't leave it; clearing camp opens both chapters' first paths.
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
	_check("right from burrow: ouroboros is still locked", world.step(Vector2.RIGHT, false), false)
	_check("down-left walks back to camp", [world.step(Vector2(-1, 1), false), world.at], [true, "camp"])
	_check("down-right walks to nest", [world.step(Vector2(1, 1), false), world.at], [true, "nest"])
	_check("right from nest: pecking order is still locked", [world.step(Vector2.RIGHT, false), world.at], [false, "nest"])
	_check_contains("the panel names the chapter", world.describe(), "3. Arrays")
	_check_contains("the panel names the level", world.describe(), "Swarm Nest")


## interact starts the level the hero stands on; Leave comes back to the same node.
func _entering(game: Game) -> void:
	var chosen: Array = []
	game.world.level_chosen.connect(func(level: String) -> void: chosen.append(level))
	var press := InputEventAction.new()
	press.action = "interact"
	press.pressed = true
	game.world._unhandled_input(press)
	_check("interact starts the level stood on", [chosen, game.current == game.battle, game.battle.level], [["nest"], true, "nest"])
	game.battle.code_panel.get_node("%Leave").pressed.emit()
	_check("Leave comes back to the same node", [game.current == game.world, game.world.at], [true, "nest"])


## Where the hero stands survives a reload; a saved node that is locked falls back to the first level.
func _saved_place(world: WorldMap) -> void:
	Progress.use_file(FILE)
	_check("the node is saved", Progress.location(), "nest")
	world.refresh()
	_check("a reload puts the hero back on it", world.at, "nest")
	Progress.set_location("gatehouse")
	world.refresh()
	_check("a locked saved node falls back to the first level", world.at, "camp")


## A v1 save keeps its clears and drafts and gains a location.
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
