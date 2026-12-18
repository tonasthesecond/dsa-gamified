class_name CodePanel
extends Control
## The code editor and replay buttons; emits what the player did and nothing else.

enum State { IDLE, SUBMITTING, REPLAYING, ERROR }

signal submit_pressed(source: String)
signal step_pressed
signal skip_pressed
signal reset_pressed
## The player paused (true) or resumed (false) the replay.
signal pause_toggled(paused: bool)
## The player picked a replay speed, as a multiple of the normal one.
signal speed_changed(multiplier: float)
## The player moved to just after event `count` with the timeline.
signal scrubbed(count: int)
## Code was loaded from a .java file; BattleScreen saves it as the level's draft.
signal code_imported(source: String)
## The state changed; BattleScreen keeps Leave disabled while SUBMITTING.
signal state_changed(state: State)
## The player changed the code; BattleScreen saves it after a pause.
signal edited

## The replay speeds the Speed menu offers, as multiples of the normal pace.
const SPEEDS := [0.5, 1.0, 2.0, 4.0]
## A longer error is cut to this many lines (the full text is its tooltip).
const ERROR_LINES := 6
const ERROR_LINE := Color(0.6, 0.12, 0.1, 0.45)
## A decide() written before commands were Maps: it no longer compiles.
const OLD_DECIDE := "public\\s+String\\s+decide\\s*\\("
## Saved as this, so an IDE compiles it as is (the class is Submission).
const FILE_NAME := "Submission.java"
## A bigger file is not code for this game (the server takes at most 50,000 bytes).
const MAX_IMPORT_BYTES := 200_000
## The editor's font size, kept within these by Ctrl+wheel and Ctrl+= / Ctrl+-.
const FONT_MIN := 10
const FONT_MAX := 32

var state: State = State.IDLE
## The code the editor starts with, for a level with no draft yet.
var starter: String = ""
## The open level's starter, which Reset to starter puts back.
var level_starter: String = ""

## Under the editor while a battle replays: scrub through its events, read its log and result.
var timeline := ReplayTimeline.new()
var _error_lines: Array[int] = []  # editor lines (from 0) marked as errors
## Above the editor while the code is an old draft: what changed, and a button to take the new starter.
var _notice: PanelContainer
var _notice_text: Label
var _notice_starter: String = ""
## Under the editor while a battle replays: the decide() call behind the action on screen.
var _console: PanelContainer
var _console_title: Label
var _console_text: Label
## Shows what decide() printed; the console starts as its one title line.
var _console_output: Button
var _console_scroll: ScrollContainer
## Desktop: the dialog Save and Open use; web uses a download and the browser's file picker.
var _file_dialog: FileDialog
## Web: the JavaScript callback the file picker answers through; kept so it is not freed.
var _web_import: JavaScriptObject
## Asks before Reset to starter replaces the code.
var _confirm_reset: ConfirmationDialog
var _theme_font_size: int

@onready var _editor: CodeEdit = %Editor
@onready var _submit: Button = %Submit
@onready var _spinner: ProgressBar = %Spinner
@onready var _status: Label = %Status
@onready var _replay: Control = %Replay
@onready var _error: Label = %Error


