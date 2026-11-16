class_name BattleScreen
extends Control
## Wires BattleRunner, ReplaySystem, BattleDisplay and CodePanel together, and autoplays the replay.

signal closed
## The replay of a won battle reached its end.
signal cleared(level_id: String)

const ACCENT := Color(1.0, 0.85, 0.3)
const MUTED := Color(0.6, 0.6, 0.66)
const CODE_COLOR := Color(0.75, 0.88, 1.0)

@export var step_seconds: float = 0.5

## A file name in data/levels/.
var level: String = Config.settings.default_level

var _autoplay := Timer.new()

@onready var replay: ReplaySystem = $ReplaySystem
@onready var battle_display: BattleDisplay = $BattleDisplay
@onready var code_panel: CodePanel = $Layout/Bottom/CodePanel


func _ready() -> void:
	battle_display.listen_to(replay)

	code_panel.submit_pressed.connect(func(source: String) -> void:
		Progress.save_draft(level, source)
		BattleRunner.submit(source, level))
	BattleRunner.result_ready.connect(replay.load_battle)

	BattleRunner.progress.connect(code_panel.show_progress)
	BattleRunner.submit_failed.connect(code_panel.show_transport_error)
	replay.submission_failed.connect(code_panel.show_submission_error)

	replay.battle_loaded.connect(code_panel.show_battle)
	code_panel.step_pressed.connect(replay.step)
	code_panel.skip_pressed.connect(func() -> void:
		_autoplay.stop()
		replay.skip_to_end())
	code_panel.reset_pressed.connect(func() -> void:
		replay.reset()
		_autoplay.start())
	%Leave.pressed.connect(leave)
	code_panel.state_changed.connect(func(state: CodePanel.State) -> void:
		%Leave.disabled = state == CodePanel.State.SUBMITTING)

	_autoplay.wait_time = step_seconds
	_autoplay.timeout.connect(func() -> void:
		if not replay.step():
			_autoplay.stop())
	add_child(_autoplay)
	replay.battle_loaded.connect(_autoplay.start)
	replay.battle_loaded.connect(%Hint.hide)
	replay.ended.connect(func(won: bool, _reason: String) -> void:
		if won:
			Progress.mark_cleared(level, replay.turn)
			cleared.emit(level))


## Shows an empty battle screen for a level, with its briefing and the player's last code for it.
func open(level_id: String) -> void:
	level = level_id
	_autoplay.stop()
	replay.reset()
	var spec: Level = load("res://data/levels/%s.tres" % level_id)
	battle_display.max_turns = spec.max_turns
	code_panel.set_source(Progress.draft(level_id, starter_for(spec)))
	code_panel.show_idle()
	%LevelTitle.text = spec.title
	%Briefing.text = briefing(spec)
	%Briefing.scroll_to_line(0)
	%Hint.show()


## Saves the code and goes back to the map; not while the code is being sent.
func leave() -> void:
	if %Leave.disabled:
		return
	_autoplay.stop()
	Progress.save_draft(level, code_panel.source())
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		leave()


## The level's starter code, or CodePanel's when it has none.
func starter_for(spec: Level) -> String:
	if spec.starter_code.is_empty():
		return code_panel.starter
	return FileAccess.get_file_as_string(spec.starter_code)


## Returns what the player needs before writing code, as BBCode: the goal, each kind of enemy
## and its crit, and the rules; anything in double quotes shows as code.
static func briefing(spec: Level) -> String:
	var seen: Dictionary = {}
	for side_index in spec.sides.size():
		if side_index == spec.player_side:
			continue
		for slot in spec.sides[side_index].units:
			if not seen.has(slot.unit):
				seen[slot.unit] = []
			seen[slot.unit].append(slot.id)
	var parts: Array[String] = [_rich(spec.briefing)]
	if not seen.is_empty():
		parts.append(_heading("Enemies"))
	for kind: UnitDef in seen:
		var line := "[b]%s[/b] [color=#%s](%s)[/color]" % [kind.name, MUTED.to_html(false), ", ".join(seen[kind])]
		if kind.crit != null:
			line += "\nCrit [code]%s[/code]: %s" % [kind.crit.id, _rich(kind.crit.description)]
		parts.append(line)
	if not spec.rules.is_empty():
		parts.append(_heading("Rules"))
	for rule in spec.rules:
		parts.append("[code]%s[/code]: %s" % [rule.id, _rich(rule.description)])
	return "\n".join(parts).strip_edges()


static func _heading(text: String) -> String:
	return "\n[color=#%s][b]%s[/b][/color]" % [ACCENT.to_html(false), text.to_upper()]


## Plain text as BBCode, with "quoted" words as code.
static func _rich(text: String) -> String:
	var quoted := RegEx.create_from_string("\"([^\"\\n]+)\"")
	return quoted.sub(text.replace("[", "[lb]"), "[color=#%s][code]$1[/code][/color]" % CODE_COLOR.to_html(false), true)
