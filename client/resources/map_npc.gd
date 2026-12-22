class_name MapNpc
extends Resource
## Someone standing on the world map: a stop joined by a path to one level, open whenever that level is.
## Who they are (name, look, colour) is the Character with the same id; what they say is the story
## scenes that play on "@ talk <id>".

## A Character's id, unique among the map's levels and npcs; it is also what Progress saves when the hero stands here.
@export var id: String = ""
## The level whose node this stop is joined to.
@export var near: String = ""
@export var position: Vector2 = Vector2.ZERO
## The name of the place they stand in, such as "Tallow Camp"; "" for just their own name.
@export var place: String = ""
