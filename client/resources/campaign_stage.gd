class_name CampaignStage
extends Resource
## One campaign level: its chapter, where its node sits on the map, and the levels to clear before it opens.

## A file name in data/levels/.
@export var level: String = ""
## Level ids that must all be cleared first; empty for the first level. Each is also a path on the map.
@export var requires: Array[String] = []
## A Chapter's id.
@export var chapter: String = ""
## Where the level's node sits on the map, in pixels.
@export var position: Vector2 = Vector2.ZERO
## Played before this level's first fight.
@export var intro: Dialogue