func _ready() -> void:
	starter = _editor.text
	level_starter = starter
	_editor.syntax_highlighter = JavaHighlighter.new()
	# Brackets and quotes typed inside a comment are not auto-closed.
	_editor.add_comment_delimiter("//", "", true)
	_editor.add_comment_delimiter("/*", "*/")
	_theme_font_size = _editor.get_theme_font_size(&"font_size")
	set_font_size(Progress.editor_font_size())
	_editor.gui_input.connect(_on_editor_input)
	_editor.text_changed.connect(_clear_error_line)
	_editor.text_changed.connect(edited.emit)
	_submit.pressed.connect(submit)
	_bind_key(_submit, KEY_ENTER, true)
	%Step.pressed.connect(step_pressed.emit)
	%Pause.toggle_mode = true
	%Pause.toggled.connect(func(paused: bool) -> void:
		set_paused(paused)
		pause_toggled.emit(paused))
	for speed: float in SPEEDS:
		%Speed.add_item("%s×" % String.num(speed))
	show_speed(Progress.replay_speed())
	%Speed.item_selected.connect(func(index: int) -> void:
		Progress.set_replay_speed(SPEEDS[index])
		speed_changed.emit(SPEEDS[index]))
	timeline.scrubbed.connect(scrubbed.emit)
	_editor.get_parent().add_child(timeline)
	_editor.get_parent().move_child(timeline, _error.get_index())
	_error.mouse_filter = Control.MOUSE_FILTER_STOP
	_error.max_lines_visible = ERROR_LINES
	_error.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bind_key(%Pause, KEY_F6)
	_bind_key(%Step, KEY_F7)
	_bind_key(%Skip, KEY_F8)
	_bind_key(%Reset, KEY_F4)
	%Skip.pressed.connect(skip_pressed.emit)
	%Reset.pressed.connect(reset_pressed.emit)
	%SaveFile.pressed.connect(export_code)
	%OpenFile.pressed.connect(import_code)
	%ResetCode.pressed.connect(ask_reset_to_starter)
	_build_notice()
	_build_console()
	_set_state(State.IDLE)


## Shows the Pause button as pausing (true) or playing (false), without emitting pause_toggled.
func set_paused(paused: bool) -> void:
	%Pause.set_pressed_no_signal(paused)
	%Pause.text = "▶ Play" if paused else "⏸ Pause"


## The playback speed the Speed menu shows, as a multiple.
func speed() -> float:
	return SPEEDS[%Speed.selected]


## Shows `multiplier` in the Speed menu (2× when it offers no such speed), without emitting speed_changed.
func show_speed(multiplier: float) -> void:
	var index := SPEEDS.find(multiplier)
	%Speed.select(index if index >= 0 else SPEEDS.find(Progress.DEFAULT_REPLAY_SPEED))


## Puts the keyboard in the editor, caret where it was.
func focus_editor() -> void:
	if _editor.is_visible_in_tree():
		_editor.grab_focus()


## Makes `key` (with Ctrl when `ctrl`) press `button` wherever the focus is; the tooltip already names it.
func _bind_key(button: Button, key: Key, ctrl: bool = false) -> void:
	var events: Array = []
	for code: Key in ([key, KEY_KP_ENTER] if key == KEY_ENTER else [key]):
		var event := InputEventKey.new()
		event.keycode = code
		event.command_or_control_autoremap = ctrl
		events.append(event)
	var shortcut := Shortcut.new()
	shortcut.events = events
	button.shortcut = shortcut
	button.shortcut_in_tooltip = false


## Sends the code, unless it is already being sent.
func submit() -> void:
	if state == State.SUBMITTING:
		return
	_clear_error_line()
	_show_run_again(true)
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


## Opens a level's code: the player's `text`, the level's `new_starter`, and the caret and scroll from view().
func load_level(text: String, new_starter: String, saved_view: Dictionary = {}) -> void:
	set_source(text)
	level_starter = new_starter
	_show_run_again(false)
	if not saved_view.is_empty():
		_restore_view.call_deferred(saved_view)


## Where the player is in the code: the caret's line and column (from 0) and the vertical scroll.
func view() -> Dictionary:
	return {"line": _editor.get_caret_line(), "column": _editor.get_caret_column(), "scroll": _editor.scroll_vertical}


## Puts the caret and scroll back where view() found them; deferred so the editor has laid the code out.
func _restore_view(saved: Dictionary) -> void:
	var line := clampi(int(saved.get("line", 0)), 0, _editor.get_line_count() - 1)
	_editor.set_caret_line(line, false)
	_editor.set_caret_column(clampi(int(saved.get("column", 0)), 0, _editor.get_line(line).length()), false)
	_editor.scroll_vertical = float(saved.get("scroll", 0.0))


