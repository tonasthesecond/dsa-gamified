class_name Game
extends Node
## The running game: switches between the title screen, the world map and a battle.

const RESET_KEY := KEY_F12

@onready var title: TitleScreen = $Screens/TitleScreen
@onready var world: WorldMap = $WorldMap
@onready var battle: BattleScreen = $Screens/BattleScreen

## The screen showing now: title, world or battle.
var current: Node


func _ready() -> void:
	title.started.connect(show_world)
	world.level_chosen.connect(show_battle)
	world.menu_requested.connect(show_title)
	battle.closed.connect(show_world)
	battle.cleared.connect(func(_level: String) -> void:
		world.refresh()
		battle.show_next(world.objective()))
	battle.next_requested.connect(play_next)
	show_title()


## Debug builds: F12 wipes the save (a timestamped copy is kept) and restarts at the title.
func _shortcut_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not OS.is_debug_build() or key == null or not key.pressed or key.echo or key.keycode != RESET_KEY:
		return
	get_viewport().set_input_as_handled()
	Progress.wipe()
	get_tree().reload_current_scene()


## Shows the title screen; the world waits, paused, behind it. Esc goes back to the map from there.
func show_title() -> void:
	title.from_map = current == world
	_show(title)
	title.refresh()


## Shows the world map, freshly painted from Progress, and the chapter's intro if it is new.
func show_world() -> void:
	world.refresh()
	Codex.refresh()
	_show(world)
	world.greet()


## Opens a level's battle over the paused world.
func show_battle(level_id: String) -> void:
	battle.open(level_id)
	_show(battle)


## Goes from a battle straight on to `level_id`: over the map, through its chapter's and its own
## "before" scenes, if any play.
func play_next(level_id: String) -> void:
	_show(world)
	world.go_to(level_id)


## Only the current screen is visible, and only the world moves while it is current.
func _show(screen: Node) -> void:
	current = screen
	title.visible = screen == title
	battle.visible = screen == battle
	world.visible = screen == world
	world.process_mode = (
		Node.PROCESS_MODE_INHERIT if screen == world else Node.PROCESS_MODE_DISABLED
	)
