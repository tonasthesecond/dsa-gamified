class_name ReplayTimeline
extends PanelContainer
## Under the editor while a battle replays: a slider over the events to scrub through the fight (the
## result beside it once the replay ends), and a log of every move, one line each, to jump to; emits
## what the player picked and nothing else. The log follows the replay while its current line is in
## view; scrolled away, it stays put until the player scrolls back or jumps.

## The player moved to just after event `count` (0 = before the first); the owner replays up to it.
signal scrubbed(count: int)

var _events: Array = []
var _decisions := 0
var _turns := 0
var _names: Dictionary = {}  # unit id -> name, from the spawn events
var _log_rows: Array[int] = []  # log row -> events applied once that row is reached
var _slider := HSlider.new()
var _count_label := Label.new()
var _summary := Label.new()
var _log_button := Button.new()
var _log := ItemList.new()


func _ready() -> void:
	theme_type_variation = &"BarPanel"
	var column := VBoxContainer.new()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.step = 1
	_slider.tooltip_text = "Drag to scrub through the fight (Left/Right when focused)"
	_slider.value_changed.connect(func(value: float) -> void: scrubbed.emit(int(value)))
	_count_label.theme_type_variation = &"MutedLabel"
	_count_label.custom_minimum_size.x = 84
	_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_log_button.text = "Log"
	_log_button.toggle_mode = true
	_log_button.tooltip_text = "List every move of the fight; click one to jump there"
	_log_button.toggled.connect(func(on: bool) -> void: _log.visible = on)
	_log.visible = false
	_log.custom_minimum_size.y = 120
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.item_selected.connect(_on_log_selected)
	_summary.theme_type_variation = &"MutedLabel"
	_summary.hide()
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.size_flags_stretch_ratio = 0.8
	_summary.clip_text = true
	_summary.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_summary.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(_summary)
	row.add_child(_slider)
	row.add_child(_count_label)
	row.add_child(_log_button)
	column.add_child(row)
	column.add_child(_log)
	add_child(column)
	hide()


## Loads the events of a battle and its envelope's decisions; the slider starts at 0.
func load_events(events: Array, decisions: Array) -> void:
	_events = events
	_decisions = decisions.size()
	_summary.hide()
	_names.clear()
	_log.clear()
	_log_rows.clear()
	_turns = 0
	for index in events.size():
		var event: Dictionary = events[index]
		_turns = maxi(_turns, int(event.get("turn", 0)))
		if event.type == "spawn":
			_names[event.unit] = str(event.name)
	for index in events.size():
		var text := describe(events[index], _names)
		if not text.is_empty():
			_log.add_item(text)
			_log_rows.append(index + 1)
	_slider.max_value = events.size()
	set_cursor(0)


## Says how the submission went, once the replay reaches the end (not before: it would spoil the fight).
func show_summary(won: bool, reason: String) -> void:
	_summary.text = "%s in %d turn%s, %d decide() call%s. %s" % [
		"Won" if won else "Lost", _turns, "" if _turns == 1 else "s", _decisions,
		"" if _decisions == 1 else "s", reason]
	_summary.tooltip_text = _summary.text
	_summary.show()


## Moves the slider to `count` events applied, without emitting scrubbed; the log follows unless the
## player scrolled its current line out of view (`jump` follows anyway).
func set_cursor(count: int, jump: bool = false) -> void:
	_slider.set_value_no_signal(count)
	_count_label.text = "%d / %d" % [count, _events.size()]
	var row := _row_for(count)
	if row < 0:
		_log.deselect_all()
		return
	var follow := jump or is_following()
	if not _log.is_selected(row):
		_log.deselect_all()
		_log.select(row)
	if follow:
		_log.ensure_current_is_visible()


## True when the log's current line is in view (or there is none), so the log keeps up with the replay.
func is_following() -> bool:
	var selected := _log.get_selected_items()
	if selected.is_empty() or not _log.is_visible_in_tree():
		return true
	var bar := _log.get_v_scroll_bar()
	var rect := _log.get_item_rect(selected[0])
	var top := rect.position.y - _log.get_theme_stylebox("panel").get_offset().y
	return top >= bar.value - 1.0 and top + rect.size.y <= bar.value + bar.page + 1.0


## The log row whose event is the latest one applied by `count` events, or -1.
func _row_for(count: int) -> int:
	var found := -1
	for row in _log_rows.size():
		if _log_rows[row] <= count:
			found = row
	return found


func _on_log_selected(row: int) -> void:
	if row >= 0 and row < _log_rows.size() and _log_rows[row] != int(_slider.value):
		scrubbed.emit(_log_rows[row])


## The log line for an event ("T3 Knight uses attack on e1"), or "" for events that are not worth a line.
static func describe(event: Dictionary, names: Dictionary) -> String:
	var who := str(names.get(event.get("unit", ""), event.get("unit", "")))
	var turn := int(event.get("turn", 0))
	match str(event.type):
		"action":
			var targets: Array = event.get("targets", [event.get("target")] if event.get("target") != null else [])
			var text := "T%d  %s: %s" % [turn, who, event.get("move", "?")]
			if not targets.is_empty():
				text += " > " + ", ".join(targets.map(func(t: Variant) -> String: return str(t)))
			return text
		"death":
			return "T%d  %s falls" % [turn, who]
		"fizzle":
			return "T%d  %s: %s fizzles (%s)" % [turn, who, event.get("move", "?"), event.get("why", "")]
		"end":
			return "%s: %s" % ["Victory" if event.won else "Defeat", event.reason]
	return ""
