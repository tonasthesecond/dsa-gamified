class_name CodePanel
extends Control
## The code editor and replay buttons; emits what the player did and nothing else.

enum State { IDLE, SUBMITTING, REPLAYING, ERROR }

signal submit_pressed(source: String)
signal step_pressed
signal skip_pressed
signal reset_pressed
## The state changed; BattleScreen keeps Leave disabled while SUBMITTING.
signal state_changed(state: State)

const ERROR_LINE := Color(0.6, 0.12, 0.1, 0.45)
## A decide() written before commands were Maps: it no longer compiles.
const OLD_DECIDE := "public\\s+String\\s+decide\\s*\\("

var state: State = State.IDLE
## The code the editor starts with, for a level with no draft yet.
var starter: String = ""

var _error_line: int = -1
## Above the editor while the code is an old draft: what changed, and a button to take the new starter.
var _notice: PanelContainer
var _notice_text: Label
var _notice_starter: String = ""
## Under the editor while a battle replays: the decide() call behind the action on screen.
var _console: PanelContainer
var _console_title: Label
var _console_text: Label

@onready var _editor: CodeEdit = %Editor
@onready var _submit: Button = %Submit
@onready var _spinner: ProgressBar = %Spinner
@onready var _status: Label = %Status
@onready var _replay: Control = %Replay
@onready var _error: Label = %Error


func _ready() -> void:
	starter = _editor.text
	_editor.syntax_highlighter = JavaHighlighter.new()
	_editor.gui_input.connect(_on_editor_input)
	_editor.text_changed.connect(_clear_error_line)
	_submit.pressed.connect(submit)
	%Step.pressed.connect(step_pressed.emit)
	%Skip.pressed.connect(skip_pressed.emit)
	%Reset.pressed.connect(reset_pressed.emit)
	_build_notice()
	_build_console()
	_set_state(State.IDLE)


## Sends the code, unless it is already being sent.
func submit() -> void:
	if state == State.SUBMITTING:
		return
	_clear_error_line()
	_set_state(State.SUBMITTING)
	submit_pressed.emit(_editor.text)


## The code in the editor.
func source() -> String:
	return _editor.text


## Replaces the code in the editor.
func set_source(text: String) -> void:
	_editor.text = text
	_editor.clear_undo_history()
	_notice.hide()


## Returns true for code whose decide() still returns a String, from before commands were Maps.
static func is_old_draft(text: String) -> bool:
	return RegEx.create_from_string(OLD_DECIDE).search(text) != null


## Shows `message` above the editor with a button that swaps the code for `new_starter`; the old code
## stays until the player presses it.
func offer_starter(message: String, new_starter: String) -> void:
	_notice_text.text = message
	_notice_starter = new_starter
	_notice.show()


func _build_notice() -> void:
	_notice = PanelContainer.new()
	_notice.theme_type_variation = &"BarPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_notice_text = Label.new()
	_notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button := Button.new()
	button.text = "Reset to starter"
	button.theme_type_variation = &"AccentButton"
	button.pressed.connect(func() -> void: set_source(_notice_starter))
	row.add_child(_notice_text)
	row.add_child(button)
	_notice.add_child(row)
	_notice.hide()
	_editor.get_parent().add_child(_notice)
	_editor.get_parent().move_child(_notice, _editor.get_index())


func _build_console() -> void:
	_console = PanelContainer.new()
	_console.theme_type_variation = &"BarPanel"
	var column := VBoxContainer.new()
	_console_title = Label.new()
	_console_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_console_title.modulate = Color(0.75, 0.88, 1.0)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = 72
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_console_text = Label.new()
	_console_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_console_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_console_text)
	column.add_child(_console_title)
	column.add_child(scroll)
	_console.add_child(column)
	_console.hide()
	_editor.get_parent().add_child(_console)
	_editor.get_parent().move_child(_console, _editor.get_index() + 1)


## Shows one decide() call, {turn, unit, command, console}, made for `who`; {} hides the box.
func show_decision(entry: Dictionary, who: String) -> void:
	if entry.is_empty():
		_console.hide()
		return
	var command: Variant = entry.get("command")
	_console_title.text = "Turn %d · decide() for %s returned %s" % [int(entry.get("turn", 0)), who,
		"null" if command == null else JSON.stringify(command)]
	var printed := str(entry.get("console", ""))
	_console_text.text = printed if not printed.is_empty() else "(printed nothing)"
	_console.show()


## Shows how far the battle being played has got.
func show_progress(turn: int, max_turns: int) -> void:
	_status.text = "Playing turn %d / %d…" % [turn, max_turns]


## Shows that the server could not be reached.
func show_transport_error(reason: String) -> void:
	_error.text = "Could not reach the server: %s" % reason
	_set_state(State.ERROR)


## Shows a compile or runtime error, selecting its line.
func show_submission_error(message: String, line: int) -> void:
	message = RegEx.create_from_string("^Submission\\.java:\\d+: (error: )?").sub(message, "")
	_error.text = message if line < 1 else "Line %d: %s" % [line, message]
	if line >= 1 and line <= _editor.get_line_count():
		_clear_error_line()
		_error_line = line - 1
		_editor.set_line_background_color(_error_line, ERROR_LINE)
		_editor.set_caret_line(_error_line)
		_editor.set_caret_column(_editor.get_line(_error_line).length())
		_editor.center_viewport_to_caret()
	_set_state(State.ERROR)


## Shows the replay controls.
func show_battle() -> void:
	_set_state(State.REPLAYING)


## Shows the editor with nothing replaying.
func show_idle() -> void:
	_set_state(State.IDLE)


func _set_state(new_state: State) -> void:
	state = new_state
	_submit.disabled = state == State.SUBMITTING
	_editor.editable = state != State.SUBMITTING
	_spinner.visible = state == State.SUBMITTING
	_status.visible = state == State.SUBMITTING
	if state == State.SUBMITTING:
		_status.text = "Compiling…"
	_replay.visible = state == State.REPLAYING
	_error.visible = state == State.ERROR
	if state == State.SUBMITTING or state == State.IDLE:
		_console.hide()
	state_changed.emit(state)


## Ctrl+Enter submits from the editor.
func _on_editor_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key and key.pressed and not key.echo and key.keycode in [KEY_ENTER, KEY_KP_ENTER] and key.is_command_or_control_pressed():
		_editor.accept_event()
		submit()


func _clear_error_line() -> void:
	if _error_line >= 0 and _error_line < _editor.get_line_count():
		_editor.set_line_background_color(_error_line, Color(0, 0, 0, 0))
	_error_line = -1
