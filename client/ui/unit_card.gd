class_name UnitCard
extends HBoxContainer
## One unit on the stage: its UnitSprite, name, HealthBar, the move it is about to use or is using,
## and its BodyView when it has a body; hovering it shows a UnitPopup.

const ICON_SIZE := Vector2(24, 24)  # an 8×8 move icon at 3×
const COMPACT_SPRITE := Vector2(44, 44)
## More units than this on one side and its cards go compact.
const ROOMY_COUNT := 3
const ACTING_COLOR := Color(1.0, 0.85, 0.2)
const DEAD_COLOR := Color(0.35, 0.35, 0.35)
const INTENT_ALPHA := 0.55  # a telegraphed move is drawn fainter than one in use
const MUTED_TEXT := Color(0.6, 0.6, 0.65)
const POPUP := preload("res://ui/unit_popup.tscn")

var unit_id: String
var unit_name: String
var hp: int
var max_hp: int
var guard: int = 0
var alive: bool = true
var sprite: UnitSprite
var bar: HealthBar
## Null for a unit without a body.
var body_view: BodyView
## The last `answer` event about a move on this unit, per question ("crit", "median").
var answers: Dictionary = {}
## The unit's kit as the replay stands, such as {"mana": 2, "maxMana": 6}; empty without one.
var kit: Dictionary = {}
## Why this unit's last move fizzled or stopped short, until its next one.
var last_fizzle: String = ""

var _base_color: Color
var _hp_label: Label
var _name_label: Label
var _move_icon: TextureRect
var _move_label: Label
var _kit_label: Label


## A card for a `spawn` event; a left-side card puts its sprite on the left, a right-side one on the right.
static func create(spawn: Dictionary, left: bool, color: Color) -> UnitCard:
	var card := UnitCard.new()
	card.unit_id = spawn.unit
	card.unit_name = spawn.name
	card.hp = spawn.hp
	card.max_hp = spawn.maxHp
	card._base_color = color
	if spawn.get("kit") is Dictionary:
		card.kit = spawn.kit
	card.add_theme_constant_override("separation", 8)
	card.alignment = BoxContainer.ALIGNMENT_BEGIN if left else BoxContainer.ALIGNMENT_END  # sprites line up on the outer edge
	card.sprite = UnitSprite.create(spawn.name, not left, color)
	card.sprite.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var info := card._build_info(left)
	if spawn.get("body") is Dictionary:
		card.body_view = BodyView.create(spawn.body)
	# Outside in: sprite, info, body; mirrored on the right.
	var parts: Array[Control] = [card.sprite, info]
	if card.body_view:
		parts.append(card.body_view)
	if not left:
		parts.reverse()
	for part in parts:
		card.add_child(part)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	var hover := HoverComponent.new()
	hover.scene = POPUP
	card.add_child(hover)
	card._refresh(false)
	return card


# --- Replay ---

## Shows the move this unit telegraphed for the turn, faint, with its targets.
func show_intent(event: Dictionary) -> void:
	_show_move(event, INTENT_ALPHA)


## Marks this unit as acting: tinted, with its move at full strength. Its guard drops, as in Battle.
func act(event: Dictionary) -> void:
	sprite.tint(ACTING_COLOR)
	guard = 0
	last_fizzle = ""
	_show_move(event, 1.0)
	_refresh(false)


## Back to resting after its action: the side's colour and no move shown.
func rest() -> void:
	if alive:
		sprite.tint(_base_color)
	clear_move()


## Hides the move slot.
func clear_move() -> void:
	_move_icon.texture = null
	_move_label.text = ""


## Applies a move's event to hp, guard and body; `animate` is false while the replay skips.
func apply(event: Dictionary, animate: bool) -> void:
	if event.type == "body" and body_view:
		body_view.show_body(event.body, animate)
	if event.type == "kit":
		kit = event.kit
	if event.type == "fizzle":
		last_fizzle = event.why
	if event.type == "answer":
		answers[event.question] = event
		if body_view and event.has("at"):
			body_view.mark(event.at, event.right)
	if event.has("hp"):
		hp = event.hp
	if event.type == "guard":
		guard = event.amount
	guard = maxi(guard - event.get("absorbed", 0), 0)
	_refresh(animate)


## Knocked out: the dead tint and no move; the sprite blinks once when `animate`.
func die(animate: bool) -> void:
	alive = false
	hp = 0
	guard = 0
	sprite.tint(DEAD_COLOR)
	if animate:
		sprite.die()
	clear_move()
	if body_view:
		body_view.set_dead()
	_refresh(animate)
	_name_label.add_theme_color_override("font_color", MUTED_TEXT)


