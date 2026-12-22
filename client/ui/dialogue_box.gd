class_name DialogueBox
extends Control
## Plays a Dialogue a line at a time: the speaker's portrait and name in their colour (from
## Content.character), then the text typed out. `interact` or a click finishes the line being typed,
## else goes on, and after the last line closes the box; Esc (`menu`) skips to the end. Sits at the
## bottom of its parent, or the top.

## The last line was dismissed.
signal finished
## A line started showing: {speaker, text, focus}.
signal line_shown(line: Dictionary)

const CHARS_PER_SECOND := 60.0
const NARRATOR_COLOR := Color(0.75, 0.75, 0.8)
const HEIGHT := 152.0
const MARGIN := 16.0

## True from play() until the last line is dismissed.
var active: bool = false
## The line showing, from 0.
var index: int = 0

var _dialogue: Dialogue
var _typing: Tween


func _ready() -> void:
	hide()
	%Panel.gui_input.connect(func(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			advance())


## Shows the first line of `dialogue`; does nothing for a dialogue with no lines.
func play(dialogue: Dialogue) -> void:
	if dialogue == null or dialogue.lines.is_empty():
		finished.emit()
		return
	_dialogue = dialogue
	active = true
	show()
	_show_line(0)


## Finishes typing the line, or shows the next one, or closes after the last.
func advance() -> void:
	if not active:
		return
	if is_typing():
		_typing.kill()
		%Text.visible_ratio = 1.0
		return
	if index + 1 < _dialogue.lines.size():
		_show_line(index + 1)
		return
	active = false
	hide()
	finished.emit()


## Closes the box at once, as if every line had been read.
func skip() -> void:
	if not active:
		return
	if is_typing():
		_typing.kill()
	active = false
	hide()
	finished.emit()


## Moves the box to the top of its parent, or back to the bottom.
func dock(top: bool) -> void:
	anchor_top = 0.0 if top else 1.0
	anchor_bottom = anchor_top
	offset_top = MARGIN if top else -HEIGHT - MARGIN
	offset_bottom = HEIGHT + MARGIN if top else -MARGIN


## True while the line is still being typed out.
func is_typing() -> bool:
	return _typing != null and _typing.is_valid() and _typing.is_running()


## The text of the line showing.
func text() -> String:
	return %Text.text


## The name shown over the line showing ("" for narration).
func speaker() -> String:
	return %Speaker.text


func _unhandled_input(event: InputEvent) -> void:
	if active and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		advance()
	elif active and event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		skip()


func _show_line(new_index: int) -> void:
	index = new_index
	var line := _dialogue.line(index)
	var who: Character = Content.character(line.speaker) if not line.speaker.is_empty() else null
	%Speaker.text = who.name if who else line.speaker
	%Speaker.visible = not line.speaker.is_empty()
	%Speaker.add_theme_color_override("font_color", who.color if who else NARRATOR_COLOR)
	%Portrait.texture = LookCatalog.unit(who.look) if who else null
	%Portrait.modulate = who.color if who else Color.WHITE
	%Frame.visible = %Portrait.texture != null
	%Text.text = line.text
	%Text.visible_ratio = 0.0
	%Text.add_theme_color_override("font_color", NARRATOR_COLOR if line.speaker.is_empty() else Color(0.92, 0.92, 0.94))
	%More.text = "E or click for next  ·  Esc skips" if index + 1 < _dialogue.lines.size() \
		else "E or click to close  ·  Esc skips"
	if _typing:
		_typing.kill()
	_typing = create_tween()
	_typing.tween_property(%Text, "visible_ratio", 1.0, line.text.length() / CHARS_PER_SECOND)
	line_shown.emit(line)
