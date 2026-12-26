class_name BattleScreen
extends Control
## Wires BattleRunner, ReplaySystem, BattleDisplay and CodePanel together, and autoplays the replay.
## Story scenes play over it on "@ open <level>", "@ replay <event type>" (pausing the replay) and
## "@ won/lost <level>", with a Spotlight on whatever a line points at (see FOCUS).

signal closed
## The replay of a won battle reached its end.
signal cleared(level_id: String)
## The player pressed Next: on to `level_id` (code saved).
signal next_requested(level_id: String)

const ACCENT := Color(1.0, 0.85, 0.3)
const MUTED := Color(0.6, 0.6, 0.66)
const CODE_COLOR := Color(0.75, 0.88, 1.0)
## The three kinds of question, by owner, tagged the same colour everywhere: a monster's crit, a level's
## rule, a recruit's skill.
const CRIT_TAG := Color(1.0, 0.5, 0.45)
const RULE_TAG := ACCENT
const SKILL_TAG := UnitSprite.FIZZLE_COLOR

## What a story line can point at with "-> <name>"; a unit id points at its card, "body:<id>" at its body,
## and "target" / "body:target" at the unit of the replay event that started the scene.
const SOLUTION_KEY := KEY_F10
const FULL_EDITOR_KEY := KEY_F2
const FOCUS := ["editor", "briefing", "submit", "replay", "stage", "heroes", "enemies", "turn", "map", "banner", "error"]

## The code is saved this long after the player stops typing.
const DRAFT_SAVE_SECONDS := 2.0

@export var step_seconds: float = 0.5

## A file name in data/levels/.
var level: String = Config.settings.default_level

var _autoplay := Timer.new()
var _result_recorded := false  # the loaded battle's win or loss is counted once, however often it replays
var _context: Dictionary = {}  # what the scene playing was picked with; its event's unit is "target"
var _replay_once_played := false  # one once-only replay scene per loaded battle, so a first replay flows
var _draft_timer := Timer.new()
var _full_button := Button.new()

@onready var replay: ReplaySystem = $ReplaySystem
@onready var battle_display: BattleDisplay = $BattleDisplay
@onready var code_panel: CodePanel = $Layout/Bottom/CodePanel
@onready var dialogue: DialogueBox = $DialogueBox
@onready var spotlight: Spotlight = $Spotlight
## The stage's chapter look, behind the units.
@onready var backdrop := ChapterBackdrop.new()


