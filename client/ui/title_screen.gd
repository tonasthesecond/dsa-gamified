class_name TitleScreen
extends Control
## Continue, or start a new game; a new game keeps the old save aside as a backup, so no code is lost.
## Behind it, the look of the chapter the hero last stood in. Esc takes back a "start over?", or returns
## to the map when the player came from it.

## The player chose to play: Continue, or New game after starting over.
signal started

## Who stands over the title: a UnitDef name and its colour.
const PARTY := [["Knight", Color(0.25, 0.45, 0.9)], ["Cleric", Color(0.25, 0.45, 0.9)],
	["Goblin", Color(0.85, 0.3, 0.3)], ["Worm", Color(0.85, 0.3, 0.3)], ["Ouroboros", Color(0.85, 0.3, 0.3)]]
const SPRITE_SCALE := 4
const CONFIRM_TEXT := "Start over? Your save is kept as a backup. Press again."


## True when the player came here from the map, so Esc goes back to it.
var from_map := false

var _confirming := false


func _ready() -> void:
	%Continue.pressed.connect(started.emit)
	%NewGame.pressed.connect(_on_new_game)
	%Quit.pressed.connect(get_tree().quit)
	%Quit.visible = not OS.has_feature("web")
	%Continue.tooltip_text = "Back to the map where you left off"
	%NewGame.tooltip_text = "Start again from the first level; your save is kept as a backup"
	_build_party()
	Content.reloaded.connect(refresh)
	refresh()


## Shows what the save holds; Continue only when there is something to continue.
func refresh() -> void:
	_confirming = false
	%NewGame.text = "New game"
	var fresh := Progress.is_new()
	%Continue.visible = not fresh
	%NewGame.theme_type_variation = &"AccentButton" if fresh else &""
	var campaign := Content.campaign
	var cleared := campaign.stages.filter(func(stage: CampaignStage) -> bool: return Progress.is_cleared(stage.level)).size()
	%Summary.text = "" if fresh else "%d of %d levels cleared" % [cleared, campaign.stages.size()]
	_show_problems()
	%Backdrop.chapter = _chapter_here()
	if is_inside_tree() and is_visible_in_tree():
		(%NewGame if fresh else %Continue).grab_focus()


## The chapter the hero last stood in (the first on a new game), whose look the title wears.
func _chapter_here() -> Chapter:
	var campaign := Content.campaign
	var chapter := campaign.chapter_of(Progress.location())
	if chapter == null and not campaign.chapters.is_empty():
		chapter = campaign.chapters[0]
	return chapter


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("menu"):
		return
	if _confirming:
		get_viewport().set_input_as_handled()
		refresh()
	elif from_map and %Continue.visible:
		get_viewport().set_input_as_handled()
		started.emit()


func _on_new_game() -> void:
	if not Progress.is_new() and not _confirming:
		_confirming = true
		%NewGame.text = CONFIRM_TEXT
		return
	Progress.start_over()
	refresh()
	started.emit()


## Debug builds: lists what is wrong in the content files, so a typo shows before it bites.
func _show_problems() -> void:
	%Problems.visible = OS.is_debug_build() and not Content.errors.is_empty()
	if %Problems.visible:
		var shown := Content.errors.slice(0, 8)
		%Problems.text = "Content problems (Ctrl+R reloads):\n" + "\n".join(shown)
		if Content.errors.size() > shown.size():
			%Problems.text += "\n…and %d more" % (Content.errors.size() - shown.size())


## The heroes facing a few monsters, mirrored, over the title.
func _build_party() -> void:
	for i in PARTY.size():
		var sprite := TextureRect.new()
		sprite.texture = LookCatalog.unit(PARTY[i][0])
		sprite.modulate = LookCatalog.tint_for(sprite.texture, PARTY[i][1])
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sprite.custom_minimum_size = Vector2(16, 16) * SPRITE_SCALE
		sprite.flip_h = PARTY[i][1] != PARTY[0][1]
		%Party.add_child(sprite)
		if i == 1:
			var gap := Control.new()
			gap.custom_minimum_size.x = 48
			%Party.add_child(gap)
