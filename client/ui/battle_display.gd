class_name BattleDisplay
extends Node
## Draws a replay on `stage` as one UnitCard per unit, playing each effect on its target
## (none while the replay skips to the end).

const LEFT_COLOR := Color(0.25, 0.45, 0.9)
const RIGHT_COLOR := Color(0.85, 0.3, 0.3)
const WON_COLOR := Color(0.5, 1.0, 0.6)
const LOST_COLOR := Color(1.0, 0.5, 0.45)

## Needs %HeroColumn, %EnemyColumn and %Banner; %TurnLabel is optional.
@export var stage: Control
## The level's turn limit, shown as "Turn 3 / 50"; 0 shows the turn alone.
var max_turns: int = 0

var _cards: Dictionary = {}  # unit id -> UnitCard
var _left_team: String = ""
var _last_actor: String = ""
var _replay: ReplaySystem


## Connects to every ReplaySystem signal.
func listen_to(replay: ReplaySystem) -> void:
	_replay = replay
	replay.battle_reset.connect(_on_reset)
	replay.spawned.connect(_on_spawned)
	replay.intent.connect(_on_intent)
	replay.action.connect(_on_action)
	replay.effect_applied.connect(_on_effect_applied)
	replay.died.connect(_on_died)
	replay.ended.connect(_on_ended)
	replay.unknown_event.connect(func(event: Dictionary) -> void: push_warning("unknown event: %s" % event))


## The card for a unit id, or null.
func card(id: String) -> UnitCard:
	return _cards.get(id)


## Puts the units of these spawn events on an empty stage, before there is a battle to replay.
func show_preview(spawns: Array) -> void:
	_on_reset()
	for event: Dictionary in spawns:
		_on_spawned(event)


# --- Events ---

func _on_reset() -> void:
	if stage:
		for column_name in ["%HeroColumn", "%EnemyColumn"]:
			_clear_column(stage.get_node(column_name))
	_cards.clear()
	_left_team = ""
	_last_actor = ""
	if stage:
		stage.get_node("%Banner").text = ""
		_show_turn(0)


## Takes every card out of a column at once (queue_free alone leaves them there until the frame ends).
func _clear_column(column: Node) -> void:
	for old in column.get_children():
		column.remove_child(old)
		old.queue_free()


func _on_spawned(event: Dictionary) -> void:
	if not stage:
		return
	if _cards.has(event.unit):  # a unit has one card, however often its spawn is replayed
		var stale: UnitCard = _cards[event.unit]
		stale.get_parent().remove_child(stale)
		stale.queue_free()
	if _left_team.is_empty():
		_left_team = event.team
	var left: bool = event.team == _left_team
	var new_card := UnitCard.create(event, left, LEFT_COLOR if left else RIGHT_COLOR)
	var column: BoxContainer = stage.get_node("%HeroColumn" if left else "%EnemyColumn")
	column.add_child(new_card)
	_cards[event.unit] = new_card
	var crowded := column.get_child_count() > UnitCard.ROOMY_COUNT
	column.add_theme_constant_override("separation", 0 if crowded else 12)
	for each in column.get_children():
		(each as UnitCard).set_compact(crowded)


func _on_intent(event: Dictionary) -> void:
	if not stage:
		return
	_show_turn(event.turn)
	if _cards.has(_last_actor):
		_cards[_last_actor].rest()
		_last_actor = ""
	_cards[event.unit].show_intent(event)


func _on_action(event: Dictionary) -> void:
	if not stage:
		return
	_show_turn(event.turn)
	if _cards.has(_last_actor):
		_cards[_last_actor].rest()
	_last_actor = event.unit
	_cards[event.unit].act(event)


func _on_effect_applied(event: Dictionary) -> void:
	if not stage:
		return
	var target: UnitCard = _cards[event.unit]
	target.apply(event, not _replay.skipping)
	if _replay.skipping:
		return
	match event.type:
		"damage":
			target.sprite.hit(event.amount, event.get("absorbed", 0), event.get("move", ""))
		"heal":
			target.sprite.heal(event.amount)
		"guard":
			target.sprite.guard(event.amount)
		"blocked":
			target.sprite.blocked()
		"answer":
			target.sprite.answered(event.question, event.right)
		"fizzle":
			target.sprite.fizzled(event.get("partial", false))


func _on_died(event: Dictionary) -> void:
	if not stage:
		return
	_cards[event.unit].die(not _replay.skipping)


func _on_ended(won: bool, reason: String) -> void:
	if not stage:
		return
	if _cards.has(_last_actor):
		_cards[_last_actor].rest()
	_last_actor = ""
	var banner: Label = stage.get_node("%Banner")
	var result: Variant = _replay.envelope.get("result")
	var error := str(result.get("error", "")) if result is Dictionary else ""
	banner.text = banner_text(won, reason, error, _replay.turn)
	banner.add_theme_color_override("font_color", WON_COLOR if won else LOST_COLOR)
	if not _replay.skipping:
		banner.pivot_offset = banner.size / 2
		banner.scale = Vector2(1.3, 1.3)
		banner.create_tween().tween_property(banner, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## The banner at the end, short enough for one line: an error is told in full under the editor (CodePanel).
func banner_text(won: bool, reason: String, error: String, turn: int) -> String:
	if won:
		return "Victory: %s in %d turn%s" % [reason, turn, "" if turn == 1 else "s"]
	if not error.is_empty():
		return "Defeat: your code hit an error (the red box under the editor says why)"
	if reason == Battle.OUT_OF_TURNS and max_turns > 0:
		return "Defeat: %s (%d turns), enemies still standing" % [reason, max_turns]
	return "Defeat: %s" % reason


func _show_turn(turn: int) -> void:
	var label := stage.get_node_or_null("%TurnLabel") as Label
	if label == null:
		return
	if turn <= 0:
		label.text = ""
	elif max_turns > 0:
		label.text = "Turn %d / %d" % [turn, max_turns]
	else:
		label.text = "Turn %d" % turn