func _ready() -> void:
	$Layout/Stage.add_child(backdrop)
	$Layout/Stage.move_child(backdrop, 0)
	battle_display.listen_to(replay)

	_full_button.toggle_mode = true
	_full_button.text = "⛶ Full editor"
	_full_button.tooltip_text = "Make the code editor fill the screen (F2)"
	_full_button.focus_mode = Control.FOCUS_NONE
	_full_button.toggled.connect(set_full_editor)
	$Layout/Header/Row/CodexButton.add_sibling(_full_button)
	replay.battle_loaded.connect(set_full_editor.bind(false))

	code_panel.submit_pressed.connect(func(source: String) -> void:
		Progress.save_draft(level, source)
		Progress.save_view(level, code_panel.view())
		BattleRunner.submit(source, level))
	BattleRunner.result_ready.connect(replay.load_battle)

	code_panel.code_imported.connect(func(source: String) -> void: Progress.save_draft(level, source))
	_draft_timer.one_shot = true
	_draft_timer.wait_time = DRAFT_SAVE_SECONDS
	_draft_timer.timeout.connect(save_code)
	add_child(_draft_timer)
	code_panel.edited.connect(_draft_timer.start)
	visibility_changed.connect(func() -> void: Codex.editor_open = is_visible_in_tree())
	Codex.code_chosen.connect(func(code: String) -> void:
		if is_visible_in_tree():
			code_panel.use_example(code))
	%Briefing.meta_clicked.connect(func(meta: Variant) -> void: Codex.open(str(meta)))
	BattleRunner.progress.connect(code_panel.show_progress)
	BattleRunner.waiting.connect(code_panel.show_waiting)
	BattleRunner.submit_failed.connect(code_panel.show_transport_error)
	replay.submission_failed.connect(code_panel.show_submission_error)
	replay.submission_failed.connect(func(_message: String, _line: int) -> void:
		_pick("lost", {"level": level, "outcome": "compile_error"}))

	replay.submission_failed.connect(func(_message: String, _line: int) -> void:
		_show_decision(replay.last_decision()))
	replay.action.connect(func(event: Dictionary) -> void:
		var entry := replay.decision(int(event.turn), str(event.unit))
		if not entry.is_empty():
			_show_decision(entry))
	replay.battle_reset.connect(func() -> void:
		code_panel.show_decision({}, "")
		code_panel.hide_battle_error())
	replay.ended.connect(func(_won: bool, _reason: String) -> void:
		var result: Variant = replay.envelope.get("result")
		if result is Dictionary and not str(result.get("error", "")).is_empty():
			code_panel.show_battle_error(str(result.error))
			_show_decision(replay.last_decision()))

	replay.battle_loaded.connect(code_panel.show_battle)
	code_panel.step_pressed.connect(func() -> void:
		_pause(true)
		replay.step())
	code_panel.skip_pressed.connect(func() -> void:
		_pause(true)
		replay.skip_to_end()
		code_panel.timeline.set_cursor(replay.cursor, true))
	code_panel.reset_pressed.connect(func() -> void:
		replay.reset()
		_pause(false))
	code_panel.pause_toggled.connect(_pause)
	code_panel.speed_changed.connect(func(multiplier: float) -> void:
		_autoplay.wait_time = step_seconds / multiplier)
	code_panel.scrubbed.connect(scrub_to)
	replay.battle_loaded.connect(func() -> void:
		var result: Dictionary = replay.envelope.get("result", {})
		code_panel.timeline.load_events(result.get("events", []), replay.envelope.get("decisions", []))
		code_panel.set_paused(false))
	replay.battle_reset.connect(func() -> void: code_panel.timeline.set_cursor(0))
	replay.stepped.connect(func(_event: Dictionary) -> void:
		if not replay.skipping:
			code_panel.timeline.set_cursor(replay.cursor))
	replay.ended.connect(func(won: bool, reason: String) -> void:
		code_panel.set_paused(true)
		code_panel.timeline.set_cursor(replay.cursor)
		code_panel.timeline.show_summary(won, reason))
	%Leave.pressed.connect(leave)
	%Next.pressed.connect(go_next)
	code_panel.state_changed.connect(func(state: CodePanel.State) -> void:
		%Leave.disabled = state == CodePanel.State.SUBMITTING)

	_autoplay.wait_time = step_seconds / code_panel.speed()
	_autoplay.timeout.connect(func() -> void:
		if not play_beat():
			_autoplay.stop())
	add_child(_autoplay)
	replay.battle_loaded.connect(_autoplay.start)
	replay.battle_loaded.connect(%Hint.hide)
	replay.battle_loaded.connect(func() -> void:
		_result_recorded = false
		_replay_once_played = false)
	replay.stepped.connect(_on_stepped)
	replay.ended.connect(_on_ended)

	dialogue.line_shown.connect(_point_at)
	dialogue.finished.connect(func() -> void:
		spotlight.hide()
		_autoplay.paused = false
		code_panel.focus_editor())
	spotlight.clicked.connect(dialogue.advance)


## Hides the stage and the briefing so the editor fills the screen (true), or brings them back.
func set_full_editor(on: bool) -> void:
	$Layout/Stage.visible = not on
	$Layout/Bottom/Side.visible = not on
	_full_button.set_pressed_no_signal(on)


## Shows an empty battle screen for a level, with its briefing and the player's last code for it.
func open(level_id: String) -> void:
	level = level_id
	set_full_editor(false)
	_autoplay.stop()
	replay.reset()
	var spec: Level = Content.level(level_id)
	battle_display.max_turns = spec.max_turns
	code_panel.show_speed(Progress.replay_speed())
	_autoplay.wait_time = step_seconds / code_panel.speed()
	code_panel.load_level(Progress.draft(level_id, starter_for(spec)), starter_for(spec), Progress.view(level_id))
	code_panel.show_idle()
	%LevelTitle.text = spec.title
	show_next("")
	backdrop.chapter = Content.campaign.chapter_of(level_id)
	Progress.mark_opened(level_id)
	%Briefing.text = briefing(spec, meet_enemies(spec))
	Codex.refresh()
	battle_display.show_preview(spec.create_battle().preview())
	%Briefing.scroll_to_line(0)
	%Hint.show()
	_start.call_deferred()