## Asks before swapping the code for the level's starter; nothing to ask when they are the same.
func ask_reset_to_starter() -> void:
	if _editor.text == level_starter:
		return
	if _confirm_reset == null:
		_confirm_reset = ConfirmationDialog.new()
		_confirm_reset.title = "Reset to starter"
		_confirm_reset.dialog_text = "Replace your code with this level's starter code?\nCtrl+Z in the editor brings yours back."
		_confirm_reset.ok_button_text = "Reset"
		_confirm_reset.confirmed.connect(reset_to_starter)
		add_child(_confirm_reset)
	_confirm_reset.popup_centered()


## Puts the level's starter in the editor, as one step Ctrl+Z undoes.
func reset_to_starter() -> void:
	_replace_code(level_starter)


## Replaces the code as one undoable edit, caret at the top.
func _replace_code(text: String) -> void:
	_editor.begin_complex_operation()
	_editor.select_all()
	_editor.insert_text_at_caret(text)
	_editor.end_complex_operation()
	_editor.set_caret_line(0)
	_editor.set_caret_column(0)
	_notice.hide()


## Names the Submit button Run again once this level's code has been sent.
func _show_run_again(again: bool) -> void:
	_submit.text = "↻ Run again" if again else "▶ Submit"
	_submit.tooltip_text = "Compile your current code and play the fight again (Ctrl+Enter)" if again \
		else "Compile your code and play the fight (Ctrl+Enter)"


# --- Editing ---

## Sets the editor's font size, kept within FONT_MIN..FONT_MAX; 0 or less is the theme's.
func set_font_size(size: int) -> void:
	_editor.add_theme_font_size_override(&"font_size",
		clampi(size, FONT_MIN, FONT_MAX) if size > 0 else _theme_font_size)


## The editor's font size.
func font_size() -> int:
	return _editor.get_theme_font_size(&"font_size")


## Grows (+1) or shrinks (-1) the editor's text, or puts the theme's size back (0), and keeps the choice.
func zoom(step: int) -> void:
	set_font_size(font_size() + step if step != 0 else 0)
	Progress.set_editor_font_size(font_size() if step != 0 else 0)


## Comments out the selected lines (or the caret's), or uncomments them when every one already is.
func toggle_comment() -> void:
	if not _editor.editable:
		return
	var from := _editor.get_caret_line()
	var to := from
	var selected := _editor.has_selection()
	if selected:
		from = _editor.get_selection_from_line()
		to = _editor.get_selection_to_line()
		if to > from and _editor.get_selection_to_column() == 0:
			to -= 1
	var code_lines: Array[int] = []
	for at in range(from, to + 1):
		if not _editor.get_line(at).strip_edges().is_empty():
			code_lines.append(at)
	if code_lines.is_empty():
		code_lines.append(from)
	var indent := -1
	var commented := true
	for at in code_lines:
		var text := _editor.get_line(at)
		var lead := text.length() - text.lstrip(" \t").length()
		indent = lead if indent < 0 else mini(indent, lead)
		commented = commented and text.substr(lead).begins_with("//")
	var column := _editor.get_caret_column()
	var caret_shift := 0
	_editor.begin_complex_operation()
	for at in code_lines:
		var text := _editor.get_line(at)
		var new_text: String
		if commented:
			var slash := text.find("//")
			var width := 3 if text.substr(slash, 3) == "// " else 2
			new_text = text.substr(0, slash) + text.substr(slash + width)
		else:
			new_text = text.substr(0, indent) + "// " + text.substr(indent)
		if at == _editor.get_caret_line():
			caret_shift = new_text.length() - text.length()
		_editor.set_line(at, new_text)
	_editor.end_complex_operation()
	if selected:
		_editor.select(from, 0, to, _editor.get_line(to).length())
	else:
		_editor.set_caret_column(maxi(column + caret_shift, 0))


# --- Files ---

## Saves the editor's code as Submission.java: a download on web, a save dialog elsewhere. A backup,
## since browser storage can be cleared, and a way to take the code to an IDE.
func export_code() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(_editor.text.to_utf8_buffer(), FILE_NAME, "text/x-java")
		return
	_open_dialog(FileDialog.FILE_MODE_SAVE_FILE)


