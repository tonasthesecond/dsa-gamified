class_name UnitPopup
extends PanelContainer
## The hover popup on a UnitCard: the unit's hp, how each answer about it was last judged, and its moves.


const BACKGROUND := Color(0.06, 0.06, 0.08, 0.95)
const BORDER := Color(0.6, 0.6, 0.66)
const PADDING := 8
## The last line, when a click on the card opens a Codex page (UnitCard.codex_page).
const CODEX_HINT := "Click: its Codex page"


func _ready() -> void:
	var panel := StyleBoxFlat.new()
	panel.bg_color = BACKGROUND
	panel.border_color = BORDER
	panel.set_border_width_all(1)
	panel.set_content_margin_all(PADDING)
	add_theme_stylebox_override("panel", panel)


## Fills the popup from a card.
func setup(card: UnitCard) -> void:
	%Text.text = describe(card)


## Returns the popup's text for a card.
static func describe(card: UnitCard) -> String:
	var lines: Array[String] = ["%s  %s" % [card.unit_name, card.unit_id]]
	lines.append("KO" if not card.alive else "hp %d/%d%s" % [card.hp, card.max_hp, "  guard %d" % card.guard if card.guard > 0 else ""])
	if not card.kit.is_empty():
		lines.append("kit: " + JSON.stringify(card.kit))
	for status: String in card.statuses:
		lines.append("%s: %d turn%s left" % [status, card.statuses[status], "" if card.statuses[status] == 1 else "s"])
	if not card.last_fizzle.is_empty():
		lines.append("skill: " + card.last_fizzle)
	for question: String in card.answers:
		lines.append(answer_line(card.answers[question]))
	if card.answers.is_empty() and card.body_view:
		lines.append("No answers about it yet.")
	var def := card.unit_def()
	if def != null and not def.moves.is_empty():
		lines.append("moves: " + ", ".join(def.moves.map(func(m: Move) -> String: return m.id)))
	if not card.codex_page().is_empty():
		lines.append(CODEX_HINT)
	return "\n".join(lines)


## Returns one answer event as a line, such as "crit middle: wrong, sent 12, expected 7".
static func answer_line(event: Dictionary) -> String:
	var question: String = event.question
	if question == "crit":
		question = "crit %s" % event.problem
	var line := "%s: %s" % [question, "right" if event.right else "wrong"]
	if event.sent != null:
		line += ", sent %s" % JSON.stringify(event.sent)
	if not event.right and event.expected != null:
		line += ", expected %s" % JSON.stringify(event.expected)
	return line
