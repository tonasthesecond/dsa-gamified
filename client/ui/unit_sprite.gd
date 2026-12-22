class_name UnitSprite
extends Control
## One unit on the stage: its LookCatalog sprite (a plain box when it has none),
## tinted (a coloured sprite only faintly, LookCatalog.tint_for), and the effects a move plays on it.

const SIZE := Vector2(64, 64)  # a 16×16 sprite at 4×
const STAMP_SIZE := Vector2(32, 32)  # an 8×8 icon at 4×
const EFFECT_SECONDS := 0.4  # under BattleScreen.step_seconds
const SHAKE_PIXELS := 4.0
const STAMP_SECONDS := EFFECT_SECONDS / 3  # the icon lands before the blink
const FLOAT_PIXELS := 28.0
const FLOAT_FONT_SIZE := 20
const DAMAGE_COLOR := Color(1.0, 0.95, 0.85)
const HEAL_COLOR := Color(0.45, 1.0, 0.55)
const GUARD_COLOR := Color(0.7, 0.85, 1.0)
## A skill's colour everywhere (BattleScreen.SKILL_TAG): a fizzle floats in it.
const FIZZLE_COLOR := Color(0.55, 0.75, 1.0)
const BLOCKED_COLOR := Color(0.7, 0.7, 0.7)
const CRIT_COLOR := Color(1.0, 0.85, 0.2)
const RIGHT_COLOR := Color(0.45, 1.0, 0.55)
const WRONG_COLOR := Color(1.0, 0.4, 0.35)
const ANSWER_RISE := 22.0  # answers float from above the middle, clear of the damage numbers
const DEAD_ALPHA := 0.4  # a knocked-out unit fades to this
const DEAD_SINK := 6.0  # and sinks this far
const CRIT_POP := 1.6  # "CRIT!" lands this much bigger, then settles

var _body: Control  # the tinted sprite; shaken on a hit
var _texture: Texture2D
var _flash: Control  # a copy over the body that blinks white or pulses a colour
var _shake: Tween
var _flash_tween: Tween


## A sprite for a UnitDef name, mirrored for the right side, in its resting colour.
static func create(unit_name: String, mirrored: bool, color: Color) -> UnitSprite:
	var sprite := UnitSprite.new()
	sprite.custom_minimum_size = SIZE
	sprite.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var texture := LookCatalog.unit(unit_name)
	sprite._texture = texture
	sprite._body = _layer(texture, mirrored)
	sprite.add_child(sprite._body)
	sprite._flash = _layer(texture, mirrored)
	sprite._flash.modulate.a = 0.0
	sprite._body.add_child(sprite._flash)
	sprite.tint(color)
	return sprite


## Sets the resting colour: the side's, acting or dead.
func tint(color: Color) -> void:
	_body.self_modulate = LookCatalog.tint_for(_texture, color)


# --- Effects ---

## A hit: the move's icon stamps on (the shield when the guard took it all),
## then the sprite blinks and shakes, and the damage floats up.
func hit(amount: int, absorbed: int, move_id: String) -> void:
	_stamp(LookCatalog.icon(move_id if amount > 0 else "block"))
	var text := "-%d" % amount
	if absorbed > 0:
		text += " (%d guarded)" % absorbed
	_float(text, DAMAGE_COLOR if amount > 0 else GUARD_COLOR)
	if amount > 0:
		_blink(STAMP_SECONDS)
		_shake_once(STAMP_SECONDS)


## Healing: a green pulse and the amount floats up; nothing when it healed 0.
func heal(amount: int) -> void:
	if amount <= 0:
		return
	_pulse(HEAL_COLOR)
	_float("+%d" % amount, HEAL_COLOR)


## A guard raised: the shield stamps on and the amount floats up.
func guard(amount: int) -> void:
	_stamp(LookCatalog.icon("block"))
	_float("guard %d" % amount, GUARD_COLOR)


## A move a level rule bounced off this unit.
func blocked() -> void:
	_float("blocked", BLOCKED_COLOR)


## A move of this unit's that did nothing (or landed short, when `partial`).
func fizzled(partial: bool) -> void:
	_float("stopped" if partial else "fizzle", FIZZLE_COLOR)


