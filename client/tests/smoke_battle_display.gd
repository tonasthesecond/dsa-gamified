extends Node
## Checks every unit and move has art, then replays fixtures into BattleDisplay and checks its UnitCards.

func _ready() -> void:
	var failed := _check_art()
	var replay: ReplaySystem = $ReplaySystem
	var display: BattleDisplay = $BattleDisplay
	display.listen_to(replay)
	display.max_turns = 50
	failed = _check_unknown_body() or failed
	failed = _check_double_spawn(replay, display) or failed
	failed = _check_wrong_answer() or failed
	for fixture in ["smoke", "camp", "burrow", "nest", "gatehouse", "ouroboros"]:
		failed = _check_replay(replay, display, fixture) or failed
	failed = _check_banner(display) or failed
	print("DISPLAY FAIL" if failed else "DISPLAY OK")
	get_tree().quit(1 if failed else 0)


## Steps a fixture event by event, checking every card against ReplaySystem; then skips it and resets it.
func _check_replay(replay: ReplaySystem, display: BattleDisplay, fixture: String) -> bool:
	var failed := false
	replay.load_battle(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/%s.json" % fixture)))
	var saw_intent := false
	while not replay.is_finished():
		var event: Dictionary = replay._events[replay.cursor]
		replay.step()
		if event.type == "answer":
			failed = _check_answer(display.card(event.unit), event, fixture) or failed
		if event.type == "intent":
			saw_intent = true
			failed = _fail(not display.card(event.unit).shows_move(), "%s: intent of %s not shown" % [fixture, event.unit]) or failed
		failed = _check_cards(replay, display, fixture) or failed
	failed = _fail(not saw_intent, "%s: no intent event to check" % fixture) or failed
	failed = _fail(display.stage.get_node("%Banner").text.is_empty(), "%s: no banner at the end" % fixture) or failed
	for id in replay.unit_ids():
		failed = _fail(display.card(id).shows_move(), "%s: %s still shows a move after the end" % [fixture, id]) or failed

	var ids := replay.unit_ids()
	var in_columns: int = display.stage.get_node("%HeroColumn").get_child_count() + display.stage.get_node("%EnemyColumn").get_child_count()
	failed = _fail(in_columns != ids.size(), "%s: %d cards on the stage for %d units" % [fixture, in_columns, ids.size()]) or failed
	replay.reset()
	in_columns = display.stage.get_node("%HeroColumn").get_child_count() + display.stage.get_node("%EnemyColumn").get_child_count()
	failed = _fail(in_columns != 0, "%s: %d cards still on the stage right after reset" % [fixture, in_columns]) or failed
	for id in ids:
		failed = _fail(display.card(id) != null, "%s: card %s left after reset" % [fixture, id]) or failed
	replay.skip_to_end()
	failed = _check_cards(replay, display, fixture + " skipped") or failed
	in_columns = display.stage.get_node("%HeroColumn").get_child_count() + display.stage.get_node("%EnemyColumn").get_child_count()
	failed = _fail(in_columns != ids.size(), "%s: %d cards after reset and skip for %d units" % [fixture, in_columns, ids.size()]) or failed
	return failed


## The end banner says why in one short line; an error is left to the code panel.
func _check_banner(display: BattleDisplay) -> bool:
	var failed := _fail(display.banner_text(true, Battle.WON, "", 1) != "Victory: All enemies defeated in 1 turn", "banner: a win")
	failed = _fail(not "(50 turns)" in display.banner_text(false, Battle.OUT_OF_TURNS, "", 50), "banner: out of turns names the limit") or failed
	var long_error := "decide() threw java.lang.NullPointerException: a long message ".repeat(4)
	failed = _fail("NullPointer" in display.banner_text(false, long_error, long_error, 3), "banner: an error stays short") or failed
	return failed


## Every card's hp, bar and life match ReplaySystem; a dead card shows no move.
func _check_cards(replay: ReplaySystem, display: BattleDisplay, fixture: String) -> bool:
	var failed := false
	for id in replay.unit_ids():
		var state := replay.unit_state(id)
		var unit_card := display.card(id)
		if _fail(unit_card == null, "%s: no card for %s" % [fixture, id]):
			failed = true
			continue
		failed = _fail(unit_card.hp != state.hp or unit_card.bar.hp != state.hp,
			"%s: %s hp %d, bar %d, replay %d" % [fixture, id, unit_card.hp, unit_card.bar.hp, state.hp]) or failed
		failed = _fail(unit_card.alive != state.alive, "%s: %s alive %s, replay %s" % [fixture, id, unit_card.alive, state.alive]) or failed
		failed = _fail(not unit_card.alive and unit_card.shows_move(), "%s: dead %s shows a move" % [fixture, id]) or failed
		failed = _check_body(unit_card, state.body, "%s: %s" % [fixture, id]) or failed
	return failed


## A card's BodyView is the view for its body's kind and shows the body ReplaySystem has; none without one.
func _check_body(unit_card: UnitCard, body: Variant, label: String) -> bool:
	if body == null:
		return _fail(unit_card.body_view != null, "%s: a BodyView without a body" % label)
	var views := {"array": ArrayBodyView, "linked_list": LinkedListBodyView}
	var failed := _fail(unit_card.body_view == null, "%s: no BodyView for its %s" % [label, body.kind])
	if failed:
		return true
	failed = _fail(not is_instance_of(unit_card.body_view, views.get(body.kind, BodyView)),
		"%s: wrong BodyView for %s" % [label, body.kind]) or failed
	failed = _fail(unit_card.body_view.body != body, "%s: BodyView shows %s, replay has %s" % [label, unit_card.body_view.body, body]) or failed
	if unit_card.body_view is LinkedListBodyView:
		var drawn: Array = (unit_card.body_view as LinkedListBodyView).order()
		failed = _fail(drawn.size() != body.nodes.size(), "%s: drew %d of %d nodes" % [label, drawn.size(), body.nodes.size()]) or failed
	return failed


## An answer is kept on its target's card, marks its place in the body, and shows in the popup.
func _check_answer(unit_card: UnitCard, event: Dictionary, fixture: String) -> bool:
	var label := "%s: %s answer on %s" % [fixture, event.question, event.unit]
	var failed := _fail(unit_card.answers.get(event.question) != event, "%s: not kept on the card" % label)
	if event.has("at"):
		failed = _fail(unit_card.body_view == null or unit_card.body_view.marked != event.at
			or unit_card.body_view.marked_right != event.right, "%s: body not marked at %d" % [label, event.at]) or failed
	failed = _fail(not UnitPopup.answer_line(event) in UnitPopup.describe(unit_card), "%s: not in the popup" % label) or failed
	return failed


## A wrong answer marks red and the popup says what was expected; a new body clears the mark.
func _check_wrong_answer() -> bool:
	var spawn := {"unit": "e1", "name": "Worm", "team": "enemy", "hp": 30, "maxHp": 30,
		"body": {"kind": "array", "values": [5, 3, 9]}}
	var unit_card := UnitCard.create(spawn, false, Color.RED)
	unit_card.apply({"type": "answer", "unit": "e1", "question": "crit", "problem": "min_index",
		"right": false, "sent": 0, "expected": 1, "at": 1, "move": "attack"}, false)
	var failed := _fail([unit_card.body_view.marked, unit_card.body_view.marked_right] != [1, false], "a wrong answer marks its place red")
	failed = _fail(not "crit min_index: wrong, sent 0, expected 1" in UnitPopup.describe(unit_card),
		"the popup says what was sent and expected: %s" % UnitPopup.describe(unit_card)) or failed
	unit_card.apply({"type": "body", "unit": "e1", "body": {"kind": "array", "values": [1, 2]}, "move": "attack"}, false)
	failed = _fail(unit_card.body_view.marked != -1, "a new body clears the mark") or failed
	unit_card.free()
	return failed


## A body kind with no view still gets a card and a tag, never an error.
func _check_unknown_body() -> bool:
	var spawn := {"unit": "x1", "name": "Mystery", "team": "enemy", "hp": 5, "maxHp": 5, "body": {"kind": "tree"}}
	var unit_card := UnitCard.create(spawn, false, Color.RED)
	var failed := _fail(unit_card.body_view == null or unit_card.body_view.get_script() != BodyView,
		"an unknown body kind gets the plain BodyView tag")
	unit_card.free()
	return failed


func _fail(condition: bool, message: String) -> bool:
	if condition:
		printerr(message)
	return condition


## Returns true when a UnitDef lacks a 16×16 sprite or a Move lacks an 8×8 icon.
func _check_art() -> bool:
	var failed := false
	for unit_def: UnitDef in Content.units():
		failed = _expect(LookCatalog.unit(unit_def.name), 16, unit_def.name) or failed
	for move: Move in Content.moves():
		failed = _expect(LookCatalog.icon(move.id), 8, move.id) or failed
	return failed


func _expect(texture: Texture2D, side: int, key: String) -> bool:
	if texture == null or texture.get_size() != Vector2(side, side):
		printerr("art: %s needs a %dx%d sprite, got %s" % [key, side, side, texture.get_size() if texture else "none"])
		return true
	return false


## A spawn seen twice without a reset (a stale or repeated replay) leaves one card per unit, not two.
func _check_double_spawn(replay: ReplaySystem, display: BattleDisplay) -> bool:
	replay.load_battle(JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/yard.json")))
	replay.step()
	replay.step()
	var event: Dictionary = replay._events[0]
	replay.spawned.emit(event)
	var count: int = display.stage.get_node("%HeroColumn").get_child_count()
	var failed := _fail(count != 1, "double spawn left %d hero cards" % count)
	replay.reset()
	return failed