## The level's opening scene, if one plays; else the keyboard goes straight to the editor.
func _start() -> void:
	_pick("open", {"level": level})
	if not dialogue.active:
		code_panel.focus_editor()


## Pauses the replay's autoplay (true) or resumes it (false); resuming a finished replay plays it again.
func _pause(paused: bool) -> void:
	if not paused and replay.is_finished() and replay.cursor > 0:
		replay.reset()
	code_panel.set_paused(paused)
	if paused or replay.is_finished():
		_autoplay.stop()
	else:
		_autoplay.start()


## Applies the next event and the ones that ride along with it, up to the next beat (ReplaySystem.BEATS)
## or a story scene; one autoplay tick. Returns false once the replay is over.
func play_beat() -> bool:
	if not replay.step():
		return false
	while not dialogue.active and not replay.next_is_beat():
		replay.step()
	return true


## Pauses and replays the battle up to just after event `count`, without effects; the timeline's scrub.
func scrub_to(count: int) -> void:
	if dialogue.active:
		code_panel.timeline.set_cursor(replay.cursor)
		return
	_pause(true)
	if count < replay.cursor:
		replay.reset()
	replay.skipping = true
	while replay.cursor < count and replay.step():
		pass
	replay.skipping = false
	code_panel.timeline.set_cursor(replay.cursor, true)


## Marks every enemy kind in `spec` as met, and returns those its campaign stage introduces that were new.
func meet_enemies(spec: Level) -> Array[String]:
	var stage := Content.campaign.stage(spec.id)
	var introduced: Array[String] = []
	for def in CodexPages.enemies_in(spec):
		if stage != null and def.id in stage.introduces and not Progress.has_met(def.id):
			introduced.append(def.id)
		Progress.meet(def.id)
	return introduced


## Saves the code and goes back to the map; not while the code is being sent.
func leave() -> void:
	if %Leave.disabled or dialogue.active:
		return
	_autoplay.stop()
	save_code()
	closed.emit()


## Offers Next for `next_level` after a win; "" hides it (no next level).
func show_next(next_level: String) -> void:
	var spec: Level = Content.level(next_level) if not next_level.is_empty() else null
	%Next.visible = spec != null and next_level != level
	%Next.set_meta("level", next_level)
	if spec:
		%Next.text = "Next: %s ▸" % spec.title


## Saves the code and goes on to the level Next offers; not while the code is being sent.
func go_next() -> void:
	if not %Next.visible or %Leave.disabled or dialogue.active:
		return
	_autoplay.stop()
	save_code()
	next_requested.emit(str(%Next.get_meta("level", "")))


## Keeps the editor's code and where the caret is as the level's draft.
func save_code() -> void:
	_draft_timer.stop()
	Progress.save_draft(level, code_panel.source())
	Progress.save_view(level, code_panel.view())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_visible_in_tree():
		save_code()


## F2 toggles the full-screen editor. Debug builds: F10 puts this level's winning code (demo/<level>.java) in the editor; Ctrl+Z undoes it.
func _shortcut_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not is_visible_in_tree() or key == null or not key.pressed or key.echo:
		return
	if key.keycode == FULL_EDITOR_KEY and not dialogue.active:
		get_viewport().set_input_as_handled()
		set_full_editor($Layout/Stage.visible)
		code_panel.focus_editor()
	if not OS.is_debug_build() or key.keycode != SOLUTION_KEY:
		return
	var file := ProjectSettings.globalize_path("res://").path_join("../demo/%s.java" % level).simplify_path()
	if FileAccess.file_exists(file):
		get_viewport().set_input_as_handled()
		code_panel.use_example(FileAccess.get_file_as_string(file))


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event.is_action_pressed("menu"):
		get_viewport().set_input_as_handled()
		leave()


# --- Story ---

## Plays `scene` (if any, and nothing else is playing) over the screen, pausing the replay until it ends;
## Progress remembers it once its last line is dismissed.
func _say(scene: StoryScene) -> void:
	if scene == null or dialogue.active or not is_visible_in_tree():
		return
	set_full_editor(false)
	_autoplay.paused = true
	get_viewport().gui_release_focus()
	var context := _context
	dialogue.finished.connect(func() -> void:
		Progress.mark_seen(Story.flag(scene))
		_context = context
		_say(Story.follow(scene, context)), CONNECT_ONE_SHOT)
	dialogue.play(Story.fill(scene, context))


