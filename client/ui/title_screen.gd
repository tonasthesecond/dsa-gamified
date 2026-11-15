class_name TitleScreen
extends Control
## Continue, or start a new game; a new game keeps the old save aside as a backup, so no code is lost.

## The player chose to play: Continue, or New game after starting over.
signal started

const CONFIRM_TEXT := "Start over? Your save is kept as a backup. Press again."

var campaign: Campaign = preload("res://data/campaign.tres")

var _confirming := false


func _ready() -> void:
	%Continue.pressed.connect(started.emit)
	%NewGame.pressed.connect(_on_new_game)
	refresh()


## Shows what the save holds; Continue only when there is something to continue.
func refresh() -> void:
	_confirming = false
	%NewGame.text = "New game"
	var fresh := Progress.is_new()
	%Continue.visible = not fresh
	var cleared := campaign.stages.filter(func(stage: CampaignStage) -> bool: return Progress.is_cleared(stage.level)).size()
	%Summary.text = "" if fresh else "%d of %d levels cleared" % [cleared, campaign.stages.size()]
	if is_inside_tree() and is_visible_in_tree():
		(%NewGame if fresh else %Continue).grab_focus()


func _on_new_game() -> void:
	if not Progress.is_new() and not _confirming:
		_confirming = true
		%NewGame.text = CONFIRM_TEXT
		return
	Progress.start_over()
	refresh()
	started.emit()
