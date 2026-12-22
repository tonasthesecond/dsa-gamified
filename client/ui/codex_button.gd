class_name CodexButton
extends Button
## Opens the Codex; one on every screen, next to F1. Headers and the map set focus_mode none, so the
## keyboard stays on the game.


func _ready() -> void:
	tooltip_text = "Short pages on writing orders, how fights work, moves and monsters (F1)"
	Codex.unread_changed.connect(_show_unread)
	_show_unread(Codex.unread())
	pressed.connect(func() -> void: Codex.open())


## Says how many pages are waiting to be read.
func _show_unread(count: int) -> void:
	text = "Codex (%d new)" % count if count > 0 else "Codex"
