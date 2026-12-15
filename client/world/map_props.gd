class_name MapProps
extends Node2D
## The small things that make a chapter's region feel lived in: grass and torches in the basics yard,
## roots and mushrooms in the lists wood, pipes and grain sheaves in the arrays town. Scattered the same
## way every time (seeded by the chapter's id), kept off the stops and paths, and gently moving.

const PER_AREA := 1.0 / 11000.0  # props per square pixel of a region
const STOP_CLEARANCE := 70.0
const PATH_CLEARANCE := 28.0
const HEADING_CLEARANCE := 120.0  # below a region's top, where its heading sits
const EDGE := 26.0
const FPS := 20.0  # how often the props redraw
const FLAME := Color(1.0, 0.7, 0.25)
const FLAME_CORE := Color(1.0, 0.95, 0.6)
const WOOD := Color(0.35, 0.24, 0.15)
const GRAIN := Color(0.85, 0.72, 0.4)
const CAP := Color(0.8, 0.35, 0.3)
## What grows in each chapter; a chapter not listed gets grass.
const KINDS := {
	"basics": ["grass", "grass", "grass", "torch", "stone"],
	"lists": ["root", "root", "mushroom", "grass", "grass"],
	"arrays": ["pipe", "grain", "grain", "crate", "grass"],
}

## Each prop: {kind, at, ink (the chapter's light colour), phase}.
var props: Array[Dictionary] = []

var _time := 0.0
var _since_draw := 0.0


## Scatters props over `world`'s chapter regions, clear of its stops and paths.
func build(world: WorldMap) -> void:
	props.clear()
	var stops: Array[Vector2] = []
	for stop: String in world.nodes:
		stops.append(world.nodes[stop].position)
	var paths := _paths(world)
	for chapter in world.campaign.chapters:
		var region := world.region_of(chapter)
		if region.has_area():
			_scatter(chapter, region, stops, paths)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	_since_draw += delta
	if _since_draw >= 1.0 / FPS:
		_since_draw = 0.0
		queue_redraw()


func _draw() -> void:
	for prop in props:
		var at: Vector2 = prop.at
		var ink: Color = prop.ink
		var t: float = _time + prop.phase
		match prop.kind:
			"grass": _grass(at, ink, t)
			"torch": _torch(at, t)
			"stone": _stone(at, ink)
			"root": _root(at, ink, prop.phase)
			"mushroom": _mushroom(at, ink)
			"pipe": _pipe(at, ink, t)
			"grain": _grain(at, t)
			"crate": _crate(at, ink)


# --- Placing ---

func _scatter(chapter: Chapter, region: Rect2, stops: Array[Vector2], paths: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(chapter.id)
	var kinds: Array = KINDS.get(chapter.id, ["grass"])
	var ink := chapter.color.lightened(0.35)
	var wanted := int(region.get_area() * PER_AREA)
	var inner := Rect2(region.position + Vector2(EDGE, HEADING_CLEARANCE), region.size - Vector2(EDGE * 2, HEADING_CLEARANCE + EDGE))
	var placed := 0
	for attempt in wanted * 4:
		if placed >= wanted:
			break
		var at := Vector2(rng.randf_range(inner.position.x, inner.end.x), rng.randf_range(inner.position.y, inner.end.y))
		if _clear(at, stops, paths):
			props.append({"kind": kinds[rng.randi() % kinds.size()], "at": at, "ink": ink, "phase": rng.randf() * TAU})
			placed += 1


func _clear(at: Vector2, stops: Array[Vector2], paths: Array) -> bool:
	for stop in stops:
		if at.distance_to(stop) < STOP_CLEARANCE:
			return false
	for path: Array in paths:
		if at.distance_to(Geometry2D.get_closest_point_to_segment(at, path[0], path[1])) < PATH_CLEARANCE:
			return false
	return true


## Every path on the map as [from, to]: stage to stage, and npc to the stage it stands near.
func _paths(world: WorldMap) -> Array:
	var found := []
	for stage in world.campaign.stages:
		for required in stage.requires:
			if world.nodes.has(required):
				found.append([world.nodes[required].position, stage.position])
	for npc in world.campaign.npcs:
		if world.nodes.has(npc.near):
			found.append([world.nodes[npc.near].position, npc.position])
	return found


# --- Props ---

func _grass(at: Vector2, ink: Color, t: float) -> void:
	var sway := sin(t * 1.6) * 2.5
	for blade in [-4.0, 0.0, 4.0]:
		draw_line(at + Vector2(blade, 0), at + Vector2(blade * 1.6 + sway, -9 - absf(blade)), ink, 1.5)


func _torch(at: Vector2, t: float) -> void:
	var flicker := 1.0 + 0.18 * sin(t * 11.0) + 0.1 * sin(t * 17.0)
	var glow := FLAME
	glow.a = 0.12
	draw_circle(at + Vector2(0, -16), 16 * flicker, glow)
	draw_line(at, at + Vector2(0, -12), WOOD, 3.0)
	draw_circle(at + Vector2(0, -16), 4.5 * flicker, FLAME)
	draw_circle(at + Vector2(0, -15), 2.2 * flicker, FLAME_CORE)


func _stone(at: Vector2, ink: Color) -> void:
	draw_circle(at, 6, ink.darkened(0.3))
	draw_circle(at + Vector2(7, 2), 4, ink.darkened(0.4))


func _root(at: Vector2, ink: Color, phase: float) -> void:
	var bend := 1.0 if phase > PI else -1.0
	draw_polyline([at + Vector2(-14, 2), at + Vector2(-6, -3 * bend), at + Vector2(2, 2), at + Vector2(10, -2 * bend),
		at + Vector2(16, 3)], ink.darkened(0.2), 2.0)
	draw_line(at + Vector2(2, 2), at + Vector2(5, 8), ink.darkened(0.2), 1.5)


func _mushroom(at: Vector2, ink: Color) -> void:
	draw_rect(Rect2(at + Vector2(-1.5, -6), Vector2(3, 6)), ink)
	draw_arc(at + Vector2(0, -6), 5, PI, TAU, 10, CAP, 4.0)


func _pipe(at: Vector2, ink: Color, t: float) -> void:
	var metal := ink.darkened(0.15)
	draw_rect(Rect2(at + Vector2(-16, -3), Vector2(24, 6)), metal)
	draw_rect(Rect2(at + Vector2(8, -12), Vector2(6, 15)), metal)
	draw_rect(Rect2(at + Vector2(-4, -4), Vector2(3, 8)), ink.lightened(0.2))
	var puff := fmod(t * 0.5, 1.0)  # a wisp of steam rising and fading from the open end
	var steam := Color(1, 1, 1, 0.25 * (1.0 - puff))
	draw_circle(at + Vector2(11, -14 - puff * 14), 2 + puff * 3, steam)


func _grain(at: Vector2, t: float) -> void:
	var sway := sin(t * 1.3) * 1.5
	for stalk in [-3.0, 0.0, 3.0]:
		var top := at + Vector2(stalk * 1.4 + sway, -14)
		draw_line(at + Vector2(stalk * 0.5, 0), top, GRAIN.darkened(0.25), 1.2)
		draw_circle(top, 1.8, GRAIN)
	draw_line(at + Vector2(-3, -4), at + Vector2(3, -4), WOOD, 1.5)


func _crate(at: Vector2, ink: Color) -> void:
	var box := Rect2(at + Vector2(-7, -12), Vector2(14, 12))
	draw_rect(box, WOOD)
	draw_rect(box, ink.darkened(0.3), false, 1.5)
	draw_line(box.position, box.end, ink.darkened(0.3), 1.0)
