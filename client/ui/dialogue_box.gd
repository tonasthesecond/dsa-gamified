class_name DialogueBox
extends Control
## Plays a Dialogue a line at a time at the bottom of the screen: the speaker's name, then the text typed
## out; `interact` finishes the line being typed, else goes on, and after the last line closes the box.

## The last line was dismissed.
signal finished

const CHARS_PER_SECOND := 60.0

## True from play() until the last line is dismissed.
var active: bool = false
## The line showing, from 0.
var index: int = 0

var _dialogue: Dialogue
var _typing: Tween


func _ready() -> void:
	hide()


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


## True while the line is still being typed out.
func is_typing() -> bool:
	return _typing != null and _typing.is_valid() and _typing.is_running()


## The text of the line showing.
func text() -> String:
	return %Text.text


func _unhandled_input(event: InputEvent) -> void:
	if active and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		advance()


func _show_line(new_index: int) -> void:
	index = new_index
	var line := _dialogue.line(index)
	%Speaker.text = line.speaker
	%Speaker.visible = not line.speaker.is_empty()
	%Text.text = line.text
	%Text.visible_ratio = 0.0
	%More.text = "E ▸" if index + 1 < _dialogue.lines.size() else "E ■"
	if _typing:
		_typing.kill()
	_typing = create_tween()
	_typing.tween_property(%Text, "visible_ratio", 1.0, line.text.length() / CHARS_PER_SECOND)