## Plays the scene for trigger `kind` (its arg is `arg`, else the level) in `context`, if one holds.
func _pick(kind: String, context: Dictionary, arg: String = "") -> void:
	if dialogue.active:
		return
	var scene := Story.pick(kind, arg if not arg.is_empty() else level, context)
	if scene:
		_context = context
		_say(scene)


## Shows a decide() call in the code panel, naming its unit as the replay knows it.
func _show_decision(entry: Dictionary) -> void:
	var unit := str(entry.get("unit", ""))
	var unit_name := str(replay.unit_state(unit).get("name", ""))
	code_panel.show_decision(entry, unit if unit_name.is_empty() else "%s (%s)" % [unit_name, unit])


## Plays a replay scene for this event; after one once-only scene, the rest wait for a later battle.
func _on_stepped(event: Dictionary) -> void:
	if replay.skipping or event.type == "end" or dialogue.active:
		return
	var context := {"level": level, "event": event, "turns": replay.turn}
	var scene := Story.pick("replay", event.type, context)
	if scene == null or (scene.is_once() and _replay_once_played):
		return
	_context = context
	_say(scene)
	_replay_once_played = _replay_once_played or (scene.is_once() and dialogue.active)


func _on_ended(won: bool, reason: String) -> void:
	if won:
		Progress.mark_cleared(level, replay.turn)
		var spec: Level = Content.level(level)
		if spec != null and not spec.recruits.is_empty():
			Progress.recruit(spec.recruits)
		cleared.emit(level)
	if _result_recorded:
		return
	_result_recorded = true
	Progress.record_result(level, won)
	var outcome := "won"
	if not won:
		var result: Variant = replay.envelope.get("result")
		var error: String = str(result.get("error", "")) if result is Dictionary else ""
		outcome = "error" if not error.is_empty() else ("out_of_turns" if reason == Battle.OUT_OF_TURNS else "lost")
	_pick("won" if won else "lost", {"level": level, "turns": replay.turn, "outcome": outcome})


## Lights what a line points at, and (once the screen is laid out) moves the box out of its way.
func _point_at(line: Dictionary) -> void:
	var target := focus_control(line.focus)
	spotlight.point_at(target)
	_dock_away_from.call_deferred(target)


func _dock_away_from(target: Control) -> void:
	var rect := target.get_global_rect() if target and is_instance_valid(target) else Rect2()
	dialogue.dock(rect.has_area() and rect.get_center().y > get_global_rect().get_center().y)


## The control a FOCUS name, a unit's card or "body:<id>" names; null when there is no such thing.
func focus_control(focus: String) -> Control:
	var target: Control = null
	match focus:
		"": return null
		"editor": target = code_panel.get_node("%Editor")
		"briefing": target = $Layout/Bottom/Side
		"submit": target = code_panel.get_node("%Submit")
		"replay": target = code_panel.get_node("%Replay")
		"error": target = code_panel.get_node("%Error")
		"stage": target = $Layout/Stage
		"heroes": target = %HeroColumn
		"enemies": target = %EnemyColumn
		"turn": target = %TurnLabel
		"map": target = %Leave
		"banner": target = %Banner
		_:
			var id := focus.trim_prefix("body:")
			if id == "target":
				id = str(_context.get("event", {}).get("unit", ""))
			var card := battle_display.card(id)
			target = (card.body_view if focus.begins_with("body:") else card) if card else null
	return target if target and target.is_visible_in_tree() else null


## The level's starter code, or CodePanel's when it has none.
func starter_for(spec: Level) -> String:
	if spec.starter_code.is_empty():
		return code_panel.starter
	return FileAccess.get_file_as_string(spec.starter_code)


