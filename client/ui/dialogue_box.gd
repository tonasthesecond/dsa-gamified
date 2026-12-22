class_name DialogueBox
extends Control
## Plays a Dialogue a line at a time: everyone who speaks in it stands on screen, and one speech
## bubble points at whoever is talking (name and colour from Content.character), the text typed out. `interact` or a click finishes the line being typed,
## else goes on, and after the last line closes the box; Esc (`menu`) skips to the end. Sits at the
## bottom of its parent, or the top. Narration is a bubble with no tail.

## The last line was dismissed.
signal finished
## A line started showing: {speaker, text, focus}.
signal line_shown(line: Dictionary)

const CHARS_PER_SECOND := 60.0
const NARRATOR_COLOR := Color(0.75, 0.75, 0.8)
const HEIGHT := 320.0
const MARGIN := 16.0
const BUBBLE_WIDTH := 760.0
const CAST_SIZE := Vector2(120, 128)
const SPRITE_SIZE := Vector2(96, 96)
const TAIL := Vector2(28, 18)  # width, length
const QUIET := Color(1, 1, 1, 0.45)  # everyone but the speaker

## True from play() until the last line is dismissed.
var active: bool = false
## The line showing, from 0.
var index: int = 0

var _dialogue: Dialogue
var _cast: Dictionary = {}  # speaker id -> their Control
var _top := false
var _typing: Tween
## True from a press of `interact` until it is let go: holding it types nothing into the editor under the box.
var _held := false


func _ready() -> void:
	hide()
	%Panel.gui_input.connect(_on_click)
	%Panel.minimum_size_changed.connect(_place, CONNECT_DEFERRED)
	resized.connect(_place)


## Shows the first line of `dialogue`; does nothing for a dialogue with no lines.
func play(dialogue: Dialogue) -> void:
	if dialogue == null or dialogue.lines.is_empty():
		finished.emit()
		return
	_dialogue = dialogue
	active = true
	show()
	_gather_cast()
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
	_top = top
	anchor_top = 0.0 if top else 1.0
	anchor_bottom = anchor_top
	offset_top = MARGIN if top else -HEIGHT - MARGIN
	offset_bottom = HEIGHT + MARGIN if top else -MARGIN
	_place()


## True while the line is still being typed out.
func is_typing() -> bool:
	return _typing != null and _typing.is_valid() and _typing.is_running()


## The text of the line showing.
func text() -> String:
	return %Text.text


## The name shown over the line showing ("" for narration).
func speaker() -> String:
	return %Speaker.text


## Before the GUI sees it, so a focused code editor or button never takes the box's keys.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.is_command_or_control_pressed():
		return  # Ctrl+Enter is Submit's
	if _held and event.is_action("interact"):
		if key and key.echo:
			get_viewport().set_input_as_handled()
			return
		_held = false
	if not active or not is_visible_in_tree():
		return
	if event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_held = key != null
		advance()
	elif event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		skip()


func _show_line(new_index: int) -> void:
	index = new_index
	var line := _dialogue.line(index)
	var who: Character = Content.character(line.speaker) if not line.speaker.is_empty() else null
	%Speaker.text = who.name if who else line.speaker
	%Speaker.visible = not line.speaker.is_empty()
	%Speaker.add_theme_color_override("font_color", who.color if who else NARRATOR_COLOR)
	for id: String in _cast:
		_cast[id].modulate = Color.WHITE if id == line.speaker else QUIET
	%Text.text = line.text
	%Text.visible_ratio = 0.0
	%Text.add_theme_color_override("font_color", NARRATOR_COLOR if line.speaker.is_empty() else Color(0.92, 0.92, 0.94))
	%More.text = "E or click for next  ·  Esc skips" if index + 1 < _dialogue.lines.size() \
		else "E or click to close  ·  Esc skips"
	if _typing:
		_typing.kill()
	_typing = create_tween()
	_typing.tween_property(%Text, "visible_ratio", 1.0, line.text.length() / CHARS_PER_SECOND)
	_place()
	line_shown.emit(line)


func _on_click(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()


## Stands one figure on screen for each person who speaks in this dialogue, in the order they first do.
func _gather_cast() -> void:
	for old in %Cast.get_children():
		old.free()
	_cast.clear()
	for i in _dialogue.lines.size():
		var id: String = _dialogue.line(i).speaker
		if id.is_empty() or _cast.has(id):
			continue
		var who: Character = Content.character(id)
		if who:
			_cast[id] = _figure(who)
			%Cast.add_child(_cast[id])


func _figure(who: Character) -> Control:
	var box := VBoxContainer.new()
	box.size = CAST_SIZE
	box.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.gui_input.connect(_on_click)
	var sprite := TextureRect.new()
	sprite.texture = LookCatalog.unit(who.look)
	sprite.modulate = who.color
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.custom_minimum_size = SPRITE_SIZE
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sprite)
	var name_label := Label.new()
	name_label.text = who.name
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_color_override("font_color", who.color)
	name_label.add_theme_color_override("font_outline_color", Color.BLACK)
	name_label.add_theme_constant_override("outline_size", 6)
	box.add_child(name_label)
	return box


## Spreads the cast along the box's edge and puts the bubble over (or under) whoever is speaking.
func _place() -> void:
	if not active:
		return
	var count := _cast.size()
	var i := 0
	for id: String in _cast:
		var along := 0.1 if count == 1 else lerpf(0.1, 0.9, i / float(count - 1))
		_cast[id].position = Vector2(clampf(size.x * along - CAST_SIZE.x / 2, 0, size.x - CAST_SIZE.x),
			0.0 if _top else size.y - CAST_SIZE.y)
		i += 1
	%Band.visible = count > 0
	%Band.position = Vector2(0, 0.0 if _top else size.y - CAST_SIZE.y)
	%Band.size = Vector2(size.x, CAST_SIZE.y)
	var figure: Control = _cast.get(_dialogue.line(index).speaker)
	var at: float = figure.position.x + CAST_SIZE.x / 2 if figure else size.x / 2
	var width := minf(BUBBLE_WIDTH, size.x)
	%Panel.custom_minimum_size.x = width
	%Panel.size = Vector2(width, 0)
	var x := clampf(at - width / 2, 0, size.x - width)
	var edge: float = CAST_SIZE.y + TAIL.y
	%Panel.position = Vector2(x, edge if _top else size.y - edge - %Panel.size.y)
	%Tail.visible = figure != null
	%TailEdge.visible = figure != null
	var base: float = %Panel.position.y + 2 if _top else %Panel.position.y + %Panel.size.y - 2
	var tip := Vector2(at, base - TAIL.y if _top else base + TAIL.y)
	var points := PackedVector2Array([Vector2(at - TAIL.x / 2, base), tip, Vector2(at + TAIL.x / 2, base)])
	%Tail.polygon = points
	%TailEdge.points = points
