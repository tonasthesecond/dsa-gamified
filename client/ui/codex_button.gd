class_name CodexButton
extends Button
## Opens the Codex; one on every screen, next to F1. Headers and the map set focus_mode none, so the
## keyboard stays on the game.


func _ready() -> void:
	text = "Codex"
	tooltip_text = "The reference: your code, the state, every move and the monsters you've met (F1)"
	pressed.connect(func() -> void: Codex.open())
