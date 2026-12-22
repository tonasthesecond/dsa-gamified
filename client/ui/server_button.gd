class_name ServerButton
extends Button
## Debug builds: shows whether the compile server is up and starts it when pressed (DevServer);
## hidden where the game cannot start it.

const DOWN_COLOR := Color(1.0, 0.5, 0.45)
const STARTING_COLOR := Color(1.0, 0.85, 0.3)
const UP_COLOR := Color(0.5, 1.0, 0.6)


func _ready() -> void:
	focus_mode = Control.FOCUS_NONE
	pressed.connect(DevServer.start)
	DevServer.status_changed.connect(_show)
	_show(DevServer.status)


func _show(status: int) -> void:
	visible = status != DevServer.Status.UNAVAILABLE
	disabled = status != DevServer.Status.DOWN
	var color := DOWN_COLOR
	match status:
		DevServer.Status.DOWN:
			text = "● Start server"
			tooltip_text = "Debug: runs server/'s ./gradlew run in the background; it stops when the game quits."
			if not DevServer.failure.is_empty():
				tooltip_text += "\nLast try: " + DevServer.failure
		DevServer.Status.STARTING:
			text = "◌ Starting server…"
			tooltip_text = "Building and starting; the first time can take a minute."
			color = STARTING_COLOR
		DevServer.Status.UP:
			text = "● Server up"
			tooltip_text = "Started by the game; it stops when the game quits." if DevServer.started_here() \
				else "Running (started outside the game)."
			color = UP_COLOR
	for state in ["font_color", "font_hover_color", "font_disabled_color", "font_pressed_color", "font_focus_color"]:
		add_theme_color_override(state, color)
