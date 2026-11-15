extends Node
## Checks every unit and move has art, then replays fixtures into BattleDisplay and checks its UnitCards.

func _ready() -> void:
	var failed := _check_art()
	var replay: ReplaySystem = $ReplaySystem
	var display: BattleDisplay = $BattleDisplay
	display.listen_to(replay)
	display.max_turns = 50
	failed = _check_unknown_body() or failed
	for fixture in ["smoke", "camp", "burrow", "nest", "gatehouse"]:
		failed = _check_replay(replay, display, fixture) or failed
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
		if event.type == "intent":
			saw_intent = true
			failed = _fail(not display.card(event.unit).shows_move(), "%s: intent of %s not shown" % [fixture, event.unit]) or failed
		failed = _check_cards(replay, display, fixture) or failed
	failed = _fail(not saw_intent, "%s: no intent event to check" % fixture) or failed
	failed = _fail(display.stage.get_node("%Banner").text.is_empty(), "%s: no banner at the end" % fixture) or failed
	for id in replay.unit_ids():
		failed = _fail(display.card(id).shows_move(), "%s: %s still shows a move after the end" % [fixture, id]) or failed

	var ids := replay.unit_ids()
	replay.reset()
	for id in ids:
		failed = _fail(display.card(id) != null, "%s: card %s left after reset" % [fixture, id]) or failed
	replay.skip_to_end()
	failed = _check_cards(replay, display, fixture + " skipped") or failed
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
	for file in DirAccess.get_files_at("res://data/units"):
		var unit_def: UnitDef = load("res://data/units/" + file.trim_suffix(".remap"))
		failed = _expect(LookCatalog.unit(unit_def.name), 16, unit_def.name) or failed
	for file in DirAccess.get_files_at("res://data/moves"):
		var move: Move = load("res://data/moves/" + file.trim_suffix(".remap"))
		failed = _expect(LookCatalog.icon(move.id), 8, move.id) or failed
	return failed


func _expect(texture: Texture2D, side: int, key: String) -> bool:
	if texture == null or texture.get_size() != Vector2(side, side):
		printerr("art: %s needs a %dx%d sprite, got %s" % [key, side, side, texture.get_size() if texture else "none"])
		return true
	return false