## Asks for a .java file and puts it in the editor (take_imported).
func import_code() -> void:
	if OS.has_feature("web"):
		_pick_web_file()
		return
	_open_dialog(FileDialog.FILE_MODE_OPEN_FILE)


## Writes the editor's code to `path`; returns the error, OK when it worked.
func write_code(path: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(_editor.text)
	return OK


## Puts loaded file contents in the editor; refuses, with a message under it, what can't be code.
func take_imported(text: String) -> void:
	if text.to_utf8_buffer().size() > MAX_IMPORT_BYTES:
		_show_file_problem("That file is too big to be a Submission (over %d KB)." % (MAX_IMPORT_BYTES / 1000))
		return
	if not "class Submission" in text:
		_show_file_problem("That file has no class Submission, so it was not loaded.")
		return
	set_source(text)
	code_imported.emit(text)
	if state == State.ERROR:
		_set_state(State.IDLE)


func _open_dialog(mode: FileDialog.FileMode) -> void:
	if _file_dialog == null:
		_file_dialog = FileDialog.new()
		_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_file_dialog.use_native_dialog = true
		_file_dialog.filters = PackedStringArray(["*.java ; Java source"])
		_file_dialog.file_selected.connect(_on_file_selected)
		add_child(_file_dialog)
	_file_dialog.file_mode = mode
	_file_dialog.title = "Save your code" if mode == FileDialog.FILE_MODE_SAVE_FILE else "Open a .java file"
	_file_dialog.current_file = FILE_NAME
	_file_dialog.popup_centered_ratio(0.6)


func _on_file_selected(path: String) -> void:
	if _file_dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE:
		var err := write_code(path)
		if err != OK:
			_show_file_problem("Could not save %s: %s" % [path, error_string(err)])
		return
	if FileAccess.get_size(path) > MAX_IMPORT_BYTES:
		take_imported("x".repeat(MAX_IMPORT_BYTES + 1))  # the same message as any too-big file
		return
	take_imported(FileAccess.get_file_as_string(path))


## Web: a hidden <input type=file>; the browser hands the chosen file's text to take_imported.
func _pick_web_file() -> void:
	_web_import = JavaScriptBridge.create_callback(func(args: Array) -> void: take_imported(str(args[0])))
	JavaScriptBridge.get_interface("window").dsaImportJava = _web_import
	JavaScriptBridge.eval("""(function () {
		var input = document.createElement('input');
		input.type = 'file';
		input.accept = '.java,text/x-java,text/plain';
		input.onchange = function () {
			var file = input.files[0];
			if (file) { file.text().then(function (text) { window.dsaImportJava(text); }); }
		};
		input.click();
	})()""", true)


func _show_file_problem(message: String) -> void:
	_set_error(message)
	_set_state(State.ERROR)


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
	button.pressed.connect(func() -> void: _replace_code(_notice_starter))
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
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_console_title = Label.new()
	_console_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_console_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_console_title.modulate = Color(0.75, 0.88, 1.0)
	_console_output = Button.new()
	_console_output.text = "Output"
	_console_output.toggle_mode = true
	_console_output.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_console_output.tooltip_text = "What this decide() call printed (System.out)"
	_console_output.toggled.connect(func(on: bool) -> void: _console_scroll.visible = on)
	_console_scroll = ScrollContainer.new()
	_console_scroll.custom_minimum_size.y = 40
	_console_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_console_scroll.visible = false
	_console_text = Label.new()
	_console_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_console_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_console_scroll.add_child(_console_text)
	row.add_child(_console_title)
	row.add_child(_console_output)
	column.add_child(row)
	column.add_child(_console_scroll)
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


## Shows that the server is busy and the submission is waiting its turn.
func show_waiting(waited_ms: int) -> void:
	var seconds := floori(waited_ms / 1000.0)
	_status.text = "Server busy, waiting for a turn…" + (" (%d s)" % seconds if seconds > 0 else "")


## Shows that the server could not be reached.
func show_transport_error(reason: String) -> void:
	_set_error("Could not reach the server: %s. Is it running? Your code is kept; Submit tries again." % reason)
	_set_state(State.ERROR)


## Shows a compile or runtime error, selecting its line; every other line javac names is marked too.
func show_submission_error(message: String, line: int) -> void:
	_clear_error_line()
	for found in RegEx.create_from_string("Submission\\.java:(\\d+):").search_all(message):
		_mark_error_line(int(found.get_string(1)))
	message = RegEx.create_from_string("^Submission\\.java:\\d+: (error: )?").sub(message, "")
	message = RegEx.create_from_string("\\n\\d+ errors?\\s*$").sub(message, "").strip_edges(false, true)
	_set_error(message if line < 1 else "Line %d: %s" % [line, message])
	if line >= 1 and line <= _editor.get_line_count():
		_mark_error_line(line)
		_editor.set_caret_line(line - 1)
		_editor.set_caret_column(_editor.get_line(line - 1).length())
		_editor.center_viewport_to_caret()
	_set_state(State.ERROR)


## Colours line `line` (from 1) as an error, until the code changes.
func _mark_error_line(line: int) -> void:
	if line < 1 or line > _editor.get_line_count() or line - 1 in _error_lines:
		return
	_error_lines.append(line - 1)
	_editor.set_line_background_color(line - 1, ERROR_LINE)


## Shows why the code lost a battle (it threw, returned null or a bad command) under the editor, keeping
## the replay controls; the box under it holds that decide() call.
func show_battle_error(message: String) -> void:
	_set_error("Your code lost the battle: %s" % message)
	_error.show()


## Hides a battle error, as the replay starts over; a compile or file error stays.
func hide_battle_error() -> void:
	if state != State.ERROR:
		_error.hide()


## Shows the replay controls.
func show_battle() -> void:
	_set_state(State.REPLAYING)


## Shows the editor with nothing replaying.
func show_idle() -> void:
	_set_state(State.IDLE)


## Shows `message` under the editor; its tooltip holds all of it when the label cuts it short.
func _set_error(message: String) -> void:
	_error.text = message
	_error.tooltip_text = message


func _set_state(new_state: State) -> void:
	state = new_state
	_submit.disabled = state == State.SUBMITTING
	_spinner.visible = state == State.SUBMITTING
	_status.visible = state == State.SUBMITTING
	if state == State.SUBMITTING:
		_status.text = "Compiling…"
	_replay.visible = state == State.REPLAYING
	timeline.visible = state == State.REPLAYING
	%Keys.visible = state != State.REPLAYING and state != State.SUBMITTING
	if state != State.REPLAYING:
		set_paused(false)
	_error.visible = state == State.ERROR
	if state == State.SUBMITTING or state == State.IDLE:
		_console.hide()
	state_changed.emit(state)


## The editor's shortcuts: Ctrl+Enter submits (before CodeEdit takes it as a new line), Ctrl+/ comments, Ctrl+wheel and Ctrl+= / Ctrl+- / Ctrl+0 size the text.
func _on_editor_input(event: InputEvent) -> void:
	var wheel := event as InputEventMouseButton
	if wheel and wheel.pressed and wheel.is_command_or_control_pressed() \
			and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_editor.accept_event()
		zoom(1 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return
	var key := event as InputEventKey
	if not key or not key.pressed or not key.is_command_or_control_pressed() or key.alt_pressed:
		return
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			if not key.echo:
				submit()
		KEY_SLASH, KEY_KP_DIVIDE:
			toggle_comment()
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD:
			zoom(1)
		KEY_MINUS, KEY_KP_SUBTRACT:
			zoom(-1)
		KEY_0, KEY_KP_0:
			zoom(0)
		_:
			return
	_editor.accept_event()


func _clear_error_line() -> void:
	for at in _error_lines:
		if at < _editor.get_line_count():
			_editor.set_line_background_color(at, Color(0, 0, 0, 0))
	_error_lines.clear()
