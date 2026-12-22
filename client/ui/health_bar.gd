class_name HealthBar
extends Control
## A unit's hp as a flat bar: hp filled, lost hp as a ghost that drains after a hit,
## and its guard as a strip underneath.

const SIZE := Vector2(120, 12)
const GUARD_HEIGHT := 3.0
const GHOST_DELAY := 0.25
const GHOST_SECONDS := 0.3
const FRAME_COLOR := Color(0.55, 0.55, 0.6)
const EMPTY_COLOR := Color(0.08, 0.08, 0.1)
const HP_COLOR := Color(0.45, 0.9, 0.5)
const LOW_HP_COLOR := Color(0.95, 0.45, 0.35)
const GHOST_COLOR := Color(1.0, 0.95, 0.85)
const GUARD_COLOR := Color(0.7, 0.85, 1.0)
const LOW_HP := 0.3  # below this share of max hp the bar turns red

var hp: int = 0
var max_hp: int = 1
var guard: int = 0
## The hp drawn as just lost; drains down to `hp`.
var ghost: float = 0.0:
	set(value):
		ghost = value
		queue_redraw()

var _tween: Tween


func _init() -> void:
	custom_minimum_size = SIZE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows new numbers; with `animate` a loss leaves a ghost that drains, without it the bar snaps.
func set_hp(new_hp: int, new_max_hp: int, new_guard: int, animate: bool) -> void:
	if _tween:
		_tween.kill()
	var lost := new_hp < hp
	hp = new_hp
	max_hp = maxi(new_max_hp, 1)
	guard = maxi(new_guard, 0)
	if animate and lost:
		_tween = create_tween()
		_tween.tween_interval(GHOST_DELAY)
		_tween.tween_property(self, "ghost", float(hp), GHOST_SECONDS)
	else:
		ghost = hp
	queue_redraw()


func _draw() -> void:
	var bar := Rect2(Vector2.ZERO, Vector2(size.x, size.y - GUARD_HEIGHT - 1))
	draw_rect(bar, FRAME_COLOR)
	var inner := bar.grow(-1)
	draw_rect(inner, EMPTY_COLOR)
	var share := clampf(float(hp) / max_hp, 0.0, 1.0)
	var ghost_share := clampf(ghost / max_hp, share, 1.0)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * ghost_share, inner.size.y)), GHOST_COLOR)
	draw_rect(Rect2(inner.position, Vector2(inner.size.x * share, inner.size.y)),
		LOW_HP_COLOR if share < LOW_HP else HP_COLOR)
	if guard > 0:
		var guard_share := clampf(float(guard) / max_hp, 0.0, 1.0)
		draw_rect(Rect2(0, size.y - GUARD_HEIGHT, size.x * guard_share, GUARD_HEIGHT), GUARD_COLOR)