## An answer about a move on this unit: a right crit pulses gold and floats "CRIT!",
## anything else floats the question with a tick or a cross.
func answered(question: String, right: bool) -> void:
	if question == "crit" and right:
		_pulse(CRIT_COLOR)
		var label := _float("CRIT!", CRIT_COLOR, -ANSWER_RISE)
		label.pivot_offset = label.size / 2
		label.scale = Vector2(CRIT_POP, CRIT_POP)
		label.create_tween().tween_property(label, "scale", Vector2.ONE, STAMP_SECONDS) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return
	_float("%s %s" % [question, "✓" if right else "✗"], RIGHT_COLOR if right else WRONG_COLOR, -ANSWER_RISE)


## Knocked out: one last blink, then it sinks and fades to DEAD_ALPHA; at once when not `animate`.
func die(animate: bool = true) -> void:
	if not animate:
		_body.modulate.a = DEAD_ALPHA
		return
	_blink()
	var fade := create_tween().set_parallel()
	fade.tween_property(_body, "modulate:a", DEAD_ALPHA, EFFECT_SECONDS * 2).set_delay(EFFECT_SECONDS)
	fade.tween_property(_body, "position:y", DEAD_SINK, EFFECT_SECONDS * 2).set_delay(EFFECT_SECONDS)


# --- Pieces ---

static func _layer(texture: Texture2D, mirrored: bool) -> Control:
	var layer: Control
	if texture:
		var rect := TextureRect.new()
		rect.texture = texture
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.flip_h = mirrored
		layer = rect
	else:
		layer = ColorRect.new()
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return layer


func _blink(delay: float = 0.0) -> void:
	_flash_to(Color.WHITE, [1.0, 0.0, 1.0, 0.0], delay)


func _pulse(color: Color) -> void:
	_flash_to(color, [0.8, 0.0])


## Steps the flash layer's alpha through `alphas` within EFFECT_SECONDS, after `delay`.
func _flash_to(color: Color, alphas: Array, delay: float = 0.0) -> void:
	if _flash_tween:
		_flash_tween.kill()
	_flash.modulate = Color(color, 0.0)
	_flash_tween = create_tween()
	_flash_tween.tween_interval(delay)
	for alpha: float in alphas:
		_flash_tween.tween_property(_flash, "modulate:a", alpha, EFFECT_SECONDS / alphas.size())


func _shake_once(delay: float) -> void:
	if _shake:
		_shake.kill()
	_body.position = Vector2.ZERO
	_shake = create_tween()
	_shake.tween_interval(delay)
	for x: float in [SHAKE_PIXELS, -SHAKE_PIXELS, SHAKE_PIXELS / 2, 0.0]:
		_shake.tween_property(_body, "position:x", x, EFFECT_SECONDS / 4)


## An icon over the sprite that pops from large and fades.
func _stamp(texture: Texture2D) -> void:
	if texture == null:
		return
	var stamp := TextureRect.new()
	stamp.texture = texture
	stamp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	stamp.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	stamp.size = STAMP_SIZE
	stamp.position = (SIZE - STAMP_SIZE) / 2
	stamp.pivot_offset = STAMP_SIZE / 2
	stamp.scale = Vector2(1.75, 1.75)
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.z_index = 1
	add_child(stamp)
	var tween := stamp.create_tween()
	tween.tween_property(stamp, "scale", Vector2.ONE, STAMP_SECONDS)
	tween.tween_property(stamp, "modulate:a", 0.0, EFFECT_SECONDS * 2 / 3)
	tween.tween_callback(stamp.queue_free)


## Text that rises from the sprite's middle (moved by `rise`) and fades; returns its label.
func _float(text: String, color: Color, rise: float = 0.0) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_font_size_override("font_size", FLOAT_FONT_SIZE)
	label.size = Vector2(SIZE.x * 3, FLOAT_FONT_SIZE + 8)
	var above := get_children().filter(func(child: Node) -> bool:
		return child is Label and not child.is_queued_for_deletion()).size()
	label.position = Vector2(-SIZE.x, (SIZE.y - label.size.y) / 2 + (rise if above == 0 else -above * label.size.y))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.z_index = 2
	add_child(label)
	_keep_on_screen(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - FLOAT_PIXELS, EFFECT_SECONDS * 1.5)
	tween.tween_property(label, "modulate:a", 0.0, EFFECT_SECONDS * 1.5).set_delay(EFFECT_SECONDS / 2)
	tween.chain().tween_callback(label.queue_free)
	return label


## Slides a float sideways so its words never run past the window's edge.
func _keep_on_screen(label: Label) -> void:
	if not is_inside_tree():
		return
	var words := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, FLOAT_FONT_SIZE).x
	var middle := global_position.x + label.position.x + label.size.x / 2
	var half := words / 2 + 8
	label.position.x += clampf(middle, half, get_viewport_rect().size.x - half) - middle