## Returns what the player needs before writing code, as BBCode: the goal, each kind of enemy (its name a
## link to its Codex page, `introduced` ones marked new) and its crit, and the rules; anything in double
## quotes shows as code.
static func briefing(spec: Level, introduced: Array[String] = []) -> String:
	var seen: Dictionary = {}
	for side_index in spec.sides.size():
		if side_index == spec.player_side:
			continue
		for slot in spec.sides[side_index].units:
			if not seen.has(slot.unit):
				seen[slot.unit] = []
			seen[slot.unit].append(slot.id)
	var parts: Array[String] = [_rich(spec.briefing)]
	parts.append_array(_codex_lines(spec))
	parts.append_array(_party_lines(spec))
	if not seen.is_empty():
		parts.append(_heading("Enemies"))
	for kind: UnitDef in seen:
		var line := "[url=%s][b]%s[/b][/url] [color=#%s](%s)[/color]" % [CodexPages.unit_page_id(kind.id), kind.name,
			MUTED.to_html(false), ", ".join(seen[kind])]
		if kind.id in introduced:
			line += " %s [url=%s]Codex page[/url]" % [_tag("NEW", ACCENT), CodexPages.unit_page_id(kind.id)]
		if kind.crit != null:
			line += "\n%s [code]%s[/code]: %s" % [_tag("CRIT", CRIT_TAG), kind.crit.id, _rich(kind.crit.description)]
		parts.append(line)
	if not spec.rules.is_empty():
		parts.append(_heading("Rules"))
	for rule in spec.rules:
		parts.append("%s [code]%s[/code]: %s" % [_tag("RULE", RULE_TAG), rule.id, _rich(rule.description)])
	return "\n".join(parts).strip_edges()


## HELP FOR THIS LEVEL: links to the Codex pages this level unlocks.
static func _codex_lines(spec: Level) -> Array[String]:
	var lines: Array[String] = []
	for entry in CodexPages.unlocked_by(spec.id):
		lines.append("▸ [url=%s]%s[/url]" % [entry.id, entry.title])
	if not lines.is_empty():
		lines.push_front(_heading("Help for this level"))
	return lines


## YOUR PARTY: who may fight (the roster, when party() is asked) with each one's skill, wage and the budget.
static func _party_lines(spec: Level) -> Array[String]:
	var members: Array[Recruit] = []
	var asks_party := spec.pick_party and "party(" in FileAccess.get_file_as_string(spec.starter_code)
	if spec.pick_party and not asks_party:
		return []  # the first levels leave party() out, so the briefing does too
	if spec.pick_party:
		members = Progress.roster()
	else:
		for slot in spec.sides[spec.player_side].units:
			var found := Content.recruit(slot.id)
			if found != null and not found.skill.is_empty():
				members.append(found)
	var lines: Array[String] = []
	if members.is_empty():
		return lines
	lines.append(_heading("Your party"))
	if spec.pick_party:
		var own: Array = spec.sides[spec.player_side].units.map(func(u: LevelUnit) -> String: return u.id)
		var rule := "Choose up to %d fighters in party(). Return null for %s." % [Battle.PARTY_SLOTS, " and ".join(own.map(func(id: String) -> String: return id.capitalize()))]
		if spec.budget >= 0:
			rule += " Their wages can total [b]%d[/b] at most." % spec.budget
		lines.append("[color=#%s]%s[/color]" % [MUTED.to_html(false), rule])
	for member in members:
		var line := "[b]%s[/b] [color=#%s](%s%s)[/color]" % [member.unit.name, MUTED.to_html(false), member.id,
			", wage %d" % member.wage if spec.budget >= 0 else ""]
		if not member.skill.is_empty():
			line += "\n%s %s" % [_tag("SKILL", SKILL_TAG), _rich(member.skill)]
		lines.append(line)
	return lines


static func _tag(text: String, color: Color) -> String:
	return "[color=#%s][b]%s[/b][/color]" % [color.to_html(false), text]


static func _heading(text: String) -> String:
	return "\n[color=#%s][b]%s[/b][/color]" % [ACCENT.to_html(false), text.to_upper()]


## Plain text as BBCode: `backticked` code as it is, quotes and all, and "quoted" words as code.
static func _rich(text: String) -> String:
	var code := "[color=#%s][code]%s[/code][/color]"
	var quoted := RegEx.create_from_string("\"([^\"\\n]+)\"")
	var out := ""
	var pieces := text.split("`")
	for i in pieces.size():
		var piece := pieces[i].replace("[", "[lb]")
		if i % 2 == 1:
			out += code % [CODE_COLOR.to_html(false), piece]
		else:
			out += quoted.sub(piece, code % [CODE_COLOR.to_html(false), "$1"], true)
	return out