## Smaller, for a side with more units than the stage has room for at full size: a smaller sprite and name.
func set_compact(on: bool) -> void:
	sprite.custom_minimum_size = COMPACT_SPRITE if on else UnitSprite.SIZE
	if on:
		_name_label.add_theme_font_size_override("font_size", 13)
	else:
		_name_label.remove_theme_font_size_override("font_size")


## Returns true while the move slot shows a move.
func shows_move() -> bool:
	return _move_icon.texture != null or not _move_label.text.is_empty()


## The targets text in the move slot, such as "→ knight".
func move_text() -> String:
	return _move_label.text


# --- Pieces ---

func _build_info(left: bool) -> VBoxContainer:
	var align := HORIZONTAL_ALIGNMENT_LEFT if left else HORIZONTAL_ALIGNMENT_RIGHT
	var row_align := BoxContainer.ALIGNMENT_BEGIN if left else BoxContainer.ALIGNMENT_END
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 2)
	info.alignment = BoxContainer.ALIGNMENT_CENTER

	_name_label = Label.new()
	_name_label.text = unit_name if unit_id == unit_name.to_lower() else "%s  %s" % [unit_name, unit_id]
	_name_label.horizontal_alignment = align
	info.add_child(_name_label)

	var hp_row := HBoxContainer.new()
	hp_row.alignment = row_align
	bar = HealthBar.new()
	_hp_label = Label.new()
	_hp_label.add_theme_font_size_override("font_size", 13)
	_hp_label.custom_minimum_size.x = 52
	_hp_label.horizontal_alignment = align
	hp_row.add_child(bar)
	hp_row.add_child(_hp_label)
	if not left:
		hp_row.move_child(_hp_label, 0)
	info.add_child(hp_row)

	var move_row := HBoxContainer.new()
	move_row.alignment = row_align
	move_row.custom_minimum_size.y = ICON_SIZE.y
	_move_icon = TextureRect.new()
	_move_icon.custom_minimum_size = ICON_SIZE
	_move_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_move_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_move_label = Label.new()
	_move_label.add_theme_font_size_override("font_size", 13)
	move_row.add_child(_move_icon)
	move_row.add_child(_move_label)
	info.add_child(move_row)

	_kit_label = Label.new()
	_kit_label.add_theme_font_size_override("font_size", 13)
	_kit_label.add_theme_color_override("font_color", UnitSprite.FIZZLE_COLOR)
	_kit_label.horizontal_alignment = align
	_kit_label.visible = not kit.is_empty()
	info.add_child(_kit_label)
	return info


## A kit as one short line: "mana 2/6", a rope as "rope e2 → e4 → e1", a list as "[3, 0, 7]".
static func kit_text(value: Dictionary) -> String:
	var parts: Array[String] = []
	for key: String in value:
		if key.begins_with("max"):
			continue
		var item: Variant = value[key]
		var cap := "max" + key.capitalize().replace(" ", "")
		if value.has(cap):
			parts.append("%s %s/%s" % [key, item, value[cap]])
		elif item is Dictionary and item.has("nodes"):
			var order := RopeKit.order(item)
			var targets := order.map(func(k: String) -> String: return str(item.nodes[k].get("target", k)))
			parts.append("%s %s" % [key, " → ".join(targets) if not targets.is_empty() else "empty"])
		else:
			parts.append("%s %s" % [key, JSON.stringify(item)])
	return "  ".join(parts)


func _show_move(event: Dictionary, alpha: float) -> void:
	var move_id: String = event.get("move", event.get("action", ""))
	_move_icon.texture = LookCatalog.icon(move_id)
	_move_icon.modulate.a = alpha
	_move_label.modulate.a = alpha
	var targets: Array = event.get("targets", [event.target] if event.has("target") else [])
	var words := " ".join(targets.map(func(t: Variant) -> String: return str(t)))
	if _move_icon.texture == null:
		words = ("%s %s" % [move_id, words]).strip_edges()
	elif not words.is_empty():
		words = "→ " + words
	_move_label.text = words


func _refresh(animate: bool) -> void:
	bar.set_hp(hp, max_hp, guard, animate)
	_kit_label.text = kit_text(kit)
	_hp_label.text = "%d/%d" % [hp, max_hp]
	if guard > 0:
		_hp_label.text += " +%d" % guard
	if not alive:
		_hp_label.text = "KO"
