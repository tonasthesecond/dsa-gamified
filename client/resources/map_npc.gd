class_name MapNpc
extends Resource
## Someone standing on the world map: a stop joined by a path to one level, open whenever that level is,
## who says their dialogue when the hero stands there and presses interact.

## Unique among the map's levels and npcs; it is also what Progress saves when the hero stands here.
@export var id: String = ""
@export var name: String = ""
## A sprite in art/units/ by name, such as "Guide".
@export var look: String = "Guide"
@export var color: Color = Color.WHITE
## The level whose node this stop is joined to.
@export var near: String = ""
@export var position: Vector2 = Vector2.ZERO
@export var dialogue: Dialogue
